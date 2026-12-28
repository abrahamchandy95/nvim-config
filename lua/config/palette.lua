-- The colors of the UI by role, from whichever theme Omarchy has active: the same accent and six colors as kitty's tabs
-- and the prompt, since they come from the same file. base, text, muted, border and surface are mixed from the background
-- and the text.
local contrast = require("config.contrast")

local function hex(color)
  return ("#%06x"):format(color)
end

-- what kitty reads, next to the file that lua/plugins/theme.lua links to
local function kitty_colors()
  local theme = vim.uv.fs_realpath(vim.fn.stdpath("config") .. "/lua/plugins/theme.lua")
  local file = theme and io.open(vim.fs.dirname(theme) .. "/kitty.conf")
  local colors = {}
  if file then
    for name, color in ("\n" .. file:read("*a")):gmatch("\n%s*([%w_]+)%s+#(%x%x%x%x%x%x)") do
      colors[name] = tonumber(color, 16)
    end
    file:close()
  end
  return colors
end

-- without such a theme: groups that every colorscheme has in about these colors
local hues = {
  red = { "color1", "DiagnosticError" },
  green = { "color2", "DiagnosticOk", "String" },
  yellow = { "color3", "DiagnosticWarn" },
  blue = { "color4", "DiagnosticInfo", "Function" },
  magenta = { "color5", "Statement", "Keyword" },
  cyan = { "color6", "DiagnosticHint" },
}

local M = { cache = nil }

---@return table<string, string> colors, { on: fun(block: string): string, label: fun(color: string): table, pale: boolean }
local function build()
  local base = contrast.background()
  local text = contrast.fg_of({ "Normal" }, vim.o.background == "dark" and 0xffffff or 0x000000)
  local surface = contrast.blend(base, text, 0.13)
  local kitty = kitty_colors()

  local C, lightness = {}, 0
  for name, from in pairs(hues) do
    C[name] = kitty[from[1]] or contrast.fg_of({ from[2], from[3] }, text)
    lightness = lightness + select(3, contrast.to_hsl(C[name])) / 6
  end
  C.accent = kitty.active_border_color or contrast.fg_of({ "Function", "Title", "Special" }, text)

  -- a dark theme with pastel colors: plugin/after/0-colors.lua and kitty/colors.py make them stronger
  local pale = contrast.luminance(base) < 0.2 and lightness > 0.74
  for name, color in pairs(C) do
    C[name] = hex(pale and contrast.strong(color) or color)
  end

  local function mix(a, b, amount)
    return contrast.blend(tonumber(a:sub(2), 16), tonumber(b:sub(2), 16), amount)
  end
  -- two more hues, which these palettes do not have
  C.orange, C.purple = hex(mix(C.yellow, C.red, 0.4)), hex(mix(C.magenta, C.blue, 0.5))

  C.pale = pale
  C.base, C.text, C.surface = hex(base), hex(text), hex(surface)
  -- a dark block with a hint of a color, as in the prompt, and that color as the text on it
  C.label = function(color)
    color = tonumber(color:sub(2), 16)
    local block = contrast.tint(base, color, 0.24, 1.4)
    return { fg = hex(contrast.lift(color, block)), bg = hex(block) }
  end
  -- the selected row of a list
  C.row = C.label(C.accent).bg
  local row = tonumber(C.row:sub(2), 16)
  -- soft themes would leave this one unreadable, on a selected row most of all
  local muted = contrast.blend(base, text, 0.55)
  C.muted = hex(contrast.lift(contrast.lift(muted, surface), row))
  C.border = hex(contrast.blend(base, text, 0.25))
  -- the text color that reads best on a block of that color
  C.on = function(block)
    block = tonumber(block:sub(2), 16)
    local best = contrast.contrast(base, block) > contrast.contrast(text, block) and base or text
    if contrast.contrast(best, block) < contrast.MIN_CONTRAST then
      best = contrast.contrast(0x000000, block) > contrast.contrast(0xffffff, block) and 0x000000 or 0xffffff
    end
    return hex(best)
  end
  return C
end

-- kept until the colorscheme changes, see plugin/after/0-colors.lua
return setmetatable(M, {
  __call = function()
    M.cache = M.cache or build()
    return M.cache
  end,
})
