-- Rust and C/C++ programs are debugged with codelldb, the test at the cursor with <leader>td.
return {
  -- A panic, an abort or a failed assert stops the program deep in a library. Go to the line of our
  -- own code that led there instead: nvim-dap shows the first frame that has a source.
  {
    "mfussenegger/nvim-dap",
    opts = function()
      local on, crashed, skipped = require("dap").listeners, false, {}
      on.before.event_stopped["own_code_first"] = function(_, event)
        crashed = event.reason == "exception"
      end
      on.before.stackTrace["own_code_first"] = function(session, _, response)
        local frames = response and response.stackFrames or {}
        if not crashed and not (frames[1] and frames[1].name:find("rust_panic", 1, true)) then
          return
        end
        local project = (session.config.cwd or vim.fn.getcwd()) .. "/"
        for i, frame in ipairs(frames) do
          if vim.startswith(vim.tbl_get(frame, "source", "path") or "", project) then
            for n = 1, i - 1 do
              skipped[n], frames[n].source = frames[n].source, nil
            end
            return
          end
        end
      end
      on.after.stackTrace["own_code_first"] = function(_, _, response)
        for n, source in pairs(skipped) do
          response.stackFrames[n].source = source
        end
        skipped = {}
      end

      -- The terminal of the program starts half as high as the screen and then shrinks to its window, which stayed
      -- scrolled past the end and looked empty. With the cursor on the last line it follows the output. A Python
      -- program has its terminal before the window opens, so go there then too.
      vim.api.nvim_create_autocmd({ "TermOpen", "BufWinEnter" }, {
        group = vim.api.nvim_create_augroup("dap_console_follows", { clear = true }),
        callback = function(args)
          if vim.bo[args.buf].filetype == "dapui_console" then
            vim.cmd("normal! G")
          end
        end,
      })
    end,
  },
}
