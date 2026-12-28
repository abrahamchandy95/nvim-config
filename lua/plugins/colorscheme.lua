-- Omarchy picks the colorscheme (theme.lua is its symlink), so nothing is set here.
-- These are only the preferences for the days it picks one of its catppuccin themes.
return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    lazy = true,
    priority = 1000,
    opts = {
      term_colors = true,
      styles = {
        comments = { "italic" },
        conditionals = { "italic" },
        keywords = { "italic" },
      },
      lsp_styles = { inlay_hints = { background = false } },
      integrations = {
        snacks = { enabled = true, indent_scope_color = "lavender" },
        noice = true,
        blink_cmp = { style = "bordered" },
        which_key = true,
        flash = true,
        gitsigns = true,
        mason = true,
        treesitter_context = true,
        mini = { enabled = true },
      },
    },
  },
}
