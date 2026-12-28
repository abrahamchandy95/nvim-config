-- clangd, mostly for C trees that were never built here. Without a compile database it finds none of
-- their headers: a file shows some 20 false errors, struct members do not complete, and going to a
-- definition stays on the call. So it gets every folder that makes an #include of the tree work.
-- A project with a compile database (also in build/, where CMake puts it), a compile_flags.txt or a
-- .clangd is left alone.

local BUILT = { "compile_commands.json", "compile_flags.txt", ".clangd" }

--- Where the headers of the C library are. macOS has no /usr/include: they are in the SDK.
local function system_includes()
  if vim.fn.has("mac") == 1 then
    local ok, sdk = pcall(vim.fn.system, { "xcrun", "--show-sdk-path" })
    if ok and vim.v.shell_error == 0 then
      return vim.trim(sdk) .. "/usr/include/"
    end
  end
  return "/usr/include/"
end

--- Runs in a thread, so a big tree never blocks typing.
local function guess(includes, files, usr_include)
  local known, named = {}, {}
  for path in files:gmatch("[^\n]+") do
    local name = path:match("[^/]+$")
    known[path], named[name] = true, named[name] or {}
    table.insert(named[name], path)
  end
  -- folders with a header named like one of the C library, which they must not replace
  local system, after = {}, {}
  for path in pairs(known) do
    local folder, name = path:match("^(.*)/([^/]+)$")
    if system[name] == nil then
      system[name] = name:find("%.h$") ~= nil and vim.uv.fs_stat(usr_include .. name) ~= nil
    end
    after[folder] = after[folder] or system[name]
  end
  local votes = {}
  for path, include in includes:gmatch("([^\n:]+):([^\n]+)") do
    if not include:find("..", 1, true) and not known[path:match("^.*/") .. include] then
      local folders = {}
      for _, header in ipairs(named[include:match("[^/]+$")] or {}) do
        if vim.endswith(header, "/" .. include) then
          table.insert(folders, header:sub(1, -#include - 2))
        end
      end
      for _, folder in ipairs(folders) do
        votes[folder] = (votes[folder] or 0) + 1 / #folders
      end
    end
  end
  local folders = vim.tbl_keys(votes)
  for _, folder in ipairs(folders) do
    -- the headers of C++ include <version>, and macOS would take a file VERSION for it
    after[folder] = after[folder] or vim.uv.fs_stat(folder .. "/version") ~= nil
  end
  table.sort(folders, function(a, b)
    if after[a] ~= after[b] then
      return after[b] -- those that must not replace a system header come last
    end
    return votes[a] > votes[b]
  end)
  return table.concat(
    vim.tbl_map(function(folder)
      -- #include "util.h" or "Math.h" takes the project's file: macOS has headers of those names, and ignores case.
      -- <string.h> or <stdint.h> still takes the real one, not a folder's own.
      return ("-iquote%s\n%s%s"):format(folder, after[folder] and "-idirafter" or "-I", folder)
    end, folders),
    "\n"
  )
end

local flags = {} ---@type table<string, string[]> by project
local function find_flags(root, done)
  local sources = "*.{c,cc,cpp,cxx,h,hh,hpp,hxx,inl,inc,def}"
  local include = [[^\s*#\s*include\s*["<]([^">]+)[">].*]]
  local usr_include = system_includes() -- asked here: vim.fn is not allowed in the callbacks below
  vim.system({ "rg", "--files", "-g", sources, root }, function(files)
    vim.system({ "rg", "-No", "--no-heading", "-r", "$1", "-g", sources, include, root }, function(includes)
      local work = vim.uv.new_work(guess, function(found)
        flags[root] = vim.split(found, "\n", { trimempty = true })
        vim.schedule(done)
      end)
      work:queue(includes.stdout, files.stdout, usr_include)
    end)
  end)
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
      local before = vim.list_slice(flags[root])
      find_flags(root, function()
        looking[root] = nil
        local now = vim.list_slice(flags[root])
        table.sort(before)
        table.sort(now)
        if not vim.deep_equal(before, now) then
          vim.cmd("silent! lsp restart clangd")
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
            local built = vim.fs.root(buf, { BUILT }) or in_build and vim.fs.dirname(vim.fs.dirname(in_build))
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
            find_flags(root, function()
              if vim.api.nvim_buf_is_valid(buf) then
                start(root)
              end
            end)
          end,
          before_init = function(params, config)
            params.initializationOptions.fallbackFlags = flags[config.root_dir]
          end,
          handlers = {
            -- When a header is still missing or refuses to compile, all other errors follow from it.
            ["textDocument/publishDiagnostics"] = function(err, result, ctx)
              if result and flags[vim.lsp.get_client_by_id(ctx.client_id).root_dir] then
                local causes = vim.tbl_filter(function(d)
                  return d.code == "pp_file_not_found" or d.code == "pp_hash_error"
                end, result.diagnostics)
                result.diagnostics = causes[1] and causes or result.diagnostics
              end
              vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
            end,
          },
        },
      },
    },
  },
}
