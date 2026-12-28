-- The mode in the places where the eyes are: the number of the current line takes the color that the mode has in the
-- status line, and so does the cursor.
local contrast, palette = require("config.contrast"), require("config.palette")

local modes = { i = "green", R = "red", v = "magenta", V = "magenta", ["\22"] = "magenta", c = "yellow", t = "cyan" }
local numbers = {}

-- only when it changes, because Neovim draws the whole screen again after it
local function number()
  local fg = numbers[modes[vim.fn.mode()] or "accent"]
  if vim.api.nvim_get_hl(0, { name = "CursorLineNr" }).fg ~= fg then
    vim.api.nvim_set_hl(0, "CursorLineNr", { fg = fg, bold = true })
  end
end

local function apply()
  local C, base = palette(), contrast.background()
  -- The number is all that marks the current line. So it is easy to read, and twice as clear as the others: some themes
  -- have an accent that is a gray like theirs.
  local others = math.max(contrast.contrast(contrast.fg_of({ "LineNr" }, base), base), 3)
  for _, name in ipairs({ "accent", "green", "red", "magenta", "yellow", "cyan" }) do
    numbers[name] = contrast.lift(tonumber(C[name]:sub(2), 16), base, math.max(2 * others, contrast.MIN_CONTRAST))
  end
  for name, color in pairs({ CursorInsert = C.green, CursorReplace = C.red, CursorVisual = C.magenta }) do
    color = ("#%06x"):format(contrast.lift(tonumber(color:sub(2), 16), base, 3))
    vim.api.nvim_set_hl(0, name, { fg = C.on(color), bg = color })
  end
  number()
end

local group = vim.api.nvim_create_augroup("mode_colors", { clear = true })
vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, { group = group, callback = apply })
vim.api.nvim_create_autocmd("ModeChanged", { group = group, callback = number })

-- the names have to be in 'guicursor', or the terminal never hears of them, see cursor-contrast.lua
vim.opt.guicursor:append({ "i-ci-ve:ver25-CursorInsert", "r-cr:hor20-CursorReplace", "v:block-CursorVisual" })

apply()
