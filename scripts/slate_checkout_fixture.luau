local root = require("./shell_fixture")
local sessions = require("@account/sessions")
local files = require("@app/screens/files/api") :: any
local read = files.read
local opened = ui.state("checkout_opened", "")
files.read = function(target, path)
	opened:set(`{target.chat or target.space}|{target.device}|{target.root}|{path}`)
	return read(target, path)
end

local chat = {
	id = "checkout", project = "beacon", device = "mac", title = "Investigate handoff",
	cwd = "/work/trees/beacon/feature", updated = os.time(), agent = "openai",
}
local now = table.clone(sessions.now:peek())
now.chats = table.clone(now.chats)
now.projects = table.clone(now.projects)
table.insert(now.projects, { id = "beacon", name = "Beacon", path = "/work/beacon", device = "mac", git = true })
table.insert(now.chats, 1, chat)
sessions.now:set(now)
local text = table.concat({
	"[Report](file:///work/beacon/handoff/.planning/run/REPORT.md#L12)",
	"[Worktree](handoff/.planning/run/REPORT.md)",
	"[Other](/work/beacon-other/REPORT.md)",
	"[Another project](/work/atlas/REPORT.md)",
}, " · ")
ui.shared("fixture.chats", {} :: any):set({ checkout = {
	session = { id = chat.id, device = chat.device, project = chat.project, cwd = chat.cwd, state = "ready", running = false },
	messages = { { id = "links", role = "assistant", text = text, blocks = { { id = "body", kind = "text", text = text } } } },
} })
return root
