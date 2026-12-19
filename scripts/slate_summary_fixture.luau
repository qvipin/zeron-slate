ui.theme.strict("warn")
local ds = require("@ds")
ds.setup()
local Edits = require("@ds/edited_files")
local ToolDetail = require("@ds/tool_detail")
local session = ui.state("summary_session", "example" :: string?)
local opened = ui.state("summary_opened", "")
local last_ref = ui.state("summary_last_ref", "")
local fetched = ui.state("summary_fetches", 0)
local broken = ui.state("summary_broken", false)
local folder = "/work/slate"
local patch = {
	kind = "diff", path = "src/session.rs", added = 2, removed = 1,
	lines = {
		{ kind = "hunk", text = "@@ -14,3 +14,4 @@" },
		{ kind = " ", old = 14, new = 14, text = "fn finish(&mut self) {" },
		{ kind = "-", old = 15, text = "    self.pending = true;" },
		{ kind = "+", new = 15, text = "    self.pending = false;" },
		{ kind = "+", new = 16, text = "    self.notify();" },
		{ kind = " ", old = 16, new = 17, text = "}" },
	},
}
ToolDetail.fetch = function(ref: string): any
	last_ref:set(ref)
	fetched:set(fetched:peek() + 1)
	return {
		after = function(_: any, ok: (any) -> (), bad: (any) -> ())
			if broken:peek() then bad("unavailable") else ok(patch) end
		end,
	}
end
local result = {
	id = "result",
	tools = {
		{ id = "edit", kind = "edit", target = "session.rs", diff_ref = "chat/changes.diff",
			stats = { { path = "/work/slate/src/session.rs", added = 2, removed = 1 } } },
		{ id = "write", kind = "write", target = "sidebar.luau", diff = {
			kind = "diff", path = "ds/sidebar.luau", added = 1, removed = 1, lines = {
				{ kind = "-", old = 22, text = "local GROUP_HEAD = 32" },
				{ kind = "+", new = 22, text = "local GROUP_HEAD = 28" },
			},
		} },
		{ id = "doc", kind = "edit", target = "README.md", added = 8, removed = 0 },
		{ id = "bad", kind = "edit", target = "failed.rs", failed = true },
	},
} :: any
local reply = ui.state("summary_data", result)
local ref = ui.state("summary_ref", "a.diff")
Edits.aside = function()
	return { { tools = { { id = "same", kind = "edit", target = "README.md", diff_ref = ref:get() } } } }
end
ui.command { id = "long_reply", title = "Long reply", run = function()
	reply:set({ id = "result", runs = { { key = "run", n = 1, sum = "same" } } })
end }
ui.command { id = "many_files", title = "More files", run = function()
	local many = table.clone(result.tools)
	for i = 1, 5 do
		table.insert(many, { id = `file-{i}`, kind = "edit", target = `tests/fixture-{i}.rs` })
	end
	reply:set({ id = "result", tools = many })
end }
local latest = ui.state("summary_latest", true)
local plugins = ui.shared("plugins", {} :: any)
plugins:set({ state = "ready", list = { { id = "git", status = "on" } } })
ui.command { id = "light", title = "Light", run = function() ui.theme.follow_system(false) ui.theme.current:set("zeron-light") end }
ui.command { id = "dark", title = "Dark", run = function() ui.theme.follow_system(false) ui.theme.current:set("zeron-dark") end }
return ui.column {
	w_full = true, h_full = true, bg = "$zeron.window", p = "$space.4",
	Edits.Card(result, function() return reply:get() end, {
		session = session, cwd = function() return folder end, here = function() return true end,
		open = function(link: string) opened:set(link) end,
		latest = function() return if latest:get() then "result" else nil end,
	}),
}
