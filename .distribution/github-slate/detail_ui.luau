--!strict
-- The shared header, property rows and disclosure used by GitHub detail tabs.
local Icon = require("@ds/icon")
local FadeText = require("@ds/fade_text")
local Segmented = require("@ds/segmented")
local people = require("@ds/people")

local FACT_LABEL, FACT_LINE = 112, 20

local UTC_OFFSET = os.time() - os.time(os.date("!*t") :: any)
local function epoch(iso: string?): number?
	local y, mo, d, h, mi, se = string.match(iso or "", "^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
	if not y then
		return nil
	end
	local t = os.time({ year = tonumber(y) :: number, month = tonumber(mo) :: number, day = tonumber(d) :: number, hour = tonumber(h) :: number, min = tonumber(mi) :: number, sec = tonumber(se) :: number })
	return t + UTC_OFFSET
end

local function top_bar(id: string, label: string, tab: any, options: { any }, actions: Node, wrap: boolean?): Node
	return ui.row {
		id = id, w_full = true, min_h = 32, items = "center",
		justify = "between", flex_wrap = wrap, gap = if wrap then "$space.1" else "$space.3",
		ui.div {
			shrink = 0,
			Segmented { value = tab, label = label, tabs = true, options = options } :: any,
		},
		actions,
	}
end

local function fact_icon(name: string, ink: string?): Node
	return ui.div {
		shrink = 0,
		color = ink or "$text.tertiary",
		Icon { name = name :: any, size = 14 },
	}
end

local function fact(id: string, mark: Node, label: string, value: Node, on_click: (() -> ())?, disclosure: { label: string, expanded: () -> boolean }?, compact: boolean?): Node
	local props: { any } = {
		id = id,
		w_full = true,
		px = 0,
		py = if compact then "$zeron.space.hair" else "$space.1",
		gap = "$space.3",
		items = "start",
		ui.row {
			w = if compact then 92 else FACT_LABEL,
			h = FACT_LINE,
			shrink = 0,
			gap = "$space.2",
			items = "center",
			mark,
			ui.text { label, literal = true, text_size = "$font.size.md", line_height = FACT_LINE, color = "$text.tertiary" },
		},
		ui.row { grow = 1, min_w = 0, min_h = FACT_LINE, items = "center", value },
	}
	if on_click then
		props.bg = "#00000000"
		props.hover = { bg = "#00000000" }
		props.active = { bg = "#00000000" }
		props.cursor = "pointer"
		props.selectable = false
		props.label = if disclosure then disclosure.label else label
		props.expanded = if disclosure then disclosure.expanded else nil
		props.on_click = on_click
		return ui.button(props)
	end
	props.role = "group"
	props.label = label
	return ui.row(props)
end

local function value_text(text: string, ink: string?): Node
	return ui.text { text, literal = true, text_size = "$font.size.md", color = ink or "$text.primary", tabular = true }
end

local function title_block(id: string, label: string, title: string, author: people.Who, when: string?, state: string, compact: boolean?): Node
	local meta: { any } = { gap = "$zeron.space.tight", items = "center", flex_wrap = true, min_w = 0 }
	if compact then
		-- Leave the status readable even with a long login in a narrow tab.
		meta.w_full = true
		meta.flex_wrap = false
		table.insert(meta, people.face(author, 16))
		table.insert(meta, FadeText {
			author.name, literal = true, tooltip = author.name, min_w = 0, shrink = 1,
			text_size = "$font.size.sm", weight = "$font.weight.medium", color = "$text.primary",
		})
	else
		table.insert(meta, people.Person { id = author.id, name = author.name, src = author.src, size = 16 } :: any)
	end
	local function dot(): Node
		return ui.text { "·", literal = true, text_size = "$font.size.md", color = "$text.tertiary" }
	end
	if when then
		table.insert(meta, dot())
		table.insert(meta, value_text(when, "$text.tertiary"))
	end
	table.insert(meta, dot())
	table.insert(meta, value_text(state, "$text.tertiary"))
	return ui.column {
		id = id,
		w_full = true,
		gap = "$space.2",
		role = "group",
		label = label,
		ui.text {
			title,
			literal = true,
			heading = 1,
			wrap = true,
			w_full = true,
			text_size = "$font.size.xl",
			line_height = "$font.line.xl",
			weight = "$font.weight.semibold",
			color = "$text.primary",
		},
		ui.row(meta),
	}
end

local function summary(title: Node, facts: Node, description: Node, compact: boolean?): Node
	return ui.column {
		w_full = true,
		gap = if compact then "$zeron.space.snug" else "$space.4",
		title,
		facts,
		ui.div { w_full = true, h = 1, shrink = 0, bg = "$border.subtle" },
		description,
	}
end

local function section(id: string, title: string, trail: Node?, is_open: () -> boolean, set_open: (boolean) -> (), body: () -> Node): Node
	return ui.column {
		id = id,
		w_full = true,
		ui.button {
			w_full = true,
			h = 32,
			p = 0,
			gap = "$zeron.space.tight",
			items = "center",
			bg = "#00000000",
			hover = { bg = "#00000000" },
			active = { bg = "#00000000" },
			color = "$text.tertiary",
			cursor = "pointer",
			selectable = false,
			label = title,
			expanded = is_open,
			on_click = function()
				set_open(not is_open())
			end,
			ui.text { title, literal = true, text_size = "$font.size.lg", line_height = "$font.line.lg", weight = "$font.weight.medium", color = "$text.primary" },
			ui.div {
				shrink = 0,
				color = "$text.tertiary",
				Icon {
					name = function(): any
						return if is_open() then "alt-arrow-down" else "alt-arrow-right"
					end,
					size = 14,
				},
			},
			ui.div { grow = 1 },
			trail,
		},
		ui.show(is_open, function(): Node
			return ui.column { w_full = true, pt = "$space.1", pb = "$space.2", body() }
		end),
	}
end

local HEADINGS: { [string]: { h1: { size: number, line: number }, h2: { size: number, line: number }, h3: { size: number, line: number } } } = {
	md = { h1 = { size = 17, line = 24 }, h2 = { size = 15, line = 22 }, h3 = { size = 13, line = 20 } },
	sm = { h1 = { size = 15, line = 22 }, h2 = { size = 13, line = 20 }, h3 = { size = 12, line = 18 } },
}

local function prose(size: ("md" | "sm")?, ...: Node): Node
	local h = if size then HEADINGS[size] else nil
	return ui.column {
		w_full = true,
		min_w = 0,
		gap = "$space.3",
		theme = if size and h
			then { zeron = { prose = { size = `\{font.size.{size}\}`, line = `\{font.line.{size}\}`, h1 = h.h1, h2 = h.h2, h3 = h.h3 } } }
			else nil,
		...,
	}
end

return {
	prose = prose,
	epoch = epoch,
	top_bar = top_bar,
	fact = fact,
	fact_icon = fact_icon,
	value_text = value_text,
	title_block = title_block,
	section = section,
	summary = summary,
	label_width = FACT_LABEL,
	line_height = FACT_LINE,
}
