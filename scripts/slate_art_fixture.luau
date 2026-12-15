local ds = require("@ds")
ds.setup()
local sessions = require("@account/sessions")
local api = require("@app/screens/files/api") :: any
local searches = ui.state("mark_searches", 0)
local function resolve(data: any): any
	return { after = function(_, ok) ui.after(0, function() ok(data) end) end }
end
api.search = function(target, query)
	searches:set(searches:peek() + 1)
	return resolve(if query == "icon.svg" and target.space == "local"
		then { { path = "app/icon.svg" } } else {})
end
api.read = function()
	return resolve({ text = '<svg viewBox="0 0 8 8"><circle cx="4" cy="4" r="3"/></svg>' })
end
local next = table.clone(sessions.now:peek())
next.here = "computer"
next.projects = {
	{ id = "local", name = "Local", git = true, device = "computer", path = "/work/local" },
	{ id = "remote", name = "Remote", git = true, device = "elsewhere", path = "/work/remote" },
	{ id = "custom", name = "Custom", git = true, device = "computer", path = "/work/custom", icon = { emoji = "🌱" } },
}
sessions.now:set(next)
return ui.row {
	ds.Tile { project = "local", size = 16 },
	ds.Tile { project = "local", size = 20 },
	ds.Tile { project = "remote", size = 16 },
	ds.Tile { project = "custom", size = 16, emoji = "🌱" },
}
