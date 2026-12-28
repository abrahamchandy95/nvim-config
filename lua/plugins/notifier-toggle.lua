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
      -- What takes longer to read than "3 lines yanked" stays for 8 seconds instead of 2. From 20 lines on, the output of
      -- a command opens in a split.
      table.insert(opts.routes, {
        view = "mini",
        filter = {
          any = {
            { event = { "notify", "msg_show" }, error = true },
            { event = { "notify", "msg_show" }, warning = true },
            { event = "notify", min_height = 4 },
            { event = "msg_show", kind = { "", "echo", "echomsg", "lua_print", "list_cmd" }, min_height = 4 },
          },
          ["not"] = { event = "msg_show", min_height = 20 },
        },
        opts = { timeout = 8000 },
      })
    end,
  },
}
