local root = require("./shell_fixture")
local sessions = require("@account/sessions")
local store = require("@app/screens/chat/store")
local native = ui.shared("chat.subagents", {} :: { any })
local function children(kids: { any })
	local now = table.clone(sessions.now:peek())
	now.children = { a2 = kids }
	sessions.now:set(now)
end
local function related()
	local at = os.time()
	children({
		{ id = "outline", parent = "a2", title = "Release note outline", device = "mac", child_kind = "side", created = at - 800, updated = at - 480 },
		{ id = "samples", parent = "a2", title = "Check code examples", device = "mac", child_kind = "subagent", status = "working", created = at - 60, updated = at - 2 },
		{ id = "review", parent = "a2", title = "Review API changes", device = "mac", child_kind = "subagent", status = "input", created = at - 90, updated = at - 4 },
	})
end
ui.command { id = "related", title = "Related chats", run = related }
ui.command { id = "related_none", title = "Remove children", run = function() children({}) end }
ui.command { id = "related_done", title = "Complete work", run = function()
	local kids = table.clone(sessions.children("a2"))
	local c = table.clone(kids[3])
	c.status = "done"
	kids[3] = c
	children(kids)
end }
ui.command { id = "many_related", title = "Many side chats", run = function()
	local kids = {}
	for i = 1, 30 do
		table.insert(kids, { id = `s{i}`, parent = "a2", title = `Draft {i}`, device = "mac", child_kind = "side", updated = os.time() - i })
	end
	children(kids)
end }
ui.command { id = "related_native", title = "Show a native agent", run = function()
	store.session:set({ id = "a2", state = "ready", title = "Write the docs", device = "mac", project = "atlas", agent = "openai", harness = "codex" } :: any)
	native:set({ { ref = "r1", title = "Trace failures", status = "running", at = os.time() - 120 } })
end }
ui.command { id = "related_crowded", title = "A mix of side chats, links and agents", run = function()
	local at = os.time()
	local kids = {
		{ id = "outline", parent = "a2", title = "Mark GitHub PRs Ready", device = "mac", child_kind = "side", created = at - 3610, updated = at - 3600 },
		{ id = "theme", parent = "a2", title = "Implement Theme Value PR", device = "mac", child_kind = "side", created = at - 7250, updated = at - 7200 },
	}
	local names = { "Review mixed pin ordering", "Check panel shortcuts", "Verify plan mode", "Validate desktop commands" }
	for i = 1, 117 do
		table.insert(kids, {id = `r{i}`, parent = "a2", title = names[i] or `Review change {i}`,
			device = "mac", child_kind = "subagent", created = at - 3600 - i * 60,
			updated = at - i * 60, status = if i == 117 then "input" else "done", agent = "openai"})
	end
	children(kids)
end }
ui.command { id = "related_demo", title = "Linked PR in the preview", run = function()
	require("@app/screens/shell/plugin_links").link("outline", {number=25, url="https://github.com/qvipin/zeron-slate/pull/25", state="open"})
end }
return root
