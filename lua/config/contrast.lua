-- Shared color math for the contrast passes in plugin/after/.
--
-- Omarchy generates its neovim theme by pouring the terminal palette into
-- aether's color slots, so a theme whose slots collide or sit too close to the
-- background produces genuinely unreadable highlights. Those passes each repair
-- one class of that damage and all need the same WCAG arithmetic, so it lives
-- here rather than in three copies.

local M = {}

M.MIN_CONTRAST = 4.5 -- WCAG AA for body text

local function channel(c)
	c = c / 255
	return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end

local function split(color)
	return math.floor(color / 0x10000) % 0x100, math.floor(color / 0x100) % 0x100, color % 0x100
end

local function join(r, g, b)
	local function byte(v)
		return math.max(0, math.min(255, math.floor(v + 0.5)))
	end
	return byte(r) * 0x10000 + byte(g) * 0x100 + byte(b)
end

function M.luminance(color)
	local r, g, b = split(color)
	return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
end

function M.contrast(a, b)
	local hi, lo = M.luminance(a), M.luminance(b)
	if hi < lo then
		hi, lo = lo, hi
	end
	return (hi + 0.05) / (lo + 0.05)
end

-- Mix `amount` of `other` into `base`, in sRGB. Good enough for picking a
-- subtle block background; we are not trying to be perceptually uniform.
function M.blend(base, other, amount)
	local br, bg, bb = split(base)
	local orr, og, ob = split(other)
	return join(br + (orr - br) * amount, bg + (og - bg) * amount, bb + (ob - bb) * amount)
end

-- A block of `other` behind text: `amount` of it, or less when it is so bright that the text on it would suffer.
function M.tint(base, other, amount, limit)
	while M.contrast(M.blend(base, other, amount), base) > limit do
		amount = amount - 0.01
	end
	return M.blend(base, other, amount)
end

function M.to_hsl(color)
	local r, g, b = split(color)
	r, g, b = r / 255, g / 255, b / 255
	local max, min = math.max(r, g, b), math.min(r, g, b)
	local l = (max + min) / 2
	if max == min then
		return 0, 0, l -- grey: hue is undefined, saturation is zero
	end
	local d = max - min
	local s = l > 0.5 and d / (2 - max - min) or d / (max + min)
	local h
	if max == r then
		h = (g - b) / d + (g < b and 6 or 0)
	elseif max == g then
		h = (b - r) / d + 2
	else
		h = (r - g) / d + 4
	end
	return h / 6, s, l
end

function M.from_hsl(h, s, l)
	local function hue(p, q, t)
		if t < 0 then
			t = t + 1
		end
		if t > 1 then
			t = t - 1
		end
		if t < 1 / 6 then
			return p + (q - p) * 6 * t
		end
		if t < 1 / 2 then
			return q
		end
		if t < 2 / 3 then
			return p + (q - p) * (2 / 3 - t) * 6
		end
		return p
	end
	local r, g, b
	if s == 0 then
		r, g, b = l, l, l
	else
		local q = l < 0.5 and l * (1 + s) or l + s - l * s
		local p = 2 * l - q
		r, g, b = hue(p, q, h + 1 / 3), hue(p, q, h), hue(p, q, h - 1 / 3)
	end
	return join(r * 255, g * 255, b * 255)
end

-- Walk a color's lightness away from `bg` until it clears `target`, keeping hue
-- and saturation so the theme still reads as itself. A color that is clear
-- enough comes back as it is.
function M.lift(color, bg, target)
	target = target or M.MIN_CONTRAST
	if M.contrast(color, bg) >= target then
		return color
	end
	local h, s, l = M.to_hsl(color)
	local step = M.luminance(bg) < 0.5 and 0.02 or -0.02
	local best = color
	for _ = 1, 60 do
		l = l + step
		if l < 0 or l > 1 then
			break
		end
		best = M.from_hsl(h, s, l)
		if M.contrast(best, bg) >= target then
			return best
		end
	end
	return best -- palette can't reach the target at this hue; return our best
end

-- A pale color at full strength: no lighter than 70 %, and saturated. Grays stay gray, and strong or dark colors as they are.
function M.strong(color)
	local r, g, b = split(color)
	if math.max(r, g, b) - math.min(r, g, b) < 46 then
		return color
	end
	local h, s, l = M.to_hsl(color)
	return l < 0.5 and color or M.from_hsl(h, math.max(s, 0.9), math.min(l, 0.7))
end

-- The color text is actually drawn against. transparency.lua clears Normal's
-- bg so the terminal shows through; omarchy paints the terminal from the
-- colors.toml next to the neovim.lua that plugins/theme.lua links to, so ask
-- that, and fall back to plain black/white per 'background'.
function M.background()
	local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
	if normal.bg then
		return normal.bg
	end
	local theme = vim.uv.fs_realpath(vim.fn.stdpath("config") .. "/lua/plugins/theme.lua")
	local file = theme and io.open(vim.fs.dirname(theme) .. "/colors.toml")
	if file then
		local hex = ("\n" .. file:read("*a")):match('\n%s*background%s*=%s*"#(%x%x%x%x%x%x)"')
		file:close()
		if hex then
			return tonumber(hex, 16)
		end
	end
	return vim.o.background == "dark" and 0x000000 or 0xffffff
end

-- First group in `names` that defines a foreground, else `fallback`.
function M.fg_of(names, fallback)
	for _, name in ipairs(names) do
		local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
		if ok and hl.fg then
			return hl.fg
		end
	end
	return fallback
end

return M
