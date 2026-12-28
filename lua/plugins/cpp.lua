-- C/C++ tooling.
-- The clangd LSP itself comes from `lazyvim.plugins.extras.lang.clangd`
-- (enabled in lua/user/lazyvim.json); format-on-save opt-in lives in autoformat.lua.
--
-- A save formats only the lines it changes: formatting all of the file rewrote 95% of the Linux
-- drivers around a one-line edit. <leader>cf still formats the whole file, or the selection.

-- the project's .clang-format, or Google style when there is none
local STYLE = { "--style=file", "--fallback-style=Google" }

--- The file as it is on disk, in the form the buffer has it. nil when there is none yet.
local function saved_text(buf)
  local file = io.open(vim.api.nvim_buf_get_name(buf), "rb")
  local text = file and file:read("*a") or ""
  if file then
    file:close()
  end
  if not text:find("%S") then
    return
  end
  local encoding = vim.bo[buf].fileencoding
  if encoding ~= "" and encoding ~= "utf-8" then
    text = vim.iconv(text, encoding, "utf-8") or text
  end
  text = text:gsub("^\239\187\191", "") -- byte order mark
  if vim.bo[buf].fileformat == "dos" then
    text = text:gsub("\r\n", "\n")
  end
  return text:sub(-1) == "\n" and text or text .. "\n"
end

--- Without a .clang-format: the stock style that the saved file follows to the letter, if any.
local function stock_style(path, text)
  local styles = vim.tbl_map(function(name)
    local arg = "--style=" .. name
    -- an error when it is missing, or the Python that it runs on
    local ok, run = pcall(vim.system, { "clang-format", arg, "--assume-filename=" .. path }, { stdin = text })
    return { arg, ok and run }
  end, { "Google", "LLVM" })
  for _, style in ipairs(styles) do
    if style[2] and style[2]:wait().stdout == text then
      return style[1]
    end
  end
end

--- The arguments that format what a save changes. nil: nothing to format.
local function changed_lines(buf)
  local old = saved_text(buf)
  if not old then
    return STYLE
  end
  local new = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  local args = {}
  for _, hunk in ipairs(vim.text.diff(old, new, { result_type = "indices" })) do
    local first, count = hunk[3], hunk[4]
    if count > 0 then
      table.insert(args, ("--lines=%d:%d"):format(first, first + count - 1))
    end
  end
  if #args > 0 then
    local path = vim.api.nvim_buf_get_name(buf)
    local own = vim.fs.find({ ".clang-format", "_clang-format" }, { path = path, upward = true })[1]
    local style = own and "--style=file" or stock_style(path, old)
    return style and vim.list_extend({ style }, args)
  end
end

local save = {} -- conform asks several times during a save
local function arguments(buf)
  -- <abuf> is the buffer of the autocommand that runs: empty for <leader>cf
  if vim.fn.expand("<abuf>") ~= tostring(buf) then
    return STYLE
  end
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  if save.buf ~= buf or save.tick ~= tick then
    save = { buf = buf, tick = tick, args = changed_lines(buf) }
  end
  return save.args
end

local function clang_format(buf)
  -- never: clangd would format all of the file
  return { arguments(buf) and "clang-format", lsp_format = "never" }
end

return {
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        c = clang_format,
        cpp = clang_format,
        objc = clang_format,
        objcpp = clang_format,
        cuda = clang_format,
      },
      formatters = {
        ["clang-format"] = {
          prepend_args = function(_, ctx)
            return arguments(ctx.buf) or STYLE
          end,
        },
      },
    },
  },
  -- macOS has no clang-format of its own
  { "mason-org/mason.nvim", opts = { ensure_installed = { "clang-format" } } },
}
