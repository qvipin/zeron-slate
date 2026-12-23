-- Resolution belongs to one result, never to the whole parent or all
-- future runs of the same agent. Native references are local to a parent.
local sessions = require("@account/sessions")
local state = require("@app/screens/panel/state")
local seen = require("@app/screens/panel/lanes_seen")
local lanes = require("@app/screens/chat/lanes")
local shared = require("@app/screens/chat/shared")
local store = require("@app/screens/chat/store")
local route = require("@app/screens/shell/route")
local view = require("@app/screens/shell/view")
local fit = require("@app/screens/shell/fit")
local asks = ui.shared("chat.asks", {} :: { [string]: string })
local drafts = ui.shared("chat.composer.drafts", {} :: { [string]: any })

local M = {}
-- Respect an existing opt-out when migrating the old review switch.
local enabled = ui.persist("slate_agents_auto", true)
M.auto = ui.persist("slate_agents_resolve", if enabled:peek() then "success" else "never")
-- The existing "success" preference follows the default delay.
local delays = { ["30s"] = 30, ["1m"] = 60, success = 120, ["5m"] = 300, reviewed = 120 }
M.hide_in_tray = ui.persist("slate_agents_collapse", true)
M.close_minutes = ui.persist("slate_agents_close_minutes", 5)
M.archive_days = ui.persist("slate_agents_archive_days", 0)

type Result = {
	stamp: number, status: string, finished: number?, reviewed: number?, resolved: number?,
	keep: boolean?, archived: boolean?,
}
local results = ui.persist("slate_agent_results", {} :: { [string]: Result })
local inactive: { [string]: number } = {}
local function identity(parent: string, id: string, native: boolean): string
	return `{#parent}:{parent}:{if native then "ref" else "chat"}:{id}`
end

local function terminal(status: string?): boolean
	return status == "done" or status == "failed"
end

-- Keep a confirmed outcome when reading clears Zeron's "done" indicator.
-- Never interpret a missing status alone as a successful run.
function M.result(parent: string, c: any): Result?
	local native = c.ref ~= nil
	if not native and c.child_kind ~= "subagent" then return nil end
	local id, stamp = c.ref or c.id, c.at or c.updated or 0
	if (not native and asks:get()[id]) or (c.status and not terminal(c.status)) then return nil end
	local r = results:get()[identity(parent, id, native)]
	if r and r.stamp == stamp and (c.status == nil or r.status == c.status) then return r end
	return nil
end

-- Child chats publish their last update. Native agents expose a start
-- time, so use the first observed completion for those instead.
function M.completed_at(c: any, r: Result): number?
	if not r.resolved then return nil end
	if not c.ref and c.updated and c.updated > 0 then return c.updated end
	return r.finished or r.resolved
end

local function loaded(): string?
	local current = store.session:get()
	return if current and current.state == "ready" then current.id else nil
end

local function each(parent: string, fn: (any) -> ())
	for _, c in sessions.children(parent) do
		if c.child_kind == "subagent" then fn(c) end
	end
	if loaded() == parent then
		for _, a in lanes.subagents() do fn(a) end
	end
end

-- The task tray only needs current work. Hidden rows are still available
-- in the panel home and in the Related chats disclosures.
function M.hidden_tasks(parent: string): { [string]: boolean }
	local hidden = {}
	each(parent, function(c)
		local r = M.result(parent, c)
		if r and (r.archived or (r.resolved and M.hide_in_tray:get())) then
			hidden[c.ref or `chat:{c.id}`] = true
		end
	end)
	return hidden
end

local function pending(chat: string): boolean
	local d = drafts:peek()[chat]
	return asks:peek()[chat] ~= nil or lanes.unsent:peek()[chat] ~= nil or lanes.forks:peek()[chat] ~= nil
		or require("@app/screens/chat/lane_tab").has_draft(chat)
		or #shared.peek_cargo(chat) > 0
		or (d ~= nil and ((d.text or "") ~= "" or #(d.cargo or {}) > 0 or #(d.atoms or {}) > 0))
end

local function protected(tab: any): boolean
	if tab.kind == "subagent" then return false end
	local v = lanes.view(tab.id)
	local live = v.session:peek()
	local draft = v.draft:peek()
	return pending(tab.chat) or (draft and (draft.text or "") ~= "")
		or (live and (live.id ~= tab.chat or live.running or live.ask ~= nil or #(live.queue or {}) > 0))
end

-- A finished agent's result outlives its chat's rows here: past this many,
-- those whose parent the account no longer has go.
local KEEP = 500
local function prune(all: { [string]: Result }): { [string]: Result }
	local n = 0
	for _ in all do n += 1 end
	if n <= KEEP then return all end
	local now = sessions.now:peek()
	local live: { [string]: boolean } = {}
	for _, list in { now.chats or {}, now.archived or {} } do
		for _, c in list do live[c.id] = true end
	end
	for parent, kids in now.children or {} do
		live[parent] = true
		for _, c in kids do live[c.id] = true end
	end
	local out: { [string]: Result } = {}
	for key, r in all do
		local size, rest = key:match("^(%d+):(.*)$")
		local parent = if size then rest:sub(1, tonumber(size) :: number) else nil
		if parent and live[parent] then out[key] = r end
	end
	return out
end

-- (Look again at something in the way (a draft, a question) this often.)
local HELD = 30
-- A closed parent panel must not silently acknowledge its selected tab,
-- nor one the window has no room to show.
-- Work from current host data on every sweep, including immediately before
-- close. Answers when there's next something to do, nil with nothing due.
function M.sweep(now: number): number?
	if sessions.now:peek().state ~= "ready" then return nil end
	local due: number? = nil
	local function at(when: number)
		due = math.min(due or when, when)
	end
	local asked = asks:peek()
	local panel_shows = view.files:peek() and fit.current:peek().right
	local old = results:peek()
	local changed: { [string]: Result }? = nil
	local still_inactive: { [string]: number } = {}
	local parents = {}
	for parent in sessions.now:peek().children or {} do parents[parent] = true end
	local here = loaded()
	if here then parents[here] = true end
	local minutes, days = M.close_minutes:peek(), M.archive_days:peek()
	for parent in parents do
		local panel_key = `chat:{parent}`
		local panel = state.sessions:peek()[panel_key]
		local visible = route.current:peek().session == parent and panel_shows
		-- (Each open agent's tab, by its kind and chat.)
		local tabs: { [string]: any } = {}
		for _, t in if panel then panel.tabs else {} do
			if t.chat and (t.kind == "subagent" or t.kind == "side_chat") then
				local k = `{t.kind}:{t.chat}`
				tabs[k] = tabs[k] or t
			end
		end
		each(parent, function(c)
			local native = c.ref ~= nil
			local id, stamp = c.ref or c.id, c.at or c.updated or 0
			local key = identity(parent, id, native)
			local previous = old[key]
			local r = previous
			if r and (r.stamp ~= stamp or (c.status and c.status ~= r.status)) then r = nil end
			if not native and asked[id] then
				r = nil
			elseif not r and terminal(c.status) then
				r = { status = c.status, stamp = stamp, finished = now }
			end
			if r then
				local tab = tabs[`{if native then "subagent" else "side_chat"}:{id}`]
				local selected = tab and panel.active == tab.id
				if not r.reviewed and selected and visible then
					r = table.clone(r)
					r.reviewed = now
				end
				-- Start the grace period when we see a successful result, not
				-- when a long-running job started. Folding does not mark it read.
				if r.status == "done" and not r.keep and not r.resolved then
					if not r.finished then
						r = table.clone(r)
						r.finished = now
					end
					local mode = M.auto:peek()
					local delay = delays[mode]
					local since = if mode == "reviewed" then r.reviewed else r.finished
					if delay and since then
						if now - since < delay then
							at(since + delay)
						elseif (native or not pending(id)) and (not tab or not protected(tab)) then
							r = table.clone(r)
							r.resolved = now
						else
							at(now + HELD)
						end
					end
				end
				if r.resolved and not selected then
					if tab and minutes > 0 and protected(tab) then
						at(now + HELD)
					elseif tab and minutes > 0 then
						local since = inactive[tab.id] or now
						still_inactive[tab.id] = since
						local close = math.max(since, r.resolved) + minutes * 60
						if now < close then
							at(close)
						elseif state.of(panel_key).active ~= tab.id and state.find(panel_key, tab.id) ~= nil then
							state.close(panel_key, tab.id)
							lanes.watch(tab.id, nil)
						end
					end
					-- The engine hides archived children from its Archive list.
					-- This local archive always stays reachable under the parent.
					if days > 0 and not r.archived then
						local archive = r.resolved + days * 86400
						if now < archive then
							at(archive)
						elseif (native or not pending(id)) and not (tab and protected(tab)) then
							r = table.clone(r)
							r.archived = true
						else
							at(now + HELD)
						end
					end
				end
			end
			if r ~= previous then
				if not changed then changed = table.clone(old) end
				changed[key] = r
			end
		end)
	end
	inactive = still_inactive
	if changed then results:set(prune(changed)) end
	return due
end

-- One wait, for the next thing due: nothing runs while nothing is.
local waits = 0
local LONGEST = 3600
local function look()
	local now = os.time()
	local due = M.sweep(now)
	waits += 1
	local mine = waits
	if not due then return end
	ui.after(math.clamp(due - now, 1, LONGEST) * 1000, function()
		if mine == waits then look() end
	end)
end

-- (`only`: the results as they were when a menu opened, by id: one come in
-- since isn't marked with them.)
function M.action(parent: string, mode: string, target: any?, only: { any }?)
	local wanted: { [string]: boolean }? = nil
	if only then
		wanted = {}
		for _, l in only do (wanted :: any)[l.id] = true end
	end
	M.sweep(os.time())
	local next = table.clone(results:peek())
	local marked = {}
	each(parent, function(c)
		local id = c.ref or c.id
		local key = identity(parent, id, c.ref ~= nil)
		if wanted and not wanted[id] then return end
		if target and (target.ref ~= c.ref or target.id ~= c.id or target.updated ~= c.updated or target.at ~= c.at) then return end
		local r = M.result(parent, c)
		if not r then return end
		if mode == "dismiss" and r.status ~= "failed" then return end
		local value = table.clone(r)
		if mode == "restore" then
			if not r.resolved then return end
			value.resolved, value.archived, value.keep = nil, nil, true
		else
			if r.resolved or (r.status == "failed" and (not target or mode ~= "dismiss")) then return end
			value.reviewed = r.reviewed or os.time()
			if mode ~= "review" then value.resolved = os.time() end
			table.insert(marked, { id = id, at = r.stamp })
		end
		next[key] = value
	end)
	results:set(next)
	if #marked > 0 then seen.mark_all(marked) end
	look()
end

function M.entry(parent: string, c: any): any
	local r = M.result(parent, c)
	if not r then return nil end
	local mode = if r.resolved then "restore" elseif r.status == "failed" then "dismiss" else "resolve"
	return {
		label = if mode == "restore" then "Move to Active" elseif mode == "dismiss" then "Dismiss failure" else "Resolve",
		icon = if mode == "restore" then "arrow-up" else "check-circle",
		on_select = function() M.action(parent, mode, c) end,
	}
end

ui.effect(function()
	sessions.now:get()
	store.session:get()
	lanes.subagents()
	asks:get()
	state.sessions:get()
	route.current:get()
	view.files:get()
	fit.current:get()
	M.auto:get()
	M.close_minutes:get()
	M.archive_days:get()
	look()
end)
return M
