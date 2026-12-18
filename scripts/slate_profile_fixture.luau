local root = require("./shell_fixture")
local sessions = require("@account/sessions")
local auth = require("@account/auth")

local function scenario(name: string, title: string, statuses: { [string]: string })
	ui.command {
		id = name,
		title = name,
		run = function()
			auth.account:set({
				state = "signed_in",
				env = "staging",
				user = { id = "demo", email = "demo@example.com", first_name = title },
			} :: any)
			local state = table.clone(sessions.now:peek())
			state.chats = table.clone(state.chats)
			for i, chat in state.chats do
				local copy = table.clone(chat)
				copy.status = statuses[chat.id]
				state.chats[i] = copy
			end
			sessions.now:set(state)
		end,
	}
end

scenario("profile_working", "Alex", { a1 = "working" })
scenario("profile_long", "Alexandra Montgomery-Smith", { a1 = "working", a2 = "working", b1 = "input" })
scenario("profile_idle", "Alex", {})
scenario("profile_many", "Alex", { a1 = "working", a2 = "working", b1 = "input", b2 = "approval" })
return root
