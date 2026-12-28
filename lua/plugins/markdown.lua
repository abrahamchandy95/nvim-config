-- markdownlint-cli2 needs Node 22 or newer and crashes silently on an older one, such as the
-- default of nvm here. Homebrew's Node is current, so look there first.
local function path()
  return "/opt/homebrew/bin:" .. vim.env.PATH
end
local rules = { "--config", vim.fn.stdpath("config") .. "/.markdownlint.yaml" }

return {
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = function(_, opts)
      -- draws tables and formulas instead of the plugin, see there and lua/config/md_math.lua
      local tables = require("config.md_tables")
      return vim.tbl_deep_extend("force", opts, {
        debounce = 0, -- or the last update of a scroll gets lost, and a table stays raw
        pipe_table = { enabled = false },
        custom_handlers = {
          markdown = { extends = true, parse = tables.parse },
          markdown_inline = { parse = tables.parse_inline },
        },
        on = { render = tables.on_render, clear = tables.on_clear },
        heading = {
          -- a bar at the left edge, as wide as the hashes it replaces so the title stays in place
          icons = function(ctx)
            return "▍" .. (" "):rep(ctx.level)
          end,
        },
        checkbox = { enabled = true, unchecked = { icon = "󰄱 " }, checked = { icon = "󰱒 " } },
        code = { left_pad = 1, right_pad = 2 },
        -- documentation in popups: code on the popup's own background and without a row for its language,
        -- and no spell checking of text that somebody else wrote
        overrides = {
          buftype = {
            nofile = {
              code = { disable_background = true, highlight_border = false, left_pad = 0, language = false },
              win_options = { spell = { default = false, rendered = false } },
            },
          },
        },
      })
    end,
  },
  -- Pictures, drawn by kitty: a picture file opens as a picture. Inside a document only local PNG
  -- files are shown: other formats have to be converted first, and opening a README should not
  -- contact other servers.
  {
    "folke/snacks.nvim",
    opts = {
      image = {
        enabled = true,
        formats = { "png", "jpg", "jpeg", "webp", "gif", "bmp" },
        resolve = function(_, src)
          if src:find("^%w+://") or not src:lower():find("%.png$") then
            return "/no picture" -- a file that does not exist is skipped without a message
          end
        end,
        doc = { max_width = 80, max_height = 20 },
        math = { enabled = false },
      },
    },
  },
  -- Marksman calls a link ambiguous when several files of the project have the same title, even if the link
  -- names the file. That made thousands of false warnings in a big project, and showing them kept Neovim
  -- busy for over a minute. Links that lead nowhere are still reported.
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        marksman = {
          handlers = {
            ["textDocument/publishDiagnostics"] = function(err, result, ctx)
              if result then
                result.diagnostics = vim.tbl_filter(function(d)
                  return not d.message:find("^Ambiguous link")
                end, result.diagnostics)
              end
              vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
            end,
          },
        },
      },
    },
  },
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters = {
        ["markdownlint-cli2"] = {
          cmd = "env",
          args = {
            function()
              return "PATH=" .. path()
            end,
            "markdownlint-cli2",
            rules[1],
            rules[2],
            "-",
          },
        },
      },
    },
  },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters = {
        ["markdownlint-cli2"] = {
          prepend_args = rules,
          env = function()
            return { PATH = path() }
          end,
        },
      },
    },
  },
}
