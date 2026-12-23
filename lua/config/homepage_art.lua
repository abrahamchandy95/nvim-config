-- Shows the picture of the start page in the size that fits the window: sharp in kitty, as colored blocks elsewhere.
-- lua/config/homepage_render.lua draws it. That takes some seconds in the background, once, and the result stays in the
-- cache folder.
local ffi = require("ffi")
local picture = require("config.homepage_render")
local api, ceil, floor, max, min = vim.api, math.ceil, math.floor, math.max, math.min
local M = {}

-- There is one for dark and one for light themes. The terminal knows them by a number, plus twice that of the buffer:
-- Neovim has no way to tell it which of two sizes of a picture belongs where, so every start page brings its own.
local CACHE = vim.fn.stdpath("cache")
local FILES = { dark = CACHE .. "/homepage-dark.rgba", light = CACHE .. "/homepage-light.rgba" }
local NUMBERS = { dark = 0x617262, light = 0x617263 }
local ns = api.nvim_create_namespace("homepage_art")

---Width over height of a cell of the terminal. Some do not tell it, like the one inside of Neovim.
function M.cell()
  local terminal = require("snacks.image.terminal")
  api.nvim_exec_autocmds("VimResized", { group = "snacks.image.terminal" }) -- or it may still know the old size
  local size = terminal.size()
  return size.cell_height > 0 and size.cell_width / size.cell_height or 0.5
end

-- a command for the terminal, see https://sw.kovidgoyal.net/kitty/graphics-protocol
local function send(command, data)
  api.nvim_ui_send(("\27_G%s,q=2;%s\27\\"):format(command, data and vim.base64.encode(data) or ""))
end

local shown = {} -- the number of the picture that a buffer shows: the terminal keeps it in memory

local function remove(buf)
  if shown[buf] then
    send(("a=d,d=I,i=%d"):format(shown[buf]))
    shown[buf] = nil
  end
end

local function remove_all()
  for buf in pairs(shown) do
    remove(buf)
  end
end

api.nvim_create_autocmd("VimLeavePre", { callback = remove_all })
api.nvim_create_autocmd("BufWipeout", {
  callback = function(event)
    remove(event.buf)
  end,
})

-- Whether there is a picture to show. Starts to render one if it is missing, damaged, or older than the code for it.
local rendered = {}
local function ready(theme)
  local file, code = FILES[theme], debug.getinfo(picture.render, "S").source:sub(2)
  local made, changed = vim.uv.fs_stat(file), vim.uv.fs_stat(code)
  local whole = made and made.size == picture.width * picture.height * 4 and vim.uv.fs_access(file, "R")
  if not rendered[theme] and not (whole and changed and made.mtime.sec >= changed.mtime.sec) then
    rendered[theme] = true -- and not again in this session, even if it fails
    local command = ("lua dofile(%q).render(%q, %s)"):format(code, file, theme == "light")
    vim.system({ vim.v.progpath, "--clean", "--headless", "-c", command, "-c", "qa!" }, { detach = true }, function(run)
      vim.schedule(function()
        if run.stderr ~= "" then
          vim.notify("The picture of the start page could not be drawn:\n" .. run.stderr, vim.log.levels.ERROR)
        end
        remove_all() -- or the terminal would go on showing an older one
        Snacks.dashboard.update()
      end)
    end)
  end
  return whole
end

-- Kitty and Ghostty put a picture in the place of special characters, if they run on the same machine as Neovim.
local function sharp()
  local terminal = vim.env.TERM == "xterm-kitty" or vim.env.TERM == "xterm-ghostty"
  return terminal and vim.o.termguicolors and not vim.env.SSH_CONNECTION
end

-- Every special character carries the row and the column of the picture that it shows, as these accents.
local ACCENTS = {}
-- stylua: ignore
for _, range in ipairs({
  { 0x305 }, { 0x30D, 0x30E }, { 0x310 }, { 0x312 }, { 0x33D, 0x33F }, { 0x346 }, { 0x34A, 0x34C }, { 0x350, 0x352 },
  { 0x357 }, { 0x35B }, { 0x363, 0x36F }, { 0x483, 0x487 }, { 0x592, 0x595 }, { 0x597, 0x599 }, { 0x59C, 0x5A1 },
  { 0x5A8, 0x5A9 }, { 0x5AB, 0x5AC }, { 0x5AF }, { 0x5C4 }, { 0x610, 0x617 }, { 0x657, 0x65B }, { 0x65D, 0x65E },
  { 0x6D6, 0x6DC }, { 0x6DF, 0x6E2 }, { 0x6E4 }, { 0x6E7, 0x6E8 }, { 0x6EB, 0x6EC }, { 0x730 }, { 0x732, 0x733 },
  { 0x735, 0x736 }, { 0x73A }, { 0x73D }, { 0x73F, 0x741 }, { 0x743 }, { 0x745 }, { 0x747 }, { 0x749, 0x74A },
  { 0x7EB, 0x7F1 }, { 0x7F3 }, { 0x816, 0x819 }, { 0x81B, 0x823 }, { 0x825, 0x827 }, { 0x829, 0x82D }, { 0x951 },
  { 0x953, 0x954 }, { 0xF82, 0xF83 }, { 0xF86, 0xF87 }, { 0x135D, 0x135F }, { 0x17DD }, { 0x193A }, { 0x1A17 },
  { 0x1A75, 0x1A7C }, { 0x1B6B }, { 0x1B6D, 0x1B73 }, { 0x1CD0, 0x1CD2 }, { 0x1CDA, 0x1CDB }, { 0x1CE0 },
  { 0x1DC0, 0x1DC1 }, { 0x1DC3, 0x1DC9 }, { 0x1DCB, 0x1DCC }, { 0x1DD1, 0x1DE6 }, { 0x1DFE }, { 0x20D0, 0x20D1 },
  { 0x20D4, 0x20D7 }, { 0x20DB, 0x20DC }, { 0x20E1 }, { 0x20E7 }, { 0x20E9 }, { 0x20F0 }, { 0x2CEF, 0x2CF1 },
  { 0x2DE0, 0x2DFF },
}) do
  for code = range[1], range[2] or range[1] do
    ACCENTS[#ACCENTS + 1] = vim.fn.nr2char(code)
  end
end

local function draw_sharp(buf, area, theme)
  local group, number = "HomepageArt" .. buf, NUMBERS[theme] + 2 * buf
  api.nvim_set_hl(0, group, { fg = number }) -- the color of the characters is the number of the picture
  if shown[buf] ~= number then
    remove(buf)
    shown[buf] = number
    send(("a=t,t=f,f=32,s=%d,v=%d,i=%d"):format(picture.width, picture.height, number), FILES[theme])
  end
  send(("a=p,U=1,i=%d,p=1,c=%d,r=%d"):format(number, area.wide, area.tall))
  for row = area.first_row, area.last_row do
    local cells = {}
    for column = area.first_column, area.last_column do
      cells[#cells + 1] = "\u{10EEEE}" .. ACCENTS[row + area.top + 1] .. ACCENTS[column + area.left + 1]
    end
    local text = { { table.concat(cells), group } }
    api.nvim_buf_set_extmark(buf, ns, row, 0, { virt_text = text, virt_text_win_col = area.first_column })
  end
end

local function draw_blocks(buf, area, theme)
  local file = assert(io.open(FILES[theme], "rb"))
  local data = file:read("*a")
  file:close()
  local pixels, bg = ffi.cast("const uint8_t *", data), Snacks.util.color("Normal", "bg") or "#1e1e2e"
  local width, height = picture.width / area.wide, picture.height / area.tall / 2 -- of half a cell, in pixels
  local function color(column, half) -- the mean of some pixels, in steps, or there would be thousands of groups
    local sum, count = { 0, 0, 0, 0 }, 0
    for y = floor((half + 0.1) * height), min(ceil((half + 0.9) * height), picture.height) - 1, 4 do
      for x = floor((column + 0.1) * width), min(ceil((column + 0.9) * width), picture.width) - 1, 4 do
        local at = (y * picture.width + x) * 4
        for i = 1, 3 do
          sum[i] = sum[i] + pixels[at + i - 1] * pixels[at + 3]
        end
        sum[4], count = sum[4] + pixels[at + 3], count + 1
      end
    end
    if sum[4] < 0.04 * 255 * count then
      return bg
    end
    local function step(i)
      return min(255, floor(sum[i] / sum[4] / 6 + 0.5) * 6)
    end
    local solid = floor(sum[4] / 255 / count * 12 + 0.5) / 12
    return Snacks.util.blend(("#%02x%02x%02x"):format(step(1), step(2), step(3)), bg, solid)
  end
  local function group(kind, value)
    local name = ("HomepageArt_%s_%s"):format(kind, value:sub(2))
    api.nvim_set_hl(0, name, { [kind] = value })
    return name
  end
  for row = area.first_row, area.last_row do
    local cells, half = {}, 2 * (row + area.top)
    for column = area.first_column, area.last_column do
      local at = column + area.left
      cells[#cells + 1] = { "▀", { group("fg", color(at, half)), group("bg", color(at, half + 1)) } }
    end
    api.nvim_buf_set_extmark(buf, ns, row, 0, { virt_text = cells, virt_text_win_col = area.first_column })
  end
end

---Draws the logo `rows` high, with its left foot at a column and its peak at a row of the window, and the light around
---it up to the column `width`.
function M.paint(buf, x, y, rows, width)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local theme = vim.o.background
  if rows == 0 or not ready(theme) then
    return
  end
  -- the whole picture in cells, and how much of it is outside of the window
  local cell, down, across = M.cell(), picture.top + picture.bottom, picture.left + picture.right
  local tall = min(#ACCENTS, floor(rows * down + 0.5))
  local size = tall / down
  local area = { tall = tall, wide = min(#ACCENTS, floor(size * across / cell + 0.5)) }
  area.top, area.left = floor(picture.top * size - y + 0.5), floor((picture.left - 0.5) * size / cell - x + 0.5)
  area.first_row, area.first_column = max(0, -area.top), max(0, -area.left)
  area.last_row = min(api.nvim_buf_line_count(buf), area.tall - area.top, y + rows + 2) - 1 -- the text may start there
  area.last_column = min(width, area.wide - area.left) - 1
  local draw = sharp() and draw_sharp or draw_blocks
  draw(buf, area, theme)
end

return M
