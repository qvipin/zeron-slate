-- A side chat at work in its own checkout, its reply linking a file.
local root = require("./lanes_fixture")
-- (A test opens this twice: each from nothing kept, its side chat in "tab1".)
require("@app/screens/panel/kept_tabs").store:set({})
local lanes = require("@app/screens/chat/lanes")
local files = require("@app/screens/files/api") :: any
local read = files.read
local opened = ui.state("side_opened", "")
files.read = function(target, path)
	opened:set(`{target.chat}|{target.device}|{target.root}|{path}`)
	return read(target, path)
end
local function link(id: string, cwd: string?)
	ui.command {
		id = id,
		title = id,
		run = function()
			local view = lanes.view("tab1")
			if cwd then
				local s = table.clone(view.session:peek() :: any)
				s.cwd = cwd
				view.session:set(s)
			end
			local text = "[The plan](src/plan.md)"
			view.messages:set({ { id = `reply-{id}`, role = "assistant", text = text, copy = text, blocks = { { id = `text-{id}`, kind = "text", text = text } } } })
		end,
	}
end
link("side_link")
link("side_link_same", "/proj")
return root
