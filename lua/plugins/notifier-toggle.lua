-- Notification popups (from formatters, linters, pickers, ...) are off by default: noice shows a message for a moment
-- at the bottom right instead. <leader>un switches. Both ways go through noice, so <leader>n lists what was missed.
local popups = false

return {
  {
    "folke/snacks.nvim",
    opts = { notifier = { enabled = true } }, -- it draws the popups
    keys = {
      {
        "<leader>un",
        function()
          popups = not popups
          vim.notify("Notification popups " .. (popups and "enabled" or "disabled"))
        end,
        desc = "Toggle notification popups",
      },
      {
        "<leader>n",
        function()
          require("noice").cmd("pick")
        end,
        desc = "Notification History",
      },
    },
  },
  {
    "folke/noice.nvim",
    opts = function(_, opts)
      local quiet = { view = "mini" }
      opts.notify = quiet
      opts.messages = { view = "mini", view_error = "mini", view_warn = "mini" }
      opts.lsp.message = quiet
      table.insert(opts.routes, {
        view = "notify",
        filter = {
          event = "notify",
          cond = function()
            return popups
          end,
        },
      })
    end,
  },
}
