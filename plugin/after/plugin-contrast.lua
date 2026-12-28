-- Colors for the plugins that the themes know nothing about. Left alone, their
-- groups link to Visual and the Diff ones, and Omarchy's generated themes fill
-- those with the terminal's selection color: the first heading of a markdown
-- file and the selected row of a picker turn into near-white slabs, while the
-- sticky context and code blocks do not stand out from the text at all.
--
-- These are the `custom_highlights` that the markdown, picker and context setup
-- was designed with, mixed from the active theme instead of catppuccin's names.
--
-- See also syntax-contrast.lua, visual-contrast.lua, cursor-contrast.lua and
-- diagnostic-contrast.lua.

local contrast = require("config.contrast")
local palette = require("config.palette")

local function apply()
	local base = contrast.background()
	local C = palette()

	-- a block of the background with a hint of the first of these groups' color
	local function tint(names, amount)
		return { bg = contrast.blend(base, contrast.fg_of(names, base), amount) }
	end

	local hint, comment = contrast.fg_of({ "LspInlayHint" }, base), contrast.fg_of({ "Comment" }, base)
	local quiet = tint({ "Normal" }, 0.07)
	local deleted = tint({ "DiagnosticError" }, 0.2)
	local groups = {
		-- the ruler of Lua files, see after/ftplugin/lua.lua
		ColorColumn = quiet,

		-- lines and bars that only divide or guide step back behind the text
		WinSeparator = { fg = C.border },
		SatelliteBar = { bg = C.border },
		PmenuThumb = { bg = C.border },
		BlinkCmpScrollBarThumb = { bg = C.border },
		BlinkCmpDocSeparator = { fg = C.border },
		RenderMarkdownDash = { fg = C.border },
		["@punctuation.special.markdown"] = { fg = C.border },
		SnacksIndent = { fg = C.border },
		-- all but the guide of the block around the cursor
		SnacksIndentScope = { fg = C.accent },
		SnacksIndentChunk = { fg = C.accent },

		-- no window has a background of its own, so the border has to hold a popup together, with its title as a label
		FloatBorder = { fg = C.accent },
		FloatTitle = vim.tbl_extend("error", C.label(C.accent), { bold = true }),
		FloatFooter = { fg = C.muted },
		SnacksPickerTitle = { link = "FloatTitle" },
		SnacksPickerPreviewTitle = { link = "FloatTitle" },
		SnacksPickerToggle = { link = "FloatTitle" },
		SnacksInputTitle = { link = "FloatTitle" },
		NeoTreeFloatTitle = { link = "FloatTitle" },
		NeoTreeTitleBar = { link = "FloatTitle" },
		NoiceCmdlinePopupBorder = { link = "FloatBorder" },
		NoiceCmdlinePopupBorderSearch = { link = "FloatBorder" },
		NoiceConfirmBorder = { link = "FloatBorder" },
		WhichKeyTitle = { link = "FloatTitle" },
		WhichKeyBorder = { link = "FloatBorder" },
		BlinkCmpMenuBorder = { link = "FloatBorder" },
		BlinkCmpDocBorder = { link = "FloatBorder" },
		BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
		BlinkCmpMenu = { link = "NormalFloat" },
		BlinkCmpDoc = { link = "NormalFloat" },
		BlinkCmpSignatureHelp = { link = "NormalFloat" },
		TroubleNormal = { link = "Normal" },
		TroubleNormalNC = { link = "Normal" },
		TabLineFill = {},
		-- the row of the file label in a split
		WinBar = {},
		WinBarNC = {},

		-- types that the language server adds to a line: not louder than a comment, and
		-- without the block that cuts the line into pieces
		LspInlayHint = { fg = contrast.contrast(hint, base) < contrast.contrast(comment, base) and hint or comment },

		-- messages in the corner; their first word had the color of virtual text, too pale in light themes
		NoiceMini = { fg = C.muted },
		NoiceFormatLevelError = { link = "DiagnosticError" },
		NoiceFormatLevelWarn = { link = "DiagnosticWarn" },
		NoiceFormatLevelInfo = { link = "DiagnosticInfo" },

		-- the lines of code that stay at the top of the window
		TreesitterContext = quiet,
		TreesitterContextLineNumber = { fg = C.muted, bg = quiet.bg },
		TreesitterContextBottom = {},

		-- markdown: code on a quiet block, table borders quieter than the text they hold
		RenderMarkdownCode = quiet,
		RenderMarkdownTableHead = { fg = C.border },
		RenderMarkdownTableRow = { fg = C.border },

		-- the selected row of every list is the same calm block, on which the icons and
		-- the text beside the names stay readable
		SnacksPickerListCursorLine = { bg = C.row },
		SnacksPickerPreviewCursorLine = { bg = C.row },
		BlinkCmpMenuSelection = { bg = C.row },
		NeoTreeCursorLine = { bg = C.row },
		QuickFixLine = { bg = C.row },
		NeoTreeRootName = { fg = contrast.lift(tonumber(C.accent:sub(2), 16), tonumber(C.row:sub(2), 16)), bold = true },
		SnacksPickerDir = { fg = C.muted },
		BlinkCmpLabelDetail = { fg = C.muted },
		BlinkCmpLabelDescription = { fg = C.muted },
		qfLineNr = { fg = C.muted },
		TroubleCount = { fg = C.muted, bg = C.surface },
		NeoTreeMessage = { fg = C.muted, italic = true },
		NeoTreeModified = { link = "DiagnosticWarn" },
		-- as the signs beside the code: a new file green, a changed one yellow
		NeoTreeGitUntracked = { link = "DiagnosticOk" },
		NeoTreeGitModified = { link = "DiagnosticWarn" },
		NeoTreeGitRenamed = { link = "DiagnosticHint" },
		WhichKeyDesc = { fg = C.text },
		-- a closed fold too, or only the arrow in the gutter tells it from an open line
		Folded = { bg = C.surface },

		-- the hatching of a diff steps back; deleted lines everywhere else stay red
		DiffDelete = { fg = C.border },
		GitSignsDeletePreview = deleted,
		GitSignsDeleteVirtLn = deleted,
		SnacksDiffDelete = deleted,
		GrugFarResultsMatchRemoved = deleted,
	}
	-- some themes take the deleted lines of a patch from DiffDelete too, gruvbox by way of diffRemoved
	for _, name in ipairs({ "@diff.minus", "diffRemoved" }) do
		if vim.api.nvim_get_hl(0, { name = name }).link == "DiffDelete" then
			groups[name] = deleted
		end
	end
	-- noice has a title for each kind of command line, linked to the border
	for _, kind in ipairs({ "", "Cmdline", "Search", "Lua", "Filter", "Help", "Calculator", "Input", "IncRename" }) do
		groups["NoiceCmdlinePopupTitle" .. kind] = { link = "FloatTitle" }
	end
	-- The icon in the completion menu on a block of its color. By the kinds and not by the groups: with a theme that has
	-- none of them, blink.cmp adds its own only after this.
	local text = contrast.fg_of({ "Normal" }, base)
	for _, kind in ipairs(vim.lsp.protocol.CompletionItemKind) do
		local name = "BlinkCmpKind" .. kind
		local color = ("#%06x"):format(contrast.fg_of({ name, "BlinkCmpKind", "PmenuKind", "Function" }, text))
		groups[name .. "Block"] = C.label(color)
	end
	for level = 1, 6 do
		local name = ("@markup.heading.%d.markdown"):format(level)
		local block = tint({ name, "@markup.heading", "Title" }, 0.15)
		groups[("RenderMarkdownH%dBg"):format(level)] = block
		-- light themes have headings in an orange or a yellow that is hard to read on it
		local title = vim.api.nvim_get_hl(0, { name = name, link = false })
		if title.fg then
			title.fg = contrast.lift(title.fg, block.bg)
			groups[name] = title
		end
	end
	-- neotest brings fixed neon colors for the themes that have none for it
	for name, link in pairs({
		Passed = "DiagnosticOk",
		Failed = "DiagnosticError",
		Running = "DiagnosticWarn",
		Watching = "DiagnosticWarn",
		Skipped = "DiagnosticHint",
		AdapterName = "Title",
		Namespace = "Title",
		File = "Normal",
		Dir = "Directory",
		Indent = "WinSeparator",
		ExpandMarker = "WinSeparator",
		Marked = "DiagnosticWarn",
		Target = "DiagnosticError",
		WinSelect = "Title",
	}) do
		if vim.tbl_isempty(vim.api.nvim_get_hl(0, { name = "Neotest" .. name })) then
			groups["Neotest" .. name] = { link = link }
		end
	end

	for name, hl in pairs(groups) do
		vim.api.nvim_set_hl(0, name, hl)
	end
end

-- also when everything is loaded: transparency.lua, which runs after this file, has colors
-- of its own for folds and for the file tree
vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, {
	group = vim.api.nvim_create_augroup("plugin_contrast", { clear = true }),
	callback = apply,
})

apply()
