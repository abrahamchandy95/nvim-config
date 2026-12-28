-- gopls reports `"os" imported and not used` at ERROR severity, but tags it
-- with the LSP `unnecessary` tag. Neovim's underline handler appends
-- DiagnosticUnnecessary purely from that tag, with no severity check (see
-- `higroups` in runtime/lua/vim/diagnostic.lua), and the omarchy theme resolves
-- that group to #322f3b -- 1.51:1 on a #0a0a0a background. The result is that a
-- build-breaking error is painted as the dimmest thing in the buffer, its
-- syntax color overridden, which is precisely backwards: you get a red undercurl
-- under a word you cannot read.
--
-- The `unnecessary` tag is a reasonable affordance where it means what it says
-- -- an unused local in TypeScript, arriving as a hint -- so it is kept, just
-- bounded. Two rules:
--
--   1. Never dim a diagnostic the compiler calls an error. Errors keep their
--      syntax color and are marked by DiagnosticUnderlineError alone.
--   2. When the dim does apply, keep it legible. Still the quietest thing on
--      screen, but never invisible.
--
-- See also syntax-contrast.lua, visual-contrast.lua and cursor-contrast.lua.

local contrast = require("config.contrast")

-- Rule 1: strip the `unnecessary` tag from error-severity diagnostics before
-- the underline handler ever sees it. `_tags` is private, so everything here is
-- defensive: if the shape changes under a Neovim upgrade, the wrapper quietly
-- becomes a pass-through and rule 2 still keeps the text readable.
local function suppress_dim_on_errors()
	local underline = vim.diagnostic.handlers.underline
	if type(underline) ~= "table" or type(underline.show) ~= "function" then
		return
	end
	if underline._dim_on_errors_suppressed then
		return -- this file was sourced twice; don't wrap our own wrapper
	end

	local show = underline.show
	local wrapper = {
		_dim_on_errors_suppressed = true,
		show = function(namespace, bufnr, diagnostics, opts)
			local patched = {}
			for i, diagnostic in ipairs(diagnostics) do
				if
					diagnostic.severity == vim.diagnostic.severity.ERROR
					and type(diagnostic._tags) == "table"
					and diagnostic._tags.unnecessary
				then
					-- Copy rather than mutate: these tables are the diagnostic
					-- cache's own, shared with every other handler and with
					-- vim.diagnostic.get().
					local copy = vim.tbl_extend("force", {}, diagnostic)
					copy._tags = vim.tbl_extend("force", {}, diagnostic._tags)
					copy._tags.unnecessary = false
					patched[i] = copy
				else
					patched[i] = diagnostic
				end
			end
			return show(namespace, bufnr, patched, opts)
		end,
	}

	-- Inherit hide() and anything else the handler grows later.
	vim.diagnostic.handlers.underline = setmetatable(wrapper, { __index = underline })
end

-- Rule 2: keep the dim readable wherever it legitimately applies.
local function apply()
	local bg = contrast.background()
	for _, name in ipairs({ "DiagnosticUnnecessary", "DiagnosticDeprecated" }) do
		local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
		if ok and hl.fg and contrast.contrast(hl.fg, bg) < contrast.MIN_CONTRAST then
			hl.fg = contrast.lift(hl.fg, bg)
			vim.api.nvim_set_hl(0, name, hl)
		end
	end
end

vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("diagnostic_contrast", { clear = true }),
	callback = apply,
})

pcall(suppress_dim_on_errors)
apply()
