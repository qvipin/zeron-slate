-- A web link a built-in plugin can show itself: a pull request's, in the GitHub plugin's tab beside the chat, while that plugin is on and its "Open pull request l

local boundary = require("@app/screens/shell/boundary")

local M = {}

local passing = false

function M.unclaimed(open: () -> ())
	passing = true
	local ok, why = pcall(open)
	passing = false
	if not ok then
		error(why, 0)
	end
end

local settings = ui.shared("plugins.settings", {} :: { any })

function M.pull_request(url: string): (string?, number?)
	local base, number, rest = string.match(url, "^(https://github%.com/[%w%-%._]+/[%w%-%._]+/pull/(%d+))(.*)$")
	if not base or not (rest == "" or string.find(rest, "^[/?#]")) then
		return nil, nil
	end
	return base, tonumber(number)
end

-- Slate: "GitHub (Slate)", a person's copy of the GitHub plugin with Slate's
-- pull request panel, takes the links while it's on; else Zeron's own does.
local PLUGINS = { "github-slate", "github" }
local plugins = ui.shared("plugins", { state = "loading", list = {} } :: any)

local function owner(lookup: boolean?, include_failed: boolean?): string?
	local on: { [string]: boolean } = {}
	for _, entry in settings:peek() do
		on[entry.plugin] = entry.values ~= nil and (lookup == true or entry.values.open_pr_links == true)
	end
	for _, item in plugins:peek().list or {} do
		if (item.failed and not include_failed) or item.status ~= "on" then on[item.id] = nil end
	end
	for _, id in PLUGINS do
		if on[id] then
			return id
		end
	end
	return nil
end

-- The GitHub link preference wins over the general web browser for
-- chat links. A plugin's explicit Open on GitHub action passes through.
function M.prefers_panel(url: string): boolean
	return not passing and M.pull_request(url) ~= nil and owner(false, true) ~= nil
end

local function unavailable(url: string, number: number)
	-- A missing panel or a plugin reload must not launch the browser.
	require("@ds/toast").show {
		key = "slate-pr-unavailable", tone = "warning",
		title = `PR #{number} couldn't open in Zeron`,
		body = "Check the GitHub plugin in Settings.",
		action = { label = "Open on GitHub", run = function()
			require("@ds/links").outside(url)
		end },
	}
end

function M.take(session: any, url: string, source: string?): boolean
	-- A linked PR button is an explicit viewer action, even when
	-- ordinary links in messages are set to open in the browser.
	local plugin = owner(source ~= nil)
	if passing or not session then return false end
	local address, number = M.pull_request(url)
	if not address or not number then return false end
	local panel: any = if plugin then boundary.load("@app/screens/panel") else nil
	if not panel or not panel.open_plugin_tab then
		if not source and M.prefers_panel(url) then
			unavailable(url, number)
			return true
		end
		return false
	end
	panel.open_plugin_tab(session, {
		plugin = plugin,
		kind = "github-pr",
		title = `#{number}`,
		icon = "pull-request",
		data = { url = address, number = number, session = source or session.id },
	})
	return true
end

-- A chat can own more than one PR. An explicit unlink must survive
-- replaying the same tool result and the GitHub plugin's branch watch.
export type Pull = {
	url: string, number: number, title: string?, state: string?,
	head: string?, base: string?, order: number?, changed: number?, source: string?,
}
type Record = { items: { Pull }, hidden: { [string]: boolean } }
local linked = ui.persist("slate_thread_prs", {} :: { [string]: any })
local watches = {
	["github-slate"] = ui.shared("plugin.github-slate.github", {} :: any),
	github = ui.shared("plugin.github.github", {} :: any),
}

local function key(pr: Pull): string
	return string.lower(pr.url)
end

local function repository(pr: Pull): string
	return string.match(key(pr), "^https://github%.com/([^/]+/[^/]+)/") or ""
end

local function read(id: string, track: boolean): Record
	local row = (if track then linked:get() else linked:peek())[id]
	if row and row.items then
		return row
	end
	-- The first version stored just one summary per chat.
	return { items = if row and row.url then { row } else {}, hidden = {} }
end

local function save(id: string, row: Record)
	local all = table.clone(linked:peek())
	all[id] = row
	linked:set(all)
end

local function find(list: { Pull }, url: string): number?
	local k = string.lower(url)
	for i, pr in list do
		if key(pr) == k then
			return i
		end
	end
	return nil
end

-- An engine watch can briefly contain the previous checkout after a
-- branch switch. Reject it until the new branch has its own response.
local expected: { [string]: string } = {}
local function branch(id: string): Pull?
	for _, plugin in PLUGINS do
		local candidate = (watches[plugin]:get() or {})[id]
		if type(candidate) == "table" and type(candidate.url) == "string" then
			if expected[id] and candidate.head and candidate.head ~= "" and candidate.head ~= expected[id] then
				continue
			end
			local url, number = M.pull_request(candidate.url)
			if url and number and number == candidate.number then
				return {
					url = url, number = number, title = candidate.title, state = candidate.state,
					head = candidate.head, base = candidate.base, source = "branch",
				}
			end
		end
	end
	return nil
end

local function active(pr: Pull): boolean
	return pr.state ~= "closed" and pr.state ~= "merged"
end

-- Prefer live work. Within a chain of linked branches prefer its tip;
-- otherwise use the most recently linked open PR, or last changed history.
local function ordered(items: { Pull }): { Pull }
	if #items < 2 then
		return items
	end
	local parents: { [string]: boolean } = {}
	for _, pr in items do
		if active(pr) and pr.base and pr.base ~= "" then
			parents[repository(pr) .. ":" .. pr.base] = true
		end
	end
	local function priority(pr: Pull): number
		if not active(pr) then
			return 0
		end
		return if pr.head and parents[repository(pr) .. ":" .. pr.head] then 1 else 2
	end
	local list = table.clone(items)
	table.sort(list, function(a: Pull, b: Pull): boolean
		local x, y = priority(a), priority(b)
		if x ~= y then
			return x > y
		end
		if x == 0 and a.changed ~= b.changed then
			return (a.changed or 0) > (b.changed or 0)
		end
		if a.order ~= b.order then
			return (a.order or 0) > (b.order or 0)
		end
		return key(a) < key(b)
	end)
	return list
end

function M.list(id: string): { Pull }
	local row = read(id, true)
	if #row.items > 0 then
		return ordered(row.items)
	end
	local pr = branch(id)
	return if pr and not row.hidden[key(pr)] then { pr } else {}
end

function M.linked(id: string): Pull?
	return M.list(id)[1]
end

function M.contains(id: string, url: string): boolean
	return find(M.list(id), url) ~= nil
end

-- The plugin still watches the checkout. Hide its copy while Slate is
-- showing explicit links, or when that particular branch PR was removed.
function M.suppress(id: string): boolean
	local row = read(id, true)
	if #row.items > 0 then
		return true
	end
	if not next(row.hidden) then
		return false
	end
	local pr = branch(id)
	return pr == nil or row.hidden[key(pr)] == true
end

local clock = 0
local function stamp(): number
	clock = math.max(clock + 1, os.time() * 1000)
	return clock
end

local revision: { [string]: number } = {}
local function identity(id: string, pr: Pull): string
	return id .. "|" .. key(pr)
end

local function invalidate(id: string, pr: Pull)
	local k = identity(id, pr)
	revision[k] = (revision[k] or 0) + 1
end

local function attach(id: string, pr: Pull, source: string, order: number)
	local row = read(id, false)
	local k = key(pr)
	if row.hidden[k] and source ~= "manual" then
		return
	end
	local items, hidden = table.clone(row.items), table.clone(row.hidden)
	local old = find(items, k)
	if old and source ~= "manual" then
		return
	end
	if #items == 0 then
		local auto = branch(id)
		if auto and key(auto) ~= k and not hidden[key(auto)] and (source == "manual" or repository(auto) ~= repository(pr)) then
			table.insert(items, auto)
		end
	end
	invalidate(id, pr)
	hidden[k] = nil
	local entry = table.clone(pr)
	entry.source = if old then items[old].source or source else source
	entry.order = if old then items[old].order else order
	entry.changed = if old and items[old].state == pr.state then items[old].changed else order
	items[old or (#items + 1)] = entry
	save(id, { items = items, hidden = hidden })
end

function M.unlink(id: string, pr: Pull)
	local row = read(id, false)
	local items, hidden = table.clone(row.items), table.clone(row.hidden)
	local at = find(items, pr.url)
	if at then
		table.remove(items, at)
	end
	invalidate(id, pr)
	hidden[key(pr)] = true
	save(id, { items = items, hidden = hidden })
end

function M.repository(project: string?): string?
	if not project then
		return nil
	end
	for _, p in require("@account/sessions").projects:get() do
		if p.id == project and type(p.github) == "string" and string.match(p.github, "^[%w%-]+/[%w%._%-]+$") then
			return p.github
		end
	end
	return nil
end

function M.reference(input: string, repo: string?): Pull?
	local value = string.match(input, "^%s*(.-)%s*$") or ""
	local digits = string.match(value, "^#?([1-9]%d*)$")
	if digits and repo then
		value = `https://github.com/{repo}/pull/{digits}`
	end
	local url, n = M.pull_request(value)
	if not url or not n or n < 1 or n > 2147483647 or string.find(url, "/%.%./") or string.find(url, "/%./") then
		return nil
	end
	return { url = url, number = n }
end

-- Only the exact repository and PR number can satisfy a lookup. A plugin's
-- link-opening preference is independent of whether it can read GitHub.
local function summary(pr: Pull, d: any): Pull?
	if type(d) ~= "table" or d.number ~= pr.number or type(d.url) ~= "string"
		or string.lower(d.url) ~= string.lower(pr.url) or type(d.title) ~= "string"
		or d.title == "" or type(d.state) ~= "string" then
		return nil
	end
	local state = string.lower(d.state)
	if state ~= "open" and state ~= "closed" and state ~= "merged" and state ~= "draft" then
		return nil
	end
	return {
		url = pr.url,
		number = pr.number,
		head = d.headRefName or d.head,
		base = d.baseRefName or d.base,
		title = string.gsub(d.title, "[\r\n]+", " "),
		state = if state == "open" and d.isDraft then "draft" else state,
	}
end

function M.fetch(pr: Pull, session: string?, project: string?, done: (any) -> (), refresh: boolean?)
	local plugin = owner(true)
	if not plugin then
		done(nil)
		return
	end
	local ok, req = pcall(ui.call, `plugin.{plugin}.github_call`, {
		op = "pr",
		refresh = refresh == true,
		session = session,
		project = if not session then project else nil,
		url = pr.url,
	})
	if not ok or not req then
		done(nil)
		return
	end
	req:after(done, function()
		done(nil)
	end)
end

local function lookup(pr: Pull, session: string?, project: string?, done: (Pull?) -> ())
	M.fetch(pr, session, project, function(d: any)
		done(summary(pr, d))
	end)
end

-- A search belongs to one field. Invalidate even an outstanding request
-- when its text, target or focus changes. Never display a stale match.
function M.search(read: () -> (Pull?, string?, string?)): () -> (Pull?, boolean)
	local result = ui.use_state(nil :: Pull?)
	local pending = ui.use_state(false)
	local generation = 0
	local last: string? = nil
	ui.effect(function()
		local pr, session, project = read()
		local key = if pr then `{session or ""}|{project or ""}|{pr.url}` else nil
		if key == last then
			return
		end
		last = key
		generation += 1
		local mine = generation
		result:set(nil)
		pending:set(pr ~= nil)
		if not pr then
			return
		end
		ui.after(180, function()
			if mine ~= generation then
				return
			end
			lookup(pr, session, project, function(found: Pull?)
				if mine == generation then
					pending:set(false)
					result:set(found)
				end
			end)
		end)
	end)
	ui.on_cleanup(function()
		generation += 1
	end)
	return function(): (Pull?, boolean)
		return result:get(), pending:get()
	end
end

local checked: { [string]: number } = {}
local pending: { [string]: number } = {}
local function update(id: string, pr: Pull, force: boolean)
	local k = identity(id, pr)
	local now = os.time()
	if not force and (pending[k] or now - (checked[k] or 0) < 300) then
		return
	end
	invalidate(id, pr)
	local version = revision[k]
	pending[k], checked[k] = version, now
	M.fetch(pr, id, nil, function(d: any)
		if pending[k] == version then
			pending[k] = nil
		end
		if revision[k] ~= version then
			return
		end
		local found = summary(pr, d)
		local row = read(id, false)
		local at = find(row.items, pr.url)
		if not found or not at then
			return
		end
		local old = row.items[at]
		if old.title == found.title and old.state == found.state and old.head == found.head and old.base == found.base then
			return
		end
		found.order, found.source = old.order, old.source
		found.changed = if old.state == found.state then old.changed else stamp()
		local items = table.clone(row.items)
		items[at] = found
		save(id, { items = items, hidden = row.hidden })
	end, force)
end

function M.refresh(id: string, force: boolean?)
	for _, pr in read(id, false).items do
		if pr.state ~= "merged" and (pr.state ~= "closed" or force or os.time() * 1000 - (pr.changed or 0) < 86400000) then
			update(id, pr, force == true)
		end
	end
end

function M.link(id: string, pr: Pull)
	checked[identity(id, pr)] = os.time()
	attach(id, pr, "manual", stamp())
end

-- Always verify an automatic candidate or a transcript URL with GitHub.
-- Only an explicit action may restore a dismissed link.
function M.resolve(id: string, pr: Pull, manual: boolean, failed: (() -> ())?)
	local row = read(id, false)
	local k = identity(id, pr)
	if not manual and (find(row.items, pr.url) or row.hidden[key(pr)] or pending[k]) then
		return
	end
	invalidate(id, pr)
	local version, order = revision[k], stamp()
	pending[k] = version
	lookup(pr, id, nil, function(found: Pull?)
		if pending[k] == version then
			pending[k] = nil
		end
		if revision[k] ~= version then
			return
		end
		if found then
			checked[k] = os.time()
			attach(id, found, if manual then "manual" else "created", order)
		elseif failed then
			failed()
		end
	end)
end

-- Only selected, verified chips in a successful send link the thread.
function M.sent(id: string, atoms: { any })
	local picks = {}
	for _, a in atoms do
		if a.data and a.data.kind == "pull_request" and a.data.pull then
			table.insert(picks, a)
		end
	end
	table.sort(picks, function(a, b) return a.from < b.from end)
	for _, a in picks do
		local pr = M.reference(a.data.link, nil)
		local verified = if pr then summary(pr, a.data.pull) else nil
		if verified then
			M.link(id, verified)
		end
	end
end

-- A child owns its PR links, but only the root conversation has a page.
local function panel_host(id: string): string?
	local now = require("@account/sessions").now:peek()
	for _, chat in now.chats or {} do
		if chat.id == id then return id end
	end
	local parents: { [string]: string } = {}
	for parent, children in now.children or {} do
		for _, child in children do parents[child.id] = parent end
	end
	if not parents[id] then return id end
	local visited = {}
	while parents[id] do
		if visited[id] then return nil end
		visited[id] = true
		id = parents[id]
	end
	for _, chat in now.chats or {} do
		if chat.id == id then return id end
	end
	return nil
end

function M.open(id: string, wanted: Pull?, expected_host: string?)
	local pr = wanted or M.linked(id)
	if not pr then
		return
	end
	local route = require("@app/screens/shell/route")
	local host = panel_host(id)
	if not host or (expected_host and expected_host ~= host) then return end
	local function show()
		if not M.take({ id = host }, pr.url, id) then
			unavailable(pr.url, pr.number)
			return
		end
		if find(read(id, false).items, pr.url) then
			update(id, pr, false)
		end
	end
	if host ~= id and not M.contains(id, pr.url) then return end
	-- Route state settles after a chat switch. Opening a tab before then
	-- can create it in a hidden panel, leaving the previous panel visible.
	local here = route.session:peek()
	route.open_session(host)
	if host == id and here and here.id == host then
		show()
	else
		-- Revalidate the destination and link in case the user moved on.
		ui.after(0, function()
			if route.current:peek().session == host and panel_host(id) == host and M.contains(id, pr.url) then
				show()
			end
		end)
	end
end

-- A background chat has no mounted transcript. Follow its run status and
-- the branch summaries already watched by the GitHub plugin. Do not attach
-- a historical branch PR just because the sidebar mounted.
function M.follow(sessions: any)
	local prior: { [string]: any } = {}
	local function sync()
		local all = sessions:get()
		if all.state ~= "ready" then
			return
		end
		local next_state = {}
		expected = {}
		for _, chat in all.chats do
			expected[chat.id] = chat.source_branch or chat.branch
		end
		for _, chat in all.chats do
			local id = chat.id
			local b = branch(id)
			local running = chat.status == "working" or chat.status == "waiting" or chat.status == "connecting"
			local last = prior[id]
			local name = expected[id]
			local fresh = b and active(b) and b.head and b.head == name
			local current = if fresh and b then key(b) else nil
			next_state[id] = { running = running, branch = name, open = current }
			if last then
				local ended = last.running and not running
				local row = read(id, false)
				if current and b and current ~= last.open and (running or ended or last.branch ~= name)
					and #row.items > 0 and not row.hidden[current] and not find(row.items, b.url) then
					attach(id, b, "created", stamp())
				end
				if ended and #row.items > 0 then
					M.refresh(id, true)
				end
			end
		end
		prior = next_state
	end
	ui.effect(sync)
	-- Limit background work even with a large collection of old chats.
	ui.every(60000, function()
		local now = sessions:peek()
		if now.state ~= "ready" then
			return
		end
		local budget = 3
		for _, chat in now.chats do
			for _, pr in read(chat.id, false).items do
				local k = identity(chat.id, pr)
				if active(pr) and not pending[k] and os.time() - (checked[k] or 0) >= 300 then
					update(chat.id, pr, false)
					budget -= 1
					if budget == 0 then
						return
					end
				end
			end
		end
	end)
end

return M
