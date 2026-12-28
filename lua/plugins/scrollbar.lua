-- Scroll position indicator down the right edge of each window, so the share of
-- the buffer still below the viewport is visible without touching the mouse.
-- Display only: the bar is deliberately not clickable, see `config` below.
return {
  {
    "lewis6991/satellite.nvim",
    event = "VeryLazy",
    opts = {
      current_only = false,
      winblend = 30,
      zindex = 40,
      excluded_filetypes = {
        "neo-tree",
        "snacks_dashboard",
        "snacks_picker_list",
        "lazy",
        "mason",
        "help",
        "trouble",
        "noice",
      },
      handlers = {
        cursor = { enable = true },
        search = { enable = true },
        diagnostic = { enable = true },
        gitsigns = { enable = true },
        marks = { enable = false },
        quickfix = { enable = true },
      },
    },
    config = function(_, opts)
      -- For every mark on the bar satellite asks Neovim for the exact height of all
      -- the text above it, and does so again on every cursor move. In a document of
      -- 4700 lines that froze Neovim for 26 seconds. Counting lines gives the same
      -- bar; only in short files folds and wrapped lines make a visible difference.
      local util = require("satellite.util")
      local exact = util.virtual_line_count
      util.virtual_line_count = function(win, first, last)
        local count = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
        if count < 100 then
          return exact(win, first, last)
        end
        return math.min(last or count, count - 1) - first + 1
      end

      require("satellite").setup(opts)

      -- Satellite has no option for this: on setup it grabs <leftmouse> (when
      -- nothing else has claimed it) so the bar can be clicked and dragged to
      -- scroll. Drop that mapping -- the bar stays a read-only indicator and
      -- clicks fall through to Neovim's built-in behaviour of just moving the
      -- cursor.
      for _, mode in ipairs({ "n", "v", "o", "i" }) do
        pcall(vim.keymap.del, mode, "<leftmouse>")
      end
    end,
  },
}
