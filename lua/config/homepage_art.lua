-- The picture on the start page: a lamp at the upper left lights the Arch logo and, through a window blind, the dark
-- wall behind it. No image is stored: the logo is an outline and the light a formula, so the picture fits any window.
local api = vim.api
local abs, ceil, floor, max, min = math.abs, math.ceil, math.floor, math.max, math.min
local M = {}

-- Numbers to play with. Places on the wall are in logo sizes, counted from the middle of the logo: its feet are at 0.5.
-- To see a change, save and run :lua package.loaded["config.homepage_art"] = nil Snacks.dashboard()
local LAMP_X, LAMP_Y = -3, -1.2 -- the lamp: the farther away it is, the more parallel the stripes
local STRIPE = 3.6 -- rows from one stripe to the next
local GAP = -0.144 -- the height of one of the dark gaps between them: behind the left notch, which keeps that clear
local SLAT = { 1, 0.2 } -- across a stripe, from the gap to its middle: where it is dark, and where it is fully lit
local LEFT, RIGHT = { -1.3, -0.6 }, { 0.58, 0.2 } -- the same for the light as a whole, coming from the sides,
local TOP, BOTTOM = { -1.2, -0.3 }, { 0.48, 0 } -- from above and from below
local LIGHT = { "#8a7ab0", "#ca8a8a", "#ffb46e" } -- the light on the wall, from its dim ends to the brightest spot
local STRENGTH, GLOW = 0.3, 0.75 -- how much of it one sees, and how long the dim ends stay visible: less is longer
local POST, LEAN, POST_EDGE = 0.52, 0.45, { 0.025, 0.05 } -- the shadow of the window post: its place, slant and width
local SHADOW, SHADOW_X, SHADOW_Y = 0.9, 0.075, 0.045 -- the shadow of the logo: how dark, how far to the right and down
local BLUR = 3 -- the columns over which its edge is soft
local LOGO = { "#41425d", "#58566f", "#907774", "#ce9d77", "#f7cb90", "#fff3dc" } -- the logo, from unlit to fully lit
local BRIGHT, FALL = 1.12, 0.62 -- the light on it: in its upper left corner, and the loss across its width or height
local RIM, RIM_WIDTH = 0.85, 0.1 -- its edges on the lit side: how much more light they catch, and how far that reaches
local EDGE = { 0.2, 0.8 } -- how much of a block it has to cover to show, and to hide the wall: closer is crisper
local SHIFT, SMALL_SHIFT = 0.15, 0.35 -- its place within a cell that brings the edges out clean (small: up to 18 rows)

-- The outline of the logo from its peak down the left side, x and y in thousandths of its size. It is the official one,
-- with slightly wider notches and blunter tips: finer shapes would blur or crumble in cells.
-- stylua: ignore
local OUTLINE = {
  500, 0, 428, 176, 384, 276, 455, 346, 498, 386, 411, 359, 360, 325, 228, 583, 0, 1000, 12, 1000, 120, 934, 221, 886,
  314, 851, 396, 831, 388, 758, 399, 687, 425, 630, 462, 594, 506, 583, 550, 601, 585, 644, 608, 704, 615, 777,
  609, 831, 690, 852, 782, 887, 882, 935, 988, 1000, 1000, 1000, 926, 863, 808, 772, 732, 727, 834, 749, 875, 768,
  738, 510, 646, 328, 580, 187, 500, 0,
}
-- the blocks that split a cell into two colors, and how many quarters of it they fill
local BLOCKS = { "▀", "▌", "▘", "▝", "▖", "▗", "▞", "▁", "▂", "▃", "▄", "▅", "▆", "▇" }
local FILLED = { 2, 2, 1, 1, 1, 1, 2, 0.5, 1, 1.5, 2, 2.5, 3, 3.5 }
local STEPS = 64 -- shades from no light to normal light
local ns, NONE = api.nvim_create_namespace("homepage_art"), {}

-- Shared by the functions below while they paint: the upper left corner and the size of the logo in cells, where eight
-- lines per row cross its outline (in, out, in, out), and for each column its place on the wall and the light it gets
local x, y, rows, cols, lines, place, fade
jit.off(true, true) -- all of this runs once per page, and compiling it would take longer than running it

-- 0 at the first end of a range, 1 at the second, with a soft start and a soft end
local function ramp(range, at)
  local t = (at - range[1]) / (range[2] - range[1])
  return t <= 0 and 0 or t >= 1 and 1 or t * t * (3 - 2 * t)
end

-- the color at t, from 0 to 1, along a list of colors
local function gradient(colors, t)
  local at = min(1, t) * (#colors - 1) + 1
  local i = min(floor(at), #colors - 1)
  return Snacks.util.blend(colors[i + 1], colors[i], at - i)
end

local function trace_outline()
  local scale = rows * 8 / 1000
  lines = {}
  for i = 1, #OUTLINE - 3, 2 do
    local x1, y1, x2, y2 = unpack(OUTLINE, i, i + 3)
    for k = ceil(min(y1, y2) * scale - 0.5), ceil(max(y1, y2) * scale - 0.5) - 1 do
      local t = ((k + 0.5) / scale - y1) / (y2 - y1)
      lines[k] = lines[k] or {}
      table.insert(lines[k], x + (x1 + t * (x2 - x1)) * cols / 1000)
    end
  end
  vim.tbl_map(table.sort, lines)
end

-- how much of a line lies inside the logo between the columns a and b
local function covered(line, a, b)
  local sum = 0
  for i = 1, #line, 2 do
    if line[i] < b and line[i + 1] > a then
      sum = sum + min(line[i + 1], b) - max(line[i], a)
    end
  end
  return sum
end

-- the light on the wall along a half row, in steps, for the columns where the logo does not fill the cell
local function wall(half, filled)
  local steps, v = {}, (half / 2 + 0.25 - y) / rows - 0.5
  local brightness, post = STEPS * ramp(TOP, v) * ramp(BOTTOM, v), LEAN * v + POST
  local shade, shift = lines[floor((v + 0.5 - SHADOW_Y) * 8 * rows)] or NONE, SHADOW_X * cols + (BLUR - 1) / 2
  for c, u in pairs(place) do
    local light = brightness * fade[c]
    if light > 0.5 and (filled[c] or 0) < 0.9 then
      -- the rays of the lamp fan out: count the stripes where a ray passes the middle of the logo
      local stripe = ((v - LAMP_Y) / (u - LAMP_X) * -LAMP_X + LAMP_Y - GAP) * rows / STRIPE
      light = light * ramp(SLAT, abs(2 * (stripe % 1) - 1)) * ramp(POST_EDGE, abs(u - post))
      light = light * (1 - SHADOW * covered(shade, c - shift, c - shift + BLUR) / BLUR)
      steps[c] = floor(min(light, 2 * STEPS) + 0.5)
    end
  end
  return steps
end

-- the light on the logo at a column and line, in steps: it fades away from the lamp, and edges with a free view to the
-- upper left catch more of it
local function face(column, k)
  local reach = RIM_WIDTH * cols
  local rim = 1 - covered(lines[k - 8] or NONE, column - reach, column) / reach
  local light = BRIGHT - FALL * ((column - x) / cols + k / (8 * rows))
  return 2 * STEPS * max(0, min(1, light * (1 + RIM * rim ^ 3)))
end

-- The block that splits a cell best, given a value in its quarters and, along an edge, in its lowest one to seven
-- eighths. Returns the block and the mean value inside and outside of it.
local function split(tl, tr, bl, br, low)
  local total = tl + tr + bl + br
  local best, block, on, off = total * total / 4 + 1e-6, " ", total / 4, total / 4
  for i, inside in ipairs({ tl + tr, tl + bl, tl, tr, bl, br, tr + bl, unpack(low, 1, 7) }) do
    local outside, share = total - inside, FILLED[i]
    local score = inside * inside / share + outside * outside / (4 - share)
    if score > best then
      best, block, on, off = score + 1e-6, BLOCKS[i], inside / share, outside / (4 - share)
    end
  end
  return block, on, off
end

---Paints a logo of `wide` x `tall` cells with its upper left corner at a column and row, and the light around it, into
---the first `width` columns of the window. For a logo of size 0 it only wipes the old picture.
function M.paint(buf, left, top, wide, tall, width)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if tall == 0 then
    return
  end
  y, cols, rows, place, fade = top, wide, tall, {}, {}
  x = left + (rows > 18 and SHIFT or SMALL_SHIFT)
  trace_outline()
  local right = { min(RIGHT[1], (width - x) / cols - 0.5), RIGHT[2] } -- the light ends sooner where the text is close
  for c = 0, width - 1 do
    local u = (c + 0.5 - x) / cols - 0.5
    place[c], fade[c] = u, ramp(LEFT, u) * ramp(right, u) * (LAMP_X / (u - LAMP_X)) ^ 2
  end

  local blend, bg = Snacks.util.blend, Snacks.util.color("Normal", "bg") or "#1e1e2e"
  local walls, logos, groups = {}, {}, { fg = {}, bg = {} }
  for i = 0, 2 * STEPS do
    local t = i / STEPS
    walls[i], logos[i] = blend(gradient(LIGHT, t), bg, STRENGTH * t ^ GLOW), gradient(LOGO, t / 2)
  end
  local function group(kind, color)
    if not groups[kind][color] then
      local name = ("HomepageArt_%s_%s"):format(kind, color:sub(2))
      api.nvim_set_hl(0, name, { [kind] = color })
      groups[kind][color] = api.nvim_get_hl_id_by_name(name)
    end
    return groups[kind][color]
  end

  for r = 0, y + rows - 1 do
    local cells, filled, k = {}, {}, 8 * (r - y) -- filled: how much of a cell is inside the logo, k: its first line
    for i = max(0, k), k + 7 do
      for c = floor(lines[i][1]), floor(lines[i][#lines[i]]) do
        filled[c] = (filled[c] or 0) + covered(lines[i], c, c + 1) / 8
      end
    end
    local upper, lower = wall(2 * r, filled), wall(2 * r + 1, filled)
    for c = 0, width - 1 do
      local up, down, share = upper[c] or 0, lower[c] or 0, filled[c] or 0
      local block, fg, back = "▀", walls[up], walls[down]
      if share > 0.9 then
        local tl, tr = face(c + 0.25, k + 2), face(c + 0.75, k + 2)
        block, fg, back = split(tl, tr, face(c + 0.25, k + 6), face(c + 0.75, k + 6), NONE)
        fg, back = logos[floor(fg + 0.5)], logos[floor(back + 0.5)]
      elseif share > 0.1 then -- less would only leave a hairline
        local low, west = { [0] = 0 }, { [0] = 0 } -- the quarters inside in the lowest eighths, and in their left half
        for i = 1, 8 do
          low[i] = low[i - 1] + covered(lines[k + 8 - i], c, c + 1) / 2
          west[i] = west[i - 1] + covered(lines[k + 8 - i], c, c + 0.5) / 2
        end
        local tl, bl = west[8] - west[4], west[4]
        block, fg, back = split(tl, low[8] - low[4] - tl, bl, low[4] - bl, low)
        local behind, front = walls[floor((up + down) / 2)], logos[floor(face(c + 0.5, k + 4) + 0.5)]
        fg, back = blend(front, behind, ramp(EDGE, fg)), blend(front, behind, ramp(EDGE, back))
      end
      cells[c + 1] = { block, { group("fg", fg), group("bg", back) } }
    end
    api.nvim_buf_set_extmark(buf, ns, r, 0, { virt_text = cells, virt_text_win_col = 0 })
  end
end

return M
