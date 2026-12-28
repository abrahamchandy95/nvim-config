-- Write the files that a rename changed: cargo, the tests and Claude Code read those, not what is open here. The
-- ones you never looked at are closed again, or a rename across a workspace leaves a tab for each of them.
local function write_renamed(edit)
  local uris = vim.tbl_keys(edit.changes or {})
  for _, change in ipairs(edit.documentChanges or {}) do
    if change.textDocument then
      table.insert(uris, change.textDocument.uri)
    end
  end

  for _, uri in ipairs(uris) do
    -- renaming a module has moved some of them by now
    for _, change in ipairs(edit.documentChanges or {}) do
      if change.kind == "rename" and vim.startswith(uri .. "/", change.oldUri .. "/") then
        uri = change.newUri .. uri:sub(#change.oldUri + 1)
      end
    end
    local buf = vim.uri_to_bufnr(uri)
    local ignored = vim.o.eventignore
    vim.o.eventignore = "BufWritePre" -- no formatting, which takes rust-analyzer half a second per file
    -- Ctrl-C at the question about a file that changed on disk is an error, and must not end this halfway
    pcall(vim.api.nvim_buf_call, buf, function()
      vim.cmd("silent! update")
    end)
    vim.o.eventignore = ignored
    if vim.fn.getbufinfo(buf)[1].lastused == 0 and not vim.bo[buf].modified then
      vim.api.nvim_buf_delete(buf, {})
    end
  end
end

return {
  {
    "smjonas/inc-rename.nvim",
    opts = function()
      -- Renaming a module moves its files with :saveas. Format on save would ask rust-analyzer about names it has not
      -- heard of yet: red messages for every file.
      local move = vim.lsp.util.rename
      vim.lsp.util.rename = function(...)
        local ignored = vim.o.eventignore
        vim.o.eventignore = "BufWritePre"
        local ok, err = pcall(move, ...)
        vim.o.eventignore = ignored
        assert(ok, err)
      end
      return { post_hook = write_renamed }
    end,
  },

  -- search and replace: Tab goes on to the next field and Ctrl-S applies it, both while you type
  {
    "MagicDuck/grug-far.nvim",
    opts = {
      keymaps = {
        nextInput = { n = "<tab>", i = "<tab>" },
        prevInput = { n = "<s-tab>", i = "<s-tab>" },
        replace = { n = "<c-s>", i = "<c-s>" },
      },
    },
  },
}
