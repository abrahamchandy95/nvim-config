-- The start page: one quiet column of text beside the Arch logo, or below it when the window is tall and narrow.
-- This file holds the menu, the text and the layout, lua/config/homepage_art.lua paints the picture.
local api, floor, max, min = vim.api, math.floor, math.max, math.min
local WIDEST, NARROWEST = 46, 25 -- columns of text: where there is room, and the least beside the logo
local CELL = 0.515 -- width over height of a terminal cell, keeps the logo in proportion

-- after the `last` entry of a group comes an empty row, where there is room
local menu = {
  { key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
  { key = "n", desc = "New File", action = ":ene" },
  { key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
  { key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')", last = true },
  { key = "c", desc = "Config", action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})" },
  { key = "x", desc = "Lazy Extras", action = ":LazyExtras" },
  { key = "l", desc = "Lazy", action = ":Lazy", last = true },
  { key = "q", desc = "Quit", action = ":qa" },
}

-- the contrast is 4.5 to 1 or more on every catppuccin, the dark tokyonights, habamax and the default theme
local function set_colors()
  local dark, blend = vim.o.background == "dark", Snacks.util.blend
  local fg, bg = Snacks.util.color("Normal") or "#cdd6f4", Snacks.util.color("Normal", "bg") or "#1e1e2e"
  local green = tonumber(bg:sub(4, 5), 16) -- shows how dark a theme is: above the 30 of mocha the red gets lighter
  local red = dark and blend("#ffffff", "#f7485c", max(0, green - 30) / 90) or "#c4122f"
  api.nvim_set_hl(0, "SnacksDashboardKey", { fg = red, bold = true })
  api.nvim_set_hl(0, "SnacksDashboardTitle", { fg = dark and "#ffd99c" or "#8a5200", bold = true })
  api.nvim_set_hl(0, "SnacksDashboardDesc", { fg = fg })
  api.nvim_set_hl(0, "SnacksDashboardDir", { fg = blend(fg, bg, dark and 0.67 or 0.85) })
end

-- How many rows the text takes in so much room. When it gets tight it does without, one after the other: the wide gaps,
-- the groups and the label, two of the five recent files, the other three, the startup time, the title.
local function fit(room)
  return vim.iter({ 28, 22, 18, 16, 12, 10 }):find(function(height)
    return height <= room
  end) or 8
end

-- the text, one item per row
local function column(width, height)
  local rows, strwidth, gap, grouped = {}, api.nvim_strwidth, height >= 28 and 3 or 1, height >= 22
  -- a row with a label at the left and a note at the right edge, below some empty ones
  local function add(empty, item, label, hl, note)
    for _ = 1, empty do
      rows[#rows + 1] = { text = "" }
    end
    local key = item.key and item.key .. "   " or ""
    local room = width - #key
    label = strwidth(label) > room and vim.fn.printf("%." .. room - 1 .. "S…", label) or label -- cells, not letters
    room = room - strwidth(label)
    local rest = note
    while rest and strwidth(note) >= room do -- drop leading folders until it fits: …/nvim/lua/plugins
      rest = rest:match("/(.+)")
      note = rest and "…/" .. rest or ""
    end
    item.text = { { key, hl = "key" }, { label, hl = hl }, { note or "", hl = "dir", width = room, align = "right" } }
    rows[#rows + 1] = item
  end

  if height >= 10 then
    local version = vim.fn.execute("version"):match("v(%d+%.%d+)") -- vim.version() would take 2 ms
    add(0, {}, "N E O V I M", "title", version)
  end
  for i, entry in ipairs(menu) do
    local empty = i == 1 and height >= 10 and gap or grouped and menu[i - 1].last and 1 or 0
    add(empty, { key = entry.key, action = entry.action }, entry.desc, "desc")
  end
  local files = Snacks.dashboard.sections.recent_files({ limit = height >= 18 and 5 or 3 })()
  if grouped and #files > 0 then
    add(gap, {}, "R E C E N T", "dir")
  end
  for i, file in ipairs(height >= 16 and files or {}) do
    local name, dir = vim.fs.basename(file.file), vim.fn.fnamemodify(file.file, ":~:h")
    add(i == 1 and 1 or 0, { key = tostring(i), action = file.action }, name, "desc", dir)
  end
  if height >= 12 then
    Snacks.dashboard.sections.startup() -- keeps the numbers of the first draw in lazy_stats
    local stats = Snacks.dashboard.lazy_stats
    local plugins, time = ("%d/%d plugins"):format(stats.loaded, stats.count), ("%.0f ms"):format(stats.startuptime)
    add(height - #rows - 1, {}, plugins, "dir", time)
  end
  return rows
end

-- Places the logo and the text: side by side and equally tall, or one above the other and equally wide, wherever the
-- logo can be larger. Returns the width and height of the text.
local function layout(self)
  -- the empty line below the window counts too: it holds the command line at first and the statusline later
  local W, H = api.nvim_win_get_width(self.win), api.nvim_win_get_height(self.win) + 1
  -- rows of the logo: beside the text by the size of the window, above it what the width allows and what 16 rows of
  -- text, a gap of 2 and 4 free rows leave
  local beside = W >= 100 and H >= 32 and 28 or W >= 88 and H >= 26 and 22 or W >= 61 and H >= 17 and 16 or 0
  local above = min(28, H - 22, floor((W - 4) * CELL))
  local rows = above >= 12 and max(beside, above) or beside
  local cols = floor(rows / CELL + 0.5)
  local width, height, dx, dy = max(16, min(WIDEST, W - 4)), fit(H - 2), 0, 0 -- dx, dy: from the logo to the text
  if rows > beside then
    width, height, dy = cols, fit(H - rows - 6), rows + 2
  elseif rows > 0 then
    local spare = W - cols - NARROWEST - 5 -- columns to share after a gap of 2 and 3 free ones at the edges
    width, height = min(WIDEST, NARROWEST + floor(spare * 0.75)), rows
    dx = cols + 2 + min(5, floor(spare / 9))
  end
  local x, y = max(0, floor((W - dx - width) / 2)), max(0, floor((H - dy - height) / 2))
  self.picture = { x, y, cols, rows, dx > 0 and x + dx - 2 or W } -- the light ends two columns before the text
  self.opts.width, self.opts.col, self.opts.row = width, x + dx, y + dy
  return width, height
end

local function page(self)
  if not self.picture then -- once per page: paint when the text is in place, and draw all again for new colors
    self.on("UpdatePost", function()
      require("config.homepage_art").paint(self.buf, unpack(self.picture))
    end, self.augroup)
    api.nvim_create_autocmd("ColorScheme", { group = self.augroup, callback = Snacks.dashboard.update })
  end
  api.nvim_win_set_cursor(self.win, { 1, 0 }) -- every row may move now: back to the first entry, never on to Quit
  set_colors()
  return column(layout(self))
end

return { "folke/snacks.nvim", opts = { dashboard = { sections = { page } } } }
