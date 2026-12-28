-- Draws the tables of render-markdown.nvim, so that a table wider than the window stays
-- readable and scrolls like normal text.
--
-- The plugin's own renderer hides every row of such a table and hangs all the drawn lines on
-- the first line below it. Neovim shows at most one screen of lines like that and the cursor
-- cannot enter them, so scrolling leapt over most of a long table.
-- Reported at https://github.com/neovim/neovim/issues/43144. Once a release fixes that, try
-- without this file: lua/plugins/markdown.lua is the only place that uses it.
--
-- Here each row keeps its own line: the raw text is concealed, the first line of the wrapped
-- cells is laid over it and the others follow as virtual lines. Before Neovim 0.13 concealed text
-- still takes up its room when a line wraps: there the drawing first fills the screen lines that
-- the raw text covers, so a row full of long links can end in an empty line.
--
-- Moving up and down leaves the rows drawn. Moving sideways inside one, clicking it, or jumping to
-- a place in it opens its raw text for editing until the cursor leaves it.
local M = {}

local TABLES = vim.treesitter.query.parse("markdown", "(pipe_table) @table")
-- treesitter-context pins the header of a long table to the top of the window, as asked for in
-- after/queries/markdown/context.scm. It copies drawings only from namespaces with this prefix.
local DRAWN = vim.api.nvim_create_namespace("nvim.md_tables")

local LINE = "RenderMarkdownTableRow"
local HEADER, PLAIN, SHADED = { "Title" }, { "Normal" }, { "RenderMarkdownCode" }

-- Layout ------------------------------------------------------------------------------------

--- What Neovim highlights and hides in the cells, as byte ranges per row.
local function inline_ranges(parser, buf, first, last)
  local rows, query = {}, assert(vim.treesitter.query.get("markdown_inline", "highlights"))
  parser:for_each_tree(function(tree, language)
    local top, _, bottom = tree:root():range()
    if language:lang() ~= "markdown_inline" or bottom < first or top > last then
      return
    end
    for id, node, meta in query:iter_captures(tree:root(), buf, first, last + 1) do
      local name, groups = query.captures[id], {}
      if name == "markup.raw" then
        groups = { "RenderMarkdownCodeInline", "@markup.raw.markdown_inline" }
      elseif not name:find("^_") and not name:find("spell$") then
        groups = { "@" .. name .. ".markdown_inline" }
      end
      local row, from, _, _, to = unpack(vim.treesitter.get_range(node, buf, meta[id]))
      rows[row] = rows[row] or {}
      table.insert(rows[row], {
        from = from,
        to = to,
        groups = groups,
        conceal = meta.conceal or (meta[id] and meta[id].conceal),
      })
    end
    for _, formula in ipairs(require("config.md_math").formulas(tree:root(), buf)) do
      local from = formula.starts[1]
      rows[formula.row] = rows[formula.row] or {}
      table.insert(rows[formula.row], {
        from = from,
        to = from + #formula.source[1],
        groups = { "RenderMarkdownMath" },
        conceal = formula.shown[1],
      })
    end
  end)
  return rows
end

--- The pattern whose matches are highlighted right now, or an empty string.
local function search_pattern()
  if vim.fn.getcmdtype():find("^[/?]") then
    return vim.fn.getcmdline() -- while it is being typed
  end
  return vim.v.hlsearch == 1 and vim.fn.getreg("/") or ""
end

--- Add the matches of the current search, which would be hidden along with the raw text.
local function add_matches(ranges, buf, first, last)
  local pattern = search_pattern()
  if vim.o.ignorecase and vim.o.smartcase and pattern:gsub("\\.", ""):find("%u") then
    pattern = "\\C" .. pattern -- the function below does not know 'smartcase'
  end
  local ok, matches = pcall(vim.fn.matchbufline, buf, pattern, first + 1, last + 1) -- maybe invalid
  for _, match in ipairs(pattern ~= "" and ok and matches or {}) do
    local row = match.lnum - 1
    ranges[row] = ranges[row] or {}
    table.insert(ranges[row], { from = match.byteidx, to = match.byteidx + #match.text, groups = { "Search" } })
  end
end

--- The visible characters of a cell with their highlights. A line may end after `ends`.
local function characters(text, from, to, ranges)
  local out, col, resume = {}, from, from
  for _, raw in ipairs(vim.fn.split(text:sub(from + 1, to), "\\zs")) do
    local shown, groups = raw == "\t" and " " or raw, {}
    for _, range in ipairs(ranges) do
      if range.from <= col and col < range.to then
        vim.list_extend(groups, range.groups)
        if range.conceal then
          shown = col == range.from and range.conceal or ""
        end
      end
    end
    local tag = #groups == 0 and text:match("^<[bB][rR] */?>", col + 1)
    if tag then
      shown, resume = "\n", col + #tag
    elseif col < resume or raw == "\\" and col + 1 < to and text:sub(col + 2, col + 2) == "|" then
      shown = "" -- the rest of a <br>, or the escape that every pipe inside a cell needs
    end
    -- several characters stand for a whole formula
    for _, char in ipairs(shown == raw and { raw } or vim.fn.split(shown, "\\zs")) do
      local before = out[#out]
      if before and before.text:find("^%l") and char:find("^%u") then
        before.ends = true -- camelCase
      elseif before and before.text:find("^[.,]") and char:find("^%d") then
        before.ends = false -- 1.5
      end
      out[#out + 1] = {
        text = char,
        width = char == "\n" and 0 or char:find("^[ -~]$") and 1 or vim.api.nvim_strwidth(char),
        groups = groups,
        ends = char:find("^[%s/_.,-]") ~= nil,
      }
    end
    col = col + #raw
  end
  return out
end

--- Width of a cell without wrapping. Counts its words in `words`, a table of width to number.
local function measure(chars, words, weight)
  local widest, line, word = 1, 0, 0
  for i, char in ipairs(chars) do
    line = char.text == "\n" and 0 or line + char.width
    widest = math.max(widest, line)
    word = word + (char.text == " " and 0 or char.width)
    if char.ends or i == #chars then
      words[word] = (words[word] or 0) + weight
      word = 0
    end
  end
  return widest
end

local function sum(list)
  return vim.iter(list):fold(0, function(total, n)
    return total + n
  end)
end

--- How many lines the words of a column would take if each stood on its own.
local function pieces(words, width)
  local lines = 0
  for word, count in pairs(words) do
    lines = lines + count * math.ceil(word / width)
  end
  return lines
end

--- Column widths for `room` cells. Every column gets its longest word, and the rest is shared by
--- how much text still waits for a place. If not even the words fit, columns shrink where that
--- breaks the smallest share of their words.
local function fit(full, words, room)
  if sum(full) <= room then
    return full
  end
  local widths = {}
  for i, column in ipairs(words) do
    widths[i] = math.max(1, unpack(vim.tbl_keys(column)))
  end
  while sum(widths) > math.max(room, #widths) do
    local victim, least = 1, math.huge
    for i, width in ipairs(widths) do
      local cost = width > 1 and pieces(words[i], width - 1) / pieces(words[i], width) or math.huge
      if cost < least then
        victim, least = i, cost
      end
    end
    widths[victim] = widths[victim] - 1
  end
  local spare, waiting = math.max(0, room - sum(widths)), sum(full) - sum(widths)
  for i, width in ipairs(widths) do
    local wanted = full[i] - width
    local more = wanted > 0 and math.floor(wanted * spare / waiting) or 0
    widths[i], spare, waiting = width + more, spare - more, waiting - wanted
  end
  return widths
end

--- Break a cell into lines of at most `width`.
local function wrap(chars, width)
  local lines, first = {}, 1
  while chars[first] do
    local last, used, stop, after = first - 1, 0, nil, chars[first]
    while after and after.text ~= "\n" and (used + after.width <= width or last < first) do
      last, used = last + 1, used + after.width
      stop, after = after.ends and last or stop, chars[last + 1]
    end
    if after and not after.text:find("^%s") then
      last = stop or last -- in the middle of a word: go back to where it may be broken
    end
    lines[#lines + 1] = vim.list_slice(chars, first, last)
    first = last + 1
    if after and after.text == "\n" then
      first = first + 1
    else
      while chars[first] and chars[first].text == " " do
        first = first + 1
      end
    end
  end
  return lines
end

--- One line of a cell as virtual text, padded to the column.
local function pad(chars, width, align, base)
  while #chars > 0 and chars[#chars].text == " " do
    table.remove(chars)
  end
  local free = width
  for _, char in ipairs(chars) do
    free = free - char.width
  end
  local left = align == "right" and free or align == "center" and math.floor(free / 2) or 0
  local out = { { (" "):rep(left + 1), base } }
  for _, char in ipairs(chars) do
    local groups = #char.groups > 0 and vim.list_extend(vim.deepcopy(base), char.groups) or base
    if vim.deep_equal(out[#out][2], groups) then
      out[#out][1] = out[#out][1] .. char.text
    else
      out[#out + 1] = { char.text, groups }
    end
  end
  out[#out + 1] = { (" "):rep(free - left + 1), base }
  return out
end

--- Cells of every row, how each column is aligned, how wide it wants to be, and its words.
local function read(parser, buf, node, first, text)
  local ranges = inline_ranges(parser, buf, first, first + #text - 1)
  add_matches(ranges, buf, first, first + #text - 1)
  local rows, aligns, full, words = {}, {}, {}, {}
  for child in node:iter_children() do
    local row, kind, nodes = child:start(), child:type(), {}
    for cell in child:iter_children() do
      if cell:type() == "pipe_table_delimiter_cell" then
        local source = vim.treesitter.get_node_text(cell, buf)
        aligns[#aligns + 1] = source:find("^:.*:$") and "center" or source:find(":$") and "right" or "left"
      elseif cell:type() == "pipe_table_cell" then
        nodes[#nodes + 1] = cell
      end
    end
    if kind == "pipe_table_header" or kind == "pipe_table_row" then
      local columns = row == first and #nodes or #full
      -- a broken word is worst in the header, which one keeps coming back to
      local weight = row == first and math.max(1, math.floor(#text / 4)) or 1
      rows[row] = {}
      for i = 1, math.min(#nodes, columns) do
        -- an unescaped pipe makes more cells than there are columns: the last one shows them all
        local _, from = nodes[i]:range()
        local _, _, _, to = nodes[i == columns and #nodes or i]:range()
        local source = text[row - first + 1]:sub(from + 1, to)
        from, to = from + #source:match("^%s*"), to - #source:match("%s*$")
        words[i] = words[i] or {}
        rows[row][i] = characters(text[row - first + 1], from, math.max(from, to), ranges[row] or {})
        full[i] = math.max(full[i] or 1, measure(rows[row][i], words[i], weight))
      end
    end
  end
  return rows, aligns, full, words
end

--- How many cells of text fit next to each other in a window.
local function text_width(win)
  return vim.api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff
end

--- The columns at which the raw text of a row goes on in the next screen line of a window.
local function breaks(win, row)
  if vim.fn.has("nvim-0.13") == 1 or not vim.wo[win].wrap then
    return {}
  end
  local cols, height = {}, vim.api.nvim_win_text_height(win, { start_row = row, end_row = row })
  for n = 1, height.all - height.fill - 1 do
    cols[n] = vim.fn.virtcol2col(win, row + 1, n * text_width(win) + 1) - 1
  end
  return cols
end

--- The marks that draw one table, for a text area of `room` cells: those of each row, and those of
--- the lines around the table. The raw text is as tall as it is in `win`.
local function draw(parser, buf, node, room, win)
  local first, indent = node:range()
  local last = first -- not the end of the node, which in a quote reaches into the next line
  for child in node:iter_children() do
    last = child:type():find("^pipe_table") and child:start() or last
  end
  local text = vim.api.nvim_buf_get_lines(buf, first, last + 1, false)
  local rows, aligns, full, words = read(parser, buf, node, first, text)
  local space = room - indent - 3 * #full - 1
  if space < 3 * #full then
    return {}, {} -- too narrow for that many columns: better raw than cut off
  end
  local widths = fit(full, words, space)

  -- what stands before the table: the indent of a list, its marker once, or the bar of a quote
  local function prefix(row, marker)
    local before = text[row - first + 1]:sub(1, indent)
    before = marker and before or before:gsub("[^>%s]", " ")
    return { (before:gsub(">", "▋")), "RenderMarkdownQuote" }
  end
  local function rule(row, left, middle, right)
    local parts = {}
    for i, width in ipairs(widths) do
      parts[i] = ("─"):rep(width + 2)
    end
    return { prefix(row), { left .. table.concat(parts, middle) .. right, LINE } }
  end

  local function is_blank(row)
    return row >= 0 and vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] == ""
  end
  -- The top border goes on the blank line above. The bottom border gets a line of its own, which
  -- leaves some air below the table, except in popups: their height is fixed before this runs.
  local above, below = is_blank(first - 1), vim.bo[buf].buftype ~= "" and is_blank(last + 1)

  local marks = {}
  for row = first, last do
    local lines, cols = {}, breaks(win, row)
    local base = row == first and HEADER or (row - first) % 2 == 0 and PLAIN or SHADED
    local bar = { "│", { base == SHADED and SHADED[1] or "Normal", LINE } }
    local wrapped, height = {}, rows[row] and #cols + 1 or #cols
    for i, width in ipairs(widths) do
      wrapped[i] = wrap(rows[row] and rows[row][i] or {}, width)
      height = math.max(height, #wrapped[i])
    end
    for n = 1, height do
      lines[n] = { prefix(row, n == 1), bar }
      for i, width in ipairs(widths) do
        vim.list_extend(lines[n], pad(wrapped[i][n] or {}, width, aligns[i], base))
        table.insert(lines[n], bar)
      end
    end
    if not rows[row] then
      lines[#lines + 1] = rule(row, "├", "┼", "┤")
    end
    if row == last and not below then
      lines[#lines + 1] = rule(row, "╰", "┴", "╯")
    end
    marks[row] = {}
    for n = 0, #cols do
      marks[row][n + 1] = {
        id = n * 2 ^ 21 + 2 * row + 1,
        col = cols[n] or 0,
        virt_text = table.remove(lines, 1),
        virt_text_pos = "overlay",
        virt_text_win_col = n > 0 and 0 or nil, -- or the indent of a list would move it
        hl_mode = "combine",
        -- above the end of line notes of other plugins, which would start at column 0 here
        priority = 4500,
      }
    end
    marks[row][1].end_col = #text[row - first + 1]
    marks[row][1].conceal = ""
    marks[row][1].virt_lines = lines
  end
  -- wide enough to cover the raw header, which is not concealed in the pinned copy
  table.insert(marks[first][1].virt_text, { (" "):rep(room) })

  local top, borders = rule(first, "╭", "┬", "╮"), {}
  if above then
    borders[first - 1] = { id = 2 * first + 2, virt_text = top, virt_text_pos = "overlay" }
  else
    borders[first] = { id = 2 * first + 2, virt_lines = { top }, virt_lines_above = true }
  end
  if below then
    local bottom = rule(last, "╰", "┴", "╯")
    borders[last + 1] = { id = 2 * last + 4, virt_text = bottom, virt_text_pos = "overlay" }
  end
  return marks, borders
end

-- Cursor ------------------------------------------------------------------------------------

---@class md_tables.State
---@field tick? integer version of the text the tables were drawn for
---@field layout? string the windows they were drawn for
---@field pattern? string search whose matches they show
---@field rows table<integer, table[]> the marks that draw a row, with their columns
---@field borders table<integer, table> marks of the lines around a table by row, by its first row
---@field shown boolean false while the plugin shows plain text, as in insert mode
---@field raw? boolean all rows show their raw text for a moment
---@field parsed? boolean the plugin is in the middle of drawing
---@field cursor? integer row of the cursor, unless it is in another buffer
---@field open? integer row that shows its raw text
---@field stepping? boolean the cursor is being moved by j or k
---@field last vim.fn.winsaveview.ret where the cursor was
local states = {} ---@type table<integer, md_tables.State>

local function is_drawn(state, row)
  return state.shown and not state.raw and state.rows[row] ~= nil and state.open ~= row
end

--- Draw a row, or let it show its raw text.
local function paint(buf, state, row)
  local drawn = is_drawn(state, row)
  -- the cursor line by itself would color only the first of its lines
  local function color(line)
    if row ~= state.cursor then
      return line
    end
    return vim.tbl_map(function(chunk)
      local groups = vim.iter({ chunk[2] or {} }):flatten():totable()
      table.insert(groups, math.min(#groups + 1, 2), "CursorLine") -- below code and search matches
      return { chunk[1], groups }
    end, line)
  end
  for _, mark in ipairs(state.rows[row] or {}) do
    if drawn then
      local opts = vim.tbl_extend("force", mark, {
        virt_text = color(mark.virt_text),
        virt_lines = mark.virt_lines and vim.tbl_map(color, mark.virt_lines),
      })
      opts.col = nil
      vim.api.nvim_buf_set_extmark(buf, DRAWN, row, mark.col, opts)
    else
      vim.api.nvim_buf_del_extmark(buf, DRAWN, mark.id)
    end
  end
  for line, border in pairs(drawn and state.borders[row] or {}) do
    vim.api.nvim_buf_set_extmark(buf, DRAWN, line, 0, border)
  end
end

local function refresh(buf, state, closed)
  if state.tick ~= vim.api.nvim_buf_get_changedtick(buf) then
    return -- the rows have moved, and the plugin is about to ask for new ones
  end
  local before, here = state.cursor, buf == vim.api.nvim_get_current_buf()
  state.cursor = here and vim.api.nvim_win_get_cursor(0)[1] - 1 or nil
  paint(buf, state, before)
  paint(buf, state, closed)
  paint(buf, state, state.cursor)
  -- Neovim does not scroll by itself to what is drawn below the last line of the file
  if is_drawn(state, state.cursor) and state.cursor + 1 == vim.api.nvim_buf_line_count(buf) then
    local line = vim.fn.winline()
    local missing = #state.rows[state.cursor][1].virt_lines - (vim.api.nvim_win_get_height(0) - line)
    if missing > 0 and line > 1 then
      vim.cmd.normal({ math.min(missing, line - 1) .. vim.keycode("<C-e>"), bang = true })
    end
  end
  -- Neovim reveals concealed text in the cursor line, and the plugin asks for that again with
  -- every update
  local conceal = is_drawn(state, state.cursor) and "nc" or ""
  if here and vim.wo[0][0].concealcursor ~= conceal then
    vim.wo[0][0].concealcursor = conceal
    vim.fn.winrestview({ curswant = state.last.curswant }) -- forgotten when that option changes
  end
end

local function on_search_match(view)
  local pattern = search_pattern()
  local ok, found = pcall(vim.fn.searchpos, pattern, "cnW", view.lnum) -- it may be an invalid one
  return pattern ~= "" and ok and vim.deep_equal(found, { view.lnum, view.col + 1 })
end

local function follow_cursor(buf, state)
  local view, last = vim.fn.winsaveview(), state.last
  local row = view.lnum - 1
  local closed = state.open ~= row and state.open or nil -- not always the last row of the cursor
  if closed then
    state.open = nil
  end
  local sideways = view.lnum == last.lnum and view.col ~= last.col
  local aimed = view.col > 0 and view.curswant ~= last.curswant -- a click, a mark, a diagnostic
  if is_drawn(state, row) and (sideways or aimed or not state.stepping and on_search_match(view)) then
    state.open = row
  end
  state.last, state.stepping = view, false
  refresh(buf, state, closed)
end

--- Show the raw text of all rows, for tools that put marks on it, or draw them again.
local function set_raw(buf, state, raw)
  if raw == (state.raw or false) or state.tick ~= vim.api.nvim_buf_get_changedtick(buf) then
    state.raw = raw
    return
  end
  state.raw = raw
  vim.api.nvim_buf_clear_namespace(buf, DRAWN, 0, -1)
  for row in pairs(state.rows) do
    paint(buf, state, row)
  end
  follow_cursor(buf, state)
end

local function attach(buf)
  local state = { last = vim.api.nvim_buf_call(buf, vim.fn.winsaveview), rows = {}, borders = {}, shown = true }
  states[buf] = state
  -- LazyVim maps j to gj, which counts displayed columns: a concealed row has none, and the
  -- cursor would lose its column there
  for key, move in pairs({ j = { "j", 1 }, ["<Down>"] = { "j", 1 }, k = { "k", -1 }, ["<Up>"] = { "k", -1 } }) do
    vim.keymap.set("n", key, function()
      local row = vim.api.nvim_win_get_cursor(0)[1] - 1
      local plain = vim.v.count > 0 or is_drawn(state, row) or is_drawn(state, row + move[2])
      state.stepping = row + move[2] >= 0 and row + move[2] < vim.api.nvim_buf_line_count(buf)
      return plain and move[1] or "g" .. move[1]
    end, { buffer = buf, expr = true, desc = move[2] == 1 and "Down" or "Up" })
  end
  -- for the same reason Ctrl-D and Ctrl-U would end up somewhere in the hidden text
  for key, desc in pairs({ ["<C-d>"] = "Half Page Down", ["<C-u>"] = "Half Page Up" }) do
    vim.keymap.set("n", key, function()
      local wanted = vim.fn.winsaveview().curswant
      state.stepping = true
      vim.cmd.normal({ (vim.v.count > 0 and vim.v.count or "") .. vim.keycode(key), bang = true })
      local col = vim.fn.virtcol2col(0, vim.fn.line("."), math.min(wanted, 9999) + 1)
      vim.fn.winrestview({ col = math.max(col - 1, 0), curswant = wanted })
    end, { buffer = buf, desc = desc })
  end
  -- Neovim ignores virtual lines here and leaves a tall row in the middle of the window
  vim.keymap.set("n", "zt", function()
    vim.cmd.normal({ (vim.v.count > 0 and vim.v.count or "") .. "zt", bang = true })
    local above = vim.fn.winline() - 1 - vim.o.scrolloff
    if above > 0 then
      vim.cmd.normal({ above .. vim.keycode("<C-e>"), bang = true })
    end
  end, { buffer = buf, desc = "Top this line" })
  -- LazyVim's keys for flash.nvim, which puts its labels on the text and so has to see it
  for key, jump in pairs({ s = "jump", S = "treesitter" }) do
    vim.keymap.set({ "n", "x", "o" }, key, function()
      set_raw(buf, state, true)
      vim.cmd.redraw()
      local ok, message = pcall(require("flash")[jump])
      set_raw(buf, state, false)
      assert(ok, message)
    end, { buffer = buf, desc = "Flash " .. jump })
  end
  return state
end

vim.api.nvim_create_autocmd("CursorMoved", {
  callback = function(event)
    if states[event.buf] then
      follow_cursor(event.buf, states[event.buf])
    end
  end,
})

-- the live preview of :s and its relatives changes the raw text, so show that while they are typed
local PREVIEWED = { substitute = true, smagic = true, snomagic = true }
vim.api.nvim_create_autocmd({ "CmdlineChanged", "CmdlineLeave" }, {
  pattern = ":",
  callback = function(event)
    local buf = vim.api.nvim_get_current_buf()
    if states[buf] then
      local ok, command = pcall(vim.api.nvim_parse_cmd, vim.fn.getcmdline(), {})
      local previewed = event.event == "CmdlineChanged" and ok and PREVIEWED[command.cmd]
      set_raw(buf, states[buf], previewed or false)
    end
  end,
})

-- not only when it is wiped out: `:bdelete` drops the mappings, and the buffer may come back
vim.api.nvim_create_autocmd("BufUnload", {
  callback = function(event)
    states[event.buf] = nil
  end,
})

-- Hooks for render-markdown -----------------------------------------------------------------

--- The windows of this tab page that show a buffer, the text width that fits all of them, and the
--- widest one: its raw text has the fewest lines. The last value changes when a new drawing is due.
local function windows(buf)
  local wins, room, widest = {}, math.huge, nil
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(win) == buf then
      wins[#wins + 1] = win
      room = math.min(room, text_width(win))
      widest = widest and text_width(widest) >= text_width(win) and widest or win
    end
  end
  local layout = widest and ("%d %d %s"):format(room, text_width(widest), vim.wo[widest].wrap)
  return wins, room, widest, layout
end

--- Draw the tables near a window.
local function draw_visible(ctx)
  local buf, found = ctx.buf, {}
  local wins, room, widest, layout = windows(buf)
  for _, win in ipairs(wins) do
    local height = vim.api.nvim_win_get_height(win)
    local top, bottom = vim.fn.line("w0", win) - height, vim.fn.line("w$", win) + height
    for _, node in TABLES:iter_captures(ctx.root, buf, math.max(top, 0), bottom) do
      if not node:has_error() then
        found[node:start()] = node
      end
    end
  end
  local state = states[buf] or next(found) and attach(buf)
  if not state then
    return
  end

  local tick = vim.api.nvim_buf_get_changedtick(buf)
  if state.tick ~= tick or state.layout ~= layout or state.pattern ~= search_pattern() then
    state.tick, state.layout, state.pattern = tick, layout, search_pattern()
    state.rows, state.borders = {}, {}
    vim.api.nvim_buf_clear_namespace(buf, DRAWN, 0, -1)
    -- treesitter-context copies the header again only for other text or other diagnostics
    pcall(vim.api.nvim_exec_autocmds, "DiagnosticChanged", { group = "treesitter_context_update" })
  end
  local parser = assert(vim.treesitter.get_parser(buf, "markdown"))
  for first, node in pairs(found) do
    if not state.borders[first] then
      local _, _, last = node:range()
      parser:parse({ first, last + 1 })
      -- icons from before this was a table take up room in its rows; the plugin renews all of them after this
      vim.api.nvim_buf_clear_namespace(buf, vim.api.nvim_create_namespace("render-markdown.nvim"), first, last + 1)
      local rows
      rows, state.borders[first] = draw(parser, buf, node, room, widest)
      for row, opts in pairs(rows) do
        state.rows[row] = opts
        paint(buf, state, row)
      end
    end
  end
  state.parsed = true
end

--- The plugin asks for marks. It gets none, because the tables draw themselves, and an error here
--- must not cost the document the rest of its drawings.
function M.parse(ctx)
  local ok, message = pcall(draw_visible, ctx)
  if not ok then
    states[ctx.buf] = nil -- or on_render() would ask for the same again
    vim.api.nvim_buf_clear_namespace(ctx.buf, DRAWN, 0, -1)
    vim.notify_once("md_tables: " .. message, vim.log.levels.ERROR)
  end
  return {}
end

--- Whether a node, usually one of a language inside markdown, stands in a cell.
local function in_cell(buf, node)
  local row, col = node:start()
  local around = vim.treesitter.get_node({ bufnr = buf, pos = { row, col } })
  return around ~= nil and around:type() == "pipe_table_cell"
end

--- What the plugin adds to links and code, and the text of formulas. Not inside cells: both would take
--- up room there, although the text around them is hidden, and a row would wrap in other places. The table has
--- the formulas in its own drawing.
function M.parse_inline(ctx)
  if in_cell(ctx.buf, ctx.root) then
    return {}
  end
  local marks = require("render-markdown.handler.markdown_inline").parse(ctx)
  return vim.list_extend(marks, require("config.md_math").parse(ctx))
end

-- snacks.nvim draws a picture below its line, which would tear a table apart: its text has to do
local found, pictures = pcall(require, "snacks.image.doc")
for _, language in ipairs(found and pictures.transforms and { "markdown_inline", "html" } or {}) do
  pictures.transforms[language] = function(picture, ctx)
    if in_cell(ctx.buf, ctx.pos.node) then
      picture.src = ""
    end
  end
end

--- The plugin has removed its drawings from a buffer.
function M.on_clear(ctx)
  local state = states[ctx.buf]
  if state and not state.parsed then -- after parse() it is only making room for new ones
    state.shown = false
    vim.api.nvim_buf_clear_namespace(ctx.buf, DRAWN, 0, -1)
  end
end

--- The plugin has drawn a buffer.
function M.on_render(ctx)
  local buf, state = ctx.buf, states[ctx.buf]
  if not state then
    return
  end
  state.parsed = false
  if not state.shown then
    state.shown = true
    for row in pairs(state.rows) do
      paint(buf, state, row)
    end
  end
  refresh(buf, state)
  -- another tab page, line numbers or wrapping switched on or off, or a new search
  if select(4, windows(buf)) ~= state.layout or search_pattern() ~= state.pattern then
    require("render-markdown").render({ buf = buf })
  elseif vim.fn.getcmdtype():find("^[/?]") then
    vim.cmd.redraw() -- Neovim would wait for the next key of the search
  end
end

return M
