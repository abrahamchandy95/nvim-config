-- Many themes of Omarchy get their colors from the aether plugin, which never tells Neovim that a theme is a light one
-- (white, lupine). At the start Neovim asks the terminal, but a theme switch sets 'background' to "dark" and it stays
-- there. The start page then shows its picture for the night, and Neovim's own green and red are pale on white.
local contrast = require("config.contrast")

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("aether_background", { clear = true }),
  pattern = "aether",
  -- a moment later, when Neovim is ready to load the color scheme once more for the new value
  callback = vim.schedule_wrap(function()
    local background = contrast.luminance(contrast.background()) > 0.5 and "light" or "dark"
    if vim.o.background ~= background then
      vim.o.background = background
    end
  end),
})
