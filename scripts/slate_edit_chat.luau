ui.theme.strict("warn")
local ds = require("@ds")
ds.setup()
local T = require("@ds/transcript")
local opened = ui.state("edit_file", "")
local session = ui.state("edit_session", "sample" :: string?)
local plugins = ui.shared("plugins", {} :: any)
plugins:set({ state = "ready", list = { { id = "git", status = "on" } } })
local messages = ui.state("test_messages", {
	{ id = "a", role = "assistant", text = "First.", tools = {
		{ id = "a1", kind = "edit", verb = "Edited", target = "src/first.rs" },
	} },
	{ id = "u", role = "user", text = "Next." },
	{ id = "b", role = "assistant", text = "Done.", blocks = {
		{ id = "b1", kind = "tools", summary = "Activity", tools = {
			{ id = "b2", kind = "edit", verb = "Edited", target = "src/last.rs" },
		} },
		{ id = "b3", kind = "text", text = "Done." },
	} },
} :: { any })
return ui.component(function(): Node
	return ui.column {
		w_full = true, h_full = true,
		T.Transcript {
			messages = messages, session = session,
			open_link = function(target: string) opened:set(target) end,
		},
	}
end)({})
