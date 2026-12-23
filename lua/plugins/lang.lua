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
      -- markdown is on Tailwind's list of file types, so its server started for every README
      vim.lsp.config("tailwindcss", {
        filetypes = vim.tbl_filter(function(ft)
          return ft ~= "markdown"
        end, vim.lsp.config.tailwindcss.filetypes or {}),
      })
    end,
  },

  -- debugger: Python uses the debugpy that is already on $PATH, not another copy from Mason
  {
    "jay-babu/mason-nvim-dap.nvim",
    opts = { automatic_installation = { exclude = { "python" } } },
  },

  -- tests: <leader>tt opens the floating terminal (plugin/floterminal.lua), so running the tests
  -- of a file moves to <leader>tf
  {
    "nvim-neotest/neotest",
    keys = {
      { "<leader>tt", false },
      {
        "<leader>tf",
        function()
          require("neotest").run.run(vim.fn.expand("%"))
        end,
        desc = "Run File (Neotest)",
      },
    },
  },

  -- c/c++: clangd finds build/compile_commands.json on its own, no copy to the root needed.
  -- Use a project's .clang-format when present, otherwise fall back to Google style.
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        c = { "clang-format" },
        cpp = { "clang-format" },
      },
      formatters = {
        ["clang-format"] = {
          prepend_args = { "--style=file", "--fallback-style=Google" },
        },
      },
    },
  },
  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "clang-format" } },
  },
}
