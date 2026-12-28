-- GSQL (TigerGraph): file type, tree-sitter highlighting and the gsql-lsp
-- language server, from the project's own Neovim plugin.
--
-- * lazy.nvim installs the plugin from GitHub (abrahamchandy95/gsql-lsp). The
--   checkout in ~/Developer is not used.
-- * The plugin compiles the tree-sitter parser the first time Neovim starts
--   (and again when an update changes the grammar). It needs a C compiler (`cc`).
-- * The language server is the `gsql-lsp` binary, found on $PATH.
return {
  {
    "abrahamchandy95/gsql-lsp",
    lazy = false, -- file type detection has to run at startup
    opts = {
      lsp = {
        settings = {
          -- The server also colors keywords and literals, over those of tree-sitter.
          gsql = { semanticTokens = { lexical = true } },
        },
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    init = function()
      vim.filetype.add({ extension = { gsql = "gsql", gsq = "gsql" } })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "gsql",
        callback = function(ev)
          local bo = vim.bo[ev.buf]
          bo.commentstring = "// %s"
          bo.comments = "s1:/*,mb:*,ex:*/,://,:#"
          -- Typing past 'textwidth' breaks only a line that holds nothing but a
          -- comment, and the new line keeps its `//` or `#`; code is never broken.
          vim.opt_local.formatoptions:remove("t")
          vim.opt_local.formatoptions:append("cq")
          local editorconfig = vim.b[ev.buf].editorconfig or {}
          if
            editorconfig.indent_size == nil
            and editorconfig.indent_style == nil
          then
            bo.shiftwidth = 4
            bo.softtabstop = 4
            bo.expandtab = true
          end
          bo.autoindent = true
          bo.smartindent = true
        end,
      })
    end,
  },

  -- A tiger-ish icon for .gsql files in the file tree, buffer line, statusline
  -- and pickers. Nerd Fonts have no TigerGraph logo; this is the cat face from
  -- Material Design Icons in TigerGraph orange (MiniIconsOrange).
  {
    "nvim-mini/mini.icons",
    opts = {
      filetype = { gsql = { glyph = "󰄛", hl = "MiniIconsOrange" } },
      extension = {
        gsql = { glyph = "󰄛", hl = "MiniIconsOrange" },
        gsq = { glyph = "󰄛", hl = "MiniIconsOrange" },
      },
    },
  },
}
