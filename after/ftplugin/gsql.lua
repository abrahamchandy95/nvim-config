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
    local from = line:find('["/#]', at)
    local two = from and line:sub(from, from + 1)
    if not from or two == "//" or line:sub(from, from) == "#" then
      return kept .. line:sub(at, (from or 0) - 1), false
    end
    kept, inside = kept .. line:sub(at, from - 1) .. (two:find('^"') and '""' or ""), two == "/*"
    -- what is between """ and """ is JSON, which is indented like code
    at = inside and from + 2 or line:match('^"""()', from) or line:match('^"[^"]*"?()', from) or from + 1
  end
end

--- Whether a line begins within a /* */: the nearest line above where one begins or ends tells.
local function in_comment(lnum)
  local lines = vim.api.nvim_buf_get_lines(0, math.max(lnum - 301, 0), lnum - 1, false)
  for i = #lines, 1, -1 do
    local ends = lines[i]:find("*/", 1, true)
    if ends or lines[i]:find("/*", 1, true) then
      if select(2, code(ends and lines[i]:match(".*%*/(.*)") or lines[i])) then
        return true
      elseif ends then
        return false
      end
    end
  end
  return false
end

--- How many ( are still open at the end of a line; less than 0 when it closes some of the lines above.
local function open_parens(line)
  local _, open = line:gsub("%(", "")
  local _, closed = line:gsub("%)", "")
  return open - closed
end

--- The * of a comment go below each other, the first one a column behind the /. Without any, its end goes below its
--- beginning. Other text in it stays where it is.
local function comment_indent(lnum, above)
  local star = vim.fn.getline(lnum):match("^%s*(%*/?)")
  if not star then
    return -1
  end
  while in_comment(above) do
    if vim.fn.getline(above):match("^%s*%*") then
      return vim.fn.indent(above)
    end
    above = above - 1
  end
  return vim.fn.indent(above) + (star == "*" and 1 or 0)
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
    line = code(vim.fn.getline(above))
  end
  local open = open_parens(line)
  local level = (open > 0 or line:match("{%s*$")) and 1 or 0
  -- Enter within "(a, b)" takes the ) of the auto pairs along to the new line, which is not the end of the list yet
  local within = line:match(",%s*$") or open > 0 and not line:match("%(%s*$")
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
