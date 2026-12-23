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
      -- draws the tables, see there; on an older Neovim the plugin does, without wrapping them
      local tables = vim.fn.has("nvim-0.13") == 1 and require("config.md_tables")
      return vim.tbl_deep_extend("force", opts, {
        debounce = 0, -- or the last update of a scroll gets lost, and a table stays raw
        pipe_table = tables and { enabled = false } or { wrap = false },
        custom_handlers = tables and {
          markdown = { extends = true, parse = tables.parse },
          markdown_inline = { parse = tables.parse_inline },
        } or {},
        on = tables and { render = tables.on_render, clear = tables.on_clear } or {},
        heading = {
          -- a bar at the left edge, as wide as the hashes it replaces so the title stays in place
          icons = function(ctx)
            return "▍" .. (" "):rep(ctx.level)
          end,
        },
        checkbox = { enabled = true, unchecked = { icon = "󰄱 " }, checked = { icon = "󰱒 " } },
        code = { left_pad = 1, right_pad = 2 },
        -- code in hover popups sits on the popup's own background
        overrides = {
          buftype = { nofile = { code = { disable_background = true, highlight_border = false, left_pad = 0 } } },
        },
      })
    end,
  },
  -- Pictures inside a document, drawn by kitty. Only PNG files on this Mac: other formats would need
  -- ImageMagick, and opening a README should not contact other servers.
  {
    "folke/snacks.nvim",
    opts = {
      image = {
        enabled = true,
        formats = { "png" },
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
