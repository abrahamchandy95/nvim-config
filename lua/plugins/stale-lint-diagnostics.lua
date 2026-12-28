-- golangci-lint and fish read the file from disk, not the text in the window. LazyVim also runs them when you leave
-- insert mode, and then they report the errors of the last saved version again, at lines that have moved since. So hold
-- them back while there are unsaved changes, and drop their messages with the first change. Saving brings them back.
return {
  "mfussenegger/nvim-lint",
  optional = true,
  opts = function()
    local lint = require("lint")
    local try_lint = lint.try_lint
    local from_disk = {} ---@type table<string, integer>

    local function clear(buf)
      for _, namespace in pairs(from_disk) do
        if vim.bo[buf].modified and next(vim.diagnostic.count(buf, { namespace = namespace })) then
          vim.diagnostic.reset(namespace, buf)
        end
      end
    end

    -- Ask a linter how it reads only when it is about to run. Loading golangci-lint's settings starts two programs, and
    -- that is 35 ms at every start when it happens for all linters up front.
    local function may_run(linter)
      from_disk[linter.name] = not linter.stdin and lint.get_namespace(linter.name) or nil
      return linter.stdin or not vim.bo.modified
    end

    lint.try_lint = function(names, opts)
      try_lint(names, vim.tbl_extend("keep", opts or {}, { filter = may_run }))
      clear(0)
    end

    vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
      group = vim.api.nvim_create_augroup("stale_lint_diagnostics", { clear = true }),
      callback = function(args)
        clear(args.buf)
      end,
    })
  end,
}
