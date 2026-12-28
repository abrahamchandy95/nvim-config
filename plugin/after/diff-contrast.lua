-- Colors of a diff. Omarchy's generated themes fill DiffText with the terminal's selection color, so the
-- words that changed are near-black text on a bright slab, while the lines around them hardly differ from
-- the background. Mix all of them from the theme's own colors for added, changed and removed instead.
--
-- See also plugin-contrast.lua for the deleted lines of gitsigns and the pickers.

local contrast = require("config.contrast")

local function apply()
  local base = contrast.background()
  local text = contrast.fg_of({ "Normal" }, vim.o.background == "dark" and 0xffffff or 0x000000)

  -- A block of the background with this much of a color, or less if the code on it would be hard to read.
  local function tint(names, amount)
    local color, bg = contrast.fg_of(names, base), nil
    repeat
      bg = contrast.blend(base, color, amount)
      amount = amount - 0.03
    until contrast.contrast(text, bg) >= contrast.MIN_CONTRAST or amount < 0.1
    return { bg = bg }
  end

  -- a faint block for the line, a stronger one for the words that changed in it
  local added, changed, removed = { "GitSignsAdd", "Added" }, { "GitSignsChange", "Changed" }, { "DiagnosticError" }
  local groups = {
    DiffAdd = tint(added, 0.18),
    DiffTextAdd = tint(added, 0.38),
    DiffChange = tint(changed, 0.12),
    DiffText = tint(changed, 0.35),
    DiffOldLine = tint(removed, 0.2),
    DiffOldText = tint(removed, 0.42),
  }
  -- those words in the color of plain text: in a comment they would nearly vanish on their block
  for _, name in ipairs({ "DiffTextAdd", "DiffText", "DiffOldText" }) do
    groups[name].fg = text
  end
  -- the same words in the preview of a hunk, which were drawn like the cursor
  groups.GitSignsAddInline = groups.DiffTextAdd
  groups.GitSignsChangeInline = groups.DiffText
  groups.GitSignsDeleteInline = groups.DiffOldText

  for name, hl in pairs(groups) do
    vim.api.nvim_set_hl(0, name, hl)
  end
end

local group = vim.api.nvim_create_augroup("diff_contrast", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = apply })

-- Vim calls a line added in whichever window has it, so the lines that were removed were green too. Of two
-- windows the first is the old side: what only that one has is gone, so make it red.
local function sides()
  local wins = vim.tbl_filter(function(win)
    return vim.wo[win].diff
  end, vim.api.nvim_tabpage_list_wins(0))
  -- the windows of a merge come one after the other, so for a moment they are two as well
  for i, win in ipairs(wins) do
    vim.wo[win][0].winhighlight = #wins == 2 and i == 1 and "DiffAdd:DiffOldLine,DiffTextAdd:DiffOldText" or ""
  end
end
vim.api.nvim_create_autocmd("DiffUpdated", { group = group, callback = sides })
-- a third window that opens or closes does not always send DiffUpdated, and one that closes still counts for a moment
vim.api.nvim_create_autocmd({ "WinNew", "WinClosed" }, { group = group, callback = vim.schedule_wrap(sides) })

apply()
