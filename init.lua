-- One list of extras for LazyVim and :LazyExtras. LazyVim reads it, and which Python server to use, before the files in
-- lua/plugins.
vim.g.lazyvim_json = vim.fn.stdpath("config") .. "/lua/user/lazyvim.json"
vim.g.lazyvim_python_lsp = "basedpyright" -- lua/plugins/lang.lua drops ruff

-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")
