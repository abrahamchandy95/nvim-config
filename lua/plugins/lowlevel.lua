-- Shader and build files of graphics and kernel projects.
return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "cmake", "glsl", "kconfig", "make", "meson", "wgsl" } },
  },
  {
    "folke/ts-comments.nvim",
    opts = { lang = { wgsl = "// %s" } }, -- gcc did nothing: Neovim knows no comment for WGSL
  },
}
