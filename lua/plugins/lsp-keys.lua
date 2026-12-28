-- LazyVim maps ]] / [[ / <a-n> / <a-p> (next / previous reference) only if Snacks.words is
-- enabled when the server attaches, but it checks the focused buffer, not the attached one.
-- A buffer that isn't focused at that moment never gets them, and ]] / [[ fall back to Vim's
-- section motions (bottom / top of the file). Check the attached buffer instead.
return {
  "neovim/nvim-lspconfig",
  opts = function(_, opts)
    local all = opts.servers and opts.servers["*"]
    for _, key in ipairs(all and all.keys or {}) do
      if key.has == "documentHighlight" then
        key.enabled = function(buf)
          return Snacks.words.is_enabled({ buf = buf })
        end
      end
    end
  end,
}
