return {
  -- diagnostics on the current line only, shown as virtual lines instead of end-of-line text
  {
    "neovim/nvim-lspconfig",
    opts = {
      diagnostics = {
        virtual_text = false,
        virtual_lines = {
          current_line = true,
          -- clippy ends each message with a link and the name of its rule: two more lines that push the code
          -- down. <leader>cd still shows them.
          format = function(diagnostic)
            local code = diagnostic.code and diagnostic.code .. ": " or ""
            return code .. diagnostic.message:gsub("\nfor further information visit.*", "")
          end,
        },
      },
    },
  },

  -- no session restore
  { "folke/persistence.nvim", enabled = false },
}
