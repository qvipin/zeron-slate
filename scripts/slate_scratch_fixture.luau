local root = require("./shell_fixture")
local sessions = require("@account/sessions")
local files = require("@app/screens/files/api") :: any
local read = files.read
local opened = ui.state("scratch_opened", "")
files.read = function(target, path)
	opened:set(`{target.chat}|{target.device}|{path}`)
	return read(target, path)
end
local cwd = "~/.zeron/scratch/2026-12-17-abc12345"
local chat = { id="scratch", device="mac", title="Quick notes", cwd=cwd, updated=os.time(), agent="claude" }
local now = table.clone(sessions.now:peek())
now.chats = table.clone(now.chats)
table.insert(now.chats,1,chat)
sessions.now:set(now)
local path = "/Users/demo/.zeron/scratch/2026-12-17-abc12345/README.md"
local tool = {id="write-scratch", kind="write", verb="Wrote", target=path, stats={{path=path,added=12,removed=0}}}
local messages = {{id="scratch-reply",role="assistant",text="Done.",blocks={
	{id="scratch-tools",kind="tools",summary="Activity",tools={tool}},
	{id="scratch-text",kind="text",text="Done."},
}}}
ui.shared("fixture.chats",{} :: any):set({scratch={
	session={id=chat.id,device=chat.device,cwd=cwd,state="ready",running=false},
	messages=messages,
}})
return root
