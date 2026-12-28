-- Keymaps, set right after those of LazyVim and Omarchy (lua/plugins/init.lua loads this file).

-- find a word anywhere in the repo: the dashboard's "Find Text", from the git root
vim.keymap.set("n", "<leader>fw", function()
  LazyVim.pick.open("live_grep", { cwd = LazyVim.root.git() })
end, { desc = "Find Word in Repo (Git Root)" })

-- LazyVim's second terminal: <leader>tt and Ctrl-/ open the floating one (lua/plugins/terminal.lua)
pcall(vim.keymap.del, "n", "<leader>ft")
pcall(vim.keymap.del, "n", "<leader>fT")

-- Cmd+C copies the selection. kitty copies its own selection, and without one hands the key on as <D-c>; the same for
-- Ctrl+Shift+C (kitty/user.conf). Without a selection in Neovim it does nothing: insert mode would type "<D-c>", and
-- Neovim would take Ctrl+Shift+C for Ctrl+C, which stops the program in a terminal.
for _, key in ipairs({ "<D-c>", "<C-S-c>" }) do
  vim.keymap.set({ "", "!", "t" }, key, "<Nop>")
  vim.keymap.set("x", key, '"+y', { desc = "Copy" })
end
