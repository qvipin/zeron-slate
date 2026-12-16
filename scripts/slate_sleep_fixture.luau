local root = require("./chat_fixture")
local sessions = require("@account/sessions")
local store = require("@app/screens/chat/store") :: any
local activity = require("@app/screens/shell/activity")
local wakes = ui.state("test_wakes", {} :: { string })
local accept: any
local function command(id: string, f: () -> ())
	ui.command { id = id, title = id, run = f }
end

local function update(id: string, change: (any) -> ())
	local now = table.clone(sessions.now:peek())
	now.chats = table.clone(now.chats)
	for i, chat in now.chats do
		if chat.id == id then
			now.chats[i] = table.clone(chat)
			change(now.chats[i])
		end
	end
	sessions.now:set(now)
end

local defer = false
local stub = sessions :: any
stub.sleep = function(id, deadline)
	if not deadline then wakes:push(id) end
	if not defer then update(id, function(c) c.sleep_until = deadline end) end
	return { after = function(_, ok) ok() end }
end
local deadline = os.time() + 3600
command("slow_sleep", function()
	defer = true
	activity.sleep("s2", deadline)
end)
command("sleep_arrives", function()
	defer = false
	update("s2", function(c) c.sleep_until = deadline end)
end)
command("sleep", function() activity.sleep("s2", deadline) end)
command("later", function() activity.sleep("s2", deadline + 3600) end)
command("other", function() activity.sleep("s1", deadline) end)
command("working", function() update("s2", function(c) c.status = "working" end) end)
command("finished", function()
	update("s2", function(c) c.status, c.turn, c.turn_fresh = "done", "reply", true end)
end)
command("read_reply", function()
	update("s2", function(c) c.status, c.turn, c.turn_fresh = nil, "read", true end)
end)
command("stale", function()
	update("s2", function(c) c.status, c.turn, c.turn_fresh = "done", "old", false end)
end)
command("delay", function()
	store.send = function() return { after = function(_, ok) accept = ok end } end
end)
command("ack", function() accept() end)
return root
