--!strict
-- The right panel's home: its page while no tab is in front (it was "Open a
-- tab"). For a session it says, as the shipping app's session card does
-- (crates/ui shell/session_info.rs), where the session runs: its device
-- (away, when it can't be reached), its project and its branch, with what
-- the branch adds over its base (`+N −M`, opening the branch's changes in
-- the Git tab); then the project's run actions (shell/actions_ui.rs: a row
-- runs one in a terminal tab of its own, its gear edits it, a zeron.json
-- action not yet added imports, Add action adds one). Then what can open
-- here, each with the one key that opens it: Browser B, File viewer F,
-- Terminal T, Side chat S, Fork chat K (plugins' rows after them,
-- `hook:panel.empty`; C and H are the Git plugin's). Last, the session's
-- ports, its side chats and forks, and its subagents: each a part that
-- folds (folded or not kept per session), a list that builds only the
-- rows in view, a row opening its lane's tab (Slate: side chats and
-- subagents one row each, as T3 Code's thread details have them). A part
-- with nothing in it isn't shown: New side chat and Fork chat are above
-- it, and subagents come from the agent.
--
--   Home.Page { key, session, open_kind, open_plugin_tab, open_action,
--               showing }
--   Home.key(e)   a key nothing else took (the panel's, the window's): the
--                 home's letter, while it shows and no text field has the
--                 keyboard. Whether it took it.
--
-- A letter the home has no row for is passed on, for plugins' rows:
-- `panel_key`, provided on the page, a state of `{ key, n }` (`n` moves
-- with each press).

local ds = require("@ds")
local locale = require("@ds/locale")
local PanelHome = require("@ds/panel_home")
local Pulls = require("@app/screens/shell/plugin_links")
local Icon = require("@ds/icon")
local Tile = require("@ds/tile")
local control = require("@ds/control")
local Tooltip = require("@ds/tooltip")
local SessionRow = require("@ds/session_row")
local FadeText = require("@ds/fade_text")
local ContextMenu = require("@ds/context_menu")
local status = require("@ds/status")
local motion = require("@ds/motion")
local sessions = require("@account/sessions")
local route = require("@app/screens/shell/route")
local boundary = require("@app/screens/shell/boundary")
local store = require("@app/screens/chat/store")
local Dock = require("@app/screens/chat/dock")
local api = require("@app/screens/panel/home_api")
local Previews = require("@app/screens/panel/previews")
-- Which finished lanes you've seen (their tabs in front).
local lanes_seen = require("@app/screens/panel/lanes_seen")
local resolution = require("@app/screens/panel/resolution")

local M = {}

-- The home showing now (one panel shows at a time): its letters, whether
-- it shows, and where a letter it has no row for goes.
type Live = { letters: { [string]: () -> () }, showing: () -> boolean, pass: (letter: string) -> () }
local live: Live? = nil

-- Each press of a letter the home has no row for (kept outside the views:
-- a reload's rows see the press they saw last as seen).
local passed = ui.state("panel_home_key", { key = "", n = 0 } :: { key: string, n: number })

function M.key(e: any): boolean
	local now = live
	if not now or e.editing or e.cmd or e.ctrl or e.alt or e.meta or e["repeat"] then
		return false
	end
	local k = e.key
	if type(k) ~= "string" or #k ~= 1 or not string.match(k, "%a") then
		return false
	end
	if not now.showing() then
		return false
	end
	local letter = string.upper(k)
	local run = now.letters[letter]
	if run then
		run()
		return true
	end
	now.pass(letter)
	return false
end

-- The sidebar's view options, as the shell's sidebar publishes them
-- (screens/shell/sidebar): the ports' rows follow them.
local sidebar_view = ui.shared("sidebar.view", {} :: { [string]: any })
-- Folded or not, per session and part (open unless folded).
local folds = ui.persist("panel_home_folds", {} :: { [string]: boolean })
-- Shown whole ("Show less") or not, per session and part (its first few
-- unless shown whole), as the sidebar's groups keep theirs.
local whole = ui.state("panel_home_whole", {} :: { [string]: boolean })

-- Each project's actions, by device and project: { state = "loading" |
-- "ready" | "saving" | "failed" | "unsupported", snapshot?, message? }
-- (`message` the engine's words; ours are drawn from the state).
local actions_by = ui.state("panel_home_actions", {} :: { [string]: any })

local ACTION_ICONS = { "play", "test", "lint", "configure", "build", "debug" }
local function action_icon(icon: string?): Icon.Name
	for _, n in ACTION_ICONS do
		if n == icon then
			return `action-{n}` :: any
		end
	end
	return "action-play"
end

local function trim(s: string?): string
	return string.match(s or "", "^%s*(.-)%s*$") or ""
end

-- The session's row in the sidebar's list, its device and its project.
local function chat_of(id: string?): sessions.Chat?
	if not id then
		return nil
	end
	for _, c in sessions.now:get().chats do
		if c.id == id then
			return c
		end
	end
	return nil
end
local function device_of(id: string?): sessions.Device?
	for _, d in sessions.devices:get() do
		if d.id == id then
			return d
		end
	end
	return nil
end
local function project_of(id: string?): sessions.Project?
	if not id then
		return nil
	end
	for _, p in sessions.projects:get() do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- A device's glyph: a Cloud machine's cloud, this Mac's laptop, a devbox's
-- server, another computer's screen.
local function device_icon(d: sessions.Device?): Icon.Name
	if not d then
		return "monitor"
	elseif d.platform == "cloud" then
		return "cloud"
	elseif d.here then
		return "laptop"
	elseif d.platform == "linux" then
		return "remote-server"
	elseif d.platform == "ios" or d.platform == "android" then
		return "smartphone"
	end
	return "monitor"
end

export type Props = {
	-- The panel's key ("chat:<id>", a project's, a page's) and the session
	-- it's for (none on a project's or a page's panel).
	key: string,
	session: string?,
	open_kind: (kind: string) -> (),
	open_plugin_tab: (session: string, tab: { [string]: any }) -> (),
	-- An action run in a terminal tab of its own (its name, and what runs it).
	open_action: (title: string, run: { [string]: any }) -> (),
	-- (`at`: where its composer starts instead of the session's place.)
	new_side_chat: ((session: string, at: { project: string?, device: string? }?) -> ())?,
	fork: ((session: string) -> ())?,
	side: ((session: string) -> { any })?,
	subagents: (() -> { any })?,
	open_side: ((session: string, child: any) -> ())?,
	open_subagent: ((session: string, sub: any) -> ())?,
	-- A web address in a browser tab of the session's panel (a port's).
	open_url: ((session: string, url: string) -> ())?,
	showing: () -> boolean,
	keys_on: (() -> boolean)?,
	-- How far its top stands under the panel's (its tab strip): its block
	-- lines up with a new chat's composer beside it, which stands by the
	-- panel's whole height.
	above: number?,
}

-- ---------------------------------------------------------------------------
-- Where it runs.

local function info(sid: string): Node
	local function chat(): sessions.Chat?
		return chat_of(sid)
	end
	local function device(): sessions.Device?
		local c = chat()
		return if c then device_of(c.device) else nil
	end
	local function project(): sessions.Project?
		local c = chat()
		return if c then project_of(c.project) else nil
	end
	local function branch(): string
		local c = chat()
		return trim(if c then c.branch else nil)
	end
	local function away(): boolean
		local d = device()
		return d ~= nil and not d.here and d.online == false
	end

	-- The branch as plugins read it in its row's slot (`panel_branch`, and
	-- `panel_details` under the panel's details): the session, by its id
	-- alone, while it has a branch. The SDK finds its device, branch and
	-- folder in the plugin's records, as far as its grants reach
	-- ("sessions.read", "files.read"): a place gives ids, never records.
	-- Git puts what the branch adds over its base there. Core says nothing
	-- of git past the branch's name.
	-- Linked work can be on a different branch from the checkout below.
	ui.effect(function()
		if Pulls.linked(sid) then
			Pulls.refresh(sid)
		end
	end)
	local branch_info = ui.state(`panel_home_branch.{sid}`, nil :: any)
	ui.effect(function()
		local c = chat()
		local now = if c and branch() ~= "" then { session = sid } else nil
		local was = branch_info:peek()
		if ui.json.encode(was) ~= ui.json.encode(now) then
			branch_info:set(now)
		end
	end)

	return ui.column {
		id = "panel-home-info",
		w_full = true,
		gap = "$zeron.list.gap",
		PanelHome.Row {
			id = "panel-home-device",
			lead = ui.presence(function(): string
				return device_icon(device())
			end, function(name: string): Node
				return Icon { name = name :: Icon.Name, size = 16 }
			end),
			label = function(): string
				local d = device()
				return if d then d.name else locale.s("panel.home.unknown_device")
			end,
			trail = ui.show(away, ui.div {
				role = "img",
				label = locale.t("panel.home.away"),
				tooltip = Tooltip { locale.t("panel.home.away") },
				color = "$warning",
				Icon { name = "wifi-off", size = 14 },
			}),
		},
		ui.presence(function(): string
			local p = project()
			return if p then `p:{p.id}` else "none"
		end, function(which: string): Node
			local p = project()
			if which == "none" or not p then
				return PanelHome.Row { id = "panel-home-project", icon = "folder", label = locale.t("panel.home.no_project"), tone = "muted" }
			end
			local id = p.id
			return PanelHome.Row {
				id = "panel-home-project",
				lead = Tile {
					label = function(): string?
						local now = project_of(id)
						return if now then now.name else nil
					end,
					hue = function(): string?
						local l = route.look(id)
						return if l then l.hue else route.hue(id)
					end,
					src = function(): string?
						local l = route.look(id)
						return if l then l.src else nil
					end,
					emoji = function(): string?
						local l = route.look(id)
						return if l then l.emoji else nil
					end,
					size = 16,
					project = id,
				},
				label = function(): string
					local now = project_of(id)
					return if now then now.name else ""
				end,
				tooltip = function(): string
					local now = project_of(id)
					return if now then now.path else ""
				end,
			}
		end, { w_full = true }),
		ui.each(ui.computed(function()
			return Pulls.list(sid)
		end), function(pr: Pulls.Pull, _: number, now: State<Pulls.Pull>): Node
			local label = `#{pr.number}`
			local repo = string.match(pr.url, "github%.com/([^/]+/[^/]+)/") or ""
			return ui.row {
				w_full = true,
				items = "center",
				gap = "$space.1",
				ui.div {
					grow = 1,
					min_w = 0,
					PanelHome.Row {
						class = "panel-linked-pr",
						icon = ui.presence(function(): string
							return now:get().state or "open"
						end, function(state: string): Node
							local icon = if state == "merged" then "git-merge" elseif state == "closed" then "pull-request-closed" elseif state == "draft" then "pull-request-draft" else "pull-request"
							return Icon { name = icon :: Icon.Name, size = 16, color = `$zeron.pr.{state}` }
						end),
						label = function(): string
							local title = now:get().title
							return if title and title ~= "" then `{label}  {title}` else `{repo}{label}`
						end,
						name = function(): string
							local p = now:get()
							return `{repo}{label} · {p.state or "Linked"} · {p.title or ""}`
						end,
						tooltip = function(): string
							return `{repo}{label} · {now:get().state or "Linked"}`
						end,
						on_click = function()
							Pulls.open(sid, now:peek())
						end,
					},
				},
				ds.IconButton {
					icon = "close",
					label = `Unlink {repo}{label}`,
					tooltip = `Unlink {repo}{label} from this chat`,
					size = "sm",
					tone = "quiet",
					on_click = function()
						Pulls.unlink(sid, now:peek())
					end,
				},
			}
		end, {
			key = function(pr: Pulls.Pull) return pr.url end,
			w_full = true,
			gap = "$zeron.list.gap",
		}),
		ui.show(function(): boolean
			return branch() ~= ""
		end, ui.column {
			w_full = true,
			PanelHome.Row {
				id = "panel-home-branch",
				icon = "git-branch",
				label = branch,
				tooltip = branch,
				-- Plugins' part of the row (the Git plugin's +N −M), after its
				-- name: a slot no plugin can offer, under Zeron's own name, given
				-- the branch.
				trail = ui.row {
					id = "panel-home-branch-slot",
					shrink = 0,
					items = "center",
					provide = { panel_branch = branch_info },
					ui.slot("zeron.panel.branch", { direction = "row", items = "center" }),
				},
			},
			-- Plugins' rows of their own under the branch (GitHub's pull
			-- request), given the branch: no room of its own while empty
			-- (a row added brings its own gap over it), so nothing moves.
			ui.column {
				id = "panel-home-details",
				hidden = function(): boolean
					return Pulls.linked(sid) ~= nil or Pulls.suppress(sid)
				end,
				w_full = true,
				provide = { panel_details = branch_info },
				ui.slot("zeron.panel.details", { w_full = true }),
			},
		}),
	}
end

-- ---------------------------------------------------------------------------
-- The project's run actions.

local function actions(props: Props, sid: string): Node
	-- Whose: the session's project, when it's on the session's device.
	local function context(): { space: string, device: string, slot: string }?
		local c = chat_of(sid)
		if not c then
			return nil
		end
		local p = project_of(c.project)
		if not p or p.device ~= c.device then
			return nil
		end
		return { space = p.id, device = c.device, slot = `{c.device}|{p.id}` }
	end
	local ctx = ui.computed(function(): string?
		local c = context()
		return if c then c.slot else nil
	end)
	local function now(): any
		local slot = ctx:get()
		return if slot then actions_by:get()[slot] else nil
	end
	local function load(c: { space: string, device: string, slot: string })
		local was = actions_by:peek()[c.slot]
		actions_by:set_key(c.slot, { state = "loading", snapshot = if was then was.snapshot else nil })
		api.actions(c.space, c.device):after(function(snapshot: any)
			actions_by:set_key(c.slot, { state = "ready", snapshot = snapshot })
		end, function(err: any)
			local m = if type(err) == "table" and err.message then tostring(err.message) else tostring(err)
			local before = actions_by:peek()[c.slot]
			actions_by:set_key(c.slot, {
				state = if m == "unsupported" then "unsupported" else "failed",
				message = m,
				snapshot = if before then before.snapshot else nil,
			})
		end)
	end
	-- Loaded once for a project (kept, as the shipping app's cache);
	-- Retry loads it again.
	ui.effect(function()
		local slot = ctx:get()
		if not slot or actions_by:peek()[slot] then
			return
		end
		local c = context()
		if c then
			load(c)
		end
	end)

	-- The editor: adding (or importing) one, or editing one.
	local editing = ui.use_state(false)
	local deleting = ui.use_state(false)
	local edit_id = ui.use_state(nil :: string?)
	local name = ui.use_state("")
	local command = ui.use_state("")
	local icon = ui.use_state("play")
	local setup = ui.use_state(false)
	local problem = ui.use_state(nil :: string?)
	local saving = ui.use_state(false)
	local function edit(a: any?)
		edit_id:set(if a then a.id else nil)
		name:set(if a then a.name or "" else "")
		command:set(if a then a.command or "" else "")
		icon:set(if a and a.icon then a.icon else "play")
		setup:set(a ~= nil and a.setup == true)
		problem:set(nil)
		saving:set(false)
		editing:set(true)
	end
	local function save()
		local c = context()
		if not c or saving:peek() then
			return
		end
		local n, cmd = trim(name:peek()), trim(command:peek())
		local why: string? = nil
		if n == "" then
			why = "name"
		elseif utf8.len(n) and (utf8.len(n) :: number) > 80 then
			why = "name_long"
		elseif cmd == "" then
			why = "command"
		elseif #cmd > 16 * 1024 then
			why = "command_long"
		end
		if why then
			problem:set(locale.s(`panel.home.editor.err_{why}`))
			return
		end
		saving:set(true)
		problem:set(nil)
		api.save_action(c.space, c.device, { id = edit_id:peek(), name = n, command = cmd, icon = icon:peek(), setup = setup:peek() }):after(function(snapshot: any)
			actions_by:set_key(c.slot, { state = "ready", snapshot = snapshot })
			saving:set(false)
			editing:set(false)
		end, function(err: any)
			saving:set(false)
			problem:set(if type(err) == "table" and err.message then tostring(err.message) else tostring(err))
		end)
	end
	local function delete()
		local c = context()
		local id = edit_id:peek()
		if not c or not id then
			return
		end
		saving:set(true)
		api.delete_action(c.space, c.device, id):after(function(snapshot: any)
			actions_by:set_key(c.slot, { state = "ready", snapshot = snapshot })
			saving:set(false)
			editing:set(false)
		end, function(err: any)
			saving:set(false)
			problem:set(if type(err) == "table" and err.message then tostring(err.message) else tostring(err))
		end)
	end
	local function run(a: any)
		local c = context()
		local s = now()
		if not c or not s or s.state ~= "ready" then
			return
		end
		props.open_action(a.name, { space = c.space, device = c.device, chat = sid, action = a.id })
	end

	-- A row each: the snapshot's actions (keyed by id), then its imports.
	local list = ui.computed(function(): { any }
		local s = now()
		local snap = if s then s.snapshot else nil
		return if snap then snap.actions or {} else {}
	end)
	local imports = ui.computed(function(): { any }
		local s = now()
		local snap = if s then s.snapshot else nil
		return if snap then snap.importable or {} else {}
	end)
	local function can_run(): boolean
		local s = now()
		return s ~= nil and s.state == "ready"
	end
	local function action_row(_a: any, _i: State<number>, a: State<any>): Node
		local gear_ring = PanelHome.inner(6)
		-- Its gear, as the shipping app's: there under the pointer, or with
		-- the keyboard on it.
		local hovered = ui.use_state(false)
		local gear_focused = ui.use_state(false)
		return ui.row {
			on_hover = function(inside: boolean)
				hovered:set(inside)
			end,
			class = "panel-home-action",
			w_full = true,
			h = PanelHome.ROW_H,
			role = "button",
			label = function(): string
				return locale.s("panel.home.run_named", { name = a:get().name })
			end,
			focusable = true,
			cursor = function(): string
				return if can_run() then "pointer" else "default"
			end,
			opacity = function(): number
				return if can_run() then 1 else 0.5
			end,
			px = "$space.2",
			pr = "$space.1",
			gap = "$space.3",
			items = "center",
			rounded = PanelHome.ROW_RADIUS,
			color = "$text.primary",
			hover = { bg = "$hover" },
			focus = require("@ds/control").ring,
			on_click = function()
				run(a:peek())
			end,
			on_key = function(e: any): boolean?
				if (e.key == "Enter" or e.key == " ") and not (e.cmd or e.ctrl or e.alt) then
					run(a:peek())
					return true
				end
				return nil
			end,
			ui.row {
				w = PanelHome.ICON,
				h = PanelHome.ICON,
				shrink = 0,
				items = "center",
				justify = "center",
				color = "$text.secondary",
				ui.presence(function(): string
					return action_icon(a:get().icon)
				end, function(n: string): Node
					return Icon { name = n :: Icon.Name, size = 16 }
				end),
			},
			ui.text {
				function(): string
					local now_a = a:get()
					return if now_a.setup then locale.s("panel.home.setup_suffix", { name = now_a.name }) else now_a.name
				end,
				literal = true,
				grow = 1,
				min_w = 0,
				truncate = true,
				text_size = "$font.size.md",
			},
			ds.IconButton {
				class = "panel-home-edit-action",
				icon = "settings-minimalistic",
				label = function(): string
					return locale.s("panel.home.edit_named", { name = a:get().name })
				end,
				tooltip = locale.s("panel.home.edit_action"),
				tooltip_side = "left",
				size = "md",
				tone = "quiet",
				rounded = gear_ring,
				opacity = function(): number
					return if hovered:get() or gear_focused:get() then 1 else 0
				end,
				on_focus = function()
					gear_focused:set(true)
				end,
				on_blur = function()
					gear_focused:set(false)
				end,
				on_click = function()
					edit(a:peek())
				end,
			},
		}
	end
	local function import_row(_d: any, _i: State<number>, d: State<any>): Node
		return ui.row {
			class = "panel-home-import",
			w_full = true,
			h = PanelHome.ROW_H,
			role = "button",
			label = function(): string
				return locale.s("panel.home.import_named", { name = d:get().name })
			end,
			focusable = true,
			cursor = "pointer",
			px = "$space.2",
			gap = "$space.3",
			items = "center",
			rounded = PanelHome.ROW_RADIUS,
			color = "$text.primary",
			hover = { bg = "$hover" },
			focus = require("@ds/control").ring,
			on_click = function()
				edit({ name = d:peek().name, command = d:peek().command, icon = d:peek().icon, setup = d:peek().setup })
			end,
			on_key = function(e: any): boolean?
				if (e.key == "Enter" or e.key == " ") and not (e.cmd or e.ctrl or e.alt) then
					edit({ name = d:peek().name, command = d:peek().command, icon = d:peek().icon, setup = d:peek().setup })
					return true
				end
				return nil
			end,
			ui.row {
				w = PanelHome.ICON,
				h = PanelHome.ICON,
				shrink = 0,
				items = "center",
				justify = "center",
				color = "$text.tertiary",
				ui.presence(function(): string
					return action_icon(d:get().icon)
				end, function(n: string): Node
					return Icon { name = n :: Icon.Name, size = 16 }
				end),
			},
			ui.text {
				function(): string
					return d:get().name
				end,
				literal = true,
				grow = 1,
				min_w = 0,
				truncate = true,
				text_size = "$font.size.md",
				color = "$text.secondary",
			},
			ds.Badge { locale.t("panel.home.import") },
		}
	end
	local function note(text: () -> string): Node
		return ui.text {
			text,
			literal = true,
			w_full = true,
			px = "$space.2",
			py = "$space.1",
			wrap = true,
			text_size = "$font.size.sm",
			color = "$text.tertiary",
		}
	end

	-- The editor's icon choice: the shipping app's six, one chosen.
	local function icon_choice(n: string): Node
		local function on(): boolean
			return icon:get() == n
		end
		return ui.button {
			class = "panel-home-icon-choice",
			role = "radio",
			label = locale.t(`panel.home.editor.icon_{n}`),
			tooltip = locale.s(`panel.home.editor.icon_{n}`),
			checked = on,
			w = 34,
			h = 34,
			items = "center",
			justify = "center",
			rounded = "$radius.lg",
			cursor = "pointer",
			bg = function(): string
				return if on() then "$zeron.selected.flat.bg" else "#00000000"
			end,
			color = function(): string
				return if on() then "$text.primary" else "$text.secondary"
			end,
			hover = { bg = "$hover", color = "$text.primary" },
			focus = require("@ds/control").ring,
			on_click = function()
				icon:set(n)
			end,
			Icon { name = `action-{n}` :: any, size = 16 },
		}
	end
	local icons: { Node } = {}
	for _, n in ACTION_ICONS do
		table.insert(icons, icon_choice(n))
	end

	local editor = ds.Dialog {
		open = editing,
		size = "md",
		title = function(): string
			return locale.s(if edit_id:get() then "panel.home.editor.edit_title" else "panel.home.editor.add_title")
		end,
		confirm = {
			label = function(): string
				return locale.s(if saving:get() then "panel.home.editor.saving" else "panel.home.editor.save")
			end,
			keep_open = true,
			on_click = save,
		},
		ds.TextField { value = name, label = locale.t("panel.home.editor.name"), w_full = true, autofocus = true },
		ds.TextArea { value = command, label = locale.t("panel.home.editor.command"), rows = 3, max_rows = 8, w_full = true, font = "$font.mono" },
		ui.column {
			w_full = true,
			gap = "$space.2",
			ui.text { locale.t("panel.home.editor.icon"), text_size = "$font.size.sm", weight = "$font.weight.medium", color = "$text.secondary" },
			ui.row { id = "panel-home-icons", role = "radiogroup", label = locale.t("panel.home.editor.icon"), gap = "$space.1", table.unpack(icons) },
		},
		ds.Checkbox { value = setup, label = locale.t("panel.home.editor.setup") },
		ui.show(function(): boolean
			return problem:get() ~= nil
		end, ui.text {
			function(): string
				return problem:get() or ""
			end,
			id = "panel-home-editor-problem",
			literal = true,
			wrap = true,
			text_size = "$font.size.sm",
			color = "$danger",
		}),
		ui.show(function(): boolean
			return edit_id:get() ~= nil
		end, ui.row {
			w_full = true,
			ds.Button {
				locale.t("panel.home.editor.delete"),
				tone = "ghost",
				size = "sm",
				color = "$danger",
				on_click = function()
					deleting:set(true)
				end,
			},
		}),
	}
	local confirm_delete = ds.Dialog {
		open = deleting,
		tone = "danger",
		title = locale.t("panel.home.editor.delete_title") :: any,
		body = function(): string
			return locale.s("panel.home.editor.delete_body", { name = trim(name:get()) })
		end,
		confirm = { label = locale.t("panel.home.editor.delete_confirm") :: any, on_click = delete },
	}

	return ui.show(function(): boolean
		local s = now()
		return ctx:get() ~= nil and not (s and s.state == "unsupported")
	end, ui.column {
		id = "panel-home-actions",
		w_full = true,
		gap = "$zeron.list.gap",
		PanelHome.Heading { label = locale.t("panel.home.actions") },
		ui.show(function(): boolean
			local s = now()
			return (s == nil or s.state == "loading") and #list:get() == 0
		end, note(function(): string
			return locale.s("panel.home.actions_loading")
		end)),
		ui.show(function(): boolean
			local s = now()
			return s ~= nil and s.state == "failed"
		end, ui.column {
			w_full = true,
			gap = "$zeron.list.gap",
			note(function(): string
				local s = now()
				return if s and s.message then s.message else ""
			end),
			PanelHome.Row {
				id = "panel-home-actions-retry",
				icon = "refresh",
				label = locale.t("panel.home.retry"),
				tone = "muted",
				on_click = function()
					local c = context()
					if c then
						load(c)
					end
				end,
			},
		}),
		ui.each(list, action_row, {
			key = function(a: any): string
				return a.id
			end,
			w_full = true,
			gap = "$zeron.list.gap",
		}),
		ui.each(imports, import_row, {
			key = function(d: any): string
				return d.name
			end,
			w_full = true,
			gap = "$zeron.list.gap",
		}),
		ui.show(function(): boolean
			local s = now()
			return s ~= nil and s.snapshot ~= nil and s.snapshot.issue ~= nil
		end, note(function(): string
			local s = now()
			return if s and s.snapshot and s.snapshot.issue then s.snapshot.issue else ""
		end)),
		PanelHome.Row {
			id = "panel-home-add-action",
			icon = "plus",
			label = locale.t("panel.home.add_action"),
			tone = "muted",
			on_click = function()
				edit(nil)
			end,
		},
		ui.div { hook = false, editor, confirm_delete },
	})
end

-- ---------------------------------------------------------------------------
-- The session's lanes.

-- Slate: a state as the rows read it: a native subagent's "running" is
-- working, a state ds has no glyph for (idle) none.
local function kind_of(s: string?): string?
	local k = if s == "running" then "working" else s
	return if k and status.KINDS[k :: any] then k else nil
end
-- Keep busy side chats visible, including those waiting for a response.
local AT_WORK = { working = true, waiting = true, connecting = true, input = true, approval = true, plan = true }

-- A one-shot request can arrive before the panel mounts, or while it is
-- already open. Only the target chat and section may consume it.
local reveal = ui.state("slate_panel_related", nil :: { parent: string, part: string }?)
ui.effect(function()
	local id = route.current:get().session
	local wanted = reveal:peek()
	if wanted and wanted.parent ~= id then reveal:set(nil) end
end)

function M.reveal_related(sid: string, part: string)
	ui.batch(function()
		if part == "side" or part == "both" then
			folds:set_key(`{sid}/side`, nil)
			whole:set_key(`{sid}/side`, true)
		end
		if part ~= "side" then folds:set_key(`{sid}/subagents`, nil) end
		reveal:set({ parent = sid, part = part })
	end)
end

-- Side chats keep their live rows. Subagents have a bounded preview.
-- Showing the full list never marks a child as read or resolved.
type LanesPart = {
	parent: string,
	agents: boolean?,
	id: string,
	list: string,
	label: string,
	items: () -> { any },
	name: (any) -> string,
	on_open: (any) -> (),
	menu: (any) -> { any }?,
	-- A side chat's or Zeron subagent's corner under the pointer.
	archive: ((any) -> ())?,
	-- What its title adds under the pointer before its "…" (side chats':
	-- a new one).
	plus: Node?,
	options: () -> { any },
	open: () -> boolean,
	on_toggle: () -> (),
	whole: () -> boolean,
	on_whole: (on: boolean) -> (),
}

local function request_label(n: number, kind: string?): string
	local zh = ui.locale.current == "zh-Hans"
	if n == 1 then
		if kind == "approval" then return locale.s("ds.transcript.delegated.needs_approval") end
		if kind == "input" then return if zh then "需要输入" else "Needs input" end
		if kind == "plan" then return locale.s("ds.status.plan") end
	end
	return if zh then `{n} 项待处理` else `{n} pending`
end

local function lanes_part(p: LanesPart): Node
	local all = ui.computed(p.items)
	-- (Most pressing first, then newest; as they came, else.)
	local ordered = ui.computed(function(): { any }
		local list = table.clone(all:get())
		local came: { [any]: number } = {}
		for i, l in list do
			came[l] = i
		end
		local function rank(l: any): number
			if l.result and l.result.resolved then return 100 end
			return if l.status then SessionRow.URGENCY[l.status] or 99 else 99
		end
		table.sort(list, function(a: any, b: any): boolean
			local x, y = rank(a), rank(b)
			if x ~= y then
				return x < y
			end
			if (a.at or 0) ~= (b.at or 0) then
				return (a.at or 0) > (b.at or 0)
			end
			return came[a] < came[b]
		end)
		return list
	end)
	-- (A row seen at work stays, past the cap, once its work is over: it
	-- never drops out from under the eye. Until the part folds, or the home
	-- is built again.)
	local kept: { [string]: boolean } = {}
	local expanded = {
		["More agents"] = ui.use_state(false),
		Archived = ui.use_state(false),
	}
	local shown = ui.computed(function(): { rows: { any }, hidden: number }
		local rows, hidden, others = {}, 0, 0
		local whole = p.whole()
		if not p.open() then
			table.clear(kept)
		end
		local more, archived = {}, {}
		for _, l in ordered:get() do
			if l.result and l.result.archived then
				table.insert(archived, l)
			elseif p.agents then
				table.insert(if #rows < PanelHome.LANE_FIRST then rows else more, l)
			elseif l.status and AT_WORK[l.status] then
				kept[l.id] = true
				table.insert(rows, l)
			elseif kept[l.id] then
				table.insert(rows, l)
			elseif others < PanelHome.LANE_FIRST then
				others += 1
				table.insert(rows, l)
			else
				hidden += 1
				if whole then
					table.insert(rows, l)
				end
			end
		end
		local function section(label: string, items: { any })
			local count = #items
			if count == 0 then return end
			local open = expanded[label]:get()
			local pager = label == "More agents"
			local requests = 0
			if pager and not open then
				for _, l in items do
					if l.status == "approval" or l.status == "input" or l.status == "plan" then
						requests += 1
					end
				end
			end
			local title = label
			if pager then
				title = if open then locale.s("ds.sidebar.show_less")
					else locale.s("ds.sidebar.show_more", { n = count })
				if requests > 0 then
					title ..= " · " .. request_label(requests, nil)
				end
			end
			-- One pager below all non-archived agents, including settled ones.
			local disclosure = {
				pager = pager, open = open,
				id = `section:{label}`, section = label, title = title, count = count,
				label = if pager then title else `{title} ({count})`,
			}
			if not pager then table.insert(rows, disclosure) end
			if open then
				for _, item in items do table.insert(rows, item) end
			end
			if pager then table.insert(rows, disclosure) end
		end
		section("More agents", more)
		section("Archived", archived)
		return { rows = rows, hidden = hidden }
	end)
	local rows = ui.computed(function(): { any }
		return shown:get().rows
	end)
	-- A new batch starts folded even if the last batch was expanded.
	if p.agents then
		local settled = false
		ui.effect(function()
			local present = {}
			local live = false
			for _, l in all:get() do
				if not (l.result and l.result.resolved) then
					live = true
					break
				end
			end
			if p.open() then
				for _, row in rows:get() do
					if row.section then present[row.section] = true end
				end
			end
			for label, toggle in expanded do
				local new_batch = label == "More agents" and settled and live
				if (new_batch or not present[label]) and toggle:peek() then toggle:set(false) end
			end
			settled = not live
		end)
	end
	local header = ui.ref()
	ui.effect(function()
		local wanted = reveal:get()
		if not wanted or wanted.parent ~= p.parent then return end
		local part = wanted.part
		local target_agents = part ~= "side"
		if target_agents ~= (p.agents == true) then return end
		-- The header mounts once the parent has published its children.
		if not p.open() or not header:get() then return end
		if p.agents then
			expanded[if part == "archive" then "Archived" else "More agents"]:set(true)
		end
		-- The panel and fold need their final height before the scroll
		-- extent includes the extra rows. Abandon a stale navigation.
		ui.after(SessionRow.FOLD.open, function()
			local current = header:peek()
			reveal:set(nil)
			if current and route.current:peek().session == p.parent and p.open() then
				current:scroll_into_view({ block = "start", animate = false })
			end
		end)
	end)
	local function paged(): boolean
		return shown:get().hidden > 0
	end
	-- (Show N more eases the list open, what's under it going with it, as
	-- the sidebar's groups do; Show less lands at once.)
	local target = ui.computed(function(): number
		return #rows:get() * PanelHome.LANE_H
	end)
	local eased = ui.use_state(target:peek())
	local going: any = nil
	ui.effect(function()
		local to = target:get()
		if going then
			going:cancel()
			going = nil
		end
		if to <= eased:peek() then
			eased:set(to)
			return
		end
		going = anime.animate(eased, motion.params({ value = to, duration = 260, ease = "out(3)" }))
	end)
	local function list_h(): number
		return math.floor(math.min(eased:get(), target:get()) + 0.5)
	end
	-- As in the transcript, requests take priority over the running count.
	-- Count the whole list, even when the preview or section is folded.
	local summary = ui.computed(function(): string
		local running, requests = 0, 0
		local kind: string? = nil
		for _, lane in all:get() do
			local k = lane.status
			if k == "input" or k == "approval" or k == "plan" then
				requests += 1
				kind = k
			elseif k and AT_WORK[k] then
				running += 1
			end
		end
		if requests > 0 then
			return request_label(requests, kind)
		elseif running > 0 then
			return locale.s("ds.transcript.delegated.running", { n = running })
		end
		return ""
	end)

	local function row(first: any, _i: State<number>, now: State<any>): Node
		if first.section then
			local toggle = expanded[first.section]
			-- Reuse the lane's icon slot, title origin and time inset.
			return ui.div {
				w_full = true, h = PanelHome.LANE_H,
				SessionRow.Frame {
					class = "panel-home-disclosure",
					panel_icon = PanelHome.ICON,
					name = function() return now:get().label end,
					on_click = function() toggle:set(not now:peek().open) end,
					lead = Icon {
						name = function()
							if first.pager then
								return if now:get().open then "alt-arrow-up" else "alt-arrow-down"
							end
							return if now:get().open then "alt-arrow-down" else "alt-arrow-right"
						end,
						size = 14,
					},
					words = SessionRow.line(
						FadeText {
							function() return now:get().title end,
							grow = 1, min_w = 0, color = "$text.secondary", text_size = "$font.size.md",
							weight = "$font.weight.regular",
						},
						if first.pager then nil else SessionRow.hint(function() return tostring(now:get().count) end)
					),
				},
			}
		end
		local function lane(): any
			return now:get()
		end
		local function cur(): SessionRow.Session
			local l = lane()
			return { id = l.id, title = l.title, status = l.status, agent = l.agent, harness = l.harness, agent_icon = l.agent_icon, time = l.at, turn_start = l.turn_start }
		end
		local hovered = ui.use_state(false)
		local function strong(): boolean
			local l = lane()
			if p.agents then return hovered:get() or not (l.result and l.result.resolved) end
			return l.status ~= nil
		end
		local archive = p.archive
		local body = SessionRow.Frame {
			class = "panel-home-lane",
			panel_icon = PanelHome.ICON,
			name = function(): string
				return p.name(lane())
			end,
			hovered = hovered,
			on_click = function()
				p.on_open(now:peek())
			end,
			-- (Its agent's mark, always: the sidebar's Harness hides a
			-- session's, never a lane's.)
			lead = SessionRow.mark(cur, strong),
			words = SessionRow.line(
				ui.row {
					class = "session-title",
					grow = 1,
					min_w = 0,
					items = "center",
					FadeText {
						function(): string
							return lane().title
						end,
						grow = 1,
						text_size = "$font.size.md",
						-- (Regular, strong or not, as Slate's rows are: it stands
						-- out by its ink alone.)
						weight = "$font.weight.regular",
						color = function(): string
							return if strong() then "$text.primary" else "$text.secondary"
						end,
					},
				},
				-- (On another device than its session: which, quietly.)
				ui.show(function(): boolean
					return lane().device ~= nil
				end, SessionRow.hint(function(): string
					return locale.s("shell.add_project.on_device", { device = lane().device or "" })
				end)),
				SessionRow.Corner {
					cur = cur,
					hovered = hovered,
					clock = true,
					action = if archive and first.child
						then SessionRow.corner_button("ds.sidebar.archive", "archive-minimalistic", function()
							archive(now:peek())
						end)
						else nil,
				}
			),
		}
		return ui.div {
			w_full = true,
			h = PanelHome.LANE_H,
			ContextMenu {
				label = locale.t("ds.sidebar.session_actions"),
				ring = "$radius.md",
				w_full = true,
				shrink = 0,
				items = function(): any
					return p.menu(now:peek())
				end,
				body,
			},
		}
	end

	-- Its "…" (and side chats' "+") under the pointer, as the sidebar's own
	-- sections have them.
	local menu_open = ui.use_state(false)
	local hovered = ui.use_state(false)
	local open_at: ((x: number, y: number) -> boolean)? = nil
	local dots_ref = ui.ref()
	local dots = ds.IconButton {
		id = `{p.id}-options`,
		ref = dots_ref,
		icon = "more-horizontal",
		label = locale.t("ds.sidebar.section_options"),
		tooltip = locale.s("ds.sidebar.section_options"),
		size = "sm",
		tone = "quiet",
		lit = menu_open,
		on_click = function()
			local el, at = dots_ref:peek(), open_at
			if not (el and at) then
				return
			end
			local menu_w = (ui.theme.get("zeron.menu.width") :: number?) or 232
			local x, y, w, h = el.x or 0, el.y or 0, el.width or 0, el.height or 0
			at(x + w - menu_w, y + h + 4)
		end,
	}
	-- Keep a pending request reachable even with a folded list.
	local function request(): any
		for _, lane in ordered:get() do
			if lane.status == "approval" or lane.status == "input" or lane.status == "plan" then return lane end
		end
		return nil
	end
	local function needs(): boolean
		return p.agents == true and request() ~= nil
	end
	local jump = ui.show(needs, ui.button {
		id = "slate-jump-request", label = function() return summary:get() end,
		tooltip = "Open the next request",
		h = 22, px = "$space.1", py = 0, rounded = "$radius.sm", shrink = 0,
		bg = "#00000000", color = "$accent", hover = { bg = "$hover" },
		on_click = function()
			local target = request()
			if target then p.on_open(target) end
		end,
		ui.text {
			function(): string return summary:get() end,
			literal = true, text_size = "$font.size.xs", tabular = true,
		},
	})
	local part = ui.column {
		id = p.id,
		class = "panel-home-fold",
		w_full = true,
		gap = "$zeron.list.gap",
		SessionRow.Section {
			title = locale.t(p.label),
			hovered = hovered,
			summary = function(): string
				return summary:get()
			end,
			open = p.open,
			on_toggle = p.on_toggle,
			count = function(): number
				return #all:get()
			end,
			-- Keep the request on the timer edge when the menu appears.
			trail = ui.row {
				shrink = 0, items = "center", gap = "$space.1",
				p.plus,
				ui.show(function(): boolean return hovered:get() or menu_open:get() end, dots),
				jump,
			},
			trail_shown = function(): boolean
				return needs() or hovered:get() or menu_open:get()
			end,
			frame = {
				id = `{p.id}-head`,
				ref = header,
				-- Match the end of a row's time, allowing for the button inset.
				pr = "$space.1",
				w_full = true,
				role = "button",
				label = locale.t(p.label),
				expanded = p.open,
				focusable = true,
				focus = control.ring,
				rounded = PanelHome.inner(4),
				on_key = function(e: any): boolean?
					if (e.key == "Enter" or e.key == " ") and not (e.cmd or e.ctrl or e.alt) then
						p.on_toggle()
						return true
					end
					return nil
				end,
			},
		},
		SessionRow.Fold {
			open = p.open,
			h = function(): number
				return list_h() + (if paged() then PanelHome.LANE_H else 0)
			end,
			body = ui.column {
				w_full = true,
				ui.div {
					w_full = true,
					overflow = "hidden",
					h = list_h,
					ui.list {
						id = p.list,
						data = rows,
						key = function(l: any): string
							return l.id
						end,
						row = row,
						height = PanelHome.LANE_H,
						w_full = true,
						virtualize = "ancestor",
					},
				},
				ui.show(paged, ui.div {
					w_full = true,
					h = PanelHome.LANE_H,
					SessionRow.Pager {
						id = `{p.list}-pager`,
						panel_icon = PanelHome.ICON,
						whole = p.whole,
						more = function(): number
							return shown:get().hidden
						end,
						on_click = function()
							p.on_whole(not p.whole())
						end,
					},
				}),
			},
		},
	}
	return ui.show(
		function(): boolean
			return #all:get() > 0
		end,
		ContextMenu {
			label = locale.t("ds.sidebar.section_options"),
			open = menu_open,
			w_full = true,
			hook = function(at: (x: number, y: number) -> boolean)
				open_at = at
			end,
			items = function(): any
				return p.options()
			end,
			part,
		}
	)
end

local function lanes(props: Props, sid: string): Node
	local function fold(part: string): () -> boolean
		return function(): boolean
			return folds:get()[`{sid}/{part}`] ~= true
		end
	end
	local function toggle(part: string): () -> ()
		return function()
			local k = `{sid}/{part}`
			folds:set_key(k, if folds:peek()[k] == true then nil else true)
		end
	end
	-- A part's group's fold (ports: one list, never grouped).
	local function group_open(part: string): (key: string) -> boolean
		return function(key: string): boolean
			return folds:get()[`{sid}/{part}/g/{key}`] ~= true
		end
	end
	local function group_toggle(part: string): (key: string) -> ()
		return function(key: string)
			local k = `{sid}/{part}/g/{key}`
			folds:set_key(k, if folds:peek()[k] == true then nil else true)
		end
	end
	local function shown_whole(part: string): (key: string) -> boolean
		return function(key: string): boolean
			return whole:get()[`{sid}/{part}/{key}`] == true
		end
	end
	local function show_whole(part: string): (key: string, on: boolean) -> ()
		return function(key: string, on: boolean)
			whole:set_key(`{sid}/{part}/{key}`, if on then true else nil)
		end
	end
	-- How the sidebar's view draws sessions (ports' rows follow its density).
	local function view(): { [string]: any }
		local v = sidebar_view:get()
		return if type(v) == "table" then v else {}
	end
	-- A finished lane's state shows until it's seen (screens/panel/
	-- lanes_seen: its tab in front), then its time, as the sidebar's.
	local function showing(id: string, status: string?, at: number?): string?
		if (status == "done" or status == "failed") and not lanes_seen.unseen({ id = id, status = status, at = at }) then
			return nil
		end
		return status
	end
	-- Slate: a child chat's row: its own agent (an ACP registry agent by
	-- its harness and icon), and its device's name where it isn't its
	-- session's.
	local asks = ui.shared("chat.asks", {} :: { [string]: string })
	local function child_lane(c: any, at: number?, parent: sessions.Chat?): any
		local ask = asks:get()[c.id]
		local other: string? = nil
		if parent and c.device and c.device ~= parent.device then
			local d = device_of(c.device)
			other = if d then d.name else locale.s("ds.sidebar.unknown_device")
		end
		return {
			id = c.id,
			title = c.title,
			status = if ask == "approval" then "approval" elseif ask == "question" then "input"
				else showing(c.id, kind_of(c.status), c.updated),
			agent = c.agent or (if c.harness then nil elseif parent then parent.agent else nil),
			harness = c.harness,
			agent_icon = c.agent_icon,
			at = at,
			device = other,
			child = c,
		}
	end
	-- Side chats and forks: the session's children that aren't subagents.
	local side = ui.computed(function(): { any }
		local out = {}
		local parent = chat_of(sid)
		for _, c in (if props.side then props.side(sid) else {}) do
			-- (A subagent Zeron spawned is listed with the subagents.)
			if c.child_kind ~= "subagent" then
				table.insert(out, child_lane(c, c.updated, parent))
			end
		end
		return out
	end)
	-- Subagents, both kinds: the harness's own (the open chat's transcript
	-- says them, so only while it's this session; its session's harness's
	-- mark, never on another device) and the child chats Zeron spawned as
	-- subagents (the session's, open or not). Both `at`s are unix seconds
	-- (a message's start; when a child was made, not its turn's `since`, so
	-- it doesn't move as a turn ends), so they sort together.
	local subs = ui.computed(function(): { any }
		local parent = chat_of(sid)
		local out = {}
		local s = store.session:get()
		if s and s.id == sid and props.subagents then
			for _, a in props.subagents() do
				table.insert(out, {
					id = a.ref,
					title = a.title,
					status = showing(a.ref, kind_of(a.status), a.at),
					agent = if parent then parent.agent else nil,
					harness = if parent then (parent :: any).harness else nil,
					agent_icon = if parent then (parent :: any).agent_icon else nil,
					at = a.at,
					-- (Its clock counts from its own start.)
					turn_start = a.at,
					sub = a,
				})
			end
		end
		for _, c in (if props.side then props.side(sid) else {}) do
			if c.child_kind == "subagent" then
				table.insert(out, child_lane(c, c.created, parent))
			end
		end
		for _, l in out do
			local r = resolution.result(sid, l.child or l.sub)
			l.result = r
			if r then
				l.at = resolution.completed_at(l.child or l.sub, r) or l.at
				l.status = if r.resolved then nil elseif r.status == "failed" then "failed"
					elseif not r.reviewed then "done" else nil
			end
		end
		return out
	end)
	-- Slate: a subagent's row opens its lane: the harness's own read only,
	-- a Zeron-spawned one as its side chat is (its composer kept).
	local function open_sub(l: any)
		if l.child then
			if props.open_side then
				props.open_side(sid, l.child)
			end
		elseif props.open_subagent then
			props.open_subagent(sid, l.sub)
		end
	end
	-- A child chat's menu: the sidebar's own session menu (screens/shell/
	-- sidebar `session_menu`), where the sidebar's there.
	local function side_menu(l: any): { any }?
		local sidebar: any = boundary.load("@app/screens/shell/sidebar")
		if sidebar and sidebar.session_menu then
			return sidebar.session_menu(l.id)
		end
		return nil
	end
	-- A child chat archived from its corner, as the sidebar's rows do.
	local function side_archive(l: any)
		local sidebar: any = boundary.load("@app/screens/shell/sidebar")
		if sidebar and sidebar.archive then
			sidebar.archive(l.id)
		end
	end
	-- Both parts' own menu: every finished lane of the session not yet
	-- seen marked seen, at once.
	local function unread(): { any }
		local out = {}
		for _, list in { side:get(), subs:get() } do
			for _, l in list do
				-- (Their state shows done or failed only while unseen.)
				if l.status == "done" or l.status == "failed" then
					table.insert(out, { id = l.id, at = l.at })
				end
			end
		end
		return out
	end
	local function lanes_options(): { any }
		local waiting = unread()
		return {
			{
				label = locale.s("panel.home.mark_all_read"),
				icon = "check-circle",
				disabled = #waiting == 0,
				on_select = function()
					lanes_seen.mark_all(waiting)
					resolution.action(sid, "review")
				end,
			},
		}
	end
	-- A part shown whole ("Show less") or not, per session.
	local function whole_of(key: string): () -> boolean
		return function(): boolean
			return whole:get()[`{sid}/{key}`] == true
		end
	end
	local function set_whole(key: string): (on: boolean) -> ()
		return function(on: boolean)
			whole:set_key(`{sid}/{key}`, if on then true else nil)
		end
	end
	-- Slate: Side chats' "+": a new side chat of the session, where the
	-- session is.
	local new_side = props.new_side_chat
	local plus: Node? = if new_side
		then ds.IconButton {
			id = "panel-home-side-new",
			icon = "plus",
			label = locale.t("chat.lanes.new_side_chat"),
			tooltip = locale.s("chat.lanes.new_side_chat"),
			size = "sm",
			tone = "quiet",
			on_click = function()
				new_side(sid)
			end,
		}
		else nil
	-- (Ports: a part of something else than sessions, its rows' glyph
	-- always leading, never grouped; its rows' tooltip and menu.)
	local function part(id: string, list: string, label: string, key: string, items: () -> { any }, name: (any) -> string, on_open: (any) -> (), menu: (any) -> { any }?, icon: (any) -> string?, tooltip: (any) -> string): Node
		return ui.show(
			function(): boolean
				return #items() > 0
			end,
			PanelHome.Lanes {
				id = id,
				list = list,
				label = locale.t(label),
				open = fold(key),
				on_toggle = toggle(key),
				group_open = group_open(key),
				on_group_toggle = group_toggle(key),
				expanded = shown_whole(key),
				on_expand = show_whole(key),
				-- The sidebar's view, whole: as it draws sessions.
				view = view :: any,
				flat = true,
				tooltip = tooltip,
				icon = icon :: any,
				menu = menu,
				items = items,
				name = name,
				on_open = on_open,
			}
		)
	end
	-- Its ports: the dev servers running for it (the engine's previews,
	-- watched while the home shows, screens/panel/previews), as the shipping
	-- app's session card lists them (shell/session_info.rs `render_session_ports`):
	-- the process serving each (its command line in its tooltip) and its
	-- port, opening it in a browser tab of the panel; its menu opens it
	-- there or in the default browser, or copies its address. Held as
	-- `Previews.hold` holds them: a test's server, open a moment, never
	-- shows; one closed stays a while, faded.
	ui.effect(function()
		if props.showing() then
			ui.on_cleanup(Previews.use(sid))
		end
	end)
	local held = Previews.hold(function(): string?
		return sid
	end)
	local ports = ui.computed(function(): { any }
		local out = {}
		for _, sv in held() do
			local host = string.match(sv.url or "", "^%a+://([^/]+)") or ""
			local name = if sv.name and sv.name ~= "" then sv.name else host
			local process = if type(sv.process) == "string" and sv.process ~= "" then sv.process else nil
			table.insert(out, {
				id = `port:{sv.id}:{sv.port}`,
				-- (What runs it; else what the engine makes of it, "HTTP server".)
				title = process or name,
				corner = `:{sv.port}`,
				detail = if sv.remote and sv.device and sv.device ~= "" then `{sv.device} · {host}` else host,
				url = sv.url,
				faded = sv.closed == true,
				command = if type(sv.command) == "string" and sv.command ~= "" then sv.command else nil,
				closed = sv.closed == true,
			})
		end
		return out
	end)
	local function port_tip(l: any): string
		local says = l.command or l.url or l.title
		return if l.closed then `{locale.s("panel.home.port_closed")}\n{says}` else says
	end
	local function port_menu(l: any): { any }?
		local url = l.url
		if type(url) ~= "string" or url == "" then
			return nil
		end
		return M.port_menu(url, function()
			if props.open_url then
				props.open_url(sid, url)
			end
		end)
	end
	-- Local previews that can't open now (the engine's proxy): one plain
	-- line, its why only in its tooltip; only while a port's open (one kept
	-- a while, closed, has nothing to open).
	local trouble = ui.computed(function(): string?
		for _, l in ports:get() do
			if not l.closed then
				return Previews.trouble(sid)
			end
		end
		return nil
	end)
	return ui.column {
		id = "panel-home-lanes",
		w_full = true,
		gap = "$space.3",
		ui.column {
			w_full = true,
			gap = "$zeron.list.gap",
			part("panel-home-ports", "panel-home-port-list", "panel.home.ports", "ports", function(): { any }
				return ports:get()
			end, function(l: any): string
				return locale.s("panel.browser.start.open_preview", { name = l.title })
			end, function(l: any)
				if props.open_url and l.url then
					props.open_url(sid, l.url)
				end
			end, port_menu, function(_l: any): string?
				return "global"
			end, port_tip),
			ui.show(function(): boolean
				return trouble:get() ~= nil
			end, ui.row {
				id = "panel-home-ports-trouble",
				role = "status",
				w_full = true,
				h = 24,
				px = "$space.2",
				items = "center",
				tooltip = Tooltip {
					function(): string
						return trouble:get() or ""
					end,
				},
				ui.text {
					locale.t("panel.home.previews_unavailable"),
					grow = 1,
					min_w = 0,
					truncate = true,
					text_size = "$font.size.sm",
					color = "$zeron.tone.warning.ink",
				},
			}),
		},
		lanes_part {
			parent = sid,
			id = "panel-home-side",
			list = "panel-home-side-list",
			label = "panel.home.side_chats",
			items = function(): { any }
				return side:get()
			end,
			name = function(l: any): string
				return locale.s("panel.home.open_side", { title = l.title })
			end,
			on_open = function(l: any)
				if props.open_side then
					props.open_side(sid, l.child)
				end
			end,
			menu = side_menu,
			archive = side_archive,
			plus = plus,
			options = lanes_options,
			open = fold("side"),
			on_toggle = toggle("side"),
			whole = whole_of("side"),
			on_whole = set_whole("side"),
		},
		lanes_part {
			parent = sid,
			id = "panel-home-subagents",
			agents = true,
			list = "panel-home-subagent-list",
			label = "panel.home.subagents",
			items = function(): { any }
				return subs:get()
			end,
			name = function(l: any): string
				return locale.s("panel.home.open_subagent", { title = l.title })
			end,
			on_open = open_sub,
			-- (A Zeron-spawned one is a chat: the sidebar's menu. The harness's
			-- own only opens: no chat of its own to rename, archive or link to.)
			menu = function(l: any): { any }?
				local entries = if l.child then side_menu(l) or {} else M.subagent_menu(function() open_sub(l) end)
				local entry = resolution.entry(sid, l.child or l.sub)
				if entry then table.insert(entries, 1, entry) end
				return entries
			end,
			archive = side_archive,
			options = function()
				local entries = lanes_options()
				local ready = false
				for _, l in subs:peek() do
					if l.result and l.result.status == "done" and not l.result.resolved then ready = true end
				end
				table.insert(entries, 1, {
					label = "Resolve completed", icon = "check", disabled = not ready,
					on_select = function() resolution.action(sid, "resolve") end,
				})
				return entries
			end,
			open = fold("subagents"),
			on_toggle = toggle("subagents"),
			whole = whole_of("subagents"),
			on_whole = set_whole("subagents"),
		},
	}
end

-- A port row's menu, on a secondary click: open it in the panel's browser,
-- or in the default browser; copy its address.
function M.port_menu(url: string, open: () -> ()): { any }
	return {
		{ label = locale.s("common.open"), icon = "global", on_select = open },
		{
			label = locale.s("panel.home.port_open_external"),
			icon = "arrow-up-right",
			on_select = function()
				require("@app/screens/panel/browser_api").open_externally(url)
			end,
		},
		{
			label = locale.s("panel.home.port_copy"),
			icon = "copy",
			on_select = function()
				ui.clipboard.write(url)
				ds.toast.show { title = locale.s("panel.home.port_copied"), tone = "success" }
			end,
		},
	}
end

-- A subagent row's menu, on a secondary click: open it.
function M.subagent_menu(open: () -> ()): { any }
	return { { label = locale.s("common.open"), icon = "side-chat", on_select = open } }
end

-- Slate: what can open, as T3 Code's right panel offers it with nothing
-- open (apps/web/src/components/RightPanelTabs.tsx, its surface launcher):
-- in the panel's middle, lifted by the top bar's height (`pb` of it), a
-- column no wider than 320 (`max-w-xs`) under a centred title (14, medium,
-- the text's own ink, 12 over the rows); each row 32 tall, 10 in, 8 round,
-- its icon (16) and its name (14) 10 apart, its key at its end, 2 between
-- rows, a wash under the pointer only.
local LAUNCHER_W, LAUNCHER_H, LAUNCHER_GAP, LAUNCHER_LIFT = 320, 32, 2, 38
local function launcher_button(id: string, icon: Icon.Name, label: any, key: string, run: () -> ()): Node
	return ui.row {
		id = id,
		class = "panel-home-choice",
		role = "button",
		label = label,
		focusable = true,
		cursor = "pointer",
		w_full = true,
		h = LAUNCHER_H,
		shrink = 0,
		px = ui.raw(10, "T3's px-2.5"),
		gap = ui.raw(10, "T3's gap-2.5"),
		items = "center",
		rounded = "$radius.lg",
		color = "$text.primary",
		hover = { bg = "$hover" },
		active = { bg = "$pressed" },
		focus = control.ring,
		on_click = run,
		on_key = function(e: any): boolean?
			if (e.key == "Enter" or e.key == " ") and not (e.cmd or e.ctrl or e.alt) then
				run()
				return true
			end
			return nil
		end,
		Icon { name = icon, size = 16 },
		ui.text { label, grow = 1, min_w = 0, truncate = true, text_size = ui.raw(14, "T3's text-sm") },
		ds.Kbd { text = key, size = "md", tone = "quiet" },
	}
end

-- ---------------------------------------------------------------------------
-- The page.

type Choice = { id: string, icon: Icon.Name, label: string, key: string, run: () -> () }

M.Page = ui.component(function(props: Props): Node
	local sid = props.session
	local choices: { Choice } = {
		-- (Browser first, as the shipping app's picker lists them.)
		{ id = "panel-open-browser", icon = "global", label = "panel.empty.browser", key = "B", run = function()
			props.open_kind("browser")
		end },
		{ id = "panel-open-files", icon = "folder-with-files", label = "panel.empty.files", key = "F", run = function()
			props.open_kind("files")
		end },
		{ id = "panel-open-terminal", icon = "terminal", label = "panel.empty.terminal", key = "T", run = function()
			props.open_kind("terminal")
		end },
	}
	-- (A new chat with no project: no folder for a file viewer to show.)
	if props.key == "no-project" then
		table.remove(choices, 2)
	end
	if sid and props.new_side_chat and props.fork then
		local new_side, fork = props.new_side_chat, props.fork
		table.insert(choices, { id = "panel-open-side-chat", icon = "side-chat", label = "panel.empty.side_chat", key = "S", run = function()
			new_side(sid)
		end })
		table.insert(choices, { id = "panel-open-fork", icon = "git-branch", label = "panel.empty.fork", key = "K", run = function()
			fork(sid)
		end })
	end
	local letters: { [string]: () -> () } = {}
	local rows: { Node } = {}
	for _, c in choices do
		letters[c.key] = c.run
		-- (Slate: with no session, T3 Code's launcher; a session's home keeps
		-- Zeron's rows among its parts.)
		if sid then
			table.insert(rows, PanelHome.Choice { id = c.id, icon = c.icon, label = locale.t(c.label), key = c.key, on_click = c.run })
		else
			table.insert(rows, launcher_button(c.id, c.icon, locale.t(c.label), c.key, c.run))
		end
	end
	-- Its letters heard while it's here (one home at a time: the last made).
	local mine: Live = {
		letters = letters,
		showing = props.keys_on or props.showing,
		pass = function(letter: string)
			passed:set({ key = letter, n = passed:peek().n + 1 })
		end,
	}
	live = mine
	ui.on_cleanup(function()
		if live == mine then
			live = nil
		end
	end)

	local parts: { Node } = {}
	if sid then
		table.insert(parts, info(sid))
		table.insert(parts, actions(props, sid))
	end
	table.insert(
		parts,
		if sid
			then ui.column {
				id = "panel-home-open",
				w_full = true,
				gap = "$zeron.list.gap",
				PanelHome.Heading { label = locale.t("panel.home.open") },
				ui.column {
					hook = "panel.empty",
					w_full = true,
					gap = "$zeron.list.gap",
					table.unpack(rows),
				},
			}
			else ui.column {
				id = "panel-home-open",
				w_full = true,
				ui.text {
					locale.t("panel.empty.title"),
					w_full = true,
					align = "center",
					mb = ui.raw(12, "T3's mb-3"),
					text_size = ui.raw(14, "T3's text-sm"),
					weight = "$font.weight.medium",
					color = "$text.primary",
				},
				ui.column {
					hook = "panel.empty",
					w_full = true,
					gap = ui.raw(LAUNCHER_GAP, "T3's gap-0.5"),
					table.unpack(rows),
				},
			}
	)
	if sid then
		table.insert(parts, lanes(props, sid))
	end

	-- Where it stands: in the panel's middle, its rows no wider than a
	-- list of rows is in ds (`zeron.form.list`: a row's icon, its words and
	-- the key at its end), each row's whole width still its target; and level with a
	-- new chat's composer, by the composer's own rule (screens/chat/dock:
	-- a little over the middle of the room under the title bar, read over
	-- the panel's whole height). What it's in is at least as tall as the
	-- scroll's window (measured) and centres it, the lift as room under it,
	-- never more than the room left: taller than the panel, it starts at the
	-- top and scrolls, nothing pushed out of reach.
	local view = ui.ref()
	local block = ui.ref()
	local room = ui.use_state(0)
	-- (Its middle that far over the scroll's: the composer's offset from the
	-- page's middle, less half the strip over it.)
	local lift = (props.above or 0) / 2 - Dock.hero_offset()
	local function under(): number
		local spare = room:get() - (block.height or 0)
		return ui.raw(math.clamp(2 * lift, 0, math.max(spare, 0)), "the composer's lift, as room under the block")
	end
	return ui.scroll {
		ref = view,
		id = "panel-empty",
		role = "group",
		label = locale.t("panel.home.label"),
		w_full = true,
		grow = 1,
		min_h = 0,
		overscroll = "contain",
		-- (Its edges fade where there's more to scroll to, as the sidebar's
		-- and Settings' lists do.)
		fade = { 24, 24 },
		fade_overflow = true,
		-- (What plugins' rows on it read: the session, and the letters it
		-- passes on.)
		provide = { session = sid, panel_key = passed },
		on_resize = function(size: { w: number, h: number })
			if math.abs(room:peek() - size.h) >= 0.5 then
				room:set(size.h)
			end
		end,
		ui.column {
			w_full = true,
			min_h = function(): number
				return room:get()
			end,
			justify = "center",
			items = "center",
			pb = if sid then under else ui.raw(LAUNCHER_LIFT, "T3's pb-(--workspace-topbar-height)"),
			ui.column {
				id = "panel-home-block",
				ref = block,
				w_full = true,
				max_w = if sid then ui.theme.get("zeron.form.list") :: number? else ui.raw(LAUNCHER_W, "T3's max-w-xs"),
				px = if sid then "$space.4" else ui.raw(24, "T3's px-6"),
				py = "$space.6",
				gap = "$space.5",
				table.unpack(parts),
			},
		},
	}
end)

return M
