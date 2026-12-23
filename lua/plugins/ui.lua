-- one set of outlined icons for signs, statusline, tabs, explorer and notifications
local icons = { Error = "󰅚 ", Warn = "󰀪 ", Hint = "󰌶 ", Info = "󰋽 " }

-- shows a part of the statusline only from this many columns on
local function from(columns, part)
  local cond = part.cond
  part.cond = function()
    return vim.o.columns >= columns and (not cond or cond())
  end
  return part
end

-- grep results without their indentation, which pushes the matched text out of a narrow list.
-- The list gets a copy: the preview still needs the real columns.
local function unindented(item, picker)
  local indent = #(item.line or ""):match("^%s*")
  if indent > 0 then
    local cols = vim.tbl_map(function(col)
      return math.max(col - indent, 0)
    end, item.positions or {})
    item = setmetatable({
      line = item.line:sub(indent + 1),
      positions = vim.tbl_filter(function(col)
        return col > 0
      end, cols),
    }, { __index = item })
  end
  return Snacks.picker.format.file(item, picker)
end

return {
  { "LazyVim/LazyVim", opts = { icons = { diagnostics = icons } } },
  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        separator_style = "thin",
        indicator = { style = "underline" },
        always_show_bufferline = false,
        show_buffer_close_icons = false,
        show_close_icon = false,
        left_trunc_marker = "",
        right_trunc_marker = "",
        get_element_icon = function(el)
          local icon, hl = require("mini.icons").get(el.directory and "directory" or "file", el.path)
          return (LazyVim.config.icons.ft[el.filetype] or icon) .. " ", hl
        end,
      },
      -- tabs sit on the editor's background, and a problem colors its count but not the file name
      highlights = function()
        local C = require("catppuccin.palettes").get_palette()
        local hl = require("catppuccin.special.bufferline").get_theme({ styles = { "bold" } })()
        hl.trunc_marker = { fg = C.overlay1 }
        for name, spec in pairs(hl) do
          spec.bg = C.base
          spec.fg = name:find("separator") and C.base or spec.fg
          spec.sp = name:find("_selected$") and C.lavender
        end
        hl.background.fg, hl.buffer_visible.fg = C.overlay1, C.overlay1
        for _, level in ipairs({ "error", "warning", "info", "hint" }) do
          hl[level].fg, hl[level .. "_visible"].fg, hl[level .. "_selected"].fg = C.overlay1, C.overlay1, C.text
        end
        return hl
      end,
    },
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options.globalstatus = true
      opts.options.component_separators = ""
      opts.options.section_separators = { left = "", right = "" }
      opts.extensions = {}

      local function dim()
        return { fg = Snacks.util.color("NonText") }
      end
      -- noice hides both the keys typed so far ("command") and the macro being recorded ("mode")
      local function noice(name, color)
        local function status()
          return package.loaded["noice"] and require("noice").api.status[name]
        end
        return {
          function()
            return (status().get():gsub("recording", "●"))
          end,
          cond = function()
            return status() and status().has()
          end,
          color = color,
        }
      end
      local pill = { left = "", right = "" }
      local path = LazyVim.lualine.pretty_path()
      local s = opts.sections
      -- LazyVim's name of the function around the cursor, only while the file name keeps its room
      local symbols = s.lualine_c[5]
      if symbols then
        symbols.fmt = function(text)
          return vim.api.nvim_eval_statusline(text, {}).width < vim.o.columns - 95 and text or ""
        end
      end

      s.lualine_a = { { "mode", separator = pill } }
      s.lualine_b = {
        from(75, {
          "branch",
          icon = " ",
          fmt = function(name)
            local room = math.floor(vim.o.columns / 7)
            return #name > room and name:sub(1, room - 1) .. "…" or name
          end,
        }),
      }
      s.lualine_c = {
        from(100, LazyVim.lualine.root_dir()),
        {
          "filetype",
          icon_only = true,
          padding = { left = 2, right = 0 },
          cond = function()
            return vim.bo.buftype == ""
          end,
        },
        {
          function(self)
            if vim.o.columns >= 100 and vim.bo.buftype == "" then
              return path(self)
            end
            local name = vim.fn.expand("%:t") .. (vim.bo.readonly and " 󰌾" or "")
            return LazyVim.lualine.format(self, name, vim.bo.modified and "MatchParen" or "Bold")
          end,
          padding = { left = 1, right = 0 },
        },
        {
          "diagnostics",
          symbols = { error = icons.Error, warn = icons.Warn, info = icons.Info, hint = icons.Hint },
          padding = { left = 2, right = 0 },
        },
        symbols,
      }
      s.lualine_x = {
        from(100, Snacks.profiler.status()),
        from(100, noice("command", dim)),
        noice("mode", function()
          return { fg = Snacks.util.color("Constant") }
        end),
        from(100, { require("lazy.status").updates, cond = require("lazy.status").has_updates, color = dim }),
        from(75, {
          "diff",
          source = function()
            local git = vim.b.gitsigns_status_dict
            return git and { added = git.added, modified = git.changed, removed = git.removed }
          end,
        }),
        from(100, { "datetime", style = "%H:%M", color = dim, padding = { left = 1, right = 2 } }),
      }
      s.lualine_y = { from(75, { "progress" }) }
      s.lualine_z = { { "location", separator = pill } }
    end,
  },
  {
    "folke/noice.nvim",
    opts = {
      presets = { lsp_doc_border = true },
      views = {
        cmdline_popup = { size = { min_width = 50 }, border = { style = "rounded", padding = { 0, 1 } } },
      },
    },
  },
  -- one line per enclosing block, not the first three lines of a long signature
  { "nvim-treesitter/nvim-treesitter-context", opts = { multiline_threshold = 1 } },
  { "mason-org/mason.nvim", opts = { ui = { backdrop = 100 } } },
  -- nine rows of "Harpoon to File N" would push the groups off the list: the first stands for all
  {
    "folke/which-key.nvim",
    opts = function(_, opts)
      local digits = { { "<leader>1", desc = "Harpoon to File 1 to 9" } }
      for i = 2, 9 do
        digits[i] = { "<leader>" .. i, hidden = true }
      end
      vim.list_extend(opts.spec, { digits, { "<leader>t", group = "test/terminal" } })
    end,
  },
  {
    "folke/snacks.nvim",
    opts = {
      indent = {
        chunk = { enabled = true, char = { corner_top = "╭", corner_bottom = "╰", arrow = "─" } },
        animate = {
          enabled = true,
          style = "out",
          duration = { step = 15, total = 300 },
        },
      },
      notifier = {
        style = "fancy",
        width = { min = 40, max = 50 },
        icons = { error = icons.Error, warn = icons.Warn, info = icons.Info },
      },
      styles = {
        -- dimming the editor behind a float would stop short of the painted frame
        float = { backdrop = false },
        zen = { backdrop = { transparent = false, blend = 99 } },
        notification = { wo = { wrap = true, winblend = 0 } },
      },
      picker = {
        icons = { tree = { last = "╰╴" }, diagnostics = icons },
        formatters = { file = { icon_width = 3, min_width = 24 } },
        layouts = {
          default = { layout = { backdrop = false } },
          vertical = { layout = { min_height = 0 } },
        },
        sources = {
          grep = { format = unindented },
          grep_word = { format = unindented },
          grep_buffers = { format = unindented },
        },
      },
    },
  },
  {
    "saghen/blink.cmp",
    opts = {
      keymap = { preset = "default" },
      completion = {
        menu = {
          border = "rounded",
          -- under the box of the command line instead of on its bottom border
          cmdline_position = function()
            local pos = vim.g.ui_cmdline_pos or { vim.o.lines, 0 }
            return { vim.fn.getcmdtype() == ":" and pos[1] or pos[1] - 1, pos[2] }
          end,
        },
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
          window = { border = "rounded", desired_min_width = 30, desired_min_height = 5 },
        },
      },
    },
  },
}
