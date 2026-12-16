-- The sidebar's quick view of the same lanes as the panel home. Reading
-- this list never opens a transcript or acknowledges an unseen result.
local sessions = require("@account/sessions")
local route = require("@app/screens/shell/route")
local view = require("@app/screens/shell/view")
local lanes = require("@app/screens/chat/lanes")
local store = require("@app/screens/chat/store")
local Pulls = require("@app/screens/shell/plugin_links")
local resolution = require("@app/screens/panel/resolution")
local panel = require("@app/screens/panel/state")
local seen = require("@app/screens/panel/lanes_seen")
local Menu = require("@ds/menu")
local Icon = require("@ds/icon")
local FadeText = require("@ds/fade_text")
local SessionRow = require("@ds/session_row")
local PanelHome = require("@ds/panel_home")
local status = require("@ds/status")
local locale = require("@ds/locale")
local control = require("@ds/control")

local M = {}
local asks = ui.shared("chat.asks", {} :: { [string]: string })
local LABEL = "Related chats"
local SECTIONS = { "More agents", "Completed", "Archived" }
type Child = {
	key: string, id: string, title: string, at: number?, device: string?,
	bucket: string?, toggle: string?, count: number?, pull: Pulls.Pull?, kind: status.Kind?, agent: boolean, summary: boolean?, heading: boolean?, divider: boolean?,
}
local function parent(id: string): sessions.Chat?
	for _, c in sessions.now:get().chats do
		if c.id == id then return c end
	end
	return nil
end

local function loaded(id: string): boolean
	local s = store.session:get()
	return s ~= nil and s.id == id and s.state == "ready"
end

local function kind(id: string, state: string?, at: number?): status.Kind?
	if state == "running" then state = "working" end
	if state == "done" or state == "failed" then
		if not seen.unseen({ id = id, status = state, at = at }) then return nil end
	end
	return if state and status.KINDS[state :: any] then state :: status.Kind else nil
end

local function outcome(id: string, c: any, k: status.Kind?): (status.Kind?, string?, number?)
	local r = resolution.result(id, c)
	if not r then return k, nil, nil end
	if r.resolved then
		local bucket = if r.archived then "Archived" elseif resolution.collapse:get() then "Completed" else nil
		return nil, bucket, resolution.completed_at(c, r)
	end
	return if r.status == "failed" then "failed" elseif not r.reviewed then "done" else nil, nil, nil
end

local function pager(label: string?): boolean
	return label == "More agents" or label == "More completed"
end

local function list(id: string, expanded: { [string]: boolean }?): { Child }
	local p = parent(id)
	local rows: { Child } = {}
	if not p then return rows end
	local pending = asks:get()
	for _, c in sessions.children(id) do
		local agent = c.child_kind == "subagent"
		local at = if agent then c.created else c.updated
		local state = if pending[c.id] == "approval" then "approval"
			elseif pending[c.id] == "question" then "input" else c.status
		local device = nil
		if c.device and c.device ~= p.device then
			device = locale.s("ds.sidebar.unknown_device")
			for _, d in sessions.devices:get() do
				if d.id == c.device then device = d.name; break end
			end
		end
		local icon, bucket, finished = outcome(id, c, kind(c.id, state, c.updated))
		table.insert(rows, {
			key = `chat:{c.id}`, id = c.id, title = c.title, at = finished or at, device = device,
			agent = agent, kind = icon, bucket = bucket,
		})
	end
	-- Native agents are published for the loaded transcript only.
	local native = if loaded(id) then lanes.subagents() else {}
	for _, a in native do
		local icon, bucket, finished = outcome(id, a, kind(a.ref, a.status, a.at))
		table.insert(rows, {
			key = `native:{a.ref}`, id = a.ref, title = a.title, at = finished or a.at,
			agent = true, kind = icon, bucket = bucket,
		})
	end
	if #native == 0 and (p.running_subagents or 0) > 0 then
		table.insert(rows, {
			key = "panel", id = id, title = "View subagents in panel", agent = true, summary = true,
		})
	end
	table.sort(rows, function(a, b)
		if a.agent ~= b.agent then return not a.agent end
		local x, y = SessionRow.URGENCY[a.kind or ""] or 99, SessionRow.URGENCY[b.kind or ""] or 99
		if x ~= y then return x < y end
		if a.at ~= b.at then return (a.at or 0) > (b.at or 0) end
		return a.key < b.key
	end)
	-- Count agents before adding PR rows. Keep a child's links with it
	-- and leave ordinary side chats and the native summary separate.
	local agents = 0
	for _, row in rows do
		if row.agent and not row.summary and not row.bucket then
			agents += 1
			if agents > PanelHome.LANE_FIRST then row.bucket = "More agents" end
		end
	end
	if expanded then
		local visible, buckets = {}, { ["More agents"] = {}, Completed = {}, Archived = {} }
		for _, row in rows do table.insert(if row.bucket then buckets[row.bucket] else visible, row) end
		for _, label in SECTIONS do
			local children = buckets[label]
			if #children == 0 then continue end
			local title = if label ~= "More agents" then `{label} ({#children})`
				elseif expanded[label] then locale.s("ds.sidebar.show_less")
				else locale.s("ds.sidebar.show_more", { n = #children })
			local disclosure = { id = label, key = `fold:{label}`, agent = true, toggle = label, count = #children, title = title }
			if label ~= "More agents" then table.insert(visible, disclosure) end
			if expanded[label] then
				local extra = if label == "Completed" then #children - PanelHome.LANE_FIRST else 0
				local all = expanded["More completed"]
				local limit = if extra > 0 and not all then PanelHome.LANE_FIRST else #children
				for i = 1, limit do table.insert(visible, children[i]) end
				if extra > 0 then
					table.insert(visible, {
						id = "More completed", key = "fold:More completed", agent = true, toggle = "More completed",
						title = if all then locale.s("ds.sidebar.show_less") else locale.s("ds.sidebar.show_more", { n = extra }),
					})
				end
			end
			if label == "More agents" then table.insert(visible, disclosure) end
		end
		rows = visible
	end
	local entries: { Child } = {}
	for i, row in rows do
		row.divider = i > 1 and rows[i-1].agent ~= row.agent
		row.heading = i == 1 or row.divider
		table.insert(entries, row)
		if row.key == `chat:{row.id}` then
			for _, pr in Pulls.list(row.id) do
				local repo = string.match(pr.url, "^https://github%.com/([^/]+/[^/]+)/pull/")
				if repo then
					table.insert(entries, {
						key = `pr:{row.id}:{pr.url}`, id = row.id, agent = row.agent,
						title = `{repo}#{pr.number}`, pull = pr, bucket = row.bucket,
					})
				end
			end
		end
	end
	return entries
end

local function select_row(id: string, row: Child)
	if row.pull then
		Pulls.open(row.id, row.pull, id)
		return
	end
	local key = row.key
	-- A result can arrive or a chat be archived while the menu is open.
	local valid = false
	for _, row in list(id) do
		if row.key == key then valid = true; break end
	end
	if not valid then return end
	route.open_session(id)
	-- Panel routing follows the parent on the next UI turn. Never open a
	-- lane in a session the user has since left.
	ui.after(0, function()
		if route.current:peek().session ~= id or not parent(id) then return end
		if key == "panel" then
			panel.activate(`chat:{id}`, nil)
			view.set_files(true)
			return
		end
		for _, c in sessions.children(id) do
			if key == `chat:{c.id}` then
				lanes.open(id, { kind = "side_chat", id = c.id, title = c.title })
				return
			end
		end
		if loaded(id) then
			for _, a in lanes.subagents() do
				if key == `native:{a.ref}` then
					lanes.open_subagent(id, a)
					return
				end
			end
		end
	end)
end

local function heading(agent: boolean): string
	return locale.s(if agent then "panel.home.subagents" else "panel.home.side_chats")
end

-- Also reachable from the chat menu when there is no active count.
function M.entry(id: string): any
	local entries = {}
	local section: boolean? = nil
	local buckets = { ["More agents"] = {}, Completed = {}, Archived = {} }
	local count = { ["More agents"] = 0, Completed = 0, Archived = 0 }
	for _, row in list(id) do
		if section ~= row.agent then
			section = row.agent
			table.insert(entries, { heading = heading(row.agent) })
		end
		if row.bucket and not row.pull then count[row.bucket] += 1 end
		table.insert(if row.bucket then buckets[row.bucket] else entries, {
			label = row.title, icon = if row.pull then "pull-request" elseif row.agent then "bot" else "side-chat",
			on_select = function() select_row(id, row) end,
		})
	end
	for _, label in SECTIONS do
		if count[label] > 0 then
			table.insert(entries, { label = if label == "More agents" then locale.s("ds.sidebar.show_more", { n = count[label] }) else `{label} ({count[label]})`, icon = if label == "More agents" then "bot" else "check-circle", submenu = buckets[label] })
		end
	end
	return if #entries > 0 then { label = LABEL, icon = "side-chat", submenu = entries } else nil
end

local function corner(row: Child): Node
	if row.count then return SessionRow.hint(tostring(row.count)) end
	local k = row.kind
	if k then
		local label = if k == "working" then "Running" elseif k == "input" or k == "approval" then "Needs you" else status.KINDS[k].label
		return ui.row {
			shrink = 0, gap = "$space.1", items = "center",
			status.StatusIcon { kind = k, size = 12 },
			ui.text { label, text_size = "$font.size.xs", color = "$text.secondary" },
		}
	end
	if row.summary then return Menu.chevron() end
	return SessionRow.hint(function(): string
		return if row.at then status.ago(status.since(row.at)) else ""
	end)
end

local function content(id: string, open: State<boolean>): Node
	local expanded = ui.use_state({} :: { [string]: boolean })
	local rows = ui.computed(function(): { Child }
		return if open:get() then list(id, expanded:get()) else {}
	end)
	ui.effect(function()
		if open:get() and #rows:get() == 0 then open:set(false) end
	end)
	local function item(first: Child, _i: number, now: State<Child>): Node
		local function current(): Child return now:get() end
		if first.pull then
			return ui.menu_item(Menu.look {
				label = first.title,
				on_click = function()
					local row = current()
					open:set(false)
					select_row(id, row)
				end,
				ui.div { w = "$zeron.menu.glyph.box", shrink = 0 },
				ui.div { color = "$text.secondary", Icon { name = "pull-request", size = 13 } },
				FadeText {
					first.title, grow = 1, min_w = 0, color = "$text.secondary", text_size = "$font.size.sm",
				},
			})
		end
		return ui.column {
			w_full = true,
			ui.show(function(): boolean return current().heading == true end, ui.column {
				w_full = true,
				ui.show(function() return current().divider == true end, Menu.Rule()),
				Menu.Heading { function() return heading(current().agent) end },
			}),
			ui.menu_item(Menu.look {
				label = function() return current().title end,
				keep_open = first.toggle ~= nil,
				on_click = function()
					local row = current()
					if row.toggle then
						if row.toggle == "Completed" then expanded:set_key("More completed", nil) end
						expanded:set_key(row.toggle, not expanded:peek()[row.toggle])
						return
					end
					open:set(false)
					select_row(id, row)
				end,
				Menu.glyph(function()
					local label = current().toggle
					if label and pager(label) then return if expanded:get()[label] then "alt-arrow-up" else "alt-arrow-down" end
					if label then return if expanded:get()[label] then "alt-arrow-down" else "alt-arrow-right" end
					return if current().agent then "bot" else "side-chat"
				end),
				FadeText {
					function()
						local c = current()
						if pager(c.toggle) then return c.title end
						return c.toggle or (if c.device then `{c.title} · {c.device}` else c.title)
					end,
					grow = 1, min_w = 0, color = "$text.primary", text_size = "$font.size.md",
				},
				if pager(first.toggle) then nil else ui.presence(function(): string
					local c = current()
					return `{c.kind or ""}:{c.at or 0}:{c.count or 0}`
				end, function() return corner(current()) end, { shrink = 0 }),
			}),
		}
	end
	return ui.scroll {
		id = "slate-related-chats",
		w_full = true, overscroll = "contain",
		h = function(): number
			local items = rows:get()
			local row = (ui.theme.get("zeron.menu.row") :: number?) or 28
			local gap = (ui.theme.get("zeron.list.gap") :: number?) or 2
			local head = (ui.theme.get("zeron.menu.heading") :: number?) or 24
			local height = #items * row + math.max(0, #items - 1) * gap
			for _, c in items do
				if c.heading then height += head end
				if c.divider then height += 1 end
			end
			return math.min(height, 310)
		end,
		ui.each(rows, item, { w_full = true, gap = "$zeron.list.gap", key = function(c: Child) return c.key end }),
	}
end

function M.button(id: string, count: () -> number, hovered: State<boolean>, open: State<boolean>): Node
	return ui.show(function(): boolean
		if count() > 0 or open:get() then return true end
		return hovered:get() and (#sessions.children(id) > 0 or (loaded(id) and #lanes.subagents() > 0))
	end, function(): Node
		return ui.menu(Menu.panel {
			open = open, label = LABEL,
			placement = { side = "right", align = "start", offset = 44 },
			w = 300, p = "$space.1",
			anchor = ui.button {
				label = LABEL, h = 18, px = "$space.1", shrink = 0,
				gap = "$space.1", items = "center", rounded = "$radius.md",
				bg = function() return if open:get() then "$hover" else "#00000000" end,
				hover = { bg = "$hover" }, focus = control.ring, color = "$text.secondary",
				on_click = function() open:set(true) end,
				SessionRow.subagents(count, true),
				ui.show(function() return count() == 0 end, Icon { name = "side-chat", size = 14 }),
			},
			build = function() return content(id, open) end,
		})
	end)
end

return M
