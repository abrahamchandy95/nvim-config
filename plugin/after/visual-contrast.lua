-- Some colorschemes paint a highlight's background without setting a matching
-- foreground, e.g. aether's `Visual = { bg = c.bg_visual }`. When that
-- background is light and the normal foreground is also light, the highlighted
-- text ends up near-white on near-white and becomes unreadable -- even though
-- the omarchy theme itself ships a `selection_foreground` the colorscheme never
-- applies.
--
-- Give such groups an explicit foreground with real contrast against their own
-- background. Groups that already read well are left untouched, so a theme with
-- a dark selection keeps its syntax colors.
--
-- The LSP document-highlight groups are deliberately absent: cursor-contrast.lua
-- restyles those into a dark tinted block, which makes them legible by
-- construction and keeps the cursor visible on top of them.
--
-- The list below is deliberately curated rather than "every group with a bg":
-- dim-on-dark chrome like TabLine and StatusLineNC is meant to recede, so
-- auto-brightening it would fight the theme. These are the groups that draw a
-- block behind text the user is actively reading.

local contrast_util = require("config.contrast")
local contrast = contrast_util.contrast
local MIN_CONTRAST = contrast_util.MIN_CONTRAST

local groups = {
	-- visual selection
	"Visual",
	"VisualNOS",
	-- selected line in quickfix / wildmenu
	"QuickFixLine",
	"WildMenu",
	-- changed region inside a diff hunk, same selection-background problem
	"DiffText",
	"DiffAdd",
	"DiffChange",
	"DiffDelete",
	-- search and :substitute previews
	"Search",
	"IncSearch",
	"CurSearch",
	"Substitute",
}

-- Candidate foregrounds: near-black and near-white, matching the theme's own
-- selection_foreground / fg rather than pure #000000 / #ffffff.
local DARK, LIGHT = 0x010101, 0xcdd6f4

local function ensure_readable(name)
	local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
	if not ok or not hl.bg then
		return
	end

	-- What the selected text is actually drawn in today.
	local fg = hl.fg
	if not fg then
		local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
		fg = normal.fg
	end
	if fg and contrast(fg, hl.bg) >= MIN_CONTRAST then
		return -- already legible, leave the theme alone
	end

	-- Pick whichever candidate reads best against this background, keeping the
	-- current foreground in the running: on a mid-tone background (aether's
	-- `Search`) the theme's own color can beat both of ours, and swapping it for
	-- a worse one would be a regression even though neither clears AA.
	local best = fg
	for _, candidate in ipairs({ DARK, LIGHT }) do
		if not best or contrast(candidate, hl.bg) > contrast(best, hl.bg) then
			best = candidate
		end
	end
	if best == fg then
		return -- nothing we can offer improves on the theme
	end

	hl.fg = best
	vim.api.nvim_set_hl(0, name, hl)
end

local function apply()
	for _, name in ipairs(groups) do
		ensure_readable(name)
	end
end

vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("visual_contrast", { clear = true }),
	callback = apply,
})

apply()
