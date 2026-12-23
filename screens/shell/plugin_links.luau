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

local function issue_url(url: string): (string?, number?, string?)
	local address, repo, n, tail = url:match("^(https://github%.com/([%w%-]+/[%w%._%-]+)/issues/([1-9]%d*))(.*)$")
	if not address or repo:match("/%.%.?$") or #n > 10 or (tonumber(n) or 0) > 2147483647
		or not (tail == "" or tail == "/" or tail:match("^/?%?")) then
		return nil, nil, nil
	end
	return address, tonumber(n), repo
end

local function owner(lookup: boolean?, include_failed: boolean?, issue: boolean?): string?
	local on: { [string]: boolean } = {}
	for _, entry in settings:peek() do
		on[entry.plugin] = entry.values ~= nil and (if issue
			then entry.plugin == "github-slate" and entry.values.open_issue_links == true
			else lookup == true or entry.values.open_pr_links == true)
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
	if passing then return false end
	if issue_url(url) then return owner(false, true, true) ~= nil end
	return M.pull_request(url) ~= nil and owner(false, true) ~= nil
end

local function unavailable(url: string, number: number, issue: boolean?)
	-- A missing panel or a plugin reload must not launch the browser.
	require("@ds/toast").show {
		key = "slate-pr-unavailable", tone = "warning",
		title = `{if issue then "Issue" else "PR"} #{number} couldn't open in Zeron`,
		body = "Check the GitHub plugin in Settings.",
		action = { label = "Open on GitHub", run = function()
			require("@ds/links").outside(url)
		end },
	}
end

function M.take(session: any, url: string, source: string?): boolean
	-- A linked PR button is an explicit viewer action, even when
	-- ordinary links in messages are set to open in the browser.
	if passing or not session then return false end
	local address, number = issue_url(url)
	local issue = address ~= nil
	if not issue then address, number = M.pull_request(url) end
	local plugin = owner(source ~= nil, false, issue)
	if not address or not number then return false end
	local panel: any = if plugin then boundary.load("@app/screens/panel") else nil
	if not panel or not panel.open_plugin_tab then
		if not source and M.prefers_panel(url) then
			unavailable(url, number, issue)
			return true
		end
		return false
	end
	panel.open_plugin_tab(session, {
		plugin = plugin,
		kind = if issue then "github-issue" else "github-pr",
		title = `#{number}`,
		icon = if issue then "inbox" else "pull-request",
		data = { url = address, number = number, session = source or session.id },
	})
	return true
end

-- Only a click in Slate can create a draft. Keep GitHub content out of
-- the prompt and never append to or move another project's draft.
function M.issue_action(data: any): Node?
	if type(data) ~= "table" or type(data.url) ~= "string" then return nil end
	local url, number, repo = issue_url(data.url)
	if not url or not repo then return nil end
	local label = if ui.locale.current == "zh-Hans" then "处理议题" else "Work on issue"
	local sessions = require("@account/sessions")
	-- The destination shown in the footer is the same checkout used on click.
	local destination = ui.computed(function(): any
		local here = sessions.here:get()
		local local_copy = nil
		for _, project in sessions.projects:get() do
			local name = project.github or (project.repository or ""):match("^github%.com/(.+)$")
			if name and name:lower() == repo:lower() then
				if project.id == data.project then return project end
				if project.device == here then local_copy = project end
			end
		end
		return local_copy
	end)
	return ui.column {
		w_full = true, shrink = 0, items = "center", class = "issue-footer",
		ui.div { h = 1, w_full = true, max_w = 680, bg = "$border.subtle" },
		ui.row {
			w_full = true, max_w = 712, items = "center", px = "$space.4", py = "$space.2", gap = "$zeron.space.snug",
			ui.row {
				shrink = 1, min_w = 0, items = "center", gap = "$zeron.space.tight", color = "$text.secondary",
				require("@ds/icon") { name = "folder", size = 14 },
				require("@ds/fade_text") {
					function(): string
						local p = destination:get()
						return if p then p.name or repo else ui.t("panel.home.no_project"):get()
					end,
					literal = true, min_w = 0, shrink = 1, text_size = "$font.size.sm", color = "$text.secondary",
				},
			},
			require("@ds/button") {
				label = label, size = "sm", shrink = 0, tone = "secondary", gap = "$zeron.space.tight",
				require("@ds/icon") { name = "chat-add", size = 14 },
				label,
				on_click = function()
					local shared = require("@app/screens/chat/shared")
					local draft = shared.draft_of("")
					if draft.text ~= "" or #draft.cargo > 0 or #draft.atoms > 0 or next(draft.chosen) then
						require("@ds/toast").show {
							key = "issue-draft-busy", tone = "warning",
							title = if ui.locale.current == "zh-Hans" then "请先完成新对话中的草稿。" else "Finish your existing new chat draft first.",
						}
						return
					end
					local target = destination:peek()
					local project = if target then target.id else "none"
					local route = require("@app/screens/shell/route")
					if project == "none" then route.quick_draft() else route.new_chat(project) end
					local prefix = if ui.locale.current == "zh-Hans" then "请处理此 GitHub 议题：" else "Work on this GitHub issue: "
					shared.set_draft_of("", "text", prefix .. url)
					shared.focus:add(1)
					-- Once the draft owns the panel, keep the issue alongside it.
					ui.after(0, function()
						if route.current:peek().name ~= "home" or shared.peek_text_of("") ~= prefix .. url then return end
						local panel: any = boundary.load("@app/screens/panel")
						if panel and panel.open_plugin_tab then
							panel.open_plugin_tab(nil, {
								plugin = "github-slate", kind = "github-issue", title = `#{number}`, icon = "inbox",
								data = { url = url, number = number, draft = true },
							}, true)
						end
					end)
				end,
			},
		},
	}
end

-- A chat can own more than one PR. An explicit unlink must survive
-- replaying the same tool result and the GitHub plugin's branch watch.
export type Pull = {
	kind: "pull_request"?,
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
	linked:set_key(id, row)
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

-- Match the requested repository, type and number before showing a result.
-- The link-opening preference is independent of GitHub read access.
local function summary(pr: Pull, d: any): Pull?
	if type(d) ~= "table" or d.number ~= pr.number or type(d.url) ~= "string"
		or string.lower(d.url) ~= string.lower(pr.url) or type(d.title) ~= "string"
		or not d.title:find("%S") or type(d.state) ~= "string" then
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

-- GitHub uses one repository-local number for both types. Keep this lookup
-- small: the selected panel fetches the full discussion only when opened.
local REFERENCE = [[
query SlateReference($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    issueOrPullRequest(number: $number) {
      __typename
      ... on Issue { number title url state }
      ... on PullRequest { number title url state isDraft headRefName baseRefName }
    }
  }
}]]

-- Use the same permission-checked gh action as the GitHub (Slate) boards.
-- Only the repo and number are sent. The query is fixed and takes JSON variables.
function M.fetch_number(repo: string, number: number, done: (any) -> ())
	local user, name = repo:match("^([%w%-]+)/([%w%._%-]+)$")
	if not user or name == "." or name == ".." or number < 1 or number > 2147483647 then
		done(nil)
		return
	end
	local ok, request = pcall(ui.call, "plugin.github-slate.run", {
		program = "gh",
		args = { "api", "graphql", "--hostname", "github.com", "--input", "-" },
		stdin = ui.json.encode({ query = REFERENCE, variables = { owner = user, name = name, number = number } }),
		timeout = 10,
	})
	if not ok or not request then
		done(nil)
		return
	end
	request:after(function(result: any)
		if type(result) ~= "table" or result.status ~= 0 or type(result.stdout) ~= "string" then
			done(nil)
			return
		end
		local decoded, response = pcall(ui.json.decode, result.stdout)
		local data = decoded and type(response) == "table" and not response.errors and response.data
		local project = type(data) == "table" and data.repository
		done(if type(project) == "table" then project.issueOrPullRequest else nil)
	end, function() done(nil) end)
end

type Issue = { kind: "issue", url: string, number: number, title: string, state: string }
type Mention = Pull | Issue
type NumberQuery = { repo: string, number: number }

local function lookup_number(query: NumberQuery, session: string?, project: string?, done: (Mention?) -> ())
	local repo, n = query.repo, query.number
	local pr = M.reference(tostring(n), repo)
	if not pr then done(nil) return end
	-- The built-in GitHub provider only knows how to look up PRs.
	if owner(true) ~= "github-slate" then
		lookup(pr, session, project, done)
		return
	end
	M.fetch_number(repo, n, function(item: any)
		if type(item) ~= "table" or owner(true) ~= "github-slate" then
			done(nil)
		elseif item.__typename == "PullRequest" then
			local pull = summary(pr, item)
			if pull then pull.url = item.url end
			done(pull)
		elseif item.__typename == "Issue" and (item.state == "OPEN" or item.state == "CLOSED") then
			local issue = summary({ number = n, url = `https://github.com/{repo}/issues/{n}` }, item)
			if not issue or not issue.title then done(nil) return end
			done({ kind = "issue", number = n, url = item.url, title = issue.title, state = item.state:lower() })
		else
			done(nil)
		end
	end)
end

-- A search belongs to one field. Invalidate even an outstanding request
-- when its text, target or focus changes. Never display a stale match.
local function search<Q, R>(
	read: () -> (Q?, string?, string?),
	identify: (Q) -> string,
	resolve: (Q, string?, string?, (R?) -> ()) -> ()
): () -> (R?, boolean)
	local result = ui.use_state(nil :: R?)
	local pending = ui.use_state(false)
	local generation = 0
	local last: string? = nil
	-- (Its wait goes with the effect's run: an edit that asks for the same
	-- thing (a space after it) while it waits starts the wait again.)
	local waiting = false
	ui.effect(function()
		local query, session, project = read()
		local key = if query then `{session or ""}|{project or ""}|{identify(query)}` else nil
		if key == last and not waiting then
			return
		end
		last, waiting = key, false
		generation += 1
		local mine = generation
		result:set(nil)
		pending:set(query ~= nil)
		if not query then
			return
		end
		waiting = true
		ui.after(180, function()
			if mine ~= generation then
				return
			end
			waiting = false
			resolve(query, session, project, function(found: R?)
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
	return function(): (R?, boolean)
		return result:get(), pending:get()
	end
end

-- The manual Link pull request dialog keeps its PR-only verification.
function M.search(read: () -> (Pull?, string?, string?)): () -> (Pull?, boolean)
	return search(read, function(pr: Pull): string return pr.url end, lookup)
end

function M.search_number(read: () -> (NumberQuery?, string?, string?)): () -> (Mention?, boolean)
	return search(read, function(q: NumberQuery): string return `{q.repo}#{q.number}` end, lookup_number)
end

-- Many pull requests in one question: each `gh` is a program of its own, so
-- a sidebar's worth of links asked one by one is a sidebar's worth of them.
-- Answers by each one's link (`key`); nil, none came back at all.
local FIELDS = "number title url state isDraft headRefName baseRefName"
function M.fetch_many(prs: { Pull }, done: ({ [string]: any }?) -> ())
	local heads, parts, variables = {}, {}, {}
	for i, pr in prs do
		local user, name = repository(pr):match("^([%w%-]+)/([%w%._%-]+)$")
		if user then
			table.insert(heads, `$o{i}: String!, $r{i}: String!, $n{i}: Int!`)
			table.insert(parts, `p{i}: repository(owner: $o{i}, name: $r{i}) \{ pullRequest(number: $n{i}) \{ {FIELDS} } }`)
			variables[`o{i}`], variables[`r{i}`], variables[`n{i}`] = user, name, pr.number
		end
	end
	if #parts == 0 then
		done({})
		return
	end
	local ok, request = pcall(ui.call, "plugin.github-slate.run", {
		program = "gh",
		args = { "api", "graphql", "--hostname", "github.com", "--input", "-" },
		stdin = ui.json.encode({ query = `query SlatePulls({table.concat(heads, ", ")}) \{ {table.concat(parts, " ")} }`, variables = variables }),
		timeout = 20,
	})
	if not ok or not request then
		done(nil)
		return
	end
	request:after(function(result: any)
		-- (One repository out of reach and `gh` says it failed, the others'
		-- answers beside it.)
		local decoded, response = pcall(ui.json.decode, if type(result) == "table" and type(result.stdout) == "string" then result.stdout else "")
		local data = if decoded and type(response) == "table" then response.data else nil
		if type(data) ~= "table" then
			done(nil)
			return
		end
		local out: { [string]: any } = {}
		for i, pr in prs do
			local found = data[`p{i}`]
			found = if type(found) == "table" then found.pullRequest else nil
			if type(found) == "table" and found.number == pr.number and type(found.url) == "string" then
				-- (A repository renamed since answers under its new name: the
				-- same pull request still.)
				local d = table.clone(found)
				if M.pull_request(d.url) then
					d.url = pr.url
				end
				out[key(pr)] = d
			end
		end
		done(out)
	end, function() done(nil) end)
end

local EVERY, LONGEST, AT_ONCE, ONE_BY_ONE = 300, 3600, 20, 3
local checked: { [string]: number } = {}
local pending: { [string]: number } = {}
-- (When each was last asked for on purpose, by `ui.now`; and how many times
-- running one hasn't been readable: asked for less and less.)
local forced: { [string]: number } = {}
local missed: { [string]: number } = {}
local function due(k: string): boolean
	return os.time() - (checked[k] or 0) >= math.min(LONGEST, EVERY * 2 ^ (missed[k] or 0))
end

type Question = { id: string, pr: Pull, version: number, force: boolean }
local function answer(q: Question, d: any)
	local id, pr = q.id, q.pr
	local k = identity(id, pr)
	if pending[k] == q.version then
		pending[k] = nil
	end
	if revision[k] ~= q.version then
		return
	end
	local found = summary(pr, d)
	missed[k] = if found then nil else math.min(4, (missed[k] or 0) + 1)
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
end

local questions: { Question } = {}
local function ask()
	local all = questions
	questions = {}
	-- (Zeron's own GitHub plugin takes one at a time, on the chat's device; so
	-- does Slate's where `gh` here has no answer.)
	local function singly(list: { Question })
		for i, q in list do
			if i > ONE_BY_ONE and not q.force then
				answer(q, nil)
			else
				M.fetch(q.pr, q.id, nil, function(d: any)
					answer(q, d)
				end, q.force)
			end
		end
	end
	if owner(true) ~= "github-slate" then
		singly(all)
		return
	end
	while #all > 0 do
		-- (One question for a pull request two chats link.)
		local part: { Question } = {}
		local prs: { Pull } = {}
		local asked: { [string]: boolean } = {}
		local rest: { Question } = {}
		for _, q in all do
			local k = key(q.pr)
			if asked[k] or #prs < AT_ONCE then
				if not asked[k] then
					asked[k] = true
					table.insert(prs, q.pr)
				end
				table.insert(part, q)
			else
				table.insert(rest, q)
			end
		end
		all = rest
		M.fetch_many(prs, function(found: { [string]: any }?)
			local left: { Question } = {}
			for _, q in part do
				local d = if found then found[key(q.pr)] else nil
				if d then
					answer(q, d)
				else
					table.insert(left, q)
				end
			end
			singly(left)
		end)
	end
end

local function update(id: string, pr: Pull, force: boolean)
	local k = identity(id, pr)
	-- (Both the sidebar and the chat's own page say a turn has ended: one
	-- question for the two.)
	if force and pending[k] and ui.now() - (forced[k] or 0) < 2000 then
		return
	elseif not force and not due(k) then
		return
	end
	invalidate(id, pr)
	local version = revision[k]
	pending[k], checked[k] = version, os.time()
	if force then
		forced[k] = ui.now()
	end
	if #questions == 0 then
		ui.after(0, ask)
	end
	table.insert(questions, { id = id, pr = pr, version = version, force = force })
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
	-- ⌘ held: on GitHub, the chat in view left where it is.
	local Links = require("@ds/links")
	if Links.outside_asked() then
		Links.outside(pr.url)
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
	type Last = { running: boolean, branch: string?, open: string?, saw: { any } }
	local prior: { [string]: Last } = {}
	local function sync()
		local all = sessions:get()
		if all.state ~= "ready" then
			return
		end
		local watched: { any } = {}
		for i, plugin in PLUGINS do
			watched[i] = watches[plugin]:get() or {}
		end
		local next_state: { [string]: Last } = {}
		-- (Only a chat whose turn, branch or watched pull request is another
		-- is looked into.)
		local changed: { any } = {}
		expected = {}
		for _, chat in all.chats do
			local id = chat.id
			local name = chat.source_branch or chat.branch
			expected[id] = name
			local running = chat.status == "working" or chat.status == "waiting" or chat.status == "connecting"
			local last = prior[id]
			local same = last ~= nil and last.running == running and last.branch == name
			for i, watch in watched do
				same = same and (last :: Last).saw[i] == watch[id]
			end
			if same then
				next_state[id] = last
			else
				table.insert(changed, chat)
			end
		end
		for _, chat in changed do
			local id = chat.id
			local b = branch(id)
			local running = chat.status == "working" or chat.status == "waiting" or chat.status == "connecting"
			local last = prior[id]
			local name = expected[id]
			local fresh = b and active(b) and b.head and b.head == name
			local current = if fresh and b then key(b) else nil
			local saw = {}
			for i, watch in watched do
				saw[i] = watch[id]
			end
			next_state[id] = { running = running, branch = name, open = current, saw = saw }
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
	-- Look again at the open ones now and then, those longest unasked first,
	-- while there's a window to show them in.
	ui.every(60000, function()
		local now = sessions:peek()
		if now.state ~= "ready" or ui.window.shown:peek() == false then
			return
		end
		local list: { { id: string, pr: Pull, at: number } } = {}
		local rows = linked:peek()
		for _, chat in now.chats do
			if rows[chat.id] then
				for _, pr in read(chat.id, false).items do
					local k = identity(chat.id, pr)
					if active(pr) and due(k) then
						table.insert(list, { id = chat.id, pr = pr, at = checked[k] or 0 })
					end
				end
			end
		end
		table.sort(list, function(a, b) return a.at < b.at end)
		for i = 1, math.min(#list, if owner(true) == "github-slate" then AT_ONCE else ONE_BY_ONE) do
			update(list[i].id, list[i].pr, false)
		end
	end)
end

return M
