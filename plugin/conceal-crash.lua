-- Neovim 0.13.0 can crash in markdown: treesitter renews the conceal marks of a row while Neovim is
-- counting the virtual lines of that row, for example right after deleting the row of a table.
-- Fixed in 0.13.1 (https://github.com/neovim/neovim/issues/43228): then this file does nothing and
-- can be deleted.
if vim.fn.has("nvim-0.13") == 0 or vim.fn.has("nvim-0.13.1") == 1 then
  return
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  once = true,
  callback = function()
    local highlighter = vim.treesitter.highlighter

    -- Leave rows with virtual lines alone. Tables conceal their rows themselves; elsewhere, such as
    -- above a picture, the raw markup shows.
    local function on_conceal(event, win, buf, row)
      local lines = { type = "virt_lines", limit = 1 }
      if #vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, lines) == 0 then
        highlighter._on_conceal(event, win, buf, row)
      end
    end

    -- the same callbacks as at the end of Neovim's own vim/treesitter/highlighter.lua
    vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace("nvim.treesitter.highlighter"), {
      on_win = highlighter._on_win,
      on_start = highlighter._on_start,
      on_range = highlighter._on_range,
      _on_spell_nav = highlighter._on_spell_nav,
      _on_conceal_line = on_conceal,
      _on_conceal = on_conceal,
    })
  end,
})
