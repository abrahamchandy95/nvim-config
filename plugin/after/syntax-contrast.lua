-- Omarchy generates its neovim theme by pouring the terminal palette into
-- aether's color slots. When a theme's `magenta` / `cyan` slots are very dark
-- -- e.g. #485362 and #5a676b at 2.54:1 and 3.38:1 on a #0a0a0a background --
-- everything mapped to them nearly disappears. That hits @keyword, Conditional,
-- Repeat and Exception, so keyword-dense languages like Go look like syntax
-- highlighting is off entirely when it is in fact running fine.
--
-- Lift only the foregrounds that fall below the contrast floor, and lift them
-- in HSL so hue and saturation survive: the theme still reads as itself, just
-- legibly. Groups that already pass are never touched.
--
-- See also visual-contrast.lua, which does the same for highlights that paint a
-- background behind text.

local contrast_util = require("config.contrast")
local contrast = contrast_util.contrast
local MIN_CONTRAST = contrast_util.MIN_CONTRAST

-- The least contrast of the dim groups that hold something to read: some themes
-- take them below 2:1. A comment is a sentence like any other text, and its slant
-- and grey already set it apart. For the rest it is what WCAG asks of large text.
local dim_text = {
	comment = MIN_CONTRAST,
	linenr = 3,
	inlayhint = 3,
	codelens = 3,
	nontext = 3,
	-- some light themes write warnings and notes in a pale yellow and blue
	snacksnotifier = MIN_CONTRAST,
	diagnosticsign = 3,
	rendermarkdowninfo = MIN_CONTRAST,
	rendermarkdownwarn = MIN_CONTRAST,
	rendermarkdownhint = MIN_CONTRAST,
	rendermarkdownsuccess = MIN_CONTRAST,
}

-- Groups that are *meant* to recede: folded/virtual text, and UI chrome that
-- would start shouting if it met AA. Matched against the group name,
-- case-insensitively, as a Lua pattern.
local keep_dim = {
	"conceal",
	"whitespace",
	"specialkey",
	"ignore",
	"unnecessary",
	"backdrop",
	"signcolumn",
	"foldcolumn",
	"winseparator",
	"vertsplit",
	"statusline",
	"tabline",
	"winbar",
	"^ibl",
	"dim",
	"deprecated",
	"disabled",
	"inactive",
	"hidden",
	"muted",
	"^diagnosticvirtualtext",
}

-- Classic syntax groups that treesitter captures still fall back to. Anything
-- starting with "@" (treesitter and LSP semantic captures) is included too.
local syntax_groups = {
	-- the messages below the lines
	"DiagnosticError",
	"DiagnosticWarn",
	"DiagnosticInfo",
	"DiagnosticHint",
	"DiagnosticOk",
	"Boolean",
	"Character",
	"Conditional",
	"Constant",
	"Debug",
	"Define",
	"Delimiter",
	"Exception",
	"Float",
	"Function",
	"Identifier",
	"Include",
	"Keyword",
	"Label",
	"Macro",
	"Number",
	"Operator",
	"PreCondit",
	"PreProc",
	"Repeat",
	"Special",
	"SpecialChar",
	"Statement",
	"StorageClass",
	"String",
	"Structure",
	"Tag",
	"Title",
	"Type",
	"Typedef",
}

local function is_syntax_group(name)
	if name:sub(1, 1) == "@" then
		return true
	end
	for _, g in ipairs(syntax_groups) do
		if name == g then
			return true
		end
	end
	return false
end

-- the least contrast that a group needs, nil when it is not ours to change
local function floor_of(name)
	local lower = name:lower()
	for pattern, floor in pairs(dim_text) do
		if lower:find(pattern) then
			return floor
		end
	end
	if not is_syntax_group(name) then
		return nil
	end
	for _, pattern in ipairs(keep_dim) do
		if lower:find(pattern) then
			return nil
		end
	end
	return MIN_CONTRAST
end

local function apply()
	local bg = contrast_util.background()

	for name, hl in pairs(vim.api.nvim_get_hl(0, {})) do
		-- A linked group is fixed by fixing its target, and rewriting it here would
		-- break the link. Only a target that is just a color, such as GruvboxBg2, is
		-- never fixed.
		local floor = floor_of(name)
		local color = floor and hl.link and not floor_of(hl.link) and vim.api.nvim_get_hl(0, { name = name, link = false })
		if color and not color.bg then
			hl = color
		end
		floor = not hl.link and hl.fg and floor
		local behind = hl.bg or bg
		if floor and contrast(hl.fg, behind) < floor then
			hl.fg = contrast_util.lift(hl.fg, behind, floor)
			vim.api.nvim_set_hl(0, name, hl)
		end
	end
end

vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("syntax_contrast", { clear = true }),
	callback = apply,
})

apply()
