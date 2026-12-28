-- Brackets in the color of their depth. Only for the lines on the screen: the plugins for this color the whole file,
-- which held up typing for a tenth of a second in a file of 3000 lines.
local contrast, palette = require("config.contrast"), require("config.palette")
local NS = vim.api.nvim_create_namespace("bracket_depth")
local GROUPS = { "BracketDepth1", "BracketDepth2", "BracketDepth3" }
-- shell and template strings open some of theirs with two characters
local OPENING = { "(", "[", "{", "${", "$(", "#{", "<(" }

local OPEN, PAIR, BRACKET = 1, 2, 3 -- the captures below, in this order

local queries, seen = {}, {}

--- The brackets that a language has, and the nodes that they enclose. A query with others would be an error.
local function brackets(language)
  if queries[language] == nil then
    local symbols = vim.treesitter.language.inspect(language).symbols
    local function known(tokens)
      return vim.tbl_filter(function(bracket)
        return symbols[('"%s"'):format(bracket)] ~= nil
      end, tokens)
    end
    local opening, closing = known(OPENING), known({ ")", "]", "}" })
    local first, all = table.concat(opening, '" "'), table.concat(vim.list_extend(closing, opening), '" "')
    queries[language] = #opening > 0
      and vim.treesitter.query.parse(
        language,
        ('(_ ["%s"] @open) @pair (ERROR ["%s"] @open) @pair ["%s"] @bracket'):format(first, first, all)
      )
  end
  return queries[language]
end

local function by_position(a, b)
  return a[1] < b[1] or a[1] == b[1] and a[2] < b[2]
end

--- The brackets in some lines of a tree: for each row a list of { first column, last column, group }.
local function depths(query, root, buf, top, bottom)
  local around, found, known = {}, {}, {}
  for _, match in query:iter_matches(root, buf, top, bottom + 1) do
    if match[BRACKET] then
      local row, col, _, last_col = match[BRACKET][1]:range()
      found[#found + 1] = { row, col, last_col }
    elseif not known[match[PAIR][1]:id()] then
      known[match[PAIR][1]:id()] = true
      -- from the bracket on, not from the start of the node: in a[b][c] the second pair is not around the first
      local row, col = match[OPEN][1]:start()
      around[#around + 1] = { row, col, match[PAIR][1]:end_() }
    end
  end
  table.sort(around, by_position)
  table.sort(found, by_position)

  local rows, open, coming = {}, {}, 1
  local function leave(place)
    while open[1] and (open[#open][3] < place[1] or open[#open][3] == place[1] and open[#open][4] <= place[2]) do
      open[#open] = nil
    end
  end
  for _, bracket in ipairs(found) do
    while around[coming] and not by_position(bracket, around[coming]) do
      leave(around[coming])
      open[#open + 1] = around[coming]
      coming = coming + 1
    end
    leave(bracket)
    if open[1] then
      local row = bracket[1]
      rows[row] = rows[row] or {}
      table.insert(rows[row], { bracket[2], bracket[3], GROUPS[(#open - 1) % #GROUPS + 1] })
    end
  end
  return rows
end

vim.api.nvim_set_decoration_provider(NS, {
  on_win = function(_, win, buf, top, bottom)
    local highlighter = vim.treesitter.highlighter.active[buf]
    local language = highlighter and highlighter.tree:lang()
    -- in markdown they belong to the prose, and to code that has a tree of its own
    local query = language and language ~= "markdown" and brackets(language)
    local tree = query and highlighter.tree:trees()[1]
    if not tree then
      return false
    end
    local last = seen[win]
    if not last or last.tree ~= tree or last.top ~= top or last.bottom ~= bottom then
      local rows = depths(query, tree:root(), buf, top, bottom)
      seen[win] = { tree = tree, top = top, bottom = bottom, rows = rows }
    end
  end,
  on_line = function(_, win, buf, row)
    for _, mark in ipairs(seen[win].rows[row] or {}) do
      -- above the gray of treesitter, below the language server and everything that marks text
      pcall(vim.api.nvim_buf_set_extmark, buf, NS, row, mark[1], {
        end_col = mark[2],
        hl_group = mark[3],
        ephemeral = true,
        priority = 101,
      })
    end
  end,
})

local function colors()
  local C, base = palette(), contrast.background()
  for i, color in ipairs({ C.yellow, C.purple, C.accent }) do
    vim.api.nvim_set_hl(0, GROUPS[i], { fg = contrast.lift(tonumber(color:sub(2), 16), base) })
  end
end

local group = vim.api.nvim_create_augroup("bracket_depth", { clear = true })
vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, { group = group, callback = colors })
vim.api.nvim_create_autocmd("WinClosed", {
  group = group,
  callback = function(ev)
    seen[tonumber(ev.match)] = nil
  end,
})
