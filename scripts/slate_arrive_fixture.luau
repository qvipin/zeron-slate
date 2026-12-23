-- The shell with projects whose branches take a moment to look up
-- (slate_arrive.test.luau).
local root = require("./shell_fixture")
local sessions = require("@account/sessions")
local store = require("@app/screens/chat/store") :: any
store.refs = function(path: string)
	return {
		after = function(_, ok: (any) -> ())
			ui.after(1200, function()
				ok({ { name = "side" }, { name = if path == "/work/one" then "main" else "dev", current = true } })
			end)
		end,
	}
end
local now = table.clone(sessions.now:peek())
now.projects = table.clone(now.projects)
table.insert(now.projects, { id = "one", name = "One", path = "/work/one", device = "mac", git = true })
table.insert(now.projects, { id = "two", name = "Two", path = "/work/two", device = "mac", git = true })
sessions.now:set(now)
return root
