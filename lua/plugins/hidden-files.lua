-- The file tree hides dotfiles until you press H (Shift-H) in it. The pickers show them.
-- Gitignored files (build dirs, node_modules, ...) stay out of the way in both; H shows
-- those in the tree too.

-- What netrw does at the start ended the folding of every long file named on the command line.
vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("no_netrw_at_start", { clear = true }),
  pattern = "LazyDone",
  once = true,
  callback = function()
    pcall(vim.api.nvim_clear_autocmds, { group = "FileExplorer", event = "VimEnter" })
  end,
})

return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    optional = true, -- :LazyExtras can turn it off
    event = "VeryLazy",
    opts = function(_, opts)
      -- From here on `:e src` opens the tree too, instead of the two ways that Neovim has to show a
      -- folder: netrw, and a list that also makes it the working directory.
      for _, group in ipairs({ "FileExplorer", "nvim.dir" }) do
        pcall(vim.api.nvim_clear_autocmds, { group = group })
      end

      -- Neo-tree has its own box to ask for a name, which left an empty `[No Name]` file
      -- in the tabs after adding a file with `a`. Use the one of the rest of the editor.
      opts.use_popups_for_input = false

      opts.filesystem = opts.filesystem or {}
      opts.filesystem.filtered_items = vim.tbl_deep_extend("force", opts.filesystem.filtered_items or {}, {
        visible = false, -- still dim/hide anything below that is filtered
        hide_dotfiles = true,
        hide_gitignored = true,
        never_show = { ".DS_Store" }, -- the Finder leaves one in every folder
      })

      -- Do not open a bogus file (e.g. `target_hidden_message`) when pressing
      -- <CR> or `l` on the `(N hidden items)` informational line in Neo-tree.
      opts.filesystem.commands = opts.filesystem.commands or {}
      opts.filesystem.commands.open = function(state)
        local node = state.tree and state.tree:get_node()
        if node and node.type == "message" then
          return
        end
        require("neo-tree.sources.filesystem.commands").open(state)
      end

      -- When Neovim is launched with a directory (e.g. `nvim .`, `nvim docs`),
      -- Neo-tree hijacks the directory buffer and creates a listed `[No Name]`
      -- buffer in the editor pane. Replace that auto-created placeholder with
      -- the dashboard (`buflisted = false`, `bufhidden = "wipe"`) so no
      -- unrequested `[No Name]` file is created or left behind in the bufferline.
      local ok, netrw = pcall(require, "neo-tree.setup.netrw")
      if ok and not netrw._wrapped_no_unnamed then
        netrw._wrapped_no_unnamed = true
        local orig_hijack = netrw.hijack
        netrw.hijack = function()
          if vim.fn.expand("<stack>"):find("netrw#") then
            vim.bo.buflisted = false
            return false -- :Texplore opens a tab page on the working directory, and in it its own list of the folder
          end
          local dir_buf = vim.api.nvim_get_current_buf()
          local alt_buf = vim.fn.bufnr("#")
          local dir_win = vim.api.nvim_get_current_win()
          local hijacked = orig_hijack()
          if hijacked and (alt_buf < 1 or alt_buf == dir_buf) then
            vim.w[dir_win].neotree_hijacked_empty = true
          end
          return hijacked
        end
      end

      opts.event_handlers = opts.event_handlers or {}
      table.insert(opts.event_handlers, {
        event = "neo_tree_window_after_open",
        handler = function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.w[win].neotree_hijacked_empty then
              vim.w[win].neotree_hijacked_empty = nil
              local buf = vim.api.nvim_win_get_buf(win)
              if vim.api.nvim_buf_get_name(buf) == "" and not vim.bo[buf].modified then
                local cur_win = vim.api.nvim_get_current_win()
                Snacks.dashboard.open({ buf = buf, win = win })
                if vim.api.nvim_win_is_valid(cur_win) then
                  vim.api.nvim_set_current_win(cur_win)
                end
              end
            end
          end
        end,
      })

      -- The popups that are left (/ filters, ? helps) do the same as long as no file is open.
      table.insert(opts.event_handlers, {
        event = "neo_tree_popup_buffer_leave",
        handler = vim.schedule_wrap(function()
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            local bo = vim.bo[buf]
            local empty = vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, 2, false), { "" }) and not bo.modified
            local unnamed = bo.buflisted and bo.buftype == "" and vim.api.nvim_buf_get_name(buf) == ""
            if empty and unnamed and #vim.fn.win_findbuf(buf) == 0 then
              vim.api.nvim_buf_delete(buf, {})
            end
          end
        end),
      })

      return opts
    end,
  },

  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          files = { hidden = true, exclude = { ".DS_Store" } },
          grep = { hidden = true, exclude = { ".DS_Store" } },
          explorer = { hidden = true, exclude = { ".DS_Store" } },
        },
      },
    },
  },
}
