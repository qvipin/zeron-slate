local Style = require("@self/project_style")
local Icon = require("@self/icon")

export type Props = {
	preview: (() -> Style.Style)?,
	cropped: ((number) -> Node)?,
	label: (string | Message | () -> string?)?,
	hue: (string | () -> string?)?,
	size: number?,
	inside: Node?,
	src: (string | () -> string?)?,
	emoji: (string | () -> string?)?,
	project: (string | () -> string?)?,
}

local control = require("@self/control")

local function corner(size: number): string
	return if size >= 56 then "$radius.xl" elseif size >= 32 then "$radius.md" else "$radius.sm"
end

local EMOJI = 0.62
local EMOJI_SMALL = 0.8
local WASH = 0.22

local function read(v: (string | () -> string?)?): string?
	if type(v) == "function" then
		return v()
	end
	return v :: string?
end

local marks = require("@self/project_mark")
-- Plugins borrow Tile for unrelated UI, without access to account state.
local has_sessions, sessions = pcall(require, "@account/sessions")
local artwork = require("@self/project_art_cache")
type Project = marks.Copy & { git: boolean?, path: string?, device: string?, icon: any? }
local projects = ui.computed(function(): { [string]: Project }
	local result = {}
	if not has_sessions then return result end
	for _, p in sessions.projects:get() do result[p.id] = p end
	return result
end)
local project_marks = ui.computed(function(): { [string]: string }
	return if has_sessions then marks.assign(sessions.projects:get()) else {}
end)
-- Look up only mounted local Git projects, once per checkout. Defer
-- until Zeron has had a chance to supply its own artwork.
local function extra_art(props: Props): () -> artwork.Art?
	local function local_project(): Project?
		local id = read(props.project)
		local p = if id then projects:get()[id] else nil
		if not p or not p.git or not p.path or p.device ~= sessions.here:get() then return nil end
		if not props.preview and p.icon and (p.icon.image or p.icon.emoji) then return nil end
		if (read(props.src) or "") ~= "" or (read(props.emoji) or "") ~= "" then return nil end
		return p
	end
	-- (Which checkout it is, on its own: its caller's `src` and `project` may
	-- follow a whole list, and the search's wait would start again with it.)
	local held: Project? = nil
	local which = ui.computed(function(): string
		held = local_project()
		return if held then `{held.id}\0{held.path}` else ""
	end)
	ui.effect(function()
		local p = if which:get() ~= "" then held else nil
		if not p or artwork.searched(p) then return end
		ui.after(250, function()
			artwork.fetch(p)
		end)
	end)
	return function()
		local p = if which:get() ~= "" then held else nil
		return if p then artwork.get(p) else nil
	end
end

local function icon_ink(style: Style.Style?, hue: string?): string
	local dark = ui.theme.kind():find("dark", 1, true) ~= nil
	if style then
		local alpha = style.opacity or Style.default_opacity(style.background)
		if alpha >= 55 then
			if style.background == "solid" then return "$palette.gray.50" end
			if style.background == "dark" then dark = true end
			if style.background == "light" then dark = false end
		end
	end
	if not hue then return "$text.secondary" end
	return if dark then `$palette.{hue}.400` else `$palette.{hue}.700`
end

local function tile(props: Props, style: Style.Style?): Node
	local size = props.size or 18
	local radius = corner(size)
	local function artwork(): Node
		return ui.div {
			w = size,
			h = size,
			shrink = 0,
			rounded = radius,
			overflow = "hidden",
			ui.image {
				src = if type(props.src) == "function"
					then function(): string
						return (props.src :: () -> string?)() or ""
					end
					else props.src :: string,
				w_full = true,
				h_full = true,
				fit = "contain",
			},
		}
	end
	local function emoji(): Node
		local hue = props.hue
		return ui.div {
			w = size,
			h = size,
			shrink = 0,
			rounded = radius,
			overflow = "hidden",
			relative = true,
			items = "center",
			justify = "center",
			bg = if style then "#00000000" else "$zeron.secondary.bg",
			ui.div {
				absolute = true,
				left = 0,
				top = 0,
				w = size,
				h = size,
				bg = if type(hue) == "function"
					then function(): string
						local h = hue()
						return if h then `$palette.{h}.500` else "#00000000"
					end
					elseif hue then `$palette.{hue}.500`
					else "#00000000",
				opacity = if style then 0 else WASH,
			},
			ui.text {
				if type(props.emoji) == "function"
					then function(): string
						return (props.emoji :: () -> string?)() or ""
					end
					else props.emoji :: string,
				text_size = ui.raw(math.floor(size * (if size < 32 then EMOJI_SMALL else EMOJI) + 0.5), "an emoji's glyph, in proportion to its tile"),
				line_height = size,
				h = size,
				align = "center",
				aria_hidden = true,
			},
		}
	end
	local function hued(): Node
		local hue = props.hue
		-- Small project icons match across tabs, the sidebar and project pickers.
		-- Leave the layout box intact so the tab and card share an icon size.
		if props.project and not props.inside and (size <= 28 or style ~= nil) then
			local side = if size > 20 then size else math.min(size, 16)
			local art = extra_art(props)
			local function generated(): string
				local id = read(props.project)
				return (id and project_marks:get()[id]) or marks.draw(id or control.text(props.label) or "")
			end
			local function mark(path: string): Node
				return ui.svg {
					class = "project-mark", w = side, h = side, aria_hidden = true, tint = "currentColor",
					code = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" width="16" height="16"><path fill="currentColor" d="{path}"/></svg>`,
				}
			end
			return ui.div {
				w = size, h = size, shrink = 0, items = "center", justify = "center",
				color = function(): string
					return icon_ink(style, read(hue))
				end,
				ui.presence(function(): string
					local found = art()
					if found then return `art:{read(props.project) or ""}:{found.revision}` end
					return generated()
				end, function(path: string): Node
					if path:sub(1, 4) == "art:" then
						local found = art()
						if not found then return mark(generated()) end
						return ui.svg {
							class = "project-art", w = side, h = side, aria_hidden = true,
							code = found.svg, tint = if found.mono then (if style and style.background ~= "none" then "currentColor" else "$text.primary") else nil,
						}
					end
					return mark(path)
				end),
			}
		end
		local function initial(): string
			local name = control.text(props.label) or ""
			local first = string.match(name, "^" .. utf8.charpattern) or ""
			return string.upper(first)
		end
		return ui.div {
			w = size,
			h = size,
			shrink = 0,
			rounded = radius,
			bg = if type(hue) == "function"
				then function(): string
					local h = hue()
					return if h then `$palette.{h}.500` else "$zeron.secondary.bg"
				end
				elseif hue then `$palette.{hue}.500`
				else "$zeron.secondary.bg",
			color = if type(hue) == "function"
				then function(): string
					local h = hue()
					return if h then `$palette.{h}.50` else "$text.secondary"
				end
				elseif hue then `$palette.{hue}.50`
				else "$text.secondary",
			items = "center",
			justify = "center",
			props.inside or ui.text {
				if type(props.label) == "function" or control.is_message(props.label) then initial else initial(),
				text_size = if size >= 32
					then ui.raw(math.floor(size * 0.46 + 0.5), "a big tile's initial, in proportion to it")
					else "$font.size.xs",
				weight = "$font.weight.semibold",
			},
		}
	end
	local src, glyph = props.src, props.emoji
	if type(src) == "function" or type(glyph) == "function" then
		return ui.switch(function(): string
			local s, e = read(src), read(glyph)
			return if s and s ~= "" then "artwork" elseif e and e ~= "" then "emoji" else "hued"
		end, {
			artwork = if src then artwork() else ui.div {},
			emoji = if glyph then emoji() else ui.div {},
			hued = hued(),
		})
	end
	if src and src ~= "" then
		return artwork()
	end
	if glyph and glyph ~= "" then
		return emoji()
	end
	return hued()
end

-- Keep the original tile box for hit testing and the project-icon hook.
-- The dialog uses an unsaved draft, all other surfaces read the same style.
local function project_face(props: Props): Node
	local size = props.size or 18
	local function current(): Style.Style?
		if props.preview then return props.preview() end
		local id = read(props.project)
		local p = if id then projects:get()[id] else nil
		return if p then Style.get(p) else nil
	end
	return ui.presence(function(): string
		local style = current()
		if not style then return "" end
		return `{style.background}:{style.hue or read(props.hue) or ""}:{style.symbol or ""}:{style.letters or ""}:{style.size or 0}:{style.opacity or -1}`
	end, function(): Node
		local style = current()
		if not style then return tile(props) end
		local solid = style.background == "solid"
		local bare = style.background == "none"
		local hue = style.hue or read(props.hue) or "gray"
		local function ink(): string
			return icon_ink(style, hue)
		end
		local ratio = math.clamp(style.size or Style.default_size(style.background), 55, 100)
		local side = math.round(size * ratio / 100)
		local function content(): Node
			if style.symbol then
				return Icon { name = style.symbol :: Icon.Name, size = side, color = ink }
			elseif style.letters then
				local two = (utf8.len(style.letters) or 1) > 1
				return ui.text {
					style.letters, literal = true, aria_hidden = true,
					weight = "$font.weight.semibold", color = ink, line_height = size,
					text_size = ui.raw(math.round(size * (if two then 0.48 else 0.64) * ratio / Style.default_size(style.background)), "fit the project initials"),
				}
			end
			if props.cropped then
				return ui.div {
					w = side, h = side, relative = true, overflow = "hidden", rounded = corner(side),
					props.cropped(side),
				}
			end
			local inner = table.clone(props)
			inner.size = side
			return tile(inner, style)
		end
		return ui.div {
			class = `project-background-{style.background}`,
			w = size, h = size, shrink = 0, relative = true, items = "center", justify = "center",
			rounded = corner(size), overflow = "hidden",
			if not bare then ui.div {
				w = size, h = size, absolute = true, left = 0, top = 0,
				bg = if style.background == "light" then "#fafafa" elseif style.background == "dark" then "#141519"
					elseif solid then `$palette.{hue}.700` else `$palette.{hue}.500`,
				opacity = math.clamp(style.opacity or Style.default_opacity(style.background), 0, 100) / 100,
			} else nil,
			content(),
		}
	end, { w = size, h = size, shrink = 0 })
end

return function(props: Props): Node
	local project = props.project
	if project == nil then
		return tile(props)
	end
	local size = props.size or 18
	return ui.div {
		w = size,
		h = size,
		shrink = 0,
		provide = {
			project = if type(project) == "function"
				then ui.computed(function(): string?
					return (project :: () -> string?)()
				end)
				else project,
		},
		ui.div {
			class = "project-icon",
			w = size,
			h = size,
			shrink = 0,
			if props.inside then tile(props) else project_face(props),
		},
	}
end
