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
      local columns, rows = 60, 20 -- of the popup, at most
      local long = { { min_height = 4 }, { min_length = 3 * columns + 1 } }
      table.insert(opts.routes, {
        view = "mini",
        filter = {
          any = {
            { event = { "notify", "msg_show" }, error = true },
            { event = { "notify", "msg_show" }, warning = true },
            { event = "notify", any = long },
            { event = "msg_show", kind = { "", "echo", "echomsg", "lua_print", "list_cmd" }, any = long },
          },
          ["not"] = { event = "msg_show", min_height = rows },
        },
        opts = { timeout = 8000 },
      })

      -- Longer lines wrap at words. noice does not count on that: it fills up each message to the width of the longest
      -- one, reckons the rows as if lines were cut at the edge, and a tab as one column.
      opts.views = vim.tbl_deep_extend("force", opts.views or {}, {
        mini = {
          size = { max_width = columns, max_height = rows },
          win_options = { wrap = true },
          buf_options = { tabstop = 1 },
        },
      })
      local format, view = require("noice.text.format"), require("noice.view.nui")
      local align, show = format._align, view.show
      format._align = function(message, width, how)
        return align(message, how == "message-right" and math.min(width, columns, vim.o.columns) or width, how)
      end
      -- The popup is at the bottom right, but at the top when it would cover the line you type or the documentation of K.
      local popup, docs
      local function window(of)
        local win = of and of._nui and of._nui.winid
        return win and vim.api.nvim_win_is_valid(win) and win
      end
      local function place()
        local win, doc = window(popup), window(docs)
        if win then
          local layout, height = popup:get_layout(), math.min(vim.api.nvim_win_text_height(win, {}).all, rows)
          local top = vim.o.lines - 1 - height
          local used = vim.api.nvim_get_mode().mode:find("^[iR]") and vim.fn.screenrow() or 0
          if doc then
            used = math.max(used, vim.fn.win_screenpos(doc)[1] + vim.api.nvim_win_get_height(doc))
          end
          layout.size.height, layout.position.row = height, used > top and 1 or top
          popup._nui:update_layout(layout)
        end
      end
      local place_soon = vim.schedule_wrap(function()
        pcall(place)
      end)
      view.show = function(self)
        show(self)
        if self._opts.backend == "mini" then
          popup = self
          place()
        elseif self._opts.view == "hover" then
          docs = self
          place_soon()
        end
      end
      vim.api.nvim_create_autocmd({ "InsertEnter", "CursorMovedI", "VimResized" }, {
        group = vim.api.nvim_create_augroup("place_messages", { clear = true }),
        callback = place_soon,
      })
    end,
  },
}
