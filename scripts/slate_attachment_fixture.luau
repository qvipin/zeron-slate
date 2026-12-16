local root = require("./chat_fixture")
local shared = require("@app/screens/chat/shared")
local store = require("@app/screens/chat/store") :: any
local pending = nil :: any
local function test(id, run)
	ui.command {id=id, title=id, run=run}
end
test("large_image", function()
	shared.attach_files({{ name="Large.png", path="/tmp/Large.png", size=25*1024*1024 }})
end)
test("another_file", function()
	shared.attach_files({{name="New.txt", path="/tmp/New.txt", size=10}})
end)
test("with_quote", function()
	shared.mention({who="Reviewer", text=string.rep("Original quote ", 16)})
	shared.push_cargo(nil, {id="excerpt", kind="text", name="Snippet", text="Attached excerpt"})
end)
test("delay_send",function()
	store.send = function(req)
		return {after=function(_,ok,bad) pending=bad end}
	end
end)
test("send_failed",function() pending({message="too_large"}) end)
return root
