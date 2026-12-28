-- Write the files that a rename changed: cargo, the tests and Claude Code read those, not what is open here. The
-- ones that only the rename opened are closed again, or one across a workspace leaves a tab for each of them.
local listed = {} -- what was open before it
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
    if not listed[buf] and #vim.fn.win_findbuf(buf) == 0 and not vim.bo[buf].modified then
      vim.api.nvim_buf_delete(buf, {})
    end
  end

  -- Neovim tells the server that a folder has moved, but not which files are in it now: rust-analyzer went on looking for
  -- the mod.rs of the new name.
  for _, change in ipairs(edit.documentChanges or {}) do
    local moved = change.kind == "rename" and vim.uri_to_fname(change.newUri)
    if moved and vim.fn.isdirectory(moved) == 1 then
      local files = {}
      for name, type in vim.fs.dir(moved, { depth = 20 }) do
        if type == "file" and vim.endswith(name, ".rs") then -- it would load any other file as well
          table.insert(files, { uri = vim.uri_from_fname(vim.fs.joinpath(moved, name)), type = 1 }) -- 1: created
        end
      end
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
        client:notify("workspace/didChangeWatchedFiles", { changes = files })
      end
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
        -- Only loaded files get their new name, not those of the command line that nobody has looked at yet: load them
        -- meanwhile, as 'binary', because :saveas writes them and must not change a byte.
        local unseen = {}
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          local name = vim.api.nvim_buf_get_name(buf)
          local inside = vim.bo[buf].buflisted and vim.startswith(name .. "/", (...) .. "/")
          if inside and not vim.api.nvim_buf_is_loaded(buf) and vim.uv.fs_stat(name) then
            vim.bo[buf].binary = true
            vim.fn.bufload(buf)
            table.insert(unseen, buf)
          end
        end
        local ignored = vim.o.eventignore
        vim.o.eventignore = "BufWritePre"
        local ok, err = pcall(move, ...)
        vim.o.eventignore = ignored
        for _, buf in ipairs(unseen) do
          vim.api.nvim_buf_delete(buf, { unload = true, force = true })
          vim.bo[buf].binary = false
        end
        assert(ok, err)
      end
      local apply = vim.lsp.util.apply_workspace_edit
      vim.lsp.util.apply_workspace_edit = function(...)
        listed = {}
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          listed[buf] = vim.bo[buf].buflisted
        end
        return apply(...)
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
