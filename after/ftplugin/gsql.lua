-- GSQL (TigerGraph): 78 columns, 4 spaces. The .editorconfig of a project still wins, Neovim applies it later.
vim.bo.commentstring = "// %s"
vim.bo.comments = "s1:/*,mb:*,ex:*/,://,:#"
vim.bo.textwidth = 78
vim.bo.expandtab = true
vim.bo.shiftwidth = 4
vim.bo.tabstop = 4

--- A line without its comments and what is in its strings, where a ( opens nothing. `inside`: it begins within a /* */.
--- The second result tells whether the next line does.
local function code(line, inside)
  line = line:gsub("\\.", "  ") -- a \" does not end a string
  local kept, at = "", 1
  while true do
    if inside then
      at = line:match("^.-%*/()", at)
      if not at then
        return kept, true
      end
    end
    local from = line:find("[\"'/#]", at)
    local two = from and line:sub(from, from + 1)
    if not from or two == "//" or line:sub(from, from) == "#" then
      return kept .. line:sub(at, (from or 0) - 1), false
    end
    kept, inside = kept .. line:sub(at, from - 1) .. (two:find("^[\"']") and '""' or ""), two == "/*"
    -- what is between """ and """ is JSON, which is indented like code
    local behind = line:match('^"""()', from) or line:match('^"[^"]*"?()', from) or line:match("^'[^']*'()", from)
    at = inside and from + 2 or behind or from + 1
  end
end

--- Whether a line begins within a /* */: the nearest line above where one begins or ends tells. A line with a path such
--- as "/data/*/x/*.csv" has both and tells nothing: what is below it depends on what is above it.
local function in_comment(lnum)
  local lines = vim.api.nvim_buf_get_lines(0, math.max(lnum - 301, 0), lnum - 1, false)
  local below = { [true] = true, [false] = false } -- the answer, if line i begins inside or outside of one
  for i = #lines, 1, -1 do
    if lines[i]:find("*/", 1, true) or lines[i]:find("/*", 1, true) then
      below = { [true] = below[select(2, code(lines[i], true))], [false] = below[select(2, code(lines[i], false))] }
      if below[true] == below[false] then
        break
      end
    end
  end
  return below[false]
end

--- How many ( are still open at the end of a line; less than 0 when it closes some of the lines above.
local function open_parens(line)
  local _, open = line:gsub("%(", "")
  local _, closed = line:gsub("%)", "")
  return open - closed
end

--- The * of a comment go below each other, the first one a column behind the /. Without any right below the /*, its end
--- goes below its beginning, and other * in it are the points of a list. Text in it stays where it is, and a new line
--- where 'autoindent' puts it, which leaves it empty below an empty one.
local function comment_indent(lnum, above)
  local line, first = vim.fn.getline(lnum), above
  if not line:find("^%s*%*") then
    return line ~= "" and -1 or vim.fn.indent(above)
  end
  while first > 1 and (not vim.fn.getline(first):find("/*", 1, true) or in_comment(first)) do
    first = first - 1
  end
  local ends, star = line:find("^%s*%*+/"), vim.fn.getline(above):find("^%s*%*")
  if not vim.fn.getline(first + 1):find("^%s*%*") or ends and first == above then
    return ends and not star and vim.fn.indent(first) or -1
  end
  while above > first and not vim.fn.getline(above):find("^%s*%*") do
    above = above - 1
  end
  return vim.fn.indent(above) + (above == first and 1 or 0)
end

--- Whether Enter within "(a, b)" took the ) of the auto pairs along to this line, where it does not end the list yet.
--- It does in a list that begins on a line of its own.
local function took_along(above)
  local open, line, last = 0, vim.fn.getline("."), math.max(above - 500, 0)
  if vim.fn.mode() ~= "i" or not line:find("^%s*%)", vim.fn.col(".")) then
    return false
  end
  while open < 1 and above > last do
    line = vim.fn.getline(above)
    open, above = open + open_parens(code(line, in_comment(above))), above - 1
  end
  return open > 0 and not line:find("%(%s*$")
end

-- One level deeper after a { or an open (. After the end of a list that goes over several lines, such as the parameters
-- of a query, count from the line it began in, and after a comment of several lines too.
function _G.GSQLIndent()
  local above = vim.fn.prevnonblank(vim.v.lnum - 1)
  local comment = in_comment(above)
  local line, goes_on = code(vim.fn.getline(above), comment)
  if goes_on then
    return comment_indent(vim.v.lnum, above)
  elseif comment then
    repeat
      above = above - 1
    until not in_comment(above)
    line = code(vim.fn.getline(above)) .. line -- what follows the */ counts too
  end
  local open = open_parens(line)
  local level = (open > 0 or line:match("{%s*$")) and 1 or 0
  local within = line:match(",%s*$") or open > 0 and not line:match("%(%s*$") or took_along(above)
  if not within and vim.fn.getline(vim.v.lnum):match("^%s*[})]") then
    level = level - 1
  end
  while open < 0 and above > 1 do
    above = above - 1
    open = open + open_parens(code(vim.fn.getline(above), in_comment(above)))
  end
  return math.max(vim.fn.indent(above) + level * vim.fn.shiftwidth(), 0)
end

vim.bo.indentexpr = "v:lua.GSQLIndent()"
vim.bo.indentkeys = "0{,0},0),o,O" -- when a bracket starts a line, and on each new line
