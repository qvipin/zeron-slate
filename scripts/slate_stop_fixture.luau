local root = require("./chat_fixture")
local store = require("@app/screens/chat/store")
local function command(name, run)
	ui.command { id = name, title = name, run = run }
end

local function session(running, waiting)
	local s = table.clone(store.session:peek())
	s.running = running
	s.waiting = waiting or {}
	store.session:set(s)
end

command("running_prompt", function() session(true) end)
command("idle_prompt", function() session(false) end)
command("pending_prompt", function()
	local tail = store.messages:at(store.messages:len())
	session(false, {{message=tail.id, text=tail.text}})
end)
command("held_prompt", function()
	store.messages:set_key({store.messages:len(), "held"}, true)
end)
command("replace_prompt", function()
	store.messages:set({{id="new-id", role="user", text="Next prompt", waiting="sending"}})
end)
command("fail_prompt", function()
	store.messages:set_key({store.messages:len(), "waiting"}, "failed")
end)
local saved
command("remember_prompt", function()
	saved = store.messages:at(store.messages:len())
end)
command("reopen_prompt", function()
	store.messages:set({saved})
end)
command("deferred_prompt", function()
	local s = table.clone(store.session:peek())
	s.running = false
	s.queue = {{id=store.messages:at(store.messages:len()).id, text="Will send later"}}
	store.session:set(s)
end)
command("recent_copy", function()
	store.messages:set({{id="restored-id", role="user", text="Check my build", waiting="sending", since=os.time() - 2}})
end)
command("expired_copy", function()
	store.messages:set({{id="restored-id", role="user", text="Check my build", waiting="sending", since=os.time() - 65}})
end)
return root
