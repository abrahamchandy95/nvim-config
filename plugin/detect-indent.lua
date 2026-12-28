-- Indent the way the open file does, and a new file like the ones next to it. Most JSON, shell and Markdown files here
-- use two columns and C sources tabs. With the four of lua/user/options.lua, >> and Enter did not match them, and
-- formatting a script changed every line. An .editorconfig comes first, and where nothing is indented the setting of the
-- language stays.

--- What the lines of a file use for one level: a number of columns, "tab", or nil if nothing is indented.
local function level(lines)
  local seen, last = {}, ""
  for _, line in ipairs(lines) do
    local indent = line:match("^(%s*)%S")
    if indent then
      local added = indent:sub(#last + 1) -- empty unless this line is deeper than the one before
      local step = added:find("^\t+$") and "tab" or added:find("^ +$") and #added or 0
      seen[step], last = (seen[step] or 0) + 1, indent
    end
  end
  local best
  for _, step in ipairs({ "tab", 4, 2, 3, 8 }) do -- other numbers line text up below something
    if seen[step] and (not best or seen[step] > seen[best]) then
      best = step
    end
  end
  return best
end

--- The same for a new file, from the first few files with its extension in the folder.
local function level_next_to(path)
  local folder, extension, tries = vim.fs.dirname(path), path:match("%.[^./]+$"), 10
  for name in vim.fs.dir(folder) do
    if extension and vim.endswith(name, extension) then
      local ok, lines = pcall(vim.fn.readfile, vim.fs.joinpath(folder, name), "", 500)
      local step = ok and level(lines)
      tries = tries - 1
      if step or tries == 0 then
        return step
      end
    end
  end
end

-- FileType can come a second time, when a plugin loads for it, and brings the setting of the language back. Formatting
-- on save can change the indent of the file
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufWritePost", "FileType" }, {
  group = vim.api.nvim_create_augroup("detect_indent", { clear = true }),
  callback = function(ev)
    local bo, project = vim.bo[ev.buf], vim.b[ev.buf].editorconfig or {}
    if bo.buftype ~= "" or project.indent_style or project.indent_size then
      return
    end
    local step
    if ev.event == "BufNewFile" then
      step = level_next_to(ev.match)
    else
      step = level(vim.api.nvim_buf_get_lines(ev.buf, 0, 500, false))
    end
    if bo.filetype == "make" or bo.filetype == "automake" then
      step = "tab" -- make wants one in front of every recipe, whatever the other lines use
    end
    if ev.event == "BufWritePost" and step == vim.b[ev.buf].indent_level then
      return -- a modeline or your own :set stays
    end
    vim.b[ev.buf].indent_level = step
    if step == "tab" then
      bo.expandtab, bo.shiftwidth, bo.softtabstop = false, 0, 0 -- as wide as 'tabstop' shows it
    elseif step then
      bo.expandtab, bo.shiftwidth, bo.softtabstop = true, step, step
    end
  end,
})

-- Neovim applies an .editorconfig after that. One that says spaces for all files does not mean the Makefile.
local properties = require("editorconfig").properties
for _, name in ipairs({ "indent_style", "indent_size" }) do
  local set = properties[name]
  properties[name] = function(buf, value, project)
    local make = vim.bo[buf].filetype == "make" or vim.bo[buf].filetype == "automake"
    return set(buf, make and project.indent_style == "space" and "tab" or value, project)
  end
end
