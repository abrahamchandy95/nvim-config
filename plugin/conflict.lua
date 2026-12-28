-- The two sides of a merge conflict in the colors of a diff: green what is here, orange what comes in.
local NS = vim.api.nvim_create_namespace("conflict")
-- how a marker looks, and the lines below it
local PARTS = {
  ["<"] = { "DiffTextAdd", "DiffAdd" },
  ["|"] = { "Folded" }, -- what both sides started from, only with some settings of git
  ["="] = { "DiffText", "DiffChange" },
  [">"] = { "DiffText" },
}

local function paint(ev)
  local buf = ev.buf
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
  if vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_line_count(buf) > 50000 or vim.fn.search("^<<<<<<< ", "nw") == 0 then
    return
  end
  local below
  for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local sign = line:match("^([<|=>])%1%1%1%1%1%1$") or line:match("^([<|>])%1%1%1%1%1%1 ")
    local part = sign and (sign == "<" or below) and PARTS[sign]
    local group = part and part[1] or below
    if part then
      below = part[2] or sign == "|" and "" or nil
    end
    if group and group ~= "" then
      vim.api.nvim_buf_set_extmark(buf, NS, row - 1, 0, { line_hl_group = group })
    end
  end
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "InsertLeave" }, {
  group = vim.api.nvim_create_augroup("conflict", { clear = true }),
  callback = paint,
})
