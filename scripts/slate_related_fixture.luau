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
return root
