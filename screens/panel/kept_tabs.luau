-- Slate: each chat's panel tabs, and the one it was on, kept for the next
-- launch. (While Zeron runs, screens/panel/state has them.) A chat's come back
-- as it is first shown, and none is built until its panel opens, so a launch
-- starts no page for a panel nobody has looked at. Terminals aren't kept:
-- their shells end with Zeron, and what they ran is never run again.
local state = require("@app/screens/panel/state")
local Files = require("@app/screens/files")
local browsing = require("@app/screens/panel/browser_data")

local M = {}

type Saved = { at: number, active: number?, visited: { number }, tabs: { any } }

local MOST_CHATS = 100
-- (A tab whose data is longer than this holds what it shows, not where to
-- find it: the edited files' review.)
local LONGEST = 4000
local KINDS = { files = true, browser = true, plugin = true, side_chat = true, subagent = true }

M.store = ui.persist("slate_panel_tabs", {} :: { [string]: Saved })
local next_id = ui.state("slate_panel_tabs_next", 1)
-- The tabs brought back and not built since, by id: a file's path, or "".
local asleep: { [string]: string } = {}
-- When each chat's last changed, and as what.
local seen: { [string]: { at: number, words: string } } = {}
local lanes: any = nil

local function saved_tab(t: any): any
	if not KINDS[t.kind] then
		return nil
	end
	local out: any = {
		kind = t.kind, path = t.path, url = t.url, chat = t.chat, title = t.title, icon = t.icon,
		plugin = t.plugin, plugin_kind = t.plugin_kind, data = t.data,
	}
	if t.kind == "files" then
		out.path = Files.tab_file(t.id) or t.path
	elseif t.kind == "browser" then
		if not browsing.keep_history:peek() or type(t.url) ~= "string" or not t.url:match("^https?://") then
			return nil
		end
	elseif t.kind == "plugin" then
		if type(t.data) == "table" and t.data.draft then
			return nil
		end
	elseif lanes and (lanes.unsent:peek()[t.chat] ~= nil or lanes.forks:peek()[t.chat] ~= nil) then
		return nil
	end
	return if #ui.json.encode(out) <= LONGEST then out else nil
end

local function saved(s: state.Session): (string?, any)
	local tabs, at = {}, {}
	for _, t in s.tabs do
		local kept = saved_tab(t)
		if kept then
			table.insert(tabs, kept)
			at[t.id] = #tabs
		end
	end
	if #tabs == 0 then
		return nil, nil
	end
	local visited = {}
	for _, id in s.visited do
		if at[id] then
			table.insert(visited, at[id])
		end
	end
	-- (On its empty page, that. On a tab that isn't kept, the one before it.)
	local active = if s.active then at[s.active] or visited[1] or 1 else nil
	local entry = { active = active, visited = visited, tabs = tabs }
	return ui.json.encode(entry), entry
end

-- What was kept, as a session again: `name` gives each tab its id.
local function session(entry: Saved, name: (i: number) -> string): state.Session
	local tabs, visited = {}, {}
	for i, t in entry.tabs do
		tabs[i] = table.clone(t)
		tabs[i].id = name(i)
	end
	for _, i in entry.visited or {} do
		table.insert(visited, tabs[i].id)
	end
	return { tabs = tabs, active = if entry.active then tabs[entry.active].id else nil, visited = visited }
end

function M.save()
	local now: { [string]: Saved } = table.clone(M.store:peek())
	local open = state.sessions:peek()
	local changed = false
	-- (With the browser's history off, no address stays in those not yet back.)
	if not browsing.keep_history:peek() then
		for key, entry in now do
			for _, t in entry.tabs do
				if t.kind == "browser" and not open[key] then
					local _, rest = saved(session(entry, tostring))
					if rest then
						rest.at = entry.at
					end
					now[key] = rest
					changed = true
					break
				end
			end
		end
	end
	for key, s in open do
		local words, entry = saved(s)
		local last = seen[key]
		if not words then
			seen[key] = nil
			changed = changed or now[key] ~= nil
			now[key] = nil
		elseif not last or last.words ~= words then
			seen[key] = { at = os.time(), words = words }
			entry.at = os.time()
			now[key] = entry
			changed = true
		end
	end
	if not changed then
		return
	end
	local keys = {}
	for key in now do
		table.insert(keys, key)
	end
	if #keys > MOST_CHATS then
		table.sort(keys, function(a, b)
			return now[a].at > now[b].at
		end)
		for i = MOST_CHATS + 1, #keys do
			now[keys[i]] = nil
		end
	end
	M.store:set(now)
end

-- `key`'s tabs brought back, if this launch hasn't had any of its own.
function M.restore(key: string)
	local entry = M.store:peek()[key]
	if not entry or state.sessions:peek()[key] then
		return
	end
	local first = next_id:peek()
	next_id:set(first + #entry.tabs)
	local s = session(entry, function(i: number): string
		return `kept{first + i - 1}`
	end)
	for _, t in s.tabs do
		asleep[t.id] = if t.kind == "files" then t.path or "" else ""
	end
	seen[key] = { at = entry.at, words = (saved(s)) or "" }
	state.sessions:set_key(key, s)
end

-- Whether a tab brought back hasn't been built yet; and that it is now.
function M.asleep(id: string): boolean
	return asleep[id] ~= nil
end
function M.wake(id: string)
	asleep[id] = nil
end
-- The file a tab brought back will open, until it has.
function M.path(id: string): string?
	local path = asleep[id]
	return if path ~= "" then path else nil
end

-- Starts keeping them (`lanes_card`: screens/chat/lanes, if it loaded).
function M.start(lanes_card: any)
	lanes = lanes_card
	local asked = 0
	ui.effect(function()
		for _, s in state.sessions:get() do
			for _, t in s.tabs do
				if t.kind == "files" then
					Files.tab_file(t.id)
				end
			end
		end
		browsing.keep_history:get()
		if lanes then
			lanes.unsent:get()
			lanes.forks:get()
		end
		asked += 1
		local mine = asked
		ui.after(300, function()
			if mine == asked then
				M.save()
			end
		end)
	end)
end

return M
