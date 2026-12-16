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
local asks = ui.shared("chat.asks", {} :: { [string]: string })
local drafts = ui.shared("chat.composer.drafts", {} :: { [string]: any })

local M = {}
-- Respect an existing opt-out when migrating the old review switch.
local enabled = ui.persist("slate_agents_auto", true)
M.auto = ui.persist("slate_agents_resolve", if enabled:peek() then "success" else "never")
M.collapse = ui.persist("slate_agents_collapse", true)
M.close_minutes = ui.persist("slate_agents_close_minutes", 5)
M.archive_days = ui.persist("slate_agents_archive_days", 0)

type Result = {
	stamp: number, status: string, finished: number?, reviewed: number?, resolved: number?,
	keep: boolean?, archived: boolean?, automatic: boolean?,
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

-- Older versions didn't record the source. A manual resolution always
-- marked the result reviewed, so an unread success was automatic.
function M.preview(r: Result): boolean
	return r.status == "done" and (r.automatic == true or r.reviewed == nil)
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
		if r and (r.archived or (r.resolved and M.collapse:get())) then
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

-- A closed parent panel must not silently acknowledge its selected tab.
-- Work from current host data on every sweep, including immediately before close.
function M.sweep(now: number)
	if sessions.now:peek().state ~= "ready" then return end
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
		local visible = route.current:peek().session == parent and view.files:peek()
		each(parent, function(c)
			local native = c.ref ~= nil
			local id, stamp = c.ref or c.id, c.at or c.updated or 0
			local key = identity(parent, id, native)
			local previous = old[key]
			local r = previous
			if r and (r.stamp ~= stamp or (c.status and c.status ~= r.status)) then r = nil end
			if not native and asks:peek()[id] then
				r = nil
			elseif not r and terminal(c.status) then
				r = { status = c.status, stamp = stamp, finished = now }
			end
			if r then
				local tab = nil
				for _, t in if panel then panel.tabs else {} do
					if t.chat == id and t.kind == (if native then "subagent" else "side_chat") then
						tab = t
						break
					end
				end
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
					local since = if mode == "success" then r.finished elseif mode == "reviewed" then r.reviewed else nil
					if since and now - since >= 30 and (native or not pending(id))
						and (not tab or not protected(tab)) then
						r = table.clone(r)
						r.resolved = now
						r.automatic = true
					end
				end
				if r.resolved and not selected then
					if tab and minutes > 0 and not protected(tab) then
						local since = inactive[tab.id] or now
						still_inactive[tab.id] = since
						if now - math.max(since, r.resolved) >= minutes * 60
							and state.of(panel_key).active ~= tab.id and state.find(panel_key, tab.id) ~= nil then
							state.close(panel_key, tab.id)
							lanes.watch(tab.id, nil)
						end
					end
					-- The engine hides archived children from its Archive list.
					-- This local archive always stays reachable under the parent.
					if days > 0 and now - r.resolved >= days * 86400 and not r.archived
						and (native or not pending(id)) and not (tab and protected(tab)) then
						r = table.clone(r)
						r.archived = true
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
	if changed then results:set(changed) end
end

function M.action(parent: string, mode: string, target: any?)
	M.sweep(os.time())
	local next = table.clone(results:peek())
	local marked = {}
	each(parent, function(c)
		local id = c.ref or c.id
		local key = identity(parent, id, c.ref ~= nil)
		if target and (target.ref ~= c.ref or target.id ~= c.id or target.updated ~= c.updated or target.at ~= c.at) then return end
		local r = M.result(parent, c)
		if not r then return end
		if mode == "dismiss" and r.status ~= "failed" then return end
		local value = table.clone(r)
		if mode == "restore" then
			if not r.resolved then return end
			value.resolved, value.archived, value.keep = nil, nil, true
			value.automatic = nil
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
	M.sweep(os.time())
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
	M.auto:get()
	M.close_minutes:get()
	M.archive_days:get()
	M.sweep(os.time())
end)
local function tick()
	ui.after(5000, function()
		if next(results:peek()) then M.sweep(os.time()) end
		tick()
	end)
end
tick()
return M
