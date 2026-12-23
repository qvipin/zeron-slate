local locale = require("@self/locale")
local HoverCard = require("@self/hover_card")
local progress = require("@self/progress")

export type Usage = { tokens: number?, window: number? }

local M = {}

-- Slate: one display preference for plan limits and context windows.
-- Inputs always represent consumption, including for warning colours.
M.mode = ui.persist("slate_usage_display", "left")

function M.display_fraction(used: number): number
	local f = math.clamp(used, 0, 1)
	return if M.mode:get() == "left" then 1 - f else f
end

function M.percent(used: number, whole_only: boolean?): string
	-- Round once so the two readings always add up to 100%.
	local consumed = math.round(math.clamp(used, 0, 1) * 10000)
	local hundredths = if M.mode:get() == "left" then 10000 - consumed else consumed
	if whole_only then
		return `{math.round(hundredths / 100)}%`
	end
	local whole, rest = math.floor(hundredths / 100), hundredths % 100
	if rest == 0 then
		return `{whole}%`
	end
	local decimals = string.gsub(string.format("%02d", rest), "0$", "")
	return `{whole}.{decimals}%`
end

function M.summary(used: number, whole_only: boolean?): string
	return `{M.percent(used, whole_only)} {M.mode:get()}`
end

function M.context_label(): string
	return if M.mode:get() == "left" then "Context left" else locale.s("ds.composer.context_used")
end

function M.grouped(n: number): string
	local digits = string.format("%d", math.max(0, math.floor(n + 0.5)))
	local out = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
	return (string.gsub(out, "^,", ""))
end

function M.fraction(u: Usage?): number?
	if u and u.tokens and u.window and u.window > 0 then
		return math.clamp(u.tokens / u.window, 0, 1)
	end
	return nil
end

function M.lines(u: Usage?): (string, string?)
	local tokens = if u then u.tokens else nil
	local window = if u then u.window else nil
	if tokens and window and window > 0 then
		local left = M.mode:get() == "left"
		local count = if left then math.max(window - tokens, 0) else tokens
		local key = if left then "ds.composer.context.left" else "ds.composer.context.used_only"
		return locale.s(key, { n = M.grouped(count) }), locale.s("ds.composer.context.capacity", { n = M.grouped(window) })
	elseif tokens then
		return locale.s("ds.composer.context.used_only", { n = M.grouped(tokens) }), locale.s("ds.composer.context.no_limit")
	elseif window and window > 0 then
		return locale.s("ds.composer.context.capacity", { n = M.grouped(window) }), locale.s("ds.composer.context.waiting")
	end
	return locale.s("ds.composer.context.unreported"), nil
end

function M.ink(f: number): string
	return if f >= 0.9 then "$danger" elseif f >= 0.75 then "$warning" else "$text.secondary"
end

function M.Ring(props: { fraction: () -> number?, ink: ((f: number) -> string)? }): Node
	local ink = props.ink or M.ink
	return ui.canvas {
		w = 12,
		h = 12,
		shrink = 0,
		draw = function(c, w, h)
			local used = props.fraction()
			c:stroke(ui.path():arc(w / 2, h / 2, 5.25, 0, 360), "$border.strong", 1.5)
			if used == nil then
				return
			end
			local f = M.display_fraction(used)
			if f > 0 then
				c:stroke(ui.path():arc(w / 2, h / 2, 5.25, -90, 360 * f), ink(used), 1.5, { cap = "round" })
			end
		end,
	}
end

function M.usage_ink(f: number): string
	return if f >= 0.95 then "$danger" elseif f >= 0.8 then "$warning" else "$accent"
end

local function tone(f: number): progress.Tone
	return if f >= 0.9 then "danger" elseif f >= 0.75 then "warning" else "neutral"
end

function M.Card(props: { usage: () -> Usage? }): Node
	local usage = props.usage
	local function fraction(): number?
		return M.fraction(usage())
	end
	local function known(): boolean
		return fraction() ~= nil
	end
	return HoverCard.Card {
		id = "composer-context-card",
		w = 248,
		p = "$space.1",
		gap = 0,
		ui.row {
			h = "$zeron.menu.heading",
			px = "$space.2",
			gap = "$space.2",
			items = "center",
			ui.text {
				locale.t("ds.composer.context.heading"),
				grow = 1,
				text_size = "$font.size.xs",
				weight = "$font.weight.medium",
				color = "$text.tertiary",
			},
			ui.show(known, ui.text {
				function(): string
					return M.summary(fraction() or 0)
				end,
				tabular = true,
				text_size = "$font.size.xs",
				weight = "$font.weight.medium",
				color = function(): string
					return M.ink(fraction() or 0)
				end,
			}),
		},
		ui.column {
			px = "$space.2",
			pt = "$space.1",
			pb = "$space.2",
			gap = "$space.2",
			ui.show(known, progress.ProgressBar {
				value = function(): number
					return M.display_fraction(fraction() or 0)
				end,
				size = "thin",
				w_full = true,
				label = M.context_label,
				tone = function(): progress.Tone
					return tone(fraction() or 0)
				end,
			}),
			ui.column {
				gap = "$zeron.space.hair",
				ui.text {
					function(): string
						return (M.lines(usage()))
					end,
					id = "composer-context-used",
					tabular = true,
					text_size = "$font.size.sm",
					line_height = "$font.line.sm",
					weight = "$font.weight.medium",
					color = "$text.primary",
				},
				ui.show(function(): boolean
					local _, second = M.lines(usage())
					return second ~= nil
				end, ui.text {
					function(): string
						local _, second = M.lines(usage())
						return second or ""
					end,
					id = "composer-context-left",
					tabular = true,
					text_size = "$font.size.sm",
					line_height = "$font.line.sm",
					color = "$text.tertiary",
				}),
			},
		},
	}
end

return M
