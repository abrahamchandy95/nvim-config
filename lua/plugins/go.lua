-- Go tooling.
-- gopls, goimports/gofumpt and golangci-lint come from
-- `lazyvim.plugins.extras.lang.go`, imported below only when Go is installed: without it
-- Mason cannot build them and reports the failure at every start. `brew install go` turns
-- it on. Format-on-save opt-in lives in autoformat.lua.
--
-- That extra sets gopls `usePlaceholders = true`, so accepting a call such as
-- `fmt.Printf` inserts the signature as real text, `Printf(format string, a ...any)`,
-- with only the first parameter selected. Typing the arguments yourself replaces
-- that one placeholder and strands the rest -- `Printf("%d", n), a ...any)` --
-- and so does leaving insert mode early: LazyVim's <Esc> ends the snippet session
-- but keeps the text. With placeholders off, gopls inserts `Printf()` and leaves
-- the cursor between the parens. The parameter names are still on screen as
-- inlay hints (`parameterNames`, also set by the extra).
if vim.fn.executable("go") == 0 then
  return {}
end

return {
  { import = "lazyvim.plugins.extras.lang.go" },
  -- neotest-golang sets dap-go up again for each test it debugs, and each time that added its entries
  -- to the list of <leader>dc once more
  {
    "leoluz/nvim-dap-go",
    lazy = true, -- with the debugger, not at every start
    config = function(_, opts)
      local go, dap = require("dap-go"), require("dap")
      local setup = go.setup
      setup(opts)
      go.setup = function(...)
        local list = vim.list_slice(dap.configurations.go)
        setup(...)
        dap.configurations.go = list
      end
    end,
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        gopls = {
          settings = {
            gopls = {
              usePlaceholders = false,
            },
          },
        },
      },
    },
  },
  -- Lint with the system's golangci-lint, which is updated together with Go. Mason's copy falls
  -- behind, and then says "could not import fmt" at the first import of every file. A function, so
  -- that it is loaded with the first Go file: as a table it is loaded with the first file of any
  -- type, and loading it starts two programs, which takes 35 ms.
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters = {
        golangcilint = function()
          local linter = require("lint.linters.golangcilint")
          for _, cmd in ipairs({ "/opt/homebrew/bin/golangci-lint", "/usr/local/bin/golangci-lint" }) do
            if vim.fn.executable(cmd) == 1 then
              linter.cmd = cmd
              break
            end
          end
          return linter
        end,
      },
    },
  },
}
