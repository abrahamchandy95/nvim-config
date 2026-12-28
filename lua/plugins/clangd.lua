-- clangd, mostly for C trees that were never built here. Without a compile database it finds none of
-- their headers: a file shows some 20 false errors, struct members do not complete, and going to a
-- definition stays on the call. So it gets every folder that makes an #include of the tree work.
-- A project with a compile database, a compile_flags.txt or a .clangd is left alone.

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
  local votes, system, after = {}, {}, {}
  for path, include in includes:gmatch("([^\n:]+):([^\n]+)") do
    if not include:find("..", 1, true) and not known[path:match("^.*/") .. include] then
      if system[include] == nil then
        system[include] = not include:find("/") and vim.uv.fs_stat(usr_include .. include) ~= nil
      end
      local folders = {}
      for _, header in ipairs(named[include:match("[^/]+$")] or {}) do
        if vim.endswith(header, "/" .. include) then
          table.insert(folders, header:sub(1, -#include - 2))
        end
      end
      for _, folder in ipairs(folders) do
        votes[folder] = (votes[folder] or 0) + 1 / #folders
        after[folder] = after[folder] or system[include]
      end
    end
  end
  local folders = vim.tbl_keys(votes)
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
            local built = vim.fs.root(buf, { BUILT })
            local root = built or vim.fs.root(buf, { ".git", "Makefile" })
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
