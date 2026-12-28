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

-- a name for the status line or the tabs: Neovim would run a "%{...}" in it, and a lone % can empty the whole line
local function plain(name)
  return (name:gsub("%%", "%%%%"))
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
  -- Omarchy's palettes have no orange and use yellow twice, so numbers looked like types: mix one from yellow and red
  {
    "omacom/aether.nvim",
    name = "aether",
    optional = true,
    opts = function(_, opts)
      local c = opts.colors
      if c and c.red and c.orange == c.yellow then
        local contrast = require("config.contrast")
        local yellow, red = tonumber(c.yellow:sub(2), 16), tonumber(c.red:sub(2), 16)
        c.orange = ("#%06x"):format(contrast.blend(yellow, red, 0.35))
      end
    end,
  },
  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        separator_style = "slant", -- the one style with a shape at both ends; the shapes are set below
        indicator = { style = "none" },
        tab_size = 0,
        offsets = { { filetype = "neo-tree" }, { filetype = "snacks_layout_box" } },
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
      -- Pills on the editor's background, like kitty's tabs: a dark tint of the accent for the active file, with its name
      -- in the accent, and for one that is open in another window. A problem colors its count but not the file name.
      highlights = function(defaults)
        local C, contrast = require("config.palette")(), require("config.contrast")
        local function on(color, pill)
          return ("#%06x"):format(contrast.lift(tonumber(color:sub(2), 16), tonumber(pill:sub(2), 16)))
        end
        local hl = vim.deepcopy(defaults.highlights)
        local states = {
          [""] = { pill = C.surface, name = C.muted },
          _visible = { pill = C.row, name = C.text },
          _selected = { pill = C.row, name = C.label(C.accent).fg },
        }
        for name, spec in pairs(hl) do
          local pill = (states[name:match("_visible$") or name:match("_selected$") or ""]).pill
          spec.bg, spec.italic, spec.sp = pill, false, nil
          if name:find("separator") then
            spec.fg, spec.bg = pill, "NONE"
          elseif (spec.fg or ""):find("^#") then -- the folder of two files with the same name, a changed file, ...
            spec.fg = on(spec.fg, pill)
          end
        end
        for state, look in pairs(states) do
          hl[state == "" and "background" or "buffer" .. state].fg = look.name
          for name, color in pairs({ error = C.red, warning = C.yellow, info = C.blue, hint = C.cyan }) do
            hl[name .. state].fg, hl[name .. "_diagnostic" .. state].fg = look.name, on(color, look.pill)
          end
        end
        for _, name in ipairs({ "fill", "offset_separator", "trunc_marker" }) do
          hl[name] = { bg = "NONE", fg = C.muted }
        end
        return hl
      end,
    },
    config = function(_, opts)
      require("bufferline.constants").sep_chars.slant = { " ", "" }
      -- the first cell has no color of its own, because in that style it belongs to the slant: here it is part of the pill
      local ui = require("bufferline.ui")
      local element = ui.element
      ui.element = function(state, tab)
        tab = element(state, tab)
        local render, inside = tab.component, require("bufferline.highlights").for_element(tab).buffer
        tab.component = function(next_tab)
          local parts = render(next_tab)
          for _, part in ipairs(parts) do
            if part.text == " " then
              part.highlight = part.highlight or inside
              break
            end
          end
          return parts
        end
        return tab
      end
      -- the folder in front of two files with the same name
      local duplicates = require("bufferline.duplicates")
      local folder = duplicates.component
      duplicates.component = function(context)
        local part = folder(context)
        if part then
          part.text = plain(part.text)
        end
        return part
      end
      -- One redraw for all errors that arrive together. After a rename in 100 open files there were so many, each of
      -- all tabs, that nothing else got its turn.
      local waiting = false
      ui.refresh = function()
        if not waiting then
          waiting = true
          vim.defer_fn(function()
            waiting = false
            vim.cmd.redrawtabline()
          end, 50)
        end
      end
      require("bufferline").setup(opts)
    end,
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options.globalstatus = true
      opts.options.component_separators = ""
      opts.options.section_separators = { left = "", right = "" }
      opts.extensions = {}

      -- Built again on every change of the colorscheme. The line shows the terminal's background, only the two pills
      -- have their own: the mode and the position in the color of the mode, the branch and the progress a quiet one.
      opts.options.theme = function()
        local C, contrast = require("config.palette")(), require("config.contrast")
        local theme, modes =
          {}, {
            normal = C.accent,
            insert = C.green,
            visual = C.magenta,
            replace = C.red,
            command = C.yellow,
            terminal = C.cyan,
            inactive = C.muted,
          }
        for mode, color in pairs(modes) do
          local lifted = contrast.lift(tonumber(color:sub(2), 16), tonumber(C.surface:sub(2), 16))
          local pill, plain = { fg = C.on(color), bg = color, gui = "bold" }, { fg = C.text, bg = "None" }
          local quiet = { fg = ("#%06x"):format(lifted), bg = C.surface }
          theme[mode] = { a = pill, b = quiet, c = plain, x = plain, y = quiet, z = pill }
        end
        return theme
      end

      local function dim()
        return { fg = require("config.palette")().muted }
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
            local text = status() and status().has() and status().get()
            -- the last keys stay until the next command: hide <20>, the space of a leader key, and ^[, Escape
            return text and text ~= "^[" and not vim.startswith(text, "<20>")
          end,
          color = color,
        }
      end
      -- what a language server is working on, by the titles that Neovim keeps
      local function busy()
        for _, client in ipairs(vim.lsp.get_clients()) do
          local _, title = next(client.progress.pending)
          if title then
            return title
          end
        end
        return ""
      end
      vim.api.nvim_create_autocmd("LspProgress", {
        group = vim.api.nvim_create_augroup("statusline_progress", {}),
        pattern = { "begin", "end" },
        callback = function()
          require("lualine").refresh({ place = { "statusline" } })
        end,
      })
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
          icon = "",
          padding = { left = 2, right = 1 },
          fmt = function(name)
            name = name:gsub("%%%%", "%%") -- lualine has doubled every %, and the cut could leave half of a pair
            local room = math.floor(vim.o.columns / 7)
            if vim.fn.strchars(name) > room then
              name = vim.fn.strcharpart(name, 0, room - 1) .. "…"
            end
            return plain(name)
          end,
        }),
      }
      s.lualine_c = {
        from(100, vim.tbl_extend("error", LazyVim.lualine.root_dir(), { fmt = plain })),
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
        from(75, { busy, fmt = plain, color = dim }),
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

      -- With several windows each one has the name of its file at the top, the active one in color: the status line only
      -- tells the name of the active one.
      local function files()
        return vim.tbl_filter(function(win)
          return vim.api.nvim_win_get_config(win).relative == "" and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
        end, vim.api.nvim_tabpage_list_wins(0))
      end
      -- mod.rs and mod.rs next to each other, or both sides of a diff: with the folder
      local function with_folder(name)
        local file = vim.api.nvim_buf_get_name(0)
        for _, win in ipairs(files()) do
          local other = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
          if file ~= "" and other ~= file and vim.fs.basename(other) == vim.fs.basename(file) then
            return plain(vim.fs.basename(vim.fs.dirname(file))) .. "/" .. name
          end
        end
        return name
      end
      local function label(color)
        local parts = {
          { "filetype", icon_only = true, colored = false, separator = { left = "" }, padding = 1 },
          {
            "filename",
            fmt = with_folder,
            symbols = { modified = "●", readonly = "󰌾" },
            separator = { right = "" },
            padding = { left = 0, right = 1 },
          },
        }
        for _, part in ipairs(parts) do
          part.color = color
          part.cond = function()
            return vim.bo.buftype == "" and #files() > 1
          end
        end
        return { lualine_x = parts }
      end
      opts.winbar = label(function()
        local C = require("config.palette")()
        return vim.tbl_extend("error", C.label(C.accent), { gui = "bold" })
      end)
      opts.inactive_winbar = label(function()
        local C = require("config.palette")()
        return { fg = C.muted, bg = C.surface }
      end)
    end,
  },
  -- The name of the function in the status line comes from trouble.nvim, which goes through the whole line again for
  -- each name in it, and keeps the rest of the line with it. A minified file has 60,000 names in one line of 700 KB:
  -- that took minutes and 20 GB. Of a long line only the first 20 names.
  {
    "folke/trouble.nvim",
    opts = function()
      local lsp = require("trouble.sources.lsp")
      local to_items = lsp.results_to_items
      lsp.results_to_items = function(client, names, uri)
        local buf, offset = uri and vim.uri_to_bufnr(uri), vim.api.nvim_buf_get_offset
        local count = {} ---@type table<integer, integer> by line
        local function keep(name)
          local row = (name.selectionRange or name.range or name.location.range).start.line
          count[row] = (count[row] or 0) + 1
          local few = count[row] <= 20 or row >= vim.api.nvim_buf_line_count(buf)
          name.children = name.children and vim.tbl_filter(keep, name.children)
          return few or offset(buf, row + 1) - offset(buf, row) <= 1000
        end
        return to_items(client, buf and vim.tbl_filter(keep, names) or names, uri)
      end
    end,
  },
  {
    "folke/noice.nvim",
    keys = { { "<leader>sn", false } }, -- an empty mapping, see <leader>t in lang.lua
    opts = {
      presets = { lsp_doc_border = true },
      -- the status line has it, see above, instead of a stack of bars over the code after every save
      lsp = { progress = { enabled = false } },
      views = {
        cmdline_popup = { size = { min_width = 50 }, border = { style = "rounded", padding = { 0, 1 } } },
      },
    },
  },
  {
    "nvim-neo-tree/neo-tree.nvim",
    optional = true,
    opts = function(_, opts)
      opts.popup_border_style = "" -- as every other popup: what 'winborder' says
      -- the icons are wider than their cell and would touch the names: a second space, as in the pickers and the tabs
      local provider = require("neo-tree.defaults").default_component_configs.icon.provider
      opts.default_component_configs.icon = {
        provider = function(icon, node, state)
          provider(icon, node, state)
          icon.text = icon.text .. " "
        end,
      }
      -- one mark for each changed file, and only the name of the folder at the top
      opts.default_component_configs.git_status = { symbols = { unstaged = "", staged = "" } }
      opts.filesystem.components = {
        name = function(config, node, state)
          local name = require("neo-tree.sources.common.components").name(config, node, state)
          if node:get_depth() == 1 then
            name.text = vim.fs.basename(node.path)
          end
          return name
        end,
      }
    end,
  },
  -- one line per enclosing block, not the first three lines of a long signature
  { "nvim-treesitter/nvim-treesitter-context", opts = { multiline_threshold = 1 } },
  { "mason-org/mason.nvim", opts = { ui = { backdrop = 100 } } },
  -- the menu brings a square border and a title without room around it
  {
    "ThePrimeagen/harpoon",
    optional = true,
    keys = {
      {
        "<leader>h",
        function()
          local harpoon = require("harpoon")
          local look = { border = "rounded", title = " Harpoon ", title_pos = "center", ui_max_width = 80 }
          harpoon.ui:toggle_quick_menu(harpoon:list(), look)
        end,
        desc = "Harpoon Quick Menu",
      },
    },
  },
  -- nine rows of "Harpoon to File N" would push the groups off the list: the first stands for all
  {
    "folke/which-key.nvim",
    opts = function(_, opts)
      local digits = { { "<leader>1", desc = "Harpoon to File 1 to 9" } }
      for i = 2, 9 do
        digits[i] = { "<leader>" .. i, hidden = true }
      end
      vim.list_extend(opts.spec, {
        digits,
        { "<leader>q", group = "quit" }, -- there are no sessions here
        { "<leader>sn", group = "noice" },
        { "<leader>t", group = "test/terminal" },
        { "ga", group = "calls" },
      })
    end,
  },
  {
    "folke/snacks.nvim",
    opts = {
      indent = {
        -- to find the current scope, every key had all embedded languages of the file parsed again
        -- (in Rust each macro and doc comment is one): 30 ms per key at 6600 lines
        scope = { treesitter = { injections = false } },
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
          draw = {
            -- the kind of each entry as a block in its color
            padding = { 0, 1 },
            components = {
              kind_icon = {
                text = function(ctx)
                  return " " .. ctx.kind_icon .. ctx.icon_gap
                end,
                highlight = function(ctx)
                  local block = ctx.kind_hl .. "Block" -- the colors of tailwind have groups without one
                  local group = next(vim.api.nvim_get_hl(0, { name = block })) and block or ctx.kind_hl
                  return { { group = group, priority = 20000 } }
                end,
              },
            },
          },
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
