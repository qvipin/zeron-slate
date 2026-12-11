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

local function owner(lookup: boolean?): string?
	local on: { [string]: boolean } = {}
	for _, entry in settings:peek() do
		on[entry.plugin] = entry.values ~= nil and (lookup == true or entry.values.open_pr_links == true)
	end
	for _, id in PLUGINS do
		if on[id] then
			return id
		end
	end
	return nil
end

function M.take(session: any, url: string): boolean
	local plugin = owner()
	if passing or not session or not plugin then
		return false
	end
	local address, number = M.pull_request(url)
	if not address then
		return false
	end
	local panel: any = boundary.load("@app/screens/panel")
	if not panel or not panel.open_plugin_tab then
		return false
	end
	panel.open_plugin_tab(session, {
		plugin = plugin,
		kind = "github-pr",
		title = `#{number}`,
		icon = "pull-request",
		data = { url = address, number = number, session = session.id },
	})
	return true
end

-- Slate: a user-selected PR belongs to the thread, even after its branch
-- changes. Keep only the link and a small display summary on this device.
export type Pull = { url: string, number: number, title: string?, state: string? }
local linked = ui.persist("slate_thread_prs", {} :: { [string]: Pull })

function M.linked(id: string): Pull?
	return linked:get()[id]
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

local function save(id: string, pr: Pull?)
	local all = table.clone(linked:peek())
	all[id] = pr
	linked:set(all)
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
		title = string.gsub(d.title, "[\r\n]+", " "),
		state = if state == "open" and d.isDraft then "draft" else state,
	}
end

function M.fetch(pr: Pull, session: string?, project: string?, done: (any) -> ())
	local plugin = owner(true)
	if not plugin then
		done(nil)
		return
	end
	local ok, req = pcall(ui.call, `plugin.{plugin}.github_call`, {
		op = "pr",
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
function M.refresh(id: string)
	local pr = linked:peek()[id]
	if not pr or os.time() - (checked[id] or 0) < 300 then
		return
	end
	checked[id] = os.time()
	lookup(pr, id, nil, function(found: Pull?)
		local current = linked:peek()[id]
		if found and current and current.url == found.url then
			save(id, found)
		end
	end)
end

function M.link(id: string, pr: Pull?)
	checked[id] = if pr then os.time() else nil
	save(id, pr)
end

-- A draft can mention several PRs. Send all the links, and use the first
-- chip still in the message as the thread's primary reference.
function M.sent(id: string, atoms: { any })
	local first: any = nil
	for _, a in atoms do
		if a.data and a.data.kind == "pull_request" and (not first or a.from < first.from) then
			first = a
		end
	end
	if first then
		local pr = M.reference(first.data.link, nil)
		if pr and first.data.pull then
			local verified = summary(pr, first.data.pull)
			if verified then
				M.link(id, verified)
			end
		end
	end
end

function M.open(id: string)
	local pr = linked:peek()[id]
	if not pr then
		return
	end
	local route = require("@app/screens/shell/route")
	route.open_session(id)
	if not M.take({ id = id }, pr.url) then
		require("@ds/links").outside(pr.url)
	end
	M.refresh(id)
end

return M
