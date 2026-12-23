-- Renders the picture of the start page: the Arch logo as a solid body in front of a wall at night, lit by a lamp
-- outside the window, through a blind. lua/config/homepage_art.lua runs this once in the background, keeps the result
-- and shows it. After a change here, the next start renders the picture again.
--
-- Places are in logo sizes: the peak of the logo is at (0, 0) and its feet are at y = 1. Light is added up in linear
-- colors, and kitty blends the picture into the background of Neovim the same way.
local ffi = require("ffi")
local abs, ceil, exp, floor, max, min, sqrt = math.abs, math.ceil, math.exp, math.floor, math.max, math.min, math.sqrt
local M = {
  size = 1400, -- pixels: about as tall as the logo gets in a full screen window on a retina display
  left = 0.62, -- the edges of the picture, seen from the peak
  right = 0.62,
  top = 0.22,
  bottom = 1.06,
}
M.width, M.height = floor((M.left + M.right) * M.size), floor((M.top + M.bottom) * M.size)

-- Numbers to play with
local WALL = "#1e1e2e" -- the unlit wall: the background of catppuccin mocha
local LAMP_X, LAMP_Y, LAMP_Z = -3, -0.25, 1.9 -- the lamp: to the left, above the logo and in front of it
local LIGHT, STRENGTH = { "#7a6cb0", "#c97f74", "#ffb163" }, 0.088 -- on the wall: from its dim ends to the brightest spot
local STRIPES, OPEN = 9, 0.6 -- stripes of light along the logo, and how much of each is light
local POST, LEAN = 0.1, 0.42 -- the shadow of the window frame: its place and its slant
local FACE, COOL, GLOSS = "#f6e6d0", "#8f9cf0", 0.8 -- the logo: its color, the light from the other side, its shine
local KEY, DARK, SHIFT = 2.31, 0.6, 0.38 -- the lamp on it, how dark the stripes are there, and how far they jump
local EDGE, CURVE = 0.047, 0.045 -- the radius of its rounded edges, and how much its face bulges
local LIFT = 0.05 -- how far it stands in front of the wall

-- The official outline, from the peak down the left side: two control points and the end of each curve, in 1/22.79 of
-- the logo. Curves 2, 3, 12 and 13 are its two notches.
-- stylua: ignore
local OUTLINE = {
  -1.01, 2.49, -1.63, 4.12, -2.76, 6.53,     -2.06, 7.26, -1.21, 8.12, 0.17, 9.08,    -1.32, 8.47, -2.33, 7.86, -3.08, 7.22,
  -4.53, 10.24, -6.79, 14.53, -11.39, 22.79, -7.78, 20.71, -4.98, 19.42, -2.37, 18.93, -2.49, 18.42, -2.55, 17.87, -2.54, 17.27,
  -2.48, 14.95, -1.28, 13.17, 0.15, 13.29,   1.58, 13.41, 2.68, 15.39, 2.63, 17.70,   2.63, 18.12, 2.58, 18.54, 2.48, 18.95,
  5.06, 19.45, 7.83, 20.73, 11.40, 22.79,    10.69, 21.50, 10.07, 20.33, 9.47, 19.22, 8.52, 18.49, 7.54, 17.54, 5.53, 16.51,
  6.91, 16.87, 7.90, 17.28, 8.67, 17.74,     2.58, 6.41, 2.09, 4.90, 0, 0,
}

local function outline(notches)
  local points, x, y = {}, 0, 0
  for i = 1, #OUTLINE, 6 do
    local x1, y1, x2, y2, x3, y3 = unpack(OUTLINE, i, i + 5)
    local curve = (i + 5) / 6
    local notch = curve == 2 or curve == 3 or curve == 12 or curve == 13
    for k = 1, 24 do
      local t = k / 24
      local a, b, c, d = (1 - t) ^ 3, 3 * t * (1 - t) ^ 2, 3 * t * t * (1 - t), t ^ 3
      if notches or not notch or k == 24 and curve % 10 == 3 then -- without them, go on where the way out ends
        table.insert(points, { (a * x + b * x1 + c * x2 + d * x3) / 22.79, (a * y + b * y1 + c * y2 + d * y3) / 22.79 })
      end
    end
    x, y = x3, y3
  end
  return points
end

-- 0 up to `from`, 1 after `to`, with a soft start and a soft end
local function ramp(from, to, x)
  local t = max(0, min(1, (x - from) / (to - from)))
  return t * t * (3 - 2 * t)
end

local function linear(color)
  local out = {}
  for i = 1, 3 do
    local c = tonumber(color:sub(2 * i, 2 * i + 1), 16) / 255
    out[i] = c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
  end
  return out
end

-- What is soft anyway is computed on a small copy of the picture, with a quarter of its width and height.
local S = M.size / 4
local W, H = ceil(M.width / 4) + 1, ceil(M.height / 4) + 1

local function numbers()
  return ffi.new("float[?]", W * H)
end

local function blur(image, sigma)
  local reach, sum, weights = ceil(3 * sigma), 0, {}
  for k = -reach, reach do
    weights[k] = exp(-0.5 * (k / sigma) ^ 2)
    sum = sum + weights[k]
  end
  for _, axis in ipairs({ { 1, W }, { W, H } }) do -- the way to the next pixel, and how many there are
    local step, n, out = axis[1], axis[2], numbers()
    for k = -reach, reach do
      local weight = weights[k] / sum
      for i = 0, W * H - 1 do
        local at = floor(i / step) % n
        out[i] = out[i] + weight * image[i + (max(0, min(n - 1, at + k)) - at) * step]
      end
    end
    image = out
  end
  return image
end

local function noise(sigma, strength)
  local image, sum = numbers(), 0
  for i = 0, W * H - 1 do
    image[i] = math.random() - 0.5
  end
  image = blur(image, sigma)
  for i = 0, W * H - 1 do
    sum = sum + image[i] ^ 2
  end
  local scale = strength / sqrt(sum / (W * H))
  for i = 0, W * H - 1 do
    image[i] = image[i] * scale
  end
  return image
end

-- How much of each pixel lies inside a closed outline that is moved by dx and dy: four lines per pixel, each exact.
local function cover(points, size, width, height, dx, dy)
  local out, lines = ffi.new("float[?]", width * height), {}
  for i, p in ipairs(points) do
    local q = points[i % #points + 1]
    local x1, y1 = (p[1] + dx + M.left) * size, (p[2] + dy + M.top) * size * 4
    local x2, y2 = (q[1] + dx + M.left) * size, (q[2] + dy + M.top) * size * 4
    for k = ceil(min(y1, y2) - 0.5), ceil(max(y1, y2) - 0.5) - 1 do
      lines[k] = lines[k] or {}
      table.insert(lines[k], x1 + (k + 0.5 - y1) / (y2 - y1) * (x2 - x1))
    end
  end
  for k, line in pairs(lines) do
    table.sort(line)
    for i = 1, k < 4 * height and #line or 0, 2 do
      local from, to = line[i], min(line[i + 1], width)
      for column = floor(from), ceil(to) - 1 do
        local at = floor(k / 4) * width + column
        out[at] = out[at] + (min(to, column + 1) - max(from, column)) / 4
      end
    end
  end
  return out
end

-- The shadow of the logo on the wall. It gets softer with its distance.
local function shadow()
  local out, points, steps = numbers(), outline(true), 40
  for k = 1, steps do
    local z = LIFT * k / steps
    local image = cover(points, S, W, H, z * -LAMP_X / LAMP_Z, z * (0.5 - LAMP_Y) / LAMP_Z)
    image = blur(image, (0.002 + 0.2 * z) * S)
    for i = 0, W * H - 1 do
      out[i] = max(out[i], image[i])
    end
  end
  return out
end

-- The body without its notches: how far it is to the edge, negative outside, and the direction of the nearest edge.
-- Then the slope of its bulging face.
local function relief()
  local points, depth, edge_x, edge_y, face = outline(false), numbers(), numbers(), numbers(), numbers()
  local count = #points
  local px, py = ffi.new("double[?]", count + 1), ffi.new("double[?]", count + 1)
  for i = 0, count do
    px[i], py[i] = points[i % count + 1][1], points[i % count + 1][2]
  end
  for row = 0, H - 1 do
    for column = 0, W - 1 do
      local at, x, y = row * W + column, (column + 0.5) / S - M.left, (row + 0.5) / S - M.top
      local best, best_x, best_y, sign = 9, 0, 0, -1
      for i = 0, count - 1 do
        local ax, ay, bx, by = px[i] - x, py[i] - y, px[i + 1] - px[i], py[i + 1] - py[i]
        local t = max(0, min(1, -(ax * bx + ay * by) / (bx * bx + by * by + 1e-12)))
        local dx, dy = ax + t * bx, ay + t * by
        local distance = dx * dx + dy * dy
        if distance < best then
          best, best_x, best_y = distance, dx, dy
        end
        if (py[i] > y) ~= (py[i + 1] > y) and ax > ay * bx / by then
          sign = -sign -- to the right the outline is crossed once more
        end
      end
      depth[at] = sign * sqrt(best)
      edge_x[at], edge_y[at] = sign * best_x / (sqrt(best) + 1e-9), sign * best_y / (sqrt(best) + 1e-9)
      face[at] = CURVE * ramp(0, 0.15, depth[at])
    end
  end
  face = blur(face, 0.026 * S)
  local slope_x, slope_y = numbers(), numbers()
  for row = 1, H - 2 do
    for at = row * W + 1, row * W + W - 2 do
      slope_x[at], slope_y[at] = (face[at + 1] - face[at - 1]) * S / 2, (face[at + W] - face[at - W]) * S / 2
    end
  end
  return depth, blur(edge_x, 1.1), blur(edge_y, 1.1), slope_x, slope_y -- no hard ridges in the corners
end

-- keeps the dark tones and rolls off the bright ones, like film
local function expose(c)
  return c * (1 + c / 4.84) / (1 + 0.82 * c)
end

---Writes the picture to a file, as four bytes per pixel. For a light theme it is only the logo and its shadow.
function M.render(file, light_theme)
  math.randomseed(3)
  local wall, face, cool, gloss = linear(WALL), linear(FACE), linear(COOL), linear("#ffe2b8")
  local dim, middle, bright = linear(LIGHT[1]), linear(LIGHT[2]), linear(LIGHT[3])
  local shade, plaster, grain = shadow(), noise(1.5, 0.025), noise(0.9, 0.011)
  local depth, edge_x, edge_y, slope_x, slope_y = relief()
  local logo = cover(outline(true), M.size, M.width, M.height, 0, 0)
  local lamp = LAMP_X ^ 2 + (LAMP_Y - 0.5) ^ 2 + LAMP_Z ^ 2

  local levels = ffi.new("float[4097]") -- from linear colors to the 255 steps of the picture, by their square root
  for i = 0, 4096 do
    local c = (i / 4096) ^ 2
    levels[i] = 255 * (c <= 0.0031308 and c * 12.92 or 1.055 * c ^ (1 / 2.4) - 0.055)
  end

  local pixels, light = ffi.new("uint8_t[?]", M.width * M.height * 4), ffi.new("double[3]")
  for row = 0, M.height - 1 do
    local y = (row + 0.5) / M.size - M.top
    local down, fy = floor(row / 4 - 0.375), (row / 4 - 0.375) % 1
    down, fy = max(0, down), down < 0 and 0 or fy
    for column = 0, M.width - 1 do
      local x = (column + 0.5) / M.size - M.left
      local across, fx = floor(column / 4 - 0.375), (column / 4 - 0.375) % 1
      across, fx = max(0, across), across < 0 and 0 or fx
      local at = down * W + across
      local function small(image) -- a value from the small copy, between its four nearest pixels
        local above = image[at] + (image[at + 1] - image[at]) * fx
        return above + (image[at + W] + (image[at + W + 1] - image[at + W]) * fx - above) * fy
      end

      local lx, ly, lz = LAMP_X - x, LAMP_Y - y, LAMP_Z
      local distance = sqrt(lx * lx + ly * ly + lz * lz)
      lx, ly, lz = lx / distance, ly / distance, lz / distance
      local near = lamp / (distance * distance)
      -- The blind: its stripes fan out from the lamp and get softer on their way.
      local ray = ((y - LAMP_Y) / (x - LAMP_X) * -LAMP_X + LAMP_Y - 0.5) * STRIPES
      local soft = 0.1 + 0.16 * ramp(-1.2, 0.7, x)
      local post = ramp(0.018, 0.048, abs(x - POST - LEAN * (y - 0.5)))
      local part, reach = logo[row * M.width + column], 0

      if part < 1 and not light_theme then
        reach = ramp(-M.left, -0.2, x)
          * (1 - ramp(0.02, 0.6, x))
          * ramp(-M.top, 0.2, y)
          * (1 - ramp(0.45, M.bottom, y))
          * near
        local bars, dark = 1 - ramp(OPEN - soft, OPEN + soft, abs(ray % 1 - 0.5) * 2), small(shade)
        -- and a little of it is scattered by the air
        reach = reach * (bars * post * (1 - 0.96 * dark) * (1 + small(plaster)) + 0.16 * (1 - 0.8 * dark))
      end
      for i = 1, 3 do
        local t = min(1, reach / 0.95)
        local color = t < 0.4 and dim[i] + (middle[i] - dim[i]) * ramp(0, 0.4, t)
          or middle[i] + (bright[i] - middle[i]) * ramp(0.4, 1, t)
        light[i - 1] = expose(wall[i] + STRENGTH * reach * color) - expose(wall[i])
      end

      if part > 0 then
        local t = max(0, min(1, small(depth) / EDGE))
        local round = 0.88 * (1 - t) / sqrt(1 - (1 - t) ^ 2 + 0.03)
        local bump = small(grain)
        local nx = round * small(edge_x) - small(slope_x) + bump
        local ny = round * small(edge_y) - small(slope_y) - bump
        local length = sqrt(nx * nx + ny * ny + 1)
        nx, ny = nx / length, ny / length
        local nz = 1 / length
        local bars = 1 - ramp(OPEN - soft, OPEN + soft, abs((ray + SHIFT) % 1 - 0.5) * 2)
        local lit = (1 - DARK * (1 - bars * (0.35 + 0.65 * post))) * near * (1 - 0.62 * ramp(-0.25, 0.62, x))
        local warm = max(0, (nx * lx + ny * ly + nz * lz + 0.12) / 1.12) * KEY * lit * (1 - 0.45 * ramp(0.45, 1.05, y))
        -- the shine is where the surface faces the middle between the lamp and the eye
        local shine = (max(0, nx * lx + ny * ly + nz * (lz + 1)) / sqrt(2 + 2 * lz)) ^ 24 * GLOSS * lit
        local other = max(0, 0.82 * nx + 0.33 * ny + 0.46 * nz)
        other = 0.075 + 0.02 * nx + 0.2 * other * sqrt(other) * (0.35 + 0.65 * ramp(-0.35, 0.45, x))
        for i = 1, 3 do
          local body = face[i] * (warm * bright[i] + other * cool[i]) + shine * gloss[i]
          light[i - 1] = light[i - 1] * (1 - part) + (expose(body) - expose(wall[i])) * part
        end
      end

      -- Only as opaque as the light is strong, so that the dark parts show the background of any dark theme. On one like
      -- the wall, the colors come out exactly as computed.
      local strong = light_theme and part + (1 - part) * 0.35 * small(shade) * (1 - ramp(0.4, 0.52, x))
        or max(part, min(1, max(light[0], light[1], light[2]) / 0.02))
      local pixel, dither = (row * M.width + column) * 4, math.random()
      for i = 0, 2 do
        local c = strong > 0 and max(0, min(1, wall[i + 1] + light[i] / strong)) or 0
        pixels[pixel + i] = min(255, levels[floor(sqrt(c) * 4096 + 0.5)] + dither)
      end
      pixels[pixel + 3] = min(255, 255 * strong + dither)
    end
  end

  local new = file .. vim.uv.os_getpid() -- so it is complete at once, even if two of them run at the same time
  local out = assert(io.open(new, "wb"))
  assert(out:write(ffi.string(pixels, M.width * M.height * 4)))
  out:close()
  assert(os.rename(new, file))
end

return M
