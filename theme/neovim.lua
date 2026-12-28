-- Neovim's theme, in the shape of an Omarchy theme: a list of lazy.nvim specs.
-- lua/plugins/theme.lua links here. Change it together with kitty.conf and colors.toml in this folder.
return {
  { "catppuccin/nvim", name = "catppuccin", priority = 1000 },
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin-mocha" } },
}
