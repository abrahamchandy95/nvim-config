-- GSQL (TigerGraph): file type, tree-sitter highlighting and the gsql-lsp
-- language server, from the local checkout of gsql-lsp.
--
-- * The plugin directory is `editors/neovim` of the repository. It carries the
--   file type detection, the highlight/indent/fold queries and the LSP config.
-- * The tree-sitter parser is compiled from `tree-sitter-gsql/src/parser.c` into
--   `editors/neovim/parser/gsql.so` the first time Neovim starts (and again when
--   the grammar changes). It needs a C compiler (`cc`).
-- * The language server is the `gsql-lsp` binary, found on $PATH
--   (installed with `cargo install --path crates/gsql-lsp --root ~/.local`).
return {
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
    opts = {
      servers = {
        gsql_lsp = {
          cmd = { "gsql-lsp" },
          filetypes = { "gsql" },
          root_markers = {
            { ".gsqlroot" },
            { ".git" },
            { "README.md", "README" },
          },
          settings = {
            gsql = { semanticTokens = { lexical = true } },
          },
        },
      },
    },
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
