local panel = require("./panel_fixture")
local Edits = require("@ds/edited_files")
local Panel = require("@app/screens/panel")
local messages = ui.shared("chat.messages", {} :: { any })
local session = ui.state("review_chat", "chat-1" :: string?)
ui.shared("chat.session", nil :: any):set({ id = "chat-1", cwd = "/proj", device = "mac" })
ui.shared("plugins", {} :: any):set({ state = "ready", list = { { id = "git", status = "on" } } })
local paths = { "tests/workspace_connection_tests.py", "src/reader.rs", "src/workspace_process.py", ".github/workflows/ci.yml" }
local tools = {}
for i, name in { "workspace_connection_tests.py", "reader.rs", "workspace_process.py", ".github/workflows/ci.yml" } do
	table.insert(tools, { id = tostring(i), kind = "edit", target = name, added = if i == 4 then 2 else nil })
end
local msg = { id = "reply", role = "assistant", tools = tools }
messages:set({ msg })
local ctx = Edits.context(messages, session, function() end)
local scope = ui.state("review_scope", "")
local opened = ui.state("review_file", "")
local calls = ui.state("review_calls", "")
local mode = ui.state("review_mode", "empty")
local original = Panel.open_plugin_tab
Panel.open_plugin_tab = function(s, spec)
	scope:set(spec.data.scope or "recorded")
	if not spec.data.scope then original(s, spec) end
end
Panel.open_file = function(id, path) opened:set(id .. ":" .. path) end
local finish: (() -> ())? = nil
Edits.git_call = function(s: any, method: string, args: any): any
	if method == "diff" then
		assert(args.a == "before" and args.b == "after" and args.path == "src/reader.rs")
		return { after = function(_, ok)
			ok({ text = "diff --git a/src/reader.rs b/src/reader.rs\n--- a/src/reader.rs\n+++ b/src/reader.rs\n@@ -1 +1 @@\n-old\n+new_value\n" })
		end }
	end
	local requested = args.scope
	assert(s.id == "chat-1" and s.device == "mac")
	calls:append(requested .. " ")
	return { after = function(_, ok, bad)
		local how = mode:peek()
		local files = {}
		if how == "partial" and requested == "working" then
			ok({ scope = "working", a = "before", b = "after", files = { { path = "src/reader.rs" }, { path = "secret.txt" } } })
			return
		end
		if how == "failed" then bad("offline") return end
		if how == "working" and requested == "turn" then bad({ message = "no_turn: missing" }) return end
		if how == requested or how == "ambiguous" or how == "extra" and requested ~= "turn" then
			for _, p in paths do table.insert(files, { path = p }) end
		end
		if how == "ambiguous" then table.insert(files, { path = "other/reader.rs" }) end
		if how == "extra" then table.insert(files, { path = "different/path" }) end
		if how == "wait" then
			finish = function() ok({ scope = requested, files = files }) end
		else
			ok({ scope = requested, files = files })
		end
	end }
end
ui.command { id = "late", title = "Complete lookup", run = function()
	messages:push({ id = "next", role = "user" })
	if finish then finish() end
end }
ui.command { id = "patch", title = "Add saved patch", run = function()
	local changed = table.clone(tools)
	changed[4] = { id = "4", kind = "edit", target = paths[4], added = 2, diff = {
		kind = "diff", path = paths[4], lines = { { kind = "+", new = 1, text = "test: enabled" } },
	} }
	messages:set({ { id = "reply", role = "assistant", tools = changed } })
end }
return ui.row {
	w_full = true, h_full = true, bg = "$zeron.window",
	ui.column { w = 450, p = "$space.4", Edits.Card(msg, function() return messages:at(1) end, ctx) },
	ui.column { grow = 1, min_w = 0, h_full = true, panel },
}
