-- GSQL (TigerGraph): 78 columns, 4 spaces. The .editorconfig of a project still wins, Neovim applies it later.
vim.bo.commentstring = "// %s"
vim.bo.comments = "s1:/*,mb:*,ex:*/,://,:#"
vim.bo.textwidth = 78
vim.bo.expandtab = true
vim.bo.shiftwidth = 4
vim.bo.tabstop = 4

-- how many ( of a line are still open at its end; less than 0 when it closes some of the lines above
local function open_parens(lnum)
  local _, open = vim.fn.getline(lnum):gsub("%(", "")
  local _, closed = vim.fn.getline(lnum):gsub("%)", "")
  return open - closed
end

-- One level deeper after a { or an open (. After the end of a list that goes over several lines, such as the parameters
-- of a query, count from the line it began in.
function _G.GSQLIndent()
  local above = vim.fn.prevnonblank(vim.v.lnum - 1)
  local line, open = vim.fn.getline(above), open_parens(above)
  local level = (open > 0 or line:match("{%s*$")) and 1 or 0
  -- Enter within "(a, b)" takes the ) of the auto pairs along to the new line, which is not the end of the list yet
  local within = open > 0 and not line:match("%(%s*$")
  if not within and vim.fn.getline(vim.v.lnum):match("^%s*[})]") then
    level = level - 1
  end
  while open < 0 and above > 1 do
    above = above - 1
    open = open + open_parens(above)
  end
  return math.max(vim.fn.indent(above) + level * vim.fn.shiftwidth(), 0)
end

vim.bo.indentexpr = "v:lua.GSQLIndent()"
vim.bo.indentkeys = "0{,0},0),o,O" -- when a bracket starts a line, and on each new line
