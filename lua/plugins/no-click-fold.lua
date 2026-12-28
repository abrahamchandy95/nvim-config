-- Snacks wraps the whole status column (line numbers and sign column included)
-- in a click region whose handler runs `za`, so a stray click in the gutter
-- collapses the block under the cursor. Keep the click region -- otherwise the
-- gutter would swallow clicks entirely -- but make it only move the cursor,
-- which is what a click anywhere else in the buffer does.
--
-- Folding itself is untouched: `za`, `zc`, `zo`, `zR`, `zM` all still work.
return {
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      require("snacks.statuscolumn").click_fold = function()
        local pos = vim.fn.getmousepos()
        if pos.winid ~= 0 and pos.line > 0 then
          pcall(vim.api.nvim_win_set_cursor, pos.winid, { pos.line, 0 })
        end
      end
      return opts
    end,
  },
}
