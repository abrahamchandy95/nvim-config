-- The omarchy/aether theme spends one color, `selection` (#c8dcdc in the
-- current theme), on both the cursor block and every highlight that paints a
-- block behind text -- Visual, QuickFixLine, WildMenu and the LSP
-- document-highlight groups all land on the same value as Cursor. A block of
-- color drawn on an identical block of color is invisible, so the cursor
-- disappears the moment it sits on a highlighted character.
--
-- It reads as Go-specific because gopls is the LSP here that actually serves
-- textDocument/documentHighlight: resting the cursor on any identifier paints
-- LspReferenceRead/Text across it, and the cursor vanishes into that block.
--
-- Two repairs, because the collision has two halves:
--
--   1. Document-highlight is restyled as a subtle tinted block lifted off the
--      background instead of a near-white slab. That is how most colorschemes
--      draw it, it keeps the word's syntax colors, and it gives the pale cursor
--      something dark to sit on.
--   2. The cursor is recolored to whichever palette color reads best against
--      *both* the normal background and the selection background, so it stays
--      findable inside a visual selection too, where the near-white slab is the
--      theme's deliberate look and should stay.
--
-- See also syntax-contrast.lua (dim syntax foregrounds) and visual-contrast.lua
-- (unreadable text inside highlight blocks).

local contrast = require("config.contrast")

local reference_groups = {
	"LspReferenceText",
	"LspReferenceRead",
	"LspReferenceWrite",
	"IlluminatedWordText",
	"IlluminatedWordRead",
	"IlluminatedWordWrite",
}

-- A document-highlight block wants to be obvious enough to spot but quiet
-- enough to read through. ~1.5:1 against the background is the usual weight.
local BLOCK_CONTRAST = 1.5
local MAX_TINT = 0.40

-- The cursor only has to be *findable*, not carry text, so it needs far less
-- separation than body text does.
local CURSOR_MIN = 2.0

local function restyle_references(bg)
	-- Tint toward the theme's accent rather than its foreground: a neutral grey
	-- block is easy to confuse with CursorLine, a tinted one is not.
	local accent = contrast.fg_of({ "@function", "Function", "DiagnosticInfo", "Identifier" }, contrast.fg_of({ "Normal" }, 0xffffff))

	local block = bg
	local tint = 0.0
	while tint < MAX_TINT do
		tint = tint + 0.02
		block = contrast.blend(bg, accent, tint)
		if contrast.contrast(block, bg) >= BLOCK_CONTRAST then
			break
		end
	end

	for _, name in ipairs(reference_groups) do
		local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
		if ok then
			-- Drop the theme's foreground so the word keeps its own syntax color;
			-- underline the write variant so it stays distinguishable from a read.
			hl.fg = nil
			hl.bg = block
			if name:find("Write") then
				hl.underline = true
			end
			vim.api.nvim_set_hl(0, name, hl)
		end
	end

	return block
end

local function recolor_cursor(bg)
	local visual = vim.api.nvim_get_hl(0, { name = "Visual", link = false })
	local selection = visual.bg
	local current = vim.api.nvim_get_hl(0, { name = "Cursor", link = false })

	-- Nothing to fix if the cursor already stands out against the selection.
	if not selection or not current.bg or contrast.contrast(current.bg, selection) >= CURSOR_MIN then
		return nil
	end

	-- Sample the theme's own palette and keep whichever color is least likely to
	-- vanish, i.e. the best worst-case against the two backgrounds it must sit
	-- on. Picking from the theme means a theme switch re-picks appropriately.
	local candidates = {
		"DiagnosticError",
		"DiagnosticWarn",
		"DiagnosticInfo",
		"DiagnosticHint",
		"@keyword",
		"@string",
		"@function",
		"@type",
		"Constant",
		"Special",
		"Normal",
	}

	-- The cursor is on plain background the overwhelming majority of the time,
	-- so maximize *that* contrast rather than the worst case -- optimizing the
	-- worst case picks a muddy mid-tone that is merely adequate everywhere and
	-- noticeably worse than the theme's own color where it matters most. The
	-- selection is handled as a floor to clear, not a quantity to maximize.
	local best, best_score = nil, 0
	for _, name in ipairs(candidates) do
		local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
		if ok and hl.fg and contrast.contrast(hl.fg, selection) >= CURSOR_MIN then
			local score = contrast.contrast(hl.fg, bg)
			if score > best_score then
				best, best_score = hl.fg, score
			end
		end
	end

	if not best then
		return nil -- no palette color clears the floor; leave the theme alone
	end

	-- The character under the block is drawn in Cursor's fg, so give it whichever
	-- extreme reads on the new block.
	local fg = contrast.contrast(0x000000, best) >= contrast.contrast(0xffffff, best) and 0x000000 or 0xffffff
	for _, name in ipairs({ "Cursor", "lCursor" }) do
		vim.api.nvim_set_hl(0, name, { fg = fg, bg = best })
	end

	return best
end

local function apply()
	local bg = contrast.background()
	restyle_references(bg)
	recolor_cursor(bg)
end

vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("cursor_contrast", { clear = true }),
	callback = apply,
})

-- Naming a highlight group in 'guicursor' is not cosmetic: with the default
-- value, which names none for the normal modes, the TUI emits no OSC 12 at all
-- and the Cursor group is simply never consulted -- the terminal draws the
-- cursor in whatever color its own config says, which is why recoloring Cursor
-- alone changes nothing. Attach Cursor to every entry that lacks a group so
-- Neovim actually sends the color, preserving each entry's shape and blink.
local function name_cursor_group(spec)
	local entries = {}
	for entry in vim.gsplit(spec, ",", { trimempty = true }) do
		local modes, args = entry:match("^([^:]+):(.*)$")
		if modes and args ~= "" then
			local has_group = false
			for token in vim.gsplit(args, "-", { trimempty = true }) do
				-- Everything that is not a shape or a blink timer is a group name.
				if
					not (
						token == "block"
						or token == "none"
						or token:match("^hor%d+$")
						or token:match("^ver%d+$")
						or token:match("^blink%a+%d+$")
					)
				then
					has_group = true
				end
			end
			entry = has_group and entry or (entry .. "-Cursor")
		end
		table.insert(entries, entry)
	end
	return table.concat(entries, ",")
end

vim.o.guicursor = name_cursor_group(vim.o.guicursor)

apply()
