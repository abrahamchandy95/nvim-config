-- `vim.g.autoformat = false` in options.lua turns format-on-save off globally.
-- Opt individual languages back in here.
local format_on_save = { "c", "cpp", "objc", "objcpp", "cuda", "rust", "go", "gomod", "lua" }

return {
  {
    "LazyVim/LazyVim",
    init = function()
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("autoformat_langs", { clear = true }),
        pattern = format_on_save,
        callback = function(ev)
          vim.b[ev.buf].autoformat = true
        end,
      })
    end,
  },

  -- Lua in a project without a style of its own: the one of after/ftplugin/lua.lua.
  {
    "stevearc/conform.nvim",
    opts = {
      formatters = {
        stylua = {
          prepend_args = function(_, ctx)
            local style = vim.fs.find({ "stylua.toml", ".stylua.toml" }, { path = ctx.dirname, upward = true })[1]
            local project = vim.b[ctx.buf].editorconfig or {} -- many of them say nothing about the indent
            if style or project.indent_style or project.indent_size then
              return {}
            end
            local args = { "--indent-type", "Spaces", "--indent-width", "2" }
            return project.max_line_length and args or vim.list_extend(args, { "--column-width", "78" })
          end,
        },
      },
    },
  },
}
