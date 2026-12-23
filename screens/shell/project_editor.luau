-- Edit project: a project's name and its icon, from its header's right click (the sidebar's "Edit project…").

local ds = require("@ds")
local sessions = require("@account/sessions")
local projects = require("@account/projects")
local look = require("@app/screens/shell/project_look")
local locale = require("@ds/locale")

local Style = require("@ds/project_style")
local artwork = require("@ds/project_art_cache")
local Icon = require("@ds/icon")
local M = {}
local background = ui.state("slate_edit_background", "none")
local icon_size = ui.state("slate_edit_size", 100)
local opacity = ui.state("slate_edit_opacity", 100)
local previous = "none"
ui.effect(function()
	local next_bg = background:get()
	if previous ~= next_bg then
		if icon_size:peek() == Style.default_size(previous) then icon_size:set(Style.default_size(next_bg)) end
		opacity:set(Style.default_opacity(next_bg))
		previous = next_bg
	end
end)
local symbol = ui.state("slate_edit_symbol", "folder")
local letters = ui.state("slate_edit_letters", "")

type Picture = { path: string, w: number, h: number }
local open = ui.state("project_edit_open", false)
local editing = ui.state("project_edit_id", nil :: string?)
local also = ui.state("project_edit_also", {} :: { string })
local name = ui.state("project_edit_name", "")
local kind = ui.state("project_edit_kind", "default")
local emoji = ui.state("project_edit_emoji", nil :: string?)
local hue = ui.state("project_edit_hue", nil :: string?)
local image = ui.state("project_edit_image", nil :: string?)
local picture = ui.state("project_edit_picture", nil :: Picture?)
local zoom = ui.state("project_edit_zoom", 1)
local centre = ui.state("project_edit_centre", { x = 0.5, y = 0.5 })
local busy = ui.state("project_edit_busy", false)
local failed = ui.state("project_edit_failed", nil :: string?)
local unnamed = ui.state("project_edit_unnamed", false)
local dropping = ui.state("project_edit_dropping", false)
local uploaded = ui.state("project_edit_uploaded", nil :: string?)
ui.effect(function()
	if open:get() then
		return
	end
	local url = uploaded:peek()
	if url then
		uploaded:set(nil)
		projects.forget_icon(url)
	end
end)
local recents = ui.persist("project_edit_emoji_recents", {} :: { string })
local tone = ui.persist("project_edit_emoji_tone", 0)

local PREVIEW = 52
local VIEW = 184
local STAGE_H = 232
local SWATCH = 16
local RING = 22
local LABEL_W = 80

local function project(): sessions.Project?
	local id = editing:get()
	for _, p in sessions.projects:get() do
		if p.id == id then
			return p
		end
	end
	return nil
end

local reload_state = ui.state("slate_favicon_reload", "")
local request = 0

local function reload()
	local p = project()
	if not p or busy:peek() or reload_state:peek() == "loading" then return end
	request += 1
	local mine = request
	reload_state:set("loading")
	look.reload(p, function(result: string)
		if mine == request and editing:peek() == p.id then
			reload_state:set(result)
		end
	end)
end

local function shown_hue(): string
	local h = hue:get()
	if h then
		return h
	end
	local id = editing:get()
	return if id then look.hue(id) else "violet"
end

local function monogram(): string
	return string.upper((letters:get():gsub("%s+", "")))
end

local function invalid(): boolean
	if kind:get() == "letters" then
		local length = utf8.len(monogram()) or 0
		return length < 1 or length > 2
	end
	return (kind:get() == "emoji" and not emoji:get())
		or (kind:get() == "image" and not (picture:get() or image:get()))
end

local function draft(): Style.Style
	local k = kind:get()
	return {
		symbol = if k == "symbol" then symbol:get() else nil,
		letters = if k == "letters" then (if invalid() then Style.initials(name:get()) else monogram()) else nil,
		background = background:get(),
		size = if icon_size:get() ~= Style.default_size(background:get()) then icon_size:get() else nil,
		opacity = if background:get() ~= "none" and opacity:get() ~= Style.default_opacity(background:get()) then opacity:get() else nil,
		hue = shown_hue(),
	}
end

local function reset()
	ui.batch(function()
		kind:set("default")
		if reload_state:peek() ~= "loading" then reload_state:set("") end
		hue:set(nil)
		background:set("none")
		icon_size:set(100)
		opacity:set(100)
		failed:set(nil)
	end)
end

function M.open(id: string, start: { [string]: any }?, others: { string }?)
	local p: sessions.Project? = nil
	for _, q in sessions.now:peek().projects do
		if q.id == id then
			p = q
		end
	end
	if not p then
		return
	end
	local icon = p.icon or {}
	local style = Style.get(p)
	ui.batch(function()
		request += 1
		reload_state:set("")
		editing:set(id)
		also:set(others or {})
		name:set(p.name)
		emoji:set(icon.emoji)
		image:set(icon.image)
		hue:set(if style and style.hue then style.hue else icon.hue)
		previous = if style then style.background elseif icon.emoji then "tint" else "none"
		background:set(previous)
		icon_size:set(if style and style.size then style.size else Style.default_size(previous))
		opacity:set(if style and style.opacity then style.opacity else Style.default_opacity(previous))
		symbol:set(if style and style.symbol then style.symbol else "folder")
		letters:set(if style and style.letters then style.letters else Style.initials(p.name))
		picture:set(nil)
		zoom:set(1)
		centre:set({ x = 0.5, y = 0.5 })
		kind:set(if style and style.symbol then "symbol" elseif style and style.letters then "letters"
			elseif icon.image then "image" elseif icon.emoji then "emoji" else "default")
		busy:set(false)
		failed:set(nil)
		unnamed:set(false)
		dropping:set(false)
		if start then
			kind:set(start.kind or kind:peek())
			emoji:set(start.emoji or emoji:peek())
			hue:set(start.hue or hue:peek())
			picture:set(start.picture)
			zoom:set(start.zoom or 1)
			centre:set(start.centre or { x = 0.5, y = 0.5 })
		end
		open:set(true)
	end)
end

local function take(path: string)
	failed:set(nil)
	projects.picture_size(path):after(function(size: any)
		ui.batch(function()
			picture:set({ path = path, w = math.max(1, size.w), h = math.max(1, size.h) })
			zoom:set(1)
			centre:set({ x = 0.5, y = 0.5 })
			kind:set("image")
		end)
	end, function()
		failed:set("open")
	end)
end

local function choose()
	ui.open_files({
		title = ui.t("shell.sidebar.project.edit.choose"):get(),
		filters = { { ui.t("shell.sidebar.project.edit.kind.image"):get(), { "png", "jpg", "jpeg" } } },
	}):after(function(files: { File })
		local f = files[1]
		if f then
			take(f.path)
		end
	end)
end

local function dropped(files: { any })
	dropping:set(false)
	for _, f in files do
		local path = if type(f) == "table" then f.path else f
		if type(path) == "string" and (string.match(string.lower(path), "%.png$") or string.match(string.lower(path), "%.jpe?g$")) then
			take(path)
			return
		end
	end
	failed:set("open")
end

local function scale(side: number): number
	local px = picture:get()
	if not px then
		return 1
	end
	return side * zoom:get() / math.min(px.w, px.h)
end
local function placed(x: number, y: number): (number, number)
	local px = picture:peek()
	if not px then
		return 0.5, 0.5
	end
	local k = zoom:peek() / math.min(px.w, px.h)
	local hx = 1 / (2 * px.w * k)
	local hy = 1 / (2 * px.h * k)
	return math.clamp(x, hx, 1 - hx), math.clamp(y, hy, 1 - hy)
end
local function settle()
	local c = centre:peek()
	local x, y = placed(c.x, c.y)
	centre:set({ x = x, y = y })
end
local function crop(): { x: number, y: number, side: number }
	local px = picture:peek() :: Picture
	local c = centre:peek()
	local side = math.min(px.w, px.h) / zoom:peek()
	return { x = c.x * px.w - side / 2, y = c.y * px.h - side / 2, side = side }
end

local function placed_picture(side: number): Node
	return ui.image {
		src = function(): string
			local px = picture:get()
			return if px then px.path else ""
		end,
		absolute = true,
		left = function(): number
			local px = picture:get()
			return if px then side / 2 - centre:get().x * px.w * scale(side) else 0
		end,
		top = function(): number
			local px = picture:get()
			return if px then side / 2 - centre:get().y * px.h * scale(side) else 0
		end,
		w = function(): number
			local px = picture:get()
			return if px then px.w * scale(side) else 0
		end,
		h = function(): number
			local px = picture:get()
			return if px then px.h * scale(side) else 0
		end,
		aria_hidden = true,
	}
end

local function corner(side: number): number
	local r = ui.theme.get("radius.xl") :: number
	return math.floor(r * side / PREVIEW + 0.5)
end

local function head(): Node
	local function tile(): Node
		return ui.switch(function(): string
			return if kind:get() == "image" and picture:get() then "placing" else "tile"
		end, {
			placing = ds.Tile {
				size = PREVIEW, project = function() return editing:get() end,
				preview = draft, cropped = placed_picture,
			},
			tile = ds.Tile {
				size = PREVIEW,
				project = function() return editing:get() end,
				preview = draft,
				label = function(): string?
					return name:get()
				end,
				hue = shown_hue,
				emoji = function(): string?
					return if kind:get() == "emoji" then emoji:get() else nil
				end,
				src = function(): string?
					local k = kind:get()
					if k == "image" then
						return look.file(image:get())
					elseif k == "default" then
						local p = project()
						return if p then look.artwork(p) else nil
					end
					return nil
				end,
			},
		})
	end
	local function where(): string
		local p = project()
		if not p then
			return ""
		end
		local device = ""
		for _, d in sessions.devices:get() do
			if d.id == p.device then
				device = d.name
			end
		end
		return if device ~= "" then `{device} · {p.path}` else p.path
	end
	return ui.row {
		w_full = true,
		gap = "$space.4",
		items = "center",
		ui.div {
			id = "project-edit-preview",
			role = "img",
			label = ui.t("shell.sidebar.project.edit.preview"),
			shrink = 0,
			rounded = "$radius.xl",
			outline = function(): number
				return if dropping:get() then 2 else 0
			end,
			outline_offset = 3,
			outline_color = "$accent",
			tile(),
		},
		ui.column {
			grow = 1,
			min_w = 0,
			gap = "$space.1",
			ds.TextField {
				value = name,
				name = ui.t("shell.sidebar.project.edit.name"),
				placeholder = function(): string
					return ui.t("shell.sidebar.project.edit.name"):get()
				end,
				error = function(): string?
					return if unnamed:get() then ui.t("shell.sidebar.project.edit.name_empty"):get() else nil
				end,
				select_on_focus = true,
				w_full = true,
			},
			ui.text { where, text_size = "$font.size.xs", color = "$text.secondary", truncate = true, literal = true, w_full = true },
		},
	}
end

local function colours(): Node
	local swatches: { Node } = {}
	for _, h in look.HUES do
		local function chosen(): boolean
			return shown_hue() == h
		end
		table.insert(
			swatches,
			ui.button {
				label = ui.t(`shell.sidebar.project.edit.hue.{h}`),
				tooltip = locale.s(`shell.sidebar.project.edit.hue.{h}`),
				role = "radio",
				checked = chosen,
				w = RING,
				h = RING,
				px = 0,
				py = 0,
				shrink = 0,
				rounded = "$radius.full",
				items = "center",
				justify = "center",
				bg = "#00000000",
				border = 2,
				border_color = function(): string
					return if chosen() then "$text.primary" else "#00000000"
				end,
				cursor = "pointer",
				hover = { border_color = "$border" },
				focus = { outline = 1, outline_offset = 1, outline_color = "$focus.ring" },
				on_click = function()
					local id = editing:peek()
					hue:set(if id and look.hue(id) == h then nil else h)
				end,
				ui.div { w = SWATCH, h = SWATCH, rounded = "$radius.full", bg = `$palette.{h}.500` },
			}
		)
	end
	return ui.row {
		w_full = true,
		h = 28,
		items = "center",
		gap = "$space.3",
		ui.text { ui.t("shell.sidebar.project.edit.color"), text_size = "$font.size.sm", color = "$text.secondary", w = LABEL_W, shrink = 0 },
		ui.row { role = "radiogroup", label = ui.t("shell.sidebar.project.edit.color"), grow = 1, min_w = 0, justify = "between", items = "center", table.unpack(swatches) },
	}
end

local function symbol_panel(): Node
	local options = {
		{ "folder", "Folder" }, { "folder-with-files", "Files" }, { "file-code", "Code" }, { "terminal", "Terminal" },
		{ "git-branch", "Branch" }, { "pull-request", "Pull request" }, { "worktree", "Worktree" }, { "action-build", "Build" },
		{ "global", "Globe" }, { "cloud", "Cloud" }, { "keyboard", "Keyboard" }, { "monitor", "Desktop" },
		{ "bot", "Bot" }, { "widget", "Grid" }, { "palette", "Palette" }, { "pen", "Pen" },
		{ "document", "Document" }, { "checklist", "Checklist" }, { "calendar", "Calendar" }, { "tag", "Tag" },
		{ "inbox", "Inbox" }, { "chat-round-line", "Message" }, { "users-group-rounded", "Team" }, { "shield-check", "Shield" },
		{ "star", "Star" }, { "heart-angle", "Heart" }, { "flag", "Flag" }, { "leaf", "Leaf" },
		{ "moon", "Moon" }, { "sun", "Sun" }, { "lightbulb-minimalistic", "Idea" }, { "fast-tier", "Lightning" },
	}
	local rows: { Node } = {}
	for first = 1, #options, 8 do
		local buttons: { Node } = {}
		for n = first, first + 7 do
			local key, label = options[n][1], options[n][2]
			local function picked(): boolean return symbol:get() == key end
			table.insert(buttons, ui.button {
				role = "radio", label = label, tooltip = label, checked = picked,
				grow = 1, basis = 0, min_w = 0, h = 34, rounded = "$radius.md",
				items = "center", justify = "center", cursor = "pointer",
				bg = function() return if picked() then "$pressed" else "#00000000" end,
				color = function() return if picked() then "$text.primary" else "$text.secondary" end,
				hover = { bg = "$hover", color = "$text.primary" },
				focus = { outline = 1, outline_offset = -1, outline_color = "$focus.ring" },
				on_click = function() symbol:set(key) end,
				Icon { name = key :: Icon.Name, size = 17, glyph_stroke = true },
			})
		end
		table.insert(rows, ui.row { w_full = true, gap = "$space.1", table.unpack(buttons) })
	end
	return ui.column {
		role = "radiogroup", label = "Symbols", id = "project-symbols",
		w_full = true, gap = "$space.1", p = "$space.1", rounded = "$radius.lg", bg = "$surface.sunken",
		table.unpack(rows),
	}
end

local function letters_panel(): Node
	return ds.TextField {
		value = letters, label = "Initials", placeholder = "One or two characters",
		w_full = true, select_on_focus = true,
		error = function()
			return if kind:get() == "letters" and invalid() then "Enter one or two characters" else nil
		end,
	}
end

local function automatic(): Node
	local function source(): string
		local state = reload_state:get()
		if state == "loading" then return "Looking for artwork…" end
		if state == "error" then return "Couldn’t reload. Try again." end
		if state == "found" then return "Favicon refreshed" end
		if state == "kept" then return "Restart Zeron to update it" end
		if state == "missing" then return "No favicon found" end
		local p = project()
		if p and (look.artwork(p) or artwork.get(p)) then return "Repository artwork" end
		return "Generated icon"
	end
	return ui.row {
		w_full = true, items = "center", gap = "$space.2",
		ui.text { source, id = "project-favicon-source", grow = 1, min_w = 0, truncate = true,
			text_size = "$font.size.sm", color = "$text.secondary" },
		ds.Button {
			id = "project-reload-favicon", label = "Reload favicon",
			tone = "secondary", size = "sm", on_click = reload,
			busy = function() return reload_state:get() == "loading" end,
			Icon { name = "refresh", size = 13 }, "Reload favicon",
		},
	}
end

local function percentage(label: string, value: State<number>, minimum: number): Node
	local function format(n: number): string return `{math.round(n)}%` end
	return ui.row {
		w_full = true, h = 22, items = "center", gap = "$space.3",
		ui.text { label, text_size = "$font.size.sm", color = "$text.secondary", w = LABEL_W, shrink = 0 },
		ds.Slider { label = label, value = value, min = minimum, max = 100, step = 1, grow = 1, format = format },
	}
end

local function appearance(): Node
	return ui.column {
		w_full = true, gap = "$space.3",
		ui.row {
			w_full = true, items = "center", gap = "$space.3",
			ui.text { "Background", text_size = "$font.size.sm", color = "$text.secondary", w = LABEL_W, shrink = 0 },
			ui.div { grow = 1, min_w = 0, ds.Segmented {
				id = "project-background", label = "Background", value = background, fill = true,
				options = {
					{ value = "none", label = "None" },
					{ value = "tint", label = "Tint" },
					{ value = "solid", label = "Solid" },
					{ value = "light", label = "Light" },
					{ value = "dark", label = "Dark" },
				},
			} },
		},
		colours(),
		ui.show(function(): boolean return background:get() ~= "none" end, percentage("Opacity", opacity, 0)),
		percentage("Icon size", icon_size, 55),
	}
end

local function emoji_panel(): Node
	local EmojiPicker = require("@ds/emoji_picker")
	return ui.column {
		w_full = true,
		gap = "$space.3",
		EmojiPicker {
			id = "project-edit-emoji",
			value = emoji,
			recents = recents,
			tone = tone,
			columns = 10,
			height = 196,
			on_pick = function(e: string)
				emoji:set(e)
			end,
		},
	}
end

local function image_panel(): Node
	local from: { x: number, y: number, cx: number, cy: number }? = nil
	local stage_w = ui.state("project_edit_stage_w", 420)
	local function inset(): number
		return (stage_w:get() - VIEW) / 2
	end
	local placing = ui.div {
		id = "project-edit-crop",
		w_full = true,
		h = STAGE_H,
		relative = true,
		overflow = "hidden",
		rounded = "$radius.lg",
		bg = "$surface.sunken",
		cursor = "grab",
		role = "img",
		label = ui.t("shell.sidebar.project.edit.crop"),
		on_resize = function(size)
			if math.abs(stage_w:peek() - size.w) >= 0.5 then
				stage_w:set(size.w)
			end
		end,
		on_press = function(e: PointerEvent)
			local c = centre:peek()
			from = { x = e.x, y = e.y, cx = c.x, cy = c.y }
		end,
		on_pointer_move = function(e: PointerEvent)
			local f = from
			local px = picture:peek()
			if not f or not px then
				return
			end
			local k = VIEW * zoom:peek() / math.min(px.w, px.h)
			local x, y = placed(f.cx - (e.x - f.x) / (px.w * k), f.cy - (e.y - f.y) / (px.h * k))
			centre:set({ x = x, y = y })
		end,
		on_release = function()
			from = nil
		end,
		on_wheel = function(e: any): boolean
			zoom:set(math.clamp(zoom:peek() - (e.dy or 0) * 0.005, 1, 4))
			settle()
			return true
		end,
		ui.div {
			absolute = true,
			left = function(): number
				return inset()
			end,
			top = (STAGE_H - VIEW) / 2,
			w = VIEW,
			h = VIEW,
			opacity = 0.32,
			placed_picture(VIEW),
		},
		ui.div {
			absolute = true,
			left = function(): number
				return inset()
			end,
			top = (STAGE_H - VIEW) / 2,
			w = VIEW,
			h = VIEW,
			overflow = "hidden",
			rounded = ui.raw(corner(VIEW), "the tile's own corner, in proportion at the crop's size"),
			border = 1,
			border_color = "$border",
			placed_picture(VIEW),
		},
	}
	local placing_panel = ui.column {
		w_full = true,
		gap = "$space.3",
		placing,
		ui.row {
			w_full = true,
			items = "center",
			gap = "$space.3",
			ds.Icon { name = "gallery", size = 14 },
			ds.Slider { value = zoom, min = 1, max = 4, step = 0.01, label = ui.t("shell.sidebar.project.edit.zoom"), grow = 1, on_change = settle },
			ds.Button { ui.t("shell.sidebar.project.edit.replace") :: any, tone = "secondary", size = "sm", on_click = choose },
		},
	}
	local kept = ui.column {
		w_full = true,
		gap = "$space.3",
		ui.div {
			w_full = true,
			h = STAGE_H,
			rounded = "$radius.lg",
			bg = "$surface.sunken",
			items = "center",
			justify = "center",
			ui.div {
				w = VIEW,
				h = VIEW,
				overflow = "hidden",
				rounded = ui.raw(corner(VIEW), "the tile's own corner, in proportion at the crop's size"),
				ui.image {
					src = function(): string
						return look.file(image:get()) or ""
					end,
					w_full = true,
					h_full = true,
					fit = "cover",
				},
			},
		},
		ui.row {
			w_full = true,
			justify = "end",
			ds.Button { ui.t("shell.sidebar.project.edit.replace") :: any, tone = "secondary", size = "sm", on_click = choose },
		},
	}
	local empty = ui.column {
		id = "project-edit-drop",
		w_full = true,
		h = STAGE_H,
		rounded = "$radius.lg",
		bg = function(): string
			return if dropping:get() then "$hover" else "$surface.sunken"
		end,
		border = 1,
		border_color = function(): string
			return if dropping:get() then "$accent" else "$zeron.well.edge"
		end,
		items = "center",
		justify = "center",
		gap = "$space.2",
		ui.div { color = "$text.tertiary", pb = "$space.1", ds.Icon { name = "upload-minimalistic", size = 24 } },
		ui.text {
			function(): string
				return if dropping:get()
					then ui.t("shell.sidebar.project.edit.drop_release"):get()
					else ui.t("shell.sidebar.project.edit.drop"):get()
			end,
			text_size = "$font.size.md",
			color = "$text.secondary",
		},
		ui.text { ui.t("shell.sidebar.project.edit.formats"), text_size = "$font.size.xs", color = "$text.tertiary" },
		ui.div { pt = "$space.2", ds.Button { ui.t("shell.sidebar.project.edit.choose") :: any, tone = "secondary", size = "sm", on_click = choose } },
	}
	return ui.switch(function(): string
		return if picture:get() then "placing" elseif image:get() then "kept" else "empty"
	end, { placing = placing_panel, kept = kept, empty = empty })
end

local function wanted(): sessions.ProjectIcon?
	local k, h = kind:peek(), hue:peek()
	if k == "emoji" and emoji:peek() then
		return { emoji = emoji:peek(), hue = h }
	elseif k == "image" and image:peek() then
		return { image = image:peek(), hue = h }
	end
	return if h then { hue = h } else nil
end

local function same(a: sessions.ProjectIcon?, b: sessions.ProjectIcon?): boolean
	local x, y = a or {}, b or {}
	return x.emoji == y.emoji and x.image == y.image and x.hue == y.hue
end

local function save()
	if busy:peek() then
		return
	end
	local id = editing:peek()
	local p: sessions.Project? = nil
	for _, q in sessions.now:peek().projects do
		if q.id == id then
			p = q
		end
	end
	if not id or not p then
		open:set(false)
		return
	end
	local new_name = string.match(name:peek(), "^%s*(.-)%s*$") or ""
	if new_name == "" then
		unnamed:set(true)
		return
	end
	unnamed:set(false)
	failed:set(nil)
	busy:set(true)
	local before = p.icon
	local saving_emoji = kind:peek() == "emoji"
	local style = draft()
	local local_icon = style.symbol ~= nil or style.letters ~= nil
	if not local_icon then style.hue = nil end
	local function done()
		Style.save(p, style, saving_emoji)
		busy:set(false)
		uploaded:set(nil)
		open:set(false)
		if not local_icon and before and before.image and before.image ~= image:peek() then
			projects.forget_icon(before.image)
		end
	end
	local targets: { sessions.Project } = { p :: sessions.Project }
	for _, other in also:peek() do
		for _, q in sessions.now:peek().projects do
			if q.id == other and q.id ~= id then
				table.insert(targets, q)
			end
		end
	end
	local function apply()
		for _, q in targets do
			if new_name ~= q.name then
				sessions.rename_project(q.id, new_name)
			end
		end
		-- Local symbols and initials leave the native icon untouched.
		if local_icon then
			done()
			return
		end
		local icon = wanted()
		local left, refused = 0, false
		for _, q in targets do
			if not same(icon, q.icon) then
				left += 1
			end
		end
		if left == 0 then
			done()
			return
		end
		for _, q in targets do
			if same(icon, q.icon) then
				continue
			end
			sessions.set_project_icon(q.id, icon):after(function()
				left -= 1
				if left == 0 and not refused then
					done()
				end
			end, function(err: any)
				if refused then
					return
				end
				refused = true
				busy:set(false)
				local word = if type(err) == "table" then err.message elseif type(err) == "string" then err else nil
				failed:set(if word == "outdated" or word == "gone" or word == "offline" then `save_{word}` else "save")
			end)
		end
	end
	if kind:peek() == "image" and picture:peek() then
		local px = picture:peek() :: Picture
		projects.upload_icon(px.path, crop()):after(function(url: any)
			image:set(url)
			uploaded:set(url)
			picture:set(nil)
			apply()
		end, function(err: any)
			busy:set(false)
			local word = if type(err) == "table" then err.message elseif type(err) == "string" then err else nil
			failed:set(if word == "offline" or word == "signed_out" or word == "too_large" or word == "unavailable" then word else "upload")
		end)
		return
	end
	apply()
end

function M.Dialog(): Node
	return ds.Dialog {
		open = open,
		title = ui.t("shell.sidebar.project.edit.title") :: any,
		size = "md",
		hold = function() return busy:get() end,
		confirm = {
			label = function(): string
				return if busy:get()
					then ui.t("shell.sidebar.project.edit.saving"):get()
					else ui.t("shell.sidebar.project.edit.save"):get()
			end,
			keep_open = true,
			disabled = function() return busy:get() or invalid() end,
			on_click = save,
		},
		ui.column {
			id = "project-edit",
			w_full = true,
			gap = "$space.3",
			on_file_hover = function(inside: boolean)
				dropping:set(inside)
			end,
			on_file_drop = dropped,
			head(),
			ui.row {
				w_full = true, items = "center", gap = "$space.1",
				ui.text { "Project icon", text_size = "$font.size.md", weight = "$font.weight.medium", color = "$text.primary" },
				ds.IconButton {
					icon = "info-circle", label = "About project icons", tone = "quiet", size = "sm",
					tooltip = "Default uses the project’s artwork or a generated icon. Symbols, initials and backgrounds stay on this device.",
				},
				ui.div { grow = 1 },
				ds.Button { "Reset", size = "sm", tone = "ghost", on_click = reset },
			},
			ds.Segmented {
				value = kind,
				label = ui.t("shell.sidebar.project.edit.icon"),
				fill = true,
				id = "project-edit-kind",
				options = {
					{ value = "default", label = ui.t("shell.sidebar.project.edit.kind.default") :: any },
					{ value = "symbol", label = "Icon" },
					{ value = "letters", label = "Letters" },
					{ value = "emoji", label = ui.t("shell.sidebar.project.edit.kind.emoji") :: any },
					{ value = "image", label = ui.t("shell.sidebar.project.edit.kind.image") :: any },
				},
			},
			ui.switch(function(): string
				return kind:get()
			end, {
				default = automatic(),
				symbol = symbol_panel(),
				letters = letters_panel(),
				emoji = emoji_panel(),
				image = image_panel(),
			}),
			ui.div { w_full = true, h = 1, bg = "$border" },
			appearance(),
			ui.show(function(): boolean
				return failed:get() ~= nil
			end, ui.row {
				id = "project-edit-error",
				role = "alert",
				w_full = true,
				gap = "$space.2",
				items = "center",
				color = "$danger",
				ds.Icon { name = "danger-triangle", size = 14 },
				ui.text {
					function(): string
						local f = failed:get()
						return if f then ui.t(`shell.sidebar.project.edit.error.{f}`):get() else ""
					end,
					text_size = "$font.size.sm",
					wrap = true,
					grow = 1,
				},
			}),
		},
	}
end

return M
