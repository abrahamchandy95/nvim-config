-- "nvim FILE" typed in a terminal inside Neovim shows the file in the Neovim around it, where another one would start a
-- second language server. Programs that wait for their editor, such as git commit, still get a Neovim of their own.
local file = vim.fn.fnamemodify(vim.fn.argv(0), ":p")
local plain = #vim.v.argv == 3 and vim.fn.argc() == 1 and vim.fn.isdirectory(file) == 0

if vim.env.NVIM and plain and vim.fs.dirname(file) ~= "/tmp" then -- zsh's edit-command-line writes to /tmp
  local starter = vim.api.nvim_get_proc(vim.api.nvim_get_proc(vim.uv.os_getppid()).ppid)
  local open = loadfile(vim.fs.normalize("~/.config/kitty/nvim_open.lua"))
  if open and vim.fs.basename(starter.name) == vim.fs.basename(vim.o.shell) then
    if open("ask", vim.env.NVIM, "show", file, "", ""):wait().code == 0 then
      vim.cmd("qall!")
    end
  end
end
