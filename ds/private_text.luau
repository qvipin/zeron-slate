local CardSeed = require("@self/card_seed")
local FadeText = require("@self/fade_text")
local Tooltip = require("@self/tooltip")
local locale = require("@self/locale")
local look = require("@self/look")
local motion = require("@self/motion")

local M = {}

M.hidden = ui.persist("private_text_hidden", true)

local ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789"
local KEEP = "[@%.%-_+]"
local STEP = 0x9e3779b9
local TWO_32 = 0x100000000

function M.stand_in(value: string): string
	local seed = CardSeed.hash(value)
	local out = table.create(#value)
	local n = #ALPHABET
	local place = 0
	for ch in string.gmatch(value, utf8.charpattern) do
		place += 1
		if string.find(ch, KEEP) then
			table.insert(out, ch)
		else
			local h = CardSeed.mix((seed + place * STEP) % TWO_32)
			local at = (h % n) + 1
			table.insert(out, string.sub(ALPHABET, at, at))
		end
	end
	return table.concat(out)
end

local BLUR = 3
-- Slate: how long the pointer rests on a blurred address before it shows, so
-- one passing over (or a list sliding under it) gives nothing away. Then how
-- long it takes to come into focus, and to go out of it.
local DWELL, FOCUS = 90, 140

-- What a cut address fades out over, as FadeText's does.
local FADE = 24

local TEXT = { text_size = true, line_height = true, weight = true, color = true, font = true, align = true, letter_spacing = true }

-- Slate: a token as the window shows it. The text size and the font chosen in
-- Appearance are set over the theme, which `ui.theme.get` alone doesn't see.
local function resolved(given: any): any
	if type(given) ~= "string" or string.sub(given, 1, 1) ~= "$" then
		return given
	end
	local name = string.sub(given, 2)
	if name == "font.sans" and look.interface_font:get() ~= "" then
		return look.interface_font:get()
	end
	local sized = look.text_theme()
	return if sized and sized[name] ~= nil then sized[name] else ui.theme.get(name)
end

-- Slate: the stand-in, set to its address's own width. Showing the address
-- then moves nothing, least of all out from under the pointer that asked.
local function width_of(props: Props, text: string): number
	return ui.measure_text(text, {
		size = tonumber(resolved(props.text_size or "$font.size.md")),
		weight = tonumber(resolved(props.weight)),
		font = resolved(props.font or "$font.sans"),
	}).w
end
local function fit(props: Props, value: string, stand_in: string): number
	local n = utf8.len(value) or 0
	return if n == 0 then 0 else (width_of(props, value) - width_of(props, stand_in)) / n
end

export type Props = {
	[number]: any,
	truncate: boolean?,
	reveal: boolean?,
	text_size: any?,
	line_height: any?,
	weight: any?,
	color: any?,
	font: string?,
	name: (string | Message)?,
	grow: number?,
	shrink: number?,
	min_w: any?,
	max_w: any?,
}

local function text_of(props: Props, content: () -> string): Node
	local p: { [any]: any } = { content }
	for k, v in props :: any do
		if TEXT[k] then
			p[k] = v
		end
	end
	if props.truncate then
		p.grow = 1
		p.min_w = 0
		return FadeText(p)
	end
	return ui.text(p)
end

local function box_of(props: Props): { [any]: any }
	local p: { [any]: any } = {}
	for k, v in props :: any do
		if type(k) == "string" and not TEXT[k] and k ~= "truncate" and k ~= "name" and k ~= "reveal" then
			p[k] = v
		end
	end
	p.min_w = p.min_w or 0
	return p
end

-- Slate: the address in the room it has, faded where it's cut. Only one cut
-- as laid out has the whole of it in a tooltip: over one that fits, that only
-- covered the row above with the same words.
local function in_room(props: Props, value: () -> string): Node
	local clip, line = ui.ref(), ui.ref()
	local function cut(): boolean
		return (line.width or 0) > (clip.width or 0) + 0.5
	end
	local text: { [any]: any } = { value, ref = line, shrink = 0, literal = true }
	for k, v in props :: any do
		if TEXT[k] then
			text[k] = v
		end
	end
	return ui.row {
		ref = clip,
		relative = true,
		grow = 1,
		min_w = 0,
		items = "center",
		ui.row {
			grow = 1,
			min_w = 0,
			items = "center",
			overflow = "hidden",
			fade_x = function()
				return { 0, if cut() then FADE else 0 }
			end,
			ui.text(text),
		},
		ui.show(cut, ui.div {
			absolute = true,
			left = 0,
			right = 0,
			top = 0,
			bottom = 0,
			-- (Over the text, so it's this the pointer is on.)
			cursor = if props.reveal ~= false then "pointer" else nil,
			tooltip = Tooltip { value },
		}),
	}
end

-- Slate: what a blurred address is drawn as: its stand-in, in its room.
local function stand_in_of(props: Props, value: () -> string): Node
	local masked = table.clone(props) :: any
	masked.truncate = nil
	masked.letter_spacing = function(): number
		local v = value()
		return fit(props, v, M.stand_in(v))
	end
	local function words(): string
		return M.stand_in(value())
	end
	if not props.truncate then
		return ui.div { selectable = false, aria_hidden = true, min_w = 0, text_of(masked, words) }
	end
	-- Too long for its room, it's the letters that do fit, set to fill it: cut
	-- or faded, a blurred line's end is never where a shorter one's is. (The
	-- whole of it, unseen, is what takes the room.)
	local clip = ui.ref()
	local function fits(): (string, number)
		local v = value()
		local all = M.stand_in(v)
		local room, width = clip.width or 0, width_of(props, v)
		if room <= 0 or width <= room + 0.5 then
			return all, fit(props, v, all)
		end
		local n = math.max(1, math.floor((utf8.len(all) or 1) * room / width))
		local part = string.sub(all, 1, (utf8.offset(all, n + 1) or #all + 1) - 1)
		return part, (room - width_of(props, part)) / n
	end
	local seen = table.clone(masked)
	seen.letter_spacing = function(): number
		local _, spacing = fits()
		return spacing
	end
	return ui.row {
		ref = clip,
		selectable = false,
		aria_hidden = true,
		relative = true,
		min_w = 0,
		grow = 1,
		ui.div { min_w = 0, overflow = "hidden", opacity = 0, text_of(masked, words) },
		ui.div {
			absolute = true,
			left = 0,
			top = 0,
			text_of(seen, function(): string
				return (fits())
			end),
		},
	}
end

local Hidden = ui.component(function(p: { props: Props, value: () -> string }): Node
	local props, value = p.props, p.value
	-- Slate: a click keeps the address shown; the pointer resting on it shows
	-- it for as long as it stays, wherever a click means something else too.
	local shown = ui.use_state(false)
	local near = ui.use_state(false)
	-- Hidden by a click, it stays so until the pointer has left and come back.
	local spent = false
	local cancel: (() -> ())? = nil
	local function settle()
		if cancel then
			cancel()
			cancel = nil
		end
	end
	local function toggle()
		settle()
		if shown:peek() then
			near:set(false)
		end
		shown:set(not shown:peek())
	end
	-- One blur, over whichever of the two is drawn: the stand-in at rest, the
	-- address itself from the moment it starts to clear until it's as blurred
	-- again. They change places only fully blurred, where they look the same.
	local blur, real = ui.use_state(BLUR), ui.use_state(false)
	local easing: any = nil
	local function open(): boolean
		return shown:get() or near:get()
	end
	local function focus(on: boolean, at_once: boolean?)
		if easing then
			easing:cancel()
			easing = nil
		end
		if on then
			real:set(true)
		end
		if at_once or motion.reduced_now() then
			blur:set(if on then 0 else BLUR)
			real:set(on)
			return
		end
		easing = anime.animate(blur, {
			value = if on then 0 else BLUR,
			duration = FOCUS,
			ease = "outCubic",
			onComplete = function()
				if not on and not (shown:peek() or near:peek()) then
					real:set(false)
				end
			end,
		})
	end
	ui.on_cleanup(function()
		settle()
		if easing then
			easing:cancel()
		end
	end)
	-- Another address in its place (a tab's, an account's) starts blurred, with
	-- none of the last one's clearing: it was the last one that was asked for.
	local was, was_open = value(), false
	ui.effect(function()
		local now, now_open = value(), open()
		if now ~= was then
			was, was_open = now, false
			settle()
			near:set(false)
			shown:set(false)
			focus(false, true)
		elseif now_open ~= was_open then
			was_open = now_open
			focus(now_open)
		end
	end)
	local box = box_of(props)
	box.items = "center"
	box.on_hover = function(inside: boolean)
		settle()
		if not inside then
			spent = false
			near:set(false)
		elseif not spent then
			cancel = ui.after(DWELL, function()
				cancel = nil
				near:set(true)
			end)
		end
	end
	if props.reveal ~= false then
		box.role = "switch"
		box.label = props.name or locale.t("ds.private_text.show_email")
		box.checked = function(): boolean
			return shown:get()
		end
		box.focusable = true
		box.cursor = "pointer"
		box.on_click = function()
			spent = shown:peek()
			toggle()
		end
		box.on_key = function(e: any): boolean
			if e.key == "Enter" or e.key == " " then
				toggle()
				return true
			end
			return false
		end
		box.focus = { outline = "$zeron.focus.width", outline_color = "$zeron.focus.ring", outline_offset = ui.raw(2, "the ring clear of the text's own ink") }
	end
	table.insert(box, ui.div {
		blur = blur,
		min_w = 0,
		grow = if props.truncate then 1 else nil,
		ui.presence(function(): boolean
			return real:get()
		end, function(is_real: boolean): Node
			if is_real then
				return if props.truncate then in_room(props, value) else text_of(props, value)
			end
			return stand_in_of(props, value)
		end, { min_w = 0 }),
	})
	return ui.row(box)
end)

function M.Text(props: Props): Node
	local given: any = props[1]
	local function value(): string
		if type(given) == "function" then
			return (given :: () -> string?)() or ""
		end
		return (given :: string?) or ""
	end
	return ui.presence(function(): boolean
		return M.hidden:get()
	end, function(hidden: boolean): Node
		if hidden then
			return Hidden { props = props, value = value }
		end
		local box = box_of(props)
		table.insert(box, text_of(props, value))
		return ui.row(box)
	end, { min_w = 0 })
end

return setmetatable(M, {
	__call = function(_: any, props: Props): Node
		return M.Text(props)
	end,
})
