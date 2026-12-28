-- Autocommands, set right after those of LazyVim and Omarchy (lua/plugins/init.lua loads this file).

-- don't jump to the last cursor position when reopening a file
pcall(vim.api.nvim_del_augroup_by_name, "lazyvim_last_loc")

-- copied text goes through registers 1 to 9 like deleted text does, so the list that " opens (Ctrl-R while you
-- type) has the last nine of both
vim.api.nvim_create_autocmd("TextYankPost", {
  group = vim.api.nvim_create_augroup("yank_history", { clear = true }),
  callback = function()
    local yank = vim.v.event
    if yank.operator ~= "y" or yank.regname ~= "" or vim.deep_equal(yank.regcontents, vim.fn.getreg("1", 1, true)) then
      return
    end
    for i = 9, 2, -1 do
      local newer = tostring(i - 1)
      vim.fn.setreg(tostring(i), vim.fn.getreg(newer, 1, true), vim.fn.getregtype(newer))
    end
    vim.fn.setreg("1", yank.regcontents, yank.regtype)
  end,
})
