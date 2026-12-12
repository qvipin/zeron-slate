local root = require("./shell_fixture")
local sessions = require("@account/sessions") :: any
local request = ui.state("group_create_request", nil :: any)
local placed = ui.state("group_placed", nil :: any)
local result = ui.state("group_create_result", "success")
local pending: any = nil
local original = sessions.place
sessions.place = function(p: any)
	placed:set(p)
	original(p)
end
sessions.create = function(req: any)
	request:set(req)
	return { after = function(_, ok: any, bad: any)
		if result:peek() == "failed" then
			ui.after(0, function() bad("offline") end)
		elseif result:peek() == "hold" then
			pending = ok
		else
			ui.after(0, function() ok(req.id or "fresh") end)
		end
	end }
end
ui.command {
	id = "complete_group_create",
	title = "Finish creating the chat",
	run = function()
		pending(request:peek().id or "fresh")
	end,
}
local combo = ui.state("test_group_combo", "")
local owner = ui.state("test_group_owner", "")
ui.command {
	id = "check_group_shortcut",
	title = "Check group shortcut",
	run = function()
		owner:set(ui.shortcut_owner(combo:peek()) or "")
	end,
}
return root
