-- One floating terminal, shown and hidden by <leader>tt and Ctrl-/, the second also while you type in it. Esc Esc goes
-- to normal mode, to scroll and copy. The shell lives on while it is hidden, and a count opens another one.
-- Snacks has a terminal of its own, but that starts another shell after :cd, and it closes in the middle of :qa, which
-- then stops without a word.
local terminals = {} ---@type table<integer, snacks.win>

local function insert()
  vim.cmd.startinsert()
end

local function terminal()
  -- without a count: inside a terminal that one, elsewhere the first
  -- (while you type in one, v:count is still that of the last command before)
  local count = vim.fn.mode() == "t" and 0 or vim.v.count
  local id = count > 0 and count or vim.b.floating_terminal or 1
  local term = terminals[id]
  if term and term:buf_valid() then
    local inside = term.buf == vim.api.nvim_get_current_buf()
    term:hide()
    if not inside then
      term:show() -- in this tab, also when it was still open in another one
    end
    return
  end

  require("snacks.terminal") -- makes the style known, which Snacks loads only for its own terminal
  term = Snacks.win({
    style = "terminal", -- gf opens the file under the cursor
    position = "float",
    width = 0.8,
    height = 0.8,
    border = "rounded",
    title = " Terminal ",
    title_pos = "center",
    b = { floating_terminal = id },
    on_win = insert,
    keys = {
      q = "hide", -- the default of a window without a style is "close", which would end the shell
      -- by itself the style hands the first Esc to the shell, and zsh takes the next key you type for Alt and that key
      term_normal = {
        "<esc><esc>",
        function()
          vim.cmd.stopinsert()
        end,
        mode = "t",
        expr = false,
      },
    },
  })
  term:on("BufEnter", insert, { buf = true })
  vim.fn.jobstart({ vim.o.shell }, {
    term = true,
    on_exit = function()
      term:close()
    end,
  })
  terminals[id] = term
end

return {
  "folke/snacks.nvim",
  keys = {
    { "<leader>tt", terminal, desc = "Toggle Floating Terminal" },
    { "<c-/>", terminal, desc = "Toggle Floating Terminal", mode = { "n", "t" } },
    { "<c-_>", terminal, desc = "which_key_ignore", mode = { "n", "t" } }, -- what older terminals send for Ctrl-/
  },
}
