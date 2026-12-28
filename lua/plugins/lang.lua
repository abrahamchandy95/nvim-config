-- JSON files whose programs allow comments and a comma at the end of a list, which jq calls errors. Without any they
-- are plain JSON, which it checks and formats.
local function json(_, buf)
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  local rest = text:gsub("\\.", ""):gsub('"[^"\n]*"', "") -- a string can have a // too
  return (not rest:find("%S") or rest:find("/[/*]") or rest:find(",%s*[%]}]")) and "jsonc" or "json"
end
vim.filetype.add({
  filename = { [".devcontainer.json"] = json },
  pattern = {
    [".*/%.vscode/.*%.json"] = json,
    [".*/%.devcontainer/.*%.json"] = json,
    [".*/%.zed/.*%.json"] = json,
    [".*/%.config/zed/.*%.json"] = json,
  },
})

return {
  -- LazyVim starts every language server that Mason has installed: name the unwanted ones here
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      -- python: basedpyright is the only language server (the extra also enables ruff)
      for _, server in ipairs({ "ruff", "pylsp" }) do
        opts.servers[server] = opts.servers[server] or {}
        opts.servers[server].enabled = false
      end
      -- its own default reports every value without a type; the settings of a project replace these
      opts.servers.basedpyright = vim.tbl_deep_extend("force", opts.servers.basedpyright or {}, {
        settings = {
          basedpyright = {
            analysis = {
              typeCheckingMode = "standard",
              diagnosticSeverityOverrides = {
                reportUnusedImport = "warning",
                reportUnusedVariable = "warning",
              },
            },
          },
        },
      })
      -- markdown is on Tailwind's list of file types, so its server started for every README
      vim.lsp.config("tailwindcss", {
        filetypes = vim.tbl_filter(function(ft)
          return ft ~= "markdown"
        end, vim.lsp.config.tailwindcss.filetypes or {}),
      })
      -- LazyVim gives the folds of a server to the window you are in when it starts. With `nvim -O a.py b.lua` that can
      -- show the other file, which could not be folded then.
      opts.folds = { enabled = false }
      Snacks.util.lsp.on({ method = "textDocument/foldingRange" }, function(buf)
        if vim.api.nvim_get_current_buf() == buf and LazyVim.set_default("foldmethod", "expr") then
          LazyVim.set_default("foldexpr", "v:lua.vim.lsp.foldexpr()")
        end
      end)
    end,
  },

  -- python: <leader>cf formats with the ruff or black that the project has in its own environment
  {
    "stevearc/conform.nvim",
    opts = function(_, opts)
      local find = require("conform.util").find_executable
      opts.formatters_by_ft.python = { "ruff_format", "black", stop_after_first = true }
      opts.formatters.ruff_format = {
        command = find({ ".venv/bin/ruff" }, "ruff"),
        -- not the ruff of this computer in place of the project's own black
        condition = function(_, ctx)
          local venv = vim.fs.find(".venv", { path = ctx.dirname, upward = true })[1]
          return not venv or vim.fn.executable(venv .. "/bin/black") == 0 or vim.fn.executable(venv .. "/bin/ruff") == 1
        end,
      }
      opts.formatters.black = { command = find({ ".venv/bin/black" }, "black") }
    end,
  },

  -- json: jq is there anyway; it shows where a file is broken, and <leader>cf formats with it
  { "stevearc/conform.nvim", opts = { formatters_by_ft = { json = { "jq" } } } },
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = { json = { "jq" } },
      linters = {
        -- "empty" prints nothing: nobody reads the output here, so jq waited forever at the end of a long file
        jq = {
          args = { "empty" },
          -- column 0: jq has read the end of the line before. nvim-lint's own parser is one line too high for the rest
          parser = function(output)
            local message, line, col = output:match("(parse error: .+) at line (%d+), column (%d+)")
            line = message and (col == "0" and line - 2 or line - 1)
            return message and { { lnum = line, col = math.max(col - 1, 0), message = message, source = "jq" } } or {}
          end,
        },
      },
    },
  },

  -- shell: bugs, not style (most of its other findings want quotes around a variable)
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = { sh = { "shellcheck" }, bash = { "shellcheck" } },
      linters = {
        -- "-" is the text in the editor; nvim-lint would let it read the file, which can be older. Without the name of
        -- the file it asks for a shebang (SC2148) in .bashrc, PKGBUILD and *.bash too
        shellcheck = { args = { "--format", "json1", "--severity", "warning", "--exclude", "SC2148", "-" } },
      },
    },
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      -- the extras for C++ and Rust both name codelldb: on a new computer Mason stopped with an error at the second one
      opts.ensure_installed = LazyVim.dedup(vim.list_extend(opts.ensure_installed, { "shellcheck" }))
    end,
  },

  -- debugger: Python uses the debugpy that is already on $PATH, not another copy from Mason
  {
    "jay-babu/mason-nvim-dap.nvim",
    opts = { automatic_installation = { exclude = { "python" } } },
  },

  -- tests: <leader>tt opens the floating terminal (lua/plugins/terminal.lua), so running the tests
  -- of a file moves to <leader>tf
  {
    "nvim-neotest/neotest",
    keys = {
      -- LazyVim names this group with an empty mapping. In some sessions Neovim takes that for the whole command when
      -- the keys come fast: <leader>tt opens nothing, and the r of <leader>tr replaces a letter. ui.lua has the name.
      { "<leader>t", false },
      { "<leader>tt", false },
      {
        "<leader>tf",
        function()
          require("neotest").run.run(vim.fn.expand("%"))
        end,
        desc = "Run File (Neotest)",
      },
    },
    opts = function(_, opts)
      -- <leader>td on a failing Python test stops at the failed assert. With the new debugging interface of Python 3.12
      -- it stopped in a file of neotest-python instead, which calls the debugger in an outdated way.
      opts.adapters["neotest-python"].dap = { env = { PYDEVD_USE_SYS_MONITORING = "0" } }

      local open, keep = vim.tbl_get(opts, "quickfix", "open"), vim.o.splitkeep
      if open then
        -- The list of failures takes the lower part of the window. 'splitkeep' holds the text still then, which moved
        -- the cursor out of the test, and the next <leader>tr ran another one.
        opts.quickfix.open = function()
          if not require("trouble").is_open("quickfix") then
            vim.o.splitkeep = "cursor"
            vim.api.nvim_create_autocmd("WinResized", {
              once = true,
              callback = function()
                vim.o.splitkeep = keep
              end,
            })
          end
          open()
        end
      end
    end,
  },
}
