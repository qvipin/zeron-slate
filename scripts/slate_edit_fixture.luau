ui.theme.strict("warn")
local ds = require("@ds")
ds.setup()
local Activity = require("@ds/activity")
local plugins = ui.shared("plugins", {} :: any)
plugins:set({ state = "ready", list = { { id = "git", status = "on" } } })
ui.command { id = "broken_git", title = "Git unavailable", run = function()
	plugins:set({ state = "ready", list = { { id = "git", status = "on", failed = "Failed to load" } } })
end }
local latest = ui.state("edit_latest", "reply")
local here = ui.state("edit_here", true)
local opened = ui.state("edit_file", "")
local tab = ui.state("edit_review", "")
local session = ui.state("edit_session", "sample")
local panel = require("@app/screens/panel") :: any
panel.open_plugin_tab = function(id, spec)
	tab:set(id .. ":" .. spec.data.scope)
end
ui.shared("chat.session", nil :: any):set({id="sample", cwd="/work/app", device="here"})
local Edits = require("@ds/edited_files")
Edits.git_call = function(_, _, args)
	return {after = function(_, done) done({scope=args.scope,files={{path="src/tracker.rs"}}}) end}
end
local reply = {
	id = "reply",
	message = function() return { streaming = false, tools = { { kind = "edit", target = "src/tracker.rs" } } } end,
	context = {
		latest = function() return latest:get() end,
		session = session,
		cwd = function() return "/work/app" end,
		here = function() return here:get() end,
		open = function(link: string) opened:set(link) end,
	},
}
local thought = "**Refining session error handling**\n\n**Updating session lock messaging**\n\n**Refining locked tracker layout**"
local tools = ui.state("edit_tools", {
	{ id = "think", kind = "thought", verb = "Thought process", call = thought, prose = true },
	{ id = "missing", kind = "edit", verb = "Edited", target = "src/tracker.rs" },
	{ id = "diff", kind = "edit", verb = "Edited", target = "labels.rs", added = 1, removed = 1,
		diff = { kind = "diff", path = "src/labels.rs", lines = {
			{ kind = "hunk", text = "@@ -1 +1 @@" },
			{ kind = "-", old = 1, text = 'let label = "Locked";' },
			{ kind = "+", new = 1, text = 'let label = "Session locked";' },
		} } },
	{ id = "write", kind = "write", verb = "Wrote", target = "notes.md" },
	{ id = "failed", kind = "edit", verb = "Edited", target = "failed.rs", failed = true, output = "No matching text" },
} :: { any })
ui.command { id = "dark", title = "Dark", run = function() ui.theme.follow_system(false); ui.theme.current:set("theme-dark") end }
ui.command { id = "light", title = "Light", run = function() ui.theme.follow_system(false); ui.theme.current:set("zeron-light") end }
return ui.scroll {
	w_full = true, h_full = true, bg = "$zeron.window",
	ui.column {
		w_full = true, p = "$space.4",
		Activity {
			key = "fixture",
			summary = function() return "Activity" end,
			edits = reply,
			tools = function() return tools:get() end,
		},
	},
}
