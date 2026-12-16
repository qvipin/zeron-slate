local root = require("./shell_fixture")
local sessions = require("@account/sessions")
ui.command {id="folders", title="Pinned chats and folders", run=function()
	local now = table.clone(sessions.now:peek())
	now.chats = table.clone(now.chats)
	for i,c in now.chats do
		local row = table.clone(c)
		row.status = nil
		row.updated = os.time() - (if c.id == "a1" then 1080 else 60 * i)
		now.chats[i] = row
	end
	now.places = {pinned={"a1","a3"}, sections={
		{id="docs",name="Docs",sessions={"a2","b1"}},
		{id="review",name="Review",sessions={"b2"}},
	}}
	sessions.place(now.places)
	sessions.now:set(now)
end}
return root
