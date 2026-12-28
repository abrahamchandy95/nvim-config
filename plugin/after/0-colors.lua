-- The base on which the other files of this folder build, hence the 0 in the name.
--
-- 1. Dark themes with pastel colors, such as catppuccin, look washed out on their background. Every color of theirs gets
--    stronger here, the same way as kitty's own (kitty/colors.py). Text, comments and other grays stay as they are, and
--    so do all other themes.
-- 2. The themes that Omarchy generates use few hues for code. Things that matter to tell apart get one of their own.
-- 3. The selection is a tint of the accent on which the code keeps its colors, not a pale block with black text, and the
--    cursor is in the accent color, as in kitty.
local contrast, palette = require("config.contrast"), require("config.palette")

local function strengthen()
  for name, hl in pairs(vim.api.nvim_get_hl(0, {})) do
    local fg, sp = hl.fg and contrast.strong(hl.fg), hl.sp and contrast.strong(hl.sp)
    -- a block behind dark text; the faint tints of diffs and headings are not pale, just dark
    local bg = hl.bg and contrast.luminance(hl.bg) > 0.3 and contrast.strong(hl.bg) or hl.bg
    -- not the tabs: lua/plugins/ui.lua has mixed theirs, and this runs again when a theme or a setting is saved
    if not vim.startswith(name, "BufferLine") and (fg ~= hl.fg or sp ~= hl.sp or bg ~= hl.bg) then
      hl.fg, hl.sp, hl.bg = fg, sp, bg
      vim.api.nvim_set_hl(0, name, hl)
    end
  end
  for i = 1, 14 do
    local color = tostring(vim.g["terminal_color_" .. i]):match("^#(%x%x%x%x%x%x)$")
    if color then
      vim.g["terminal_color_" .. i] = ("#%06x"):format(contrast.strong(tonumber(color, 16)))
    end
  end
end

--- More hues for code in the themes that Omarchy generates.
local function code(C)
  local groups = {
    ["@variable.builtin"] = { fg = C.red, italic = true }, -- self and this
    ["@type.builtin"] = { fg = C.yellow, italic = true },
    ["@string.documentation"] = { link = "String" },
    -- a language server calls nil, constants and fields just variables: let the finer colors of treesitter show
    ["@lsp.type.variable"] = {},
    ["@lsp.typemod.variable.readonly.go"] = { link = "Constant" },
  }
  -- keywords everywhere, not the blue of functions
  for _, name in ipairs({ "@keyword.import", "Statement", "sqlKeyword" }) do
    groups[name] = { link = "@keyword" }
  end
  -- parameters like fields and constants like types are hard to tell apart; in other themes these mixes can be a gray
  if C.pale then
    groups["@variable.parameter"] = { fg = C.orange }
    for _, name in ipairs({
      "Constant",
      "Number",
      "Float",
      "Boolean",
      "@constant.builtin",
      "@constant.macro",
      "@lsp.type.enumMember",
    }) do
      groups[name] = { fg = C.purple }
    end
    -- in yellow, because the selection and the references of a word are tints of the accent
    local block = contrast.blend(tonumber(C.base:sub(2), 16), tonumber(C.yellow:sub(2), 16), 0.33)
    groups.Search = { bg = block, fg = C.text, bold = true }
  end
  return groups
end

local function apply()
  palette.cache = nil
  local C = palette()
  if C.pale then
    strengthen()
  end

  local groups = vim.g.colors_name == "aether" and code(C) or {}
  groups.Cursor = { fg = C.on(C.accent), bg = C.accent }
  local base, visual = contrast.background(), vim.api.nvim_get_hl(0, { name = "Visual", link = false })
  local strength = visual.bg and contrast.luminance(base) < 0.2 and contrast.contrast(visual.bg, base) or 0
  if strength > 5 or strength > 1.6 and not visual.fg then
    groups.Visual = { bg = contrast.tint(base, tonumber(C.accent:sub(2), 16), 0.36, 1.6) }
    groups.VisualNOS = groups.Visual
  end
  for name, hl in pairs(groups) do
    vim.api.nvim_set_hl(0, name, hl)
  end
end

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("base_colors", { clear = true }),
  callback = apply,
})

apply()
