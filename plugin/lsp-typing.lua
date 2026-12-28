-- After every typed character Neovim asks the language server again for all inlay hints, folds and diagnostics
-- of the file, and rust-analyzer answers with the whole file each time: close to 1 MB per key at 5500 lines.
-- In insert mode these requests wait until the typing pauses. Until then the hints on screen stay where they
-- are and move with the text; completion, signature help and semantic colors are not delayed.
local PAUSE = 250 -- milliseconds
local whole_file = {
  ["textDocument/inlayHint"] = true,
  ["textDocument/foldingRange"] = true,
  ["textDocument/diagnostic"] = true,
}

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("lsp_typing", { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client or client._waits_for_pause then
      return
    end
    client._waits_for_pause = true

    local request, latest = client.request, {}
    client.request = function(self, method, params, handler, buf)
      if not whole_file[method] or vim.fn.mode() ~= "i" then
        return request(self, method, params, handler, buf)
      end
      -- only the last one asked for is sent
      local key = method .. params.textDocument.uri .. (params.identifier or "")
      local turn = (latest[key] or 0) + 1
      latest[key] = turn
      vim.defer_fn(function()
        if latest[key] == turn and not client:is_stopped() then
          request(self, method, params, handler, buf)
        end
      end, PAUSE)
      return true
    end
  end,
})
