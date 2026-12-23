local ds = require("@ds")
local material = require("@ds/material")
local auth = require("@account/auth")
local activity = require("@app/screens/shell/activity")
local sessions = require("@account/sessions")
local route = require("@app/screens/shell/route")
local boundary = require("@app/screens/shell/boundary")
local KeptWallpaper = require("@app/screens/shell/kept_wallpaper")
local view = require("@app/screens/shell/view")
local Links = require("@ds/links")
local plugin_links = require("@app/screens/shell/plugin_links")
local MenuAt = require("@ds/menu_at")
local prefs = require("@app/screens/settings/prefs")
local fit = require("@app/screens/shell/fit")
local keys = require("@app/screens/shell/keys")
local host = require("@app/screens/settings/host")
local appearance = require("@app/screens/shell/appearance")
local motion = require("@ds/motion")
-- Slate: New chat in project… (⌘⇧O), the palette on your projects.
local CommandPalette = require("@ds/command_palette")
local locale = require("@ds/locale")

local TITLE_H = 38

for _, module in {
	"@app/screens/shell/sidebar",
	"@app/screens/shell/page",
	"@app/screens/shell/title_bar",
	"@app/screens/shell/palette",
	"@app/screens/shell/add_project",
	"@app/screens/shell/settings",
	"@app/screens/settings",
	"@app/screens/chat",
	"@app/screens/panel",
	"@app/screens/files",
	-- Slate: its timer runs as long as the window does.
	"@app/screens/shell/after_sleep",
} do
	boundary.load(module)
end

local seen_told: string? = nil

return function(): Node
	route.make()
	local files = view.files
	local collapsed = ui.computed(function(): boolean
		return view.collapsed:get() or not fit.current:get().sidebar
	end)
	local function sidebar_limit(): number
		return fit.sidebar_room:get()
	end
	local sidebar_seen_vw = fit.viewport:peek()
	local function sidebar_direct(): boolean
		local vw = fit.viewport:get()
		local moved = vw ~= sidebar_seen_vw
		sidebar_seen_vw = vw
		return moved
	end

	local runs: { [string]: () -> ...unknown } = {}
	runs["shell.find"] = function()
		local panel: any = boundary.load("@app/screens/panel")
		if panel and panel.find_in_browser and (panel.find_in_browser :: any)() == true then
			return true
		end
		-- (So does a chat's lane with it: its own transcript's.)
		if panel and panel.find_in_lane and (panel.find_in_lane :: any)() == true then
			return true
		end
		local search: any = boundary.load("@app/screens/settings/search")
		if search ~= nil and search.focus ~= nil and (search.focus :: any)() == true then
			return true
		end
		local find: any = boundary.load("@app/screens/chat/find")
		return find ~= nil and find.open ~= nil and (find.open :: any)() == true
	end
	runs["shell.new_chat"] = function()
		route.request_new_chat()
		local shared: any = boundary.load("@app/screens/chat/shared")
		if shared and shared.focus then
			shared.focus:add(1)
		end
	end
	-- Slate: New chat in project… (⌘⇧O), T3 Code's "New thread in…": the
	-- palette opened on your projects alone (the one shown first, then the
	-- rest by their latest chat; typing narrows them by name or path), and
	-- Enter starts a chat in the one picked, its composer with the keys.
	local picking = ui.state("shell_new_chat_in_open", false)
	-- (Its own recent picks, emptied as it opens: the palette's Recent
	-- would lead with the last one picked, not the one shown now.)
	local picked = ui.state("shell_new_chat_in_recent", {} :: { string })
	-- (The order as it opened, so rows hold still while it's open.)
	local rank: { [string]: number } = {}
	-- A folder is only a destination once the user chooses a project.
	-- Capture the choice per palette opening so Escape leaves the draft alone.
	type Destination = { name: string, choose: (string) -> boolean }
	local destination: Destination? = nil
	ui.effect(function()
		if not picking:get() then destination = nil end
	end)
	local function start_in(project: string, choose: ((string) -> boolean)?)
		if choose then
			if not choose(project) then return end
		else
			route.new_chat(project)
		end
		-- (After the palette lets go of the keys; also when the page shown
		-- is that project's new chat already.)
		ui.after(0, function()
			local shared: any = boundary.load("@app/screens/chat/shared")
			if shared and shared.focus then
				shared.focus:add(1)
			end
		end)
	end
	local function rank_projects()
		local here = route.project:peek()
		-- (A live chat's time; an archived one doesn't count.)
		local latest: { [string]: number } = {}
		for _, c in sessions.now:peek().chats do
			if c.project and c.updated > (latest[c.project] or 0) then
				latest[c.project] = c.updated
			end
		end
		local list = table.clone(sessions.projects:peek())
		local placed: { [string]: number } = {}
		for i, p in list do
			placed[p.id] = i
		end
		table.sort(list, function(a, b): boolean
			local ah, bh = here ~= nil and a.id == here.id, here ~= nil and b.id == here.id
			if ah ~= bh then
				return ah
			end
			local ta, tb = latest[a.id] or 0, latest[b.id] or 0
			if ta ~= tb then
				return ta > tb
			end
			return placed[a.id] < placed[b.id]
		end)
		rank = {}
		for i, p in list do
			rank[p.id] = i
		end
	end
	local function project_items(): { any }
		local choose = if destination then destination.choose else nil
		local list = table.clone(sessions.projects:get())
		local placed: { [string]: number } = {}
		for i, p in list do
			placed[p.id] = i
		end
		-- (One added while it's open goes last.)
		table.sort(list, function(a, b): boolean
			local ra, rb = rank[a.id] or math.huge, rank[b.id] or math.huge
			if ra ~= rb then
				return ra < rb
			end
			return placed[a.id] < placed[b.id]
		end)
		-- (Each row as the palette's own New chat in… has it.)
		local out: { any } = {}
		for _, p in list do
			local id = p.id
			table.insert(out, {
				id = `project:{id}`,
				label = p.name,
				section = locale.s("shell.palette.projects"),
				project = id,
				hue = (route.look(id) or { hue = route.hue(id) }).hue,
				src = (route.look(id) or {}).src,
				emoji = (route.look(id) or {}).emoji,
				keywords = p.path,
				verb = locale.s("shell.palette.start"),
				run = function()
					start_in(id, choose)
				end,
			})
		end
		table.insert(out, {
			id = "project:none",
			label = locale.s("shell.palette.no_project"),
			section = locale.s("shell.palette.projects"),
			icon = "chat-round-line",
			verb = locale.s("shell.palette.start"),
			run = function()
				start_in("none", choose)
			end,
		})
		return out
	end
	local projects_page = setmetatable({ id = "new-chat-in", items = project_items }, {
		__index = function(_, field: string): any
			if field == "title" then
				if destination then
					-- Leave room for the search field even with long folder names.
					local name = destination.name
					local cut = utf8.offset(name, 21)
					if cut and cut <= #name then name = string.sub(name, 1, cut - 1) .. "…" end
					return locale.s("ds.sidebar.new_chat_in", { name = name })
				end
				return locale.s("shell.palette.new_chat_in")
			elseif field == "placeholder" then
				return locale.s("shell.palette.search_projects")
			elseif field == "empty" then
				return { title = locale.s("shell.palette.no_projects") }
			end
			return nil
		end,
	}) :: any
	local function open_projects(target: Destination?)
		-- (Open, it closes anywhere.)
		if picking:peek() then
			picking:set(false)
			return
		end
		if route.current:peek().name == "settings" then
			return
		end
		local add: any = boundary.load("@app/screens/shell/add_project")
		if add and add.shown:peek() then
			add.shown:set(false)
		end
		view.palette:set(false)
		destination = target
		rank_projects()
		picked:set({})
		picking:set(true)
	end
	runs["shell.new_chat_in_project"] = function()
		open_projects(nil)
	end
	local function pick_group_project(name: string, choose: (string) -> boolean)
		open_projects({ name = name, choose = choose })
	end
	-- (New project opened from anywhere, the composer's menu or a lane's
	-- too, closes it: one dialog at a time.)
	ui.effect(function()
		local add: any = boundary.load("@app/screens/shell/add_project")
		if add and add.shown:get() then
			picking:set(false)
		end
	end)
	runs["shell.palette"] = function()
		-- Slate: one palette at a time.
		picking:set(false)
		view.palette:set(not view.palette:peek())
	end
	runs["shell.settings"] = function()
		route.settings()
	end
	runs["shell.check_updates"] = function()
		route.settings("about")
		local about: any = boundary.load("@app/screens/settings/about")
		if about and about.check then
			about.check()
		end
	end
	runs["shell.toggle_sidebar"] = function()
		fit.toggle_sidebar()
	end
	runs["shell.toggle_files"] = function()
		local name = route.current:peek().name
		-- (A new chat's page has a panel of its own too.)
		if name == "session" or name == "plugin" or name == "home" then
			fit.toggle_panel()
		end
	end
	runs["shell.close"] = function()
		local panel: any = boundary.load("@app/screens/panel")
		if panel and panel.close_active_tab and (panel.close_active_tab :: any)() then
			return
		end
		ui.invoke("close")
	end
	local function step(by: number)
		local panel: any = boundary.load("@app/screens/panel")
		if panel and panel.step_tab and (panel.step_tab :: any)(by) then
			return
		end
		local sidebar: any = boundary.load("@app/screens/shell/sidebar")
		local ids: { string } = if sidebar then sidebar.order:peek() else {}
		if #ids == 0 then
			return
		end
		local at = table.find(ids, route.current:peek().session or "")
		local i = if at then (at - 1 + by) % #ids + 1 elseif by > 0 then 1 else #ids
		route.open_session(ids[i])
	end
	runs["shell.next_session"] = function()
		step(1)
	end
	runs["shell.previous_session"] = function()
		step(-1)
	end
	Links.panel = function(url: string): boolean
		local panel: any = boundary.load("@app/screens/panel")
		local session = route.session:peek()
		local page = if session then nil else route.page:peek()
		if not panel or not panel.open_url or not (session or page) then
			return false
		end
		return (panel.open_url :: any)(session, url, route.project:peek(), page) == true
	end
	Links.in_app = function(url: string): boolean
		return prefs.open_links:peek() == "zeron"
			or (route.session:peek() ~= nil and plugin_links.prefers_panel(url))
	end
	local on_mac = string.find(ui.shortcut_text("cmd"), "⌘", 1, true) ~= nil
	local browser_key = if on_mac then ui.modifiers.meta else ui.modifiers.control
	Links.held = function(): boolean
		return browser_key:peek()
	end
	Links.panel_ready = function(): boolean
		return route.session:peek() ~= nil or route.page:peek() ~= nil
	end
	Links.opener = function(url: string): boolean
		if plugin_links.take(route.session:peek(), url) then
			return true
		end
		if prefs.open_links:peek() ~= "zeron" then
			return false
		end
		return (Links.panel :: (string) -> boolean)(url)
	end
	local function panel_call(name: string): () -> ()
		return function()
			local panel: any = boundary.load("@app/screens/panel")
			local call = panel and panel[name]
			if call then
				call()
			end
		end
	end
	runs["shell.toggle_files_tab"] = panel_call("toggle_files")
	runs["shell.toggle_terminal"] = panel_call("toggle_terminal")
	-- Keep the naming dialog outside the sidebar so it works on Settings
	-- and with the sidebar hidden. Only commit a section on confirmation.
	local creating_group = ui.state("slate_new_group_open", false)
	local group_name = ui.state("slate_new_group_name", "")
	local function trimmed_group_name(): string
		return string.match(group_name:get(), "^%s*(.-)%s*$") or ""
	end
	runs["shell.new_group"] = function()
		if creating_group:peek() then return end
		view.palette:set(false)
		picking:set(false)
		group_name:set("")
		creating_group:set(true)
	end
	runs["shell.group_picker"] = function()
		if route.current:peek().name ~= "home" or route.needs_project:peek() or #sessions.places:peek().sections == 0 then
			return
		end
		local add: any = boundary.load("@app/screens/shell/add_project")
		if view.palette:peek() or picking:peek() or (add and add.shown:peek()) then
			return
		end
		local shared: any = boundary.load("@app/screens/chat/shared")
		if shared and shared.open_group then
			shared.open_group:add(1)
		end
	end
	runs["shell.model_picker"] = function()
		-- (A side chat with the keyboard: its own.)
		local panel: any = boundary.load("@app/screens/panel")
		if panel and panel.model_in_lane and (panel.model_in_lane :: any)() == true then
			return
		end
		local chat: any = boundary.load("@app/screens/chat")
		if chat and chat.open_model_picker then
			(chat.open_model_picker :: any)()
		end
	end
	runs["shell.refresh_models"] = function()
		-- On a populated catalog the desktop forces a fresh local discovery.
		host.invoke("chat.catalog")
	end
	runs["shell.focus_composer"] = function()
		if CommandPalette.type_path() or view.palette:peek() or view.add_project:peek() or picking:peek() or creating_group:peek() then
			return
		end
		local panel: any = boundary.load("@app/screens/panel")
		if panel and panel.address_in_browser and (panel.address_in_browser :: any)() == true then
			return
		end
		if panel and panel.focus_in_lane and (panel.focus_in_lane :: any)() == true then
			return
		end
		local name = route.current:peek().name
		if name == "session" or name == "home" then
			local shared: any = boundary.load("@app/screens/chat/shared")
			if shared and shared.focus then
				shared.focus:add(1)
			end
		end
	end
	-- Slate: ⌘T, a new tab in the panel (screens/panel `new_tab`). On its empty
	-- page the keyboard leaves the message box, for the page's letters.
	local let_go: (() -> ())? = nil
	runs["shell.new_tab"] = function()
		if view.palette:peek() or view.add_project:peek() or picking:peek() or creating_group:peek() then
			return
		end
		local panel: any = boundary.load("@app/screens/panel")
		if panel and panel.new_tab and (panel.new_tab :: any)() == true and let_go then
			let_go()
		end
	end
	runs["shell.archive"] = function()
		local id = route.current:peek().session
		if not id then
			return
		end
		for _, c in sessions.now:peek().chats do
			if c.id == id and c.status ~= "working" then
				local sidebar: any = boundary.load("@app/screens/shell/sidebar")
				if sidebar then
					sidebar.archive(id)
				end
			end
		end
	end
	-- Slate: ⌘⇧R, as cmux's: the chat in view renamed, or, pressed in the
	-- panel's browser, its page reloaded. (Chosen from the menu, no key is
	-- held: always the name.)
	runs["shell.rename_chat"] = function()
		if view.palette:peek() or view.add_project:peek() or picking:peek() or creating_group:peek() then
			return
		end
		if browser_key:peek() and keys.shares_reload() then
			local panel: any = boundary.load("@app/screens/panel")
			if panel and panel.reload_in_browser and (panel.reload_in_browser :: any)() == true then
				return
			end
		end
		local id = route.current:peek().session
		local sidebar: any = boundary.load("@app/screens/shell/sidebar")
		if id and sidebar then
			sidebar.ask_name(id)
		end
	end
	for i = 1, 9 do
		runs[`shell.session_{i}`] = function()
			local sidebar: any = boundary.load("@app/screens/shell/sidebar")
			local id = sidebar and sidebar.order:peek()[i]
			if id then
				route.open_session(id)
			end
		end
	end
	runs["shell.new_project"] = function()
		if route.current:peek().name == "settings" then
			return
		end
		-- Slate: New chat in project… closes first.
		picking:set(false)
		local add: any = boundary.load("@app/screens/shell/add_project")
		if add then
			if add.shown:peek() then
				add.shown:set(false)
			else
				add.open()
			end
		end
	end
	runs["shell.reload"] = function()
		host.invoke("app.relaunch")
	end
	runs["shell.reload_interface"] = function()
		host.invoke("app.reload_interface")
	end
	runs["shell.pin"] = function()
		local s = route.current:peek().session
		local sidebar = boundary.load("@app/screens/shell/sidebar")
		if s and sidebar then
			sidebar.pin(s)
		end
	end
	for _, k in keys.LIST do
		local run = runs[k.id]
		if run then
			local jump = string.match(k.id, "^shell%.session_%d$") ~= nil
			ui.command {
				id = k.id,
				title = keys.title(k),
				menu = k.menu,
				key = keys.key(k.id),
				reserved = k.reserved,
				run = function()
					local sidebar: any = boundary.load("@app/screens/shell/sidebar")
					if sidebar and sidebar.key_pressed then
						sidebar.key_pressed(jump)
					end
					run()
				end,
			}
			if k.rule then
				ui.command { separator = true, menu = k.menu }
			end
		end
	end

	local finished = ui.computed(function(): string?
		local s = route.session:get()
		if not s then
			return nil
		end
		for _, c in sessions.now:get().chats do
			if c.id == s.id and (c.status == "done" or c.status == "failed") then
				return c.id
			end
		end
		return nil
	end)
	ui.effect(function()
		local id = finished:get()
		if id == seen_told then
			return
		end
		seen_told = id
		if id then
			sessions.seen(id)
		end
	end)
	local was_signed_in = auth.signed_in:peek()
	ui.effect(function()
		local state = auth.state:get()
		if state == "signed_in" then
			was_signed_in = true
		elseif state == "signed_out" and was_signed_in then
			was_signed_in = false
			ui.invoke("app.onboard")
		end
	end)

	local root = ui.ref()
	let_go = function()
		local el = root:peek()
		if el then
			el:blur()
		end
	end
	local function window_w(): number
		return root.width or 1240
	end
	local function in_settings(): boolean
		return route.current:get().name == "settings"
	end
	local was_settings = in_settings()
	ui.effect(function()
		local now = in_settings()
		if was_settings and not now then
			ui.after(0, function()
				local el = root:peek()
				if el then
					el:blur()
				end
			end)
		end
		was_settings = now
	end)
	local function art(): boolean
		return route.current:get().name == "home" and appearance.showing:get() ~= "none"
	end
	local frosted = ui.computed(function(): number
		return if material.see_through() then 1 else 0
	end)
	return ui.column {
		ref = root,
		on_resize = function(size)
			fit.set_viewport(size.w)
		end,
		id = "shell",
		on_aux_click = route.aux_click,
		theme = function()
			return ds.look.window_theme()
		end,
		provide = {
			appearance = ui.computed(function(): string
				local kind = ui.theme.kind()
				return if kind == "light" or kind == "high-contrast-light" then "light" else "dark"
			end),
			route = ui.computed(function(): { [string]: string }
				local c = route.current:get()
				return { name = c.name, session = c.session, page = c.page } :: any
			end),
		},
		w_full = true,
		h_full = true,
		relative = true,
		on_key = function(e): boolean
			local sidebar: any = boundary.load("@app/screens/shell/sidebar")
			if sidebar and sidebar.key_pressed then
				sidebar.key_pressed(string.match(e.key, "^[1-9]$") ~= nil and not (e.shift or e.alt or (e.ctrl and e.meta)))
			end
			-- Ctrl+N also starts a chat on Mac. Let focused controls and
			-- custom shortcuts take it first, without adding another File item.
			if e.key == "n" and e.ctrl and not (e.alt or e.shift or e.meta)
				and string.find(ui.shortcut_text("cmd"), "⌘", 1, true)
				and not keys.customized("shell.new_chat") and not ui.shortcut_owner("ctrl+n") then
				if not e["repeat"] then runs["shell.new_chat"]() end
				return true
			end
			if e.key == "Escape" and not (e.shift or e.cmd or e.alt or e.ctrl) then
				local store: any = boundary.load("@app/screens/chat/store")
				return store ~= nil and store.escape ~= nil and (store.escape :: any)() == true
			end
			if e.key == "i" and not (e.editing or e.shift or e.cmd or e.alt or e.ctrl or e.meta or e["repeat"]) then
				local name = route.current:peek().name
				if name == "session" or name == "home" then
					local shared: any = boundary.load("@app/screens/chat/shared")
					if shared and shared.focus then
						shared.focus:add(1)
						return true
					end
				end
			end
			local panel: any = boundary.load("@app/screens/panel")
			if panel and panel.home_key and (panel.home_key :: any)(e) == true then
				return true
			end
			return false
		end,
		on_focus = function()
			local panel: any = boundary.load("@app/screens/panel")
			if panel and panel.focus_moved then
				(panel.focus_moved :: any)()
			end
		end,
		bg = ui.tween(frosted, { from = "$zeron.window", to = "$background", duration = 320, ease = "outQuad" }),
		KeptWallpaper {
			width = window_w,
			height = function(): number
				return root.height or 0
			end,
		},
		ui.column {
			id = "shell-chats",
			w_full = true,
			h_full = true,
			relative = true,
			hidden = in_settings,
			ui.row {
				grow = 1,
				min_h = 0,
				w_full = true,
				boundary.screen(boundary.named("shell.boundary.screen.sidebar"), "@app/screens/shell/sidebar", function(Sidebar): Node
					return Sidebar {
						collapsed = collapsed :: any,
						pick_group_project = pick_group_project,
						limit = sidebar_limit,
						direct = sidebar_direct,
						top = TITLE_H,
						card = false,
					}
				end),
				boundary.screen(boundary.named("shell.boundary.screen.page"), "@app/screens/shell/page", function(Page): Node
					return Page { files = files, width = window_w }
				end),
			},
			if view.rail
				then ui.div {
					id = "shell-rail",
					absolute = true,
					left = ds.island.metrics().inset,
					bottom = ds.island.metrics().inset,
					boundary.screen(boundary.named("shell.boundary.screen.rail"), "@app/screens/shell/sidebar", function(Sidebar): Node
						return Sidebar { collapsed = collapsed :: any, pick_group_project = pick_group_project, island = true }
					end, { pass = true }),
				}
				else nil,
			boundary.screen(boundary.named("shell.boundary.screen.title_bar"), "@app/screens/shell/title_bar", function(TitleBar): Node
				return TitleBar { collapsed = collapsed :: any, files = files, panel_on_home = true, art = art, caption_over_art = true }
			end, { pass = true }),
		},
		ui.div {
			absolute = true,
			left = 0,
			top = 0,
			w = 0,
			h = 0,
			overflow = "visible",
			pointer_events = "none",
			hidden = in_settings,
			ui.presence(function(): string
				local sidebar: any = boundary.load("@app/screens/shell/sidebar")
				local c = sidebar and sidebar.card:get()
				return if c then c.id else ""
			end, function(id: string): Node
				local sidebar: any = boundary.load("@app/screens/shell/sidebar")
				local at = sidebar and sidebar.card:peek()
				if id == "" or not at then
					return ui.div {}
				end
				local function chat(): any
					local now = sessions.now:get()
					for _, list in { now.chats, now.archived or {} } do
						for _, c in list do
							if c.id == id then
								return c
							end
						end
					end
					return nil
				end
				local function device(): (string?, boolean)
					local c = chat()
					for _, d in sessions.devices:get() do
						if c and d.id == c.device then
							return d.name, d.here or d.id == sessions.here:get()
						end
					end
					return nil, false
				end
				local card = ui.ref()
				return ui.div {
					pointer_events = "none",
					w = function(): number
						return root.width or 0
					end,
					h = function(): number
						return root.height or 0
					end,
					ui.div {
						ref = card,
						absolute = true,
						left = at.x + at.w + 10,
						top = function(): number
							local h = card.height or 0
							return math.max(8, math.min(at.y, (root.height or 0) - h - 8))
						end,
						ds.SessionCard {
							session = id,
							title = function(): string
								local c = chat()
								return if c then c.title else ""
							end,
							time = function(): number?
								local c = chat()
								return if c then c.updated else nil
							end,
							device = function(): string?
								return (device())
							end,
							here = function(): boolean
								local _, here = device()
								return here
							end,
							-- (What a waiting chat waits on, as Zeron's card says.)
							waiting = function(): string?
								local c = chat()
								if not c or c.status ~= "waiting" then
									return nil
								end
								local names: { [string]: string } = {}
								for _, d in sessions.devices:get() do
									names[d.id] = d.name
								end
								return activity.waiting_on(c, names)
							end,
							project = function(): string?
								local c = chat()
								if not c or not c.project then
									return nil
								end
								for _, p in sessions.projects:get() do
									if p.id == c.project then
										return p.name
									end
								end
								return nil
							end,
							branch = function(): string?
								local c = chat()
								return if c then c.branch else nil
							end,
						},
					},
				}
			end, {
				w_full = true,
				h_full = true,
				enter = motion.transition({ opacity = { 0, 1 }, duration = 140 }),
				exit = motion.transition({ opacity = 0, duration = 100 }),
			}),
		},
		ui.show(
			in_settings,
			ui.column {
				id = "shell-settings",
				w_full = true,
				h_full = true,
				focusable = true,
				focus = { outline = 0 },
				on_mount = function(el)
					el:focus()
				end,
				on_key = function(e): boolean
					if e.key == "Escape" then
						route.leave_settings()
						return true
					end
					return false
				end,
				boundary.screen(boundary.named("shell.boundary.screen.settings"), "@app/screens/shell/settings", function(settings): Node
					return settings.View()
				end),
			}
		),
		ds.Dialog {
			open = creating_group,
			title = "New group",
			size = "sm",
			confirm = {
				label = "Create group",
				disabled = function(): boolean
					local length = utf8.len(trimmed_group_name()) or 0
					return length == 0 or length > 120 or sessions.now:get().state ~= "ready"
				end,
				on_click = function()
					local sidebar = boundary.load("@app/screens/shell/sidebar")
					if sidebar then sidebar.create_group(trimmed_group_name()) end
				end,
			},
			ds.TextField {
				value = group_name,
				name = "Group name",
				placeholder = "Group name",
				icon = "folder",
				autofocus = true,
				w_full = true,
				error = function(): string?
					return if (utf8.len(trimmed_group_name()) or 0) > 120 then "Use 120 characters or fewer" else nil
				end,
			},
		},
		ds.toast.Host {},
		MenuAt.Host {},
		boundary.screen(boundary.named("shell.boundary.screen.update_watch"), "@app/screens/engine/update", function(update): Node
			return update.Watch()
		end, { pass = true }),
		ui.div {
			absolute = true,
			left = 0,
			top = 0,
			boundary.screen(boundary.named("shell.boundary.screen.search"), "@app/screens/shell/palette", function(Palette): Node
				return Palette()
			end),
			-- Slate: New chat in project…'s.
			ui.div {
				id = "shell-new-chat-in",
				CommandPalette { open = picking, root = projects_page, recent = picked },
			},
			boundary.screen(boundary.named("shell.boundary.screen.new_project"), "@app/screens/shell/add_project", function(AddProject): Node
				return AddProject()
			end),
		},
	}
end
