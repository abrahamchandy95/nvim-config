-- wrapped list items continue below their text, not below the bullet
vim.opt_local.breakindent = true
vim.opt_local.breakindentopt = "list:-1"

-- indent guides only leave stray bars on the blank lines of prose
vim.b.snacks_indent = false

-- the scroll animation swallows keys while a tall table row goes by, see lua/config/md_tables.lua
vim.b.snacks_scroll = false

-- the dividers of a hover popup, which Neovim writes into its text as rows of this sign
if vim.bo.buftype == "nofile" then
  vim.fn.matchadd("WinSeparator", [[^─\+$]])
end
