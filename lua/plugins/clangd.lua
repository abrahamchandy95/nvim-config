-- clangd, mostly for C trees that were never built here. Without a compile database it finds none of
-- their headers: a file shows some 20 false errors, struct members do not complete, and going to a
-- definition stays on the call. So it gets every folder that makes an #include of the tree work.
-- A project with a compile database (also in build/, where CMake puts it), a compile_flags.txt or a
-- .clangd is left alone.

local BUILT = { "compile_commands.json", "compile_flags.txt", ".clangd" }

--- Where the headers of the C library are. macOS has no /usr/include: they are in the SDK.
local usr_include ---@type string?
local function system_includes()
  if not usr_include then
    local ok, sdk = pcall(vim.fn.system, { "xcrun", "--show-sdk-path" })
    usr_include = (ok and vim.v.shell_error == 0 and vim.trim(sdk) or "") .. "/usr/include/"
  end
  return usr_include
end

--- Whether a compile database has nothing in it: "[]", which bear writes when make had nothing to do.
local function empty(path)
  local file = vim.uv.fs_stat(path)
  return file and file.size < 10
end

--- Whether the compile database of a project names an SDK that an update of Xcode has removed.
local function outdated(root)
  for _, name in ipairs({ "/compile_commands.json", "/build/compile_commands.json" }) do
    local file = root and io.open(root .. name)
    if file then
      local sdk = (file:read(65536) or ""):match('%-isysroot[", ]+([^", ]+)')
      file:close()
      return sdk and not vim.uv.fs_stat(sdk)
    end
  end
end

--- Runs in a thread, so a big tree never blocks typing.
local function guess(includes, files, system, opened)
  local known, named = {}, {}
  for path in files:gmatch("[^\n]+") do
    local name = path:match("[^/]+$")
    known[path], named[name] = true, named[name] or {}
    table.insert(named[name], path)
  end
  -- Folders with a header named like one of the C library, which they must not replace. These five are not in its
  -- folder: they come with the compiler.
  local after, compiler = {}, { "stdalign.h", "stdarg.h", "stdatomic.h", "stdbool.h", "stdnoreturn.h" }
  local exists = {} ---@type table<string, boolean>
  local function of_system(include)
    if exists[include] == nil then
      local there = include:find("%.h$") and vim.uv.fs_stat(system .. include)
      exists[include] = there ~= nil or vim.list_contains(compiler, include)
    end
    return exists[include]
  end
  for path in pairs(known) do
    local folder, name = path:match("^(.*)/([^/]+)$")
    after[folder] = after[folder] or of_system(name)
  end
  local votes = {}
  for path, include in includes:gmatch("([^\n:]+):([^\n]+)") do
    local found = known[path:match("^.*/") .. include] or vim.list_contains(compiler, include)
    if not found and not include:find("..", 1, true) then
      local folders = {}
      for _, header in ipairs(named[include:match("[^/]+$")] or {}) do
        if vim.endswith(header, "/" .. include) then
          table.insert(folders, header:sub(1, -#include - 2))
        end
      end
      for _, folder in ipairs(folders) do
        votes[folder] = (votes[folder] or 0) + 1 / #folders
        after[folder] = after[folder] or include:find("^sys/") and of_system(include) -- <sys/time.h>
      end
    end
  end
  local folders = vim.tbl_keys(votes)
  for _, folder in ipairs(folders) do
    -- the headers of C++ include <version>, and macOS would take a file VERSION for it
    after[folder] = after[folder] or vim.uv.fs_stat(folder .. "/version") ~= nil
  end
  --- How much of its path a folder has in common with the file that was opened: the nearest of equal ones comes first.
  local function near(folder)
    local n = 1
    while n <= #folder and folder:byte(n) == opened:byte(n) do
      n = n + 1
    end
    return n
  end
  table.sort(folders, function(a, b)
    if votes[a] ~= votes[b] then
      return votes[a] > votes[b]
    end
    return near(a) > near(b) or near(a) == near(b) and a < b
  end)
  -- #include "util.h" or "Math.h" takes the project's file: macOS has headers of those names, and ignores case.
  -- <string.h> or <stdint.h> still takes the real one, not a folder's own. A folder behind such a one comes after the
  -- real ones too, or it would overtake it.
  local found, last = {}, false
  for _, folder in ipairs(folders) do
    last = last or after[folder]
    vim.list_extend(found, { "-iquote" .. folder, (last and "-idirafter" or "-I") .. folder })
  end
  return table.concat(found, "\n")
end

-- By project. lazy.nvim reads this file again when it was changed, but the servers that run keep the table they know.
_G.clangd_flags = _G.clangd_flags or {}
local flags = _G.clangd_flags ---@type table<string, string[]>
local function find_flags(root, opened, done)
  local sources = "*.{c,cc,cpp,cxx,h,hh,hpp,hxx,inl,inc,def}"
  local include = [[^\s*#\s*include\s*["<]([^">]+)[">].*]]
  local system = system_includes() -- asked here: vim.fn is not allowed in the callbacks below
  vim.system({ "rg", "--files", "-g", sources, root }, function(files)
    vim.system({ "rg", "-No", "--no-heading", "-r", "$1", "-g", sources, include, root }, function(includes)
      local work = vim.uv.new_work(guess, function(found)
        flags[root] = vim.split(found, "\n", { trimempty = true })
        vim.schedule(done)
      end)
      work:queue(includes.stdout, files.stdout, system, opened)
    end)
  end)
end

--- The folders that a project got, without their order: of equal ones it depends on the file that was opened or saved.
local function folders(root)
  local found = vim.tbl_filter(function(flag)
    return vim.startswith(flag, "-iquote")
  end, flags[root])
  table.sort(found)
  return found
end

-- A header that is still missing after a save can be in a folder that is newer than the search: look again, and start
-- clangd anew when there are others now.
local looking = {} ---@type table<string, boolean> by project
vim.api.nvim_create_autocmd("BufWritePost", {
  group = vim.api.nvim_create_augroup("clangd_new_folders", { clear = true }),
  callback = function(ev)
    local client = vim.lsp.get_clients({ bufnr = ev.buf, name = "clangd" })[1]
    local root = client and client.root_dir
    if not root or not flags[root] or looking[root] then
      return
    end
    looking[root] = true
    vim.defer_fn(function() -- clangd needs a moment to report it
      local missing = vim.iter(vim.diagnostic.get()):any(function(d)
        return d.code == "pp_file_not_found" and vim.startswith(vim.api.nvim_buf_get_name(d.bufnr), root .. "/")
      end)
      if not missing then
        looking[root] = nil
        return
      end
      local before = folders(root)
      find_flags(root, vim.api.nvim_buf_get_name(ev.buf), function()
        looking[root] = nil
        for _, server in ipairs(vim.lsp.get_clients({ name = "clangd" })) do
          if server.root_dir == root and not vim.deep_equal(before, folders(root)) then
            local buf = next(server.attached_buffers) -- the saved file can be closed by now
            if buf then
              vim.api.nvim_buf_call(buf, function()
                vim.cmd("silent! lsp restart") -- without a name: not the servers of other projects
              end)
            else
              server:stop()
            end
          end
        end
      end)
    end, 1000)
  end,
})

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          cmd = {
            "clangd",
            "--background-index",
            "--clang-tidy",
            "--header-insertion=iwyu",
            "--completion-style=detailed",
            -- accepting a call adds only its parentheses, as in go.lua: typing the arguments
            -- replaced the first placeholder and left the others behind
            "--function-arg-placeholders=0",
            "--fallback-style=Google", -- as in cpp.lua
            -- or each edit adds the whole command line, with every guessed folder, to lsp.log
            "--log=error",
          },
          -- One clangd for the repository. The extra started one for every folder with a Makefile.
          root_dir = function(buf, start)
            local folder = vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
            local in_build = vim.fs.find("build/compile_commands.json", { path = folder, upward = true })[1]
            local built = vim.fs.root(buf, { BUILT })
            if not built or empty(built .. "/compile_commands.json") then
              built = in_build and not empty(in_build) and vim.fs.dirname(vim.fs.dirname(in_build)) or nil
            end
            local root = built or vim.fs.root(buf, ".git")
            if not root then -- the sources of an archive: the topmost folder that tells how to build them
              local files = vim.fs.find({ "Makefile", "CMakeLists.txt", "configure" }, {
                path = folder,
                upward = true,
                stop = vim.env.HOME,
                limit = math.huge,
              })
              root = files[1] and vim.fs.dirname(files[#files])
            end
            if built or not root or flags[root] then
              return start(root)
            end
            find_flags(root, vim.api.nvim_buf_get_name(buf), function()
              if vim.api.nvim_buf_is_valid(buf) then
                start(root)
              end
            end)
          end,
          before_init = function(params, config)
            params.initializationOptions.fallbackFlags = flags[config.root_dir]
          end,
          handlers = {
            -- When a header is still missing or refuses to compile, all other errors follow from it. A compile database
            -- knows better, unless an update of Xcode has removed its SDK: then not even <assert.h> is found.
            ["textDocument/publishDiagnostics"] = function(err, result, ctx)
              local causes = vim.tbl_filter(function(d)
                return d.code == "pp_file_not_found" or d.code == "pp_hash_error"
              end, result and result.diagnostics or {})
              local root = vim.lsp.get_client_by_id(ctx.client_id).root_dir
              if causes[1] and (flags[root] or outdated(root)) then
                result.diagnostics = causes
              end
              vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
            end,
          },
        },
      },
    },
  },
}
