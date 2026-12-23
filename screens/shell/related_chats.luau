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
-- Five chats share the preview. Reserve two extra rows for linked PRs
-- and one for the action that opens the full list in the right panel.
local PREVIEW = PanelHome.LANE_FIRST
local LINK_ROWS = 2
type Child = {
	key: string, id: string, title: string, at: number?, device: string?,
	settled: boolean?, archived: boolean?, reveal: string?, count: number?, pull: Pulls.Pull?, kind: status.Kind?, agent: boolean, summary: boolean?, heading: boolean?, divider: boolean?,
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

local function outcome(id: string, c: any, k: status.Kind?): (status.Kind?, boolean?, number?)
	local r = resolution.result(id, c)
	if not r then return k, nil, nil end
	if r.resolved then
		return nil, r.archived, resolution.completed_at(c, r)
	end
	return if r.status == "failed" then "failed" elseif not r.reviewed then "done" else nil, nil, nil
end

local function children(id: string): { Child }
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
		local icon, archived, finished = outcome(id, c, kind(c.id, state, c.updated))
		table.insert(rows, {
			key = `chat:{c.id}`, id = c.id, title = c.title, at = finished or at, device = device,
			agent = agent, kind = icon, archived = archived, settled = finished ~= nil,
		})
	end
	-- Native agents are published for the loaded transcript only.
	local native = if loaded(id) then lanes.subagents() else {}
	for _, a in native do
		local icon, archived, finished = outcome(id, a, kind(a.ref, a.status, a.at))
		table.insert(rows, {
			key = `native:{a.ref}`, id = a.ref, title = a.title, at = finished or a.at,
			agent = true, kind = icon, archived = archived, settled = finished ~= nil,
		})
	end
	if #native == 0 and (p.running_subagents or 0) > 0 then
		table.insert(rows, {
			key = "panel", id = id, title = "View subagents in panel", agent = true, summary = true,
		})
	end
	table.sort(rows, function(a, b)
		if a.agent ~= b.agent then return not a.agent end
		if (a.settled == true) ~= (b.settled == true) then return not a.settled end
		local x, y = SessionRow.URGENCY[a.kind or ""] or 99, SessionRow.URGENCY[b.kind or ""] or 99
		if x ~= y then return x < y end
		if a.at ~= b.at then return (a.at or 0) > (b.at or 0) end
		return a.key < b.key
	end)
	return rows
end

local function preview(id: string): { Child }
	local sides, agents, archived = {}, {}, 0
	for _, row in children(id) do
		if row.archived then
			archived += 1
		else
			table.insert(if row.agent then agents else sides, row)
		end
	end

	-- Keep both kinds reachable when either has a large backlog.
	local side_count = math.min(#sides, math.max(math.floor(PREVIEW / 2), PREVIEW - #agents))
	local agent_count = math.min(#agents, PREVIEW - side_count)
	local hidden = #sides - side_count + #agents - agent_count
	local entries: { Child } = {}
	-- Further links remain available on the child’s context menu.
	local links = LINK_ROWS - (if archived > 0 then 1 else 0)
	local more_links: string? = nil
	local function add(rows: { Child }, count: number)
		for i = 1, count do
			local row = rows[i]
			row.heading = i == 1
			row.divider = i == 1 and #entries > 0
			table.insert(entries, row)
			if row.key ~= `chat:{row.id}` then continue end
			for _, pr in Pulls.list(row.id) do
				if links == 0 then
					more_links = if row.agent then "subagents" else "side"
					break
				end
				local repo = string.match(pr.url, "^https://github%.com/([^/]+/[^/]+)/pull/")
				if repo then
					table.insert(entries, {
						key = `pr:{row.id}:{pr.url}`, id = row.id, agent = row.agent,
						title = `{repo}#{pr.number}`, pull = pr,
					})
					links -= 1
				end
			end
		end
	end
	add(sides, side_count)
	add(agents, agent_count)
	if archived > 0 then
		table.insert(entries, {
			key = "archive", id = "archive", agent = true, reveal = "archive", count = archived,
			title = `Archived ({archived})`, heading = agent_count == 0, divider = agent_count == 0 and side_count > 0,
		})
	end
	if hidden > 0 or more_links then
		local target = if hidden == 0 then more_links
			elseif #sides == side_count then "subagents" elseif #agents == agent_count then "side" else "both"
		table.insert(entries, {
			key = "more", id = "more", agent = agent_count > 0, reveal = target,
			title = if hidden > 0 then locale.s("ds.sidebar.show_more", { n = hidden }) else "View in panel",
		})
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
	if not row.reveal then
		local valid = false
		for _, child in children(id) do
			if child.key == key then valid = true; break end
		end
		if not valid then return end
	end
	route.open_session(id)
	-- Panel routing follows the parent on the next UI turn. Never open a
	-- lane in a session the user has since left.
	ui.after(0, function()
		if route.current:peek().session ~= id or not parent(id) then return end
		if row.reveal or key == "panel" then
			require("@app/screens/panel/kept_tabs").restore(`chat:{id}`)
			panel.activate(`chat:{id}`, nil)
			view.set_files(true)
			require("@app/screens/panel/home").reveal_related(id, row.reveal or "subagents")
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
	for _, row in preview(id) do
		if row.heading then
			table.insert(entries, { heading = heading(row.agent) })
		end
		table.insert(entries, {
			label = row.title,
			icon = if row.reveal or row.summary then "arrow-right" elseif row.pull then "pull-request" elseif row.agent then "bot" else "side-chat",
			on_select = function() select_row(id, row) end,
		})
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
	local rows = ui.computed(function(): { Child }
		return if open:get() then preview(id) else {}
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
				on_click = function()
					local row = current()
					open:set(false)
					select_row(id, row)
				end,
				Menu.glyph(function()
					if current().reveal then return "arrow-right" end
					return if current().agent then "bot" else "side-chat"
				end),
				FadeText {
					function()
						local c = current()
						if c.count then return "Archived" end
						return if c.device then `{c.title} · {c.device}` else c.title
					end,
					grow = 1, min_w = 0, text_size = "$font.size.md",
					color = function() return if current().settled or current().reveal then "$text.secondary" else "$text.primary" end,
				},
				if first.key == "more" then nil else ui.presence(function(): string
					local c = current()
					return `{c.kind or ""}:{c.at or 0}:{c.count or 0}`
				end, function() return corner(current()) end, { shrink = 0 }),
			}),
		}
	end
	return ui.column {
		id = "slate-related-chats",
		w_full = true,
		ui.each(rows, item, { w_full = true, gap = "$zeron.list.gap", key = function(c: Child) return c.key end }),
	}
end

function M.button(id: string, count: () -> number, hovered: State<boolean>, open: State<boolean>, dim: (() -> number)?): Node
	return ui.show(function(): boolean
		if count() > 0 or open:get() then return true end
		return hovered:get() and (#sessions.children(id) > 0 or (loaded(id) and #lanes.subagents() > 0))
	end, function(): Node
		return ui.menu(Menu.panel {
			open = open, label = LABEL,
			placement = { side = "right", align = "start", offset = 44 },
			w = 300, p = "$space.1",
			anchor = ui.button {
				label = LABEL, h = 18, px = "$space.1", shrink = 0, opacity = dim,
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
