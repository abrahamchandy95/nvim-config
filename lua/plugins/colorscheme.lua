-- kitty pads its window with its own background, a dark frame around the theme. Paint that frame
-- like Normal while Neovim is on screen, and hand it back on suspend and exit (UILeave would be
-- too late: the terminal is no longer attached by then). The color is one bit off on purpose:
-- cells that match kitty's background exactly become see-through with its background_opacity.
local frame = vim.api.nvim_create_augroup("terminal_frame", { clear = true })
vim.api.nvim_create_autocmd({ "UIEnter", "ColorScheme" }, {
  group = frame,
  callback = function()
    local bg = vim.api.nvim_get_hl(0, { name = "Normal" }).bg
    vim.api.nvim_ui_send(bg and ("\27]11;#%06x\27\\"):format(bit.bxor(bg, 1)) or "\27]111\27\\")
  end,
})
vim.api.nvim_create_autocmd({ "VimSuspend", "VimLeavePre" }, {
  group = frame,
  callback = function()
    vim.api.nvim_ui_send("\27]111\27\\")
  end,
})

return {
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin-mocha" } },
  {
    "catppuccin/nvim",
    name = "catppuccin",
    lazy = true,
    priority = 1000,
    opts = {
      flavour = "mocha",
      transparent_background = false,
      -- floats share the editor's background, so a rounded border has no dark square behind it
      float = { transparent = true, solid = false },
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
        -- the bar has no background of its own, only its two pills do
        lualine = {
          all = function(C)
            return { normal = { c = { bg = C.base } }, inactive = { c = { bg = C.base } } }
          end,
        },
      },
      custom_highlights = function(C)
        local deleted = { bg = require("catppuccin.utils.colors").darken(C.red, 0.18, C.base) }
        local groups = {
          LineNrAbove = { fg = C.overlay0 },
          LineNrBelow = { fg = C.overlay0 },
          CursorLineNr = { fg = C.lavender, style = { "bold" } },
          TreesitterContextBottom = { style = {} },
          TreesitterContextLineNumber = { fg = C.overlay0, bg = C.mantle },
          WinSeparator = { fg = C.surface1 },
          Folded = { fg = C.blue, bg = C.surface0 },
          ColorColumn = { bg = C.mantle },
          StatusLine = { fg = C.text, bg = C.base },
          TabLineFill = { bg = C.base },
          -- the hatching of a diff steps back; deleted lines in git previews stay as they were
          DiffDelete = { fg = C.surface1, bg = C.base },
          GitSignsDeletePreview = deleted,
          GitSignsDeleteVirtLn = deleted,
          -- menus and lists sit on the same background as the floats
          BlinkCmpMenu = { fg = C.overlay2, bg = C.base },
          BlinkCmpMenuBorder = { fg = C.blue, bg = C.base },
          BlinkCmpMenuSelection = { bg = C.surface0, style = { "bold" } },
          TroubleNormal = { fg = C.text, bg = C.base },
          -- a calmer selected row, on which the folder stays readable
          SnacksPickerListCursorLine = { bg = C.surface0 },
          SnacksPickerDir = { fg = C.overlay1 },
          WhichKeyDesc = { fg = C.text },
          -- borders of markdown tables, quieter than the text they hold
          RenderMarkdownTableHead = { fg = C.surface2 },
          RenderMarkdownTableRow = { fg = C.surface2 },
        }
        for level, color in ipairs({ C.red, C.peach, C.yellow, C.green, C.sapphire, C.lavender }) do
          groups["@markup.heading." .. level .. ".markdown"] = { fg = color, style = { "bold" } }
        end
        return groups
      end,
    },
  },
}
