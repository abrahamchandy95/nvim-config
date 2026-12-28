-- Rust tooling.
-- rust-analyzer (via rustaceanvim), crates.nvim and the rust treesitter parser
-- come from `lazyvim.plugins.extras.lang.rust` (enabled in lua/user/lazyvim.json);
-- format-on-save opt-in lives in autoformat.lua.
--
-- Formatting is done by rust-analyzer -> rustfmt, so it picks up the project's
-- rustfmt.toml and edition. No conform formatter is registered for rust on
-- purpose: conform falls back to the LSP.
--
-- `rust-analyzer` on PATH is rustup's proxy, which picks the toolchain per
-- directory: inside a project pinned by rust-toolchain.toml it runs that
-- toolchain's rust-analyzer. A toolchain installed with `profile = "minimal"`
-- has none, so the server exits at once ("Unknown binary 'rust-analyzer' in
-- official toolchain ...") and nothing in the editor says why. The extra only
-- checks that the proxy exists, so this runs the resolved binary once per
-- project and names the fix.

local ROOT_MARKERS = { "rust-toolchain.toml", "rust-toolchain", "Cargo.toml" }

local checked_roots = {}
local warned_toolchains = {}

-- Async and once per project root, so opening a Rust file never waits on it.
local function preflight(root)
  if checked_roots[root] or vim.fn.executable("rust-analyzer") == 0 then
    return
  end
  checked_roots[root] = true

  -- the proxy resolves the toolchain from its working directory
  vim.system({ "rust-analyzer", "--version" }, { cwd = root, text = true }, function(probe)
    if probe.code == 0 then
      return
    end
    -- only the missing-component case is ours; a missing proxy is reported by the extra
    local toolchain = (probe.stderr or ""):match("official toolchain '([^']+)'")
    if not toolchain or warned_toolchains[toolchain] then
      return
    end
    warned_toolchains[toolchain] = true
    vim.schedule(function()
      vim.notify(
        ("rust-analyzer is not installed for the toolchain this project pins (%s), so the LSP cannot start here.\n\n"):format(
          toolchain
        )
          .. ("Fix:\n  rustup component add rust-analyzer --toolchain %s\n\n"):format(toolchain)
          .. 'To fix it for every machine and for CI, add "rust-analyzer" to the components '
          .. "list in the project's rust-toolchain.toml.",
        vim.log.levels.WARN,
        { title = "rustaceanvim" }
      )
    end)
  end)
end

return {
  {
    "mrcjkb/rustaceanvim",
    init = function()
      -- To fill the list of <leader>dc, rustaceanvim ran `cargo test --no-run` for every test of
      -- every file you opened. <leader>dr and <leader>td build only what you pick. Set here because
      -- the extra replaces `opts.dap`.
      vim.g.rustaceanvim =
        vim.tbl_deep_extend("keep", vim.g.rustaceanvim or {}, { dap = { autoload_configurations = false } })

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("RustAnalyzerPreflight", { clear = true }),
        pattern = "rust",
        callback = function(args)
          local path = vim.api.nvim_buf_get_name(args.buf)
          if vim.bo[args.buf].buftype ~= "" or path == "" then
            return
          end
          local root = vim.fs.root(path, ROOT_MARKERS) or vim.fs.dirname(path)
          if vim.uv.fs_stat(root) then -- a new file can be in a folder that does not exist yet
            preflight(root)
          end
          -- rustaceanvim starts nothing for a file that is not on disk yet: start it after the first save
          if not vim.uv.fs_stat(path) and vim.tbl_get(vim.g.rustaceanvim, "server", "auto_attach") ~= false then
            vim.api.nvim_create_autocmd("BufWritePost", {
              buffer = args.buf,
              callback = function()
                -- it also comes when the write failed, and when it went to another file
                if vim.uv.fs_stat(vim.api.nvim_buf_get_name(args.buf)) then
                  require("rustaceanvim.lsp").start(args.buf)
                  return true
                end
              end,
            })
          end
        end,
      })
    end,
    opts = {
      -- as large as the hover of the other languages, or the docs of a std type fill the screen
      tools = { float_win_config = { max_width = 120, max_height = 20 } },
      server = {
        -- a proxy that shares one rust-analyzer between editors; looking for it (`pgrep`) held up
        -- the opening of every Rust file
        lspmux = { enable = false },
        -- LazyVim promises every server a message before a file is renamed, but Neovim's rename does
        -- not send it. rust-analyzer waits for it: renaming a module moved the file and left "mod"
        -- and all paths in the code as they were.
        before_init = function(params)
          params.capabilities.workspace.fileOperations.willRename = false
        end,
        default_settings = {
          ["rust-analyzer"] = {
            cargo = {
              -- the extra asks for all features, but features can exclude each other. To work on
              -- code behind one: :RustAnalyzer config { cargo = { features = { "name" } } }
              allFeatures = false,
              -- target/rust-analyzer: checks here and builds in a terminal never wait for each other
              targetDir = true,
            },
            -- Lint with clippy instead of plain `cargo check`. rust-analyzer adds --workspace and
            -- --all-targets itself; cargo refuses a flag that is given twice.
            check = { command = "clippy" },
            workspace = { symbol = { search = { kind = "all_symbols", limit = 1000 } } },
            -- Accepting a call adds only its parentheses, as in go.lua: typing the arguments
            -- replaced the first placeholder and left the names of the others behind.
            completion = { callable = { snippets = "add_parentheses" } },
            inlayHints = {
              parameterHints = { enable = true },
              typeHints = { enable = true },
            },
          },
        },
      },
    },
  },

  -- K and <leader>a use rustaceanvim's grouped hover and code actions. They used to live in
  -- after/ftplugin/rust.lua, but LazyVim maps K to plain hover when the client attaches, which is
  -- later. Keys under a server's name are applied after the "*" ones; `enabled = false` stops
  -- lspconfig from starting a second client, since rustaceanvim starts this one itself.
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ["rust-analyzer"] = {
          enabled = false,
          keys = {
            {
              "K",
              function()
                vim.cmd.RustLsp({ "hover", "actions" })
              end,
              desc = "Hover Actions (Rust)",
            },
            {
              "<leader>a",
              function()
                vim.cmd.RustLsp("codeAction")
              end,
              desc = "Code Action (Rust)",
            },
          },
        },
      },
    },
  },
}
