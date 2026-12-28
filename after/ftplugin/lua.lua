-- Two columns per level and a ruler behind the text width. Formatting on save is
-- up to conform, see lua/plugins/autoformat.lua: piping the buffer through
-- `%!stylua` replaces the whole file with the error message when it does not parse.
local set = vim.opt_local
set.tabstop = 2
set.softtabstop = 2
set.shiftwidth = 2
if vim.bo.textwidth == 0 then
  set.textwidth = 78
end
set.colorcolumn = "+1"
