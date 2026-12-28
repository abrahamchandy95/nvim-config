-- Options, set right after those of LazyVim and Omarchy (lua/plugins/init.lua loads this file).
-- LazyVim has read a few settings by then: 'clipboard', vim.g.ai_cmp and vim.g.lazyvim_{picker,cmp,explorer,blink_main}.
-- Those work only from lua/config/options.lua, which Omarchy may reset. What an extra reads works only from init.lua.
vim.g.lazyvim_python_lsp = "basedpyright" -- as there; this line counts after a reset of that file
vim.opt.relativenumber = true
vim.g.autoformat = false -- lua/plugins/autoformat.lua turns it on for some languages

-- LazyVim ships tabstop/shiftwidth = 2. Go indents with real tabs (its own
-- ftplugin sets noexpandtab), so a 2-column tabstop made gofmt'd files render
-- at half the intended depth. Widen the default to 4 for every filetype; Go
-- keeps its tabs and now displays them 4 columns wide.
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4

-- LazyVim turns on `list`, and Neovim's default listchars includes `trail:-`,
-- so a space at the end of a line renders as a hyphen until you type past it.
-- Keep tab/nbsp markers, drop the trailing-space one.
vim.opt.listchars = { tab = "> ", nbsp = "+" }

vim.o.winborder = "rounded"
vim.opt.fillchars:append({ eob = " ", diff = "╱" })
vim.o.scrolloff = 8

-- the window title names the file and its folder, however long
vim.o.title, vim.o.titlelen = true, 0

-- Neovim's SQL file type maps a dozen keys that start with Ctrl-C, so leaving insert mode with it waited for another key
vim.g.omni_sql_no_default_maps = 1

-- powerlevel10k then marks its prompts, and [[ and ]] jump from one command to the next in a terminal
vim.env.VSCODE_SHELL_INTEGRATION = 1
