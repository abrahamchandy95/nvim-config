-- What Neovim hands to other programs: links (gx) and PDF files.
if vim.g.loaded_open_elsewhere then
  return -- lazy.nvim reads this folder twice, because Omarchy's theme reload lists it as a plugin
end
vim.g.loaded_open_elsewhere = true

-- The path of a link starts at the folder of its file, not at the working directory.
local open = vim.ui.open
vim.ui.open = function(path, opts)
  local here = vim.fs.joinpath(vim.fn.expand("%:p:h"), path)
  return open(vim.uv.fs_stat(here) and here or path, opts)
end

-- A PDF opens in the system's viewer, and Neovim stays at the file it was opened from.
vim.api.nvim_create_autocmd("BufReadCmd", {
  pattern = "*.pdf",
  command = "setlocal buftype=nowrite", -- instead of reading its bytes
})
vim.api.nvim_create_autocmd("BufWinEnter", { -- this one does not come for a preview in the file tree
  pattern = "*.pdf",
  callback = function(ev)
    local path = vim.api.nvim_buf_get_name(ev.buf)
    if not vim.uv.fs_stat(path) then
      return -- an old version in a diff, or a name that does not exist
    end
    vim.ui.open(path)
    vim.schedule(function()
      Snacks.bufdelete({ buf = ev.buf, force = true, wipe = true })
    end)
  end,
})
