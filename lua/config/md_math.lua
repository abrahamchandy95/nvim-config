-- Formulas in Markdown as text: $\omega_o^2$ reads ωₒ², without a TeX installation.
--
-- render-markdown asks this file for the formulas on the screen (lua/plugins/markdown.lua). Its own way
-- needs a parser that makes scrolling slow and starts a Python program for each formula; pictures need
-- 100 MB of TeX. What has no character of its own stays readable, as in x_λ or (a + b)/2, and the line
-- of the cursor shows the source.

local M = {}

--- The characters of Vim's own TeX syntax file, and a few more: ω for "omega", ² for "^2", ₒ for "_o".
local symbols = setmetatable({
  ["_="] = "₌",
  ["^="] = "⁼",
  ["_,"] = ",", -- that file has a wide one for vertical text
  ["^,"] = ",",
  ["^∘"] = "°",
  langle = "⟨",
  rangle = "⟩",
  lvert = "|",
  rvert = "|",
  lVert = "‖",
  rVert = "‖",
}, {
  __index = function(symbols, key)
    setmetatable(symbols, nil) -- the file is read once, for the first formula
    for line in io.lines(vim.env.VIMRUNTIME .. "/syntax/tex.vim") do
      local name, char = line:match("^%s*\\ %['(%a+)'%s*,%s*'([^' ]+)'%]")
      if not name then
        name, char = line:match("'texGreek','\\\\(%a+)\\>'%s*,%s*'(.-)'%)")
      end
      if name then
        symbols[name] = symbols[name] or char
      end
      local kind, from, to = line:match("'texSu%a+','\\?([_^])','(.-)'%s*,%s*'(.-)'%)")
      if kind then
        local small = kind .. (symbols[from:match("^\\\\(%a+)")] or from)
        symbols[small] = symbols[small] or to
      end
    end
    return symbols[key]
  end,
})

local convert

--- Brackets around an argument of several parts.
local function whole(text)
  return text:find("[ +/-]") and "(" .. text .. ")" or text
end

--- A command that keeps its argument and puts a mark on it.
local function accent(mark)
  return {
    1,
    function(text)
      return text .. mark
    end,
  }
end

-- commands with arguments: how many, and what they become
local COMMANDS = {
  frac = {
    2,
    function(a, b)
      return whole(a) .. "/" .. whole(b)
    end,
  },
  sqrt = {
    1,
    function(a)
      return "√" .. whole(a)
    end,
  },
  tag = {
    1,
    function(a)
      return "  (" .. a .. ")"
    end,
  },
  hat = accent("\u{302}"),
  tilde = accent("\u{303}"),
  bar = accent("\u{304}"),
  overline = accent("\u{304}"),
  dot = accent("\u{307}"),
  vec = accent("\u{20D7}"),
}
COMMANDS.dfrac, COMMANDS.tfrac = COMMANDS.frac, COMMANDS.frac
for _, font in ipairs({ "mathbf", "boldsymbol", "mathrm", "mathcal", "mathbb", "mathit", "text", "operatorname" }) do
  COMMANDS[font] = accent("")
end
for _, environment in ipairs({ "begin", "end" }) do
  COMMANDS[environment] = {
    1,
    function()
      return ""
    end,
  }
end

-- commands that only set a size, and spaces
local HIDDEN = { quad = "  ", qquad = "    ", displaystyle = "", limits = "", nolimits = "" }
for _, size in ipairs({ "left", "right", "big", "Big", "bigg", "Bigg" }) do
  HIDDEN[size], HIDDEN[size .. "l"], HIDDEN[size .. "r"] = "", "", ""
end

--- The next piece of a formula as text, and the position after it: one character, a group in braces,
--- or a command with its arguments.
local function read(tex, at)
  local char = tex:match("^[^\128-\191][\128-\191]*", at) or ""
  local group = char == "{" and tex:match("^%b{}", at)
  if group then
    return convert(group:sub(2, -2)), at + #group
  elseif char ~= "\\" then
    return char:match("[{}&]") and "" or char == "~" and " " or char, at + math.max(#char, 1)
  end

  local name = tex:match("^%a+", at + 1)
  if not name then -- an escaped character, a space or the end of a row
    char = tex:sub(at + 1, at + 1)
    return char:match("[,;: ]") and " " or char:match("[^!\\]") or "", at + 2
  end
  at = at + 1 + #name
  local command = COMMANDS[name]
  if command then
    local arguments = {}
    for i = 1, command[1] do
      arguments[i], at = read(tex, tex:match("^%s*()", at))
    end
    return command[2](unpack(arguments)), at
  end
  return HIDDEN[name] or symbols[name] or name, at -- a word, as in \cos
end

function convert(tex)
  local out, at = {}, 1
  while at <= #tex do
    local kind, text = tex:sub(at, at), nil
    if kind == "_" or kind == "^" then
      text, at = read(tex, tex:match("^%s*()", at + 1))
      local small = text:gsub("[^\128-\191][\128-\191]*", function(char)
        return symbols[kind .. char] or char == " " and "" or char == "′" and char or "\0"
      end)
      text = small:find("%z") and kind .. whole(text) or small
    else
      text, at = read(tex, at)
    end
    out[#out + 1] = text
  end
  return table.concat(out)
end

--- Two prices in a sentence look like a formula to the parser, and so do 5$, 10$, "$5 or 5$" and ${HOME}/${USER}.
--- What TeX alone uses tells them apart, as in 90$^\circ$.
local function is_formula(tex, before, after)
  local price = before:find("%w") or tex:find("^%$[%d.,]+%s.*%a%a")
  return tex:sub(1, 2) == "$$"
    or not (tex:find("^%$%s") or tex:find("%s%$$") or after:find("[%w{]") or price and not tex:find("[\\^_]"))
end

local BLOCKS = vim.treesitter.query.parse("markdown_inline", "(latex_block) @formula")

--- The formulas below a node: the row, and for each line its first column, its source and the text to show.
function M.formulas(root, buf)
  local out = {}
  for _, node in BLOCKS:iter_captures(root, buf) do
    local row, col, last, last_col = node:range()
    local source, starts = vim.api.nvim_buf_get_text(buf, row, col, last, last_col, {}), { col }
    for i = 2, #source do -- the indent and the bars of a quote stay
      starts[i] = #source[i]:match("^[ >]*")
      source[i] = source[i]:sub(starts[i] + 1)
    end
    local tex = table.concat(source, "\n")
    local before = vim.api.nvim_buf_get_text(buf, row, math.max(col - 1, 0), row, col, {})[1]
    local after = vim.api.nvim_buf_get_lines(buf, last, last + 1, false)[1]:sub(last_col + 1, last_col + 1)
    local shown = is_formula(tex, before, after) and vim.split(convert((tex:gsub("%$", ""))), "\n") or {}
    if #shown == #source then
      out[#out + 1] = { row = row, starts = starts, source = source, shown = shown }
    end
  end
  return out
end

--- Handler for render-markdown: hide the source of a formula and show its text in the same lines.
function M.parse(ctx)
  local marks = {}
  for _, formula in ipairs(M.formulas(ctx.root, ctx.buf)) do
    for i, text in ipairs(formula.shown) do
      marks[#marks + 1] = {
        conceal = true, -- not on the line of the cursor
        start_row = formula.row + i - 1,
        start_col = formula.starts[i],
        opts = {
          end_col = formula.starts[i] + #formula.source[i],
          conceal = "",
          virt_text = { { text, "RenderMarkdownMath" } },
          virt_text_pos = "inline",
        },
      }
    end
  end
  return marks
end

return M
