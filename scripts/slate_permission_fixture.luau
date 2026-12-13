local root = require("./chat_fixture")
local store = require("@app/screens/chat/store") :: any
local reply = ui.state("permission_reply", "")
store.answer = function(id: string, request: string, answer: any)
	reply:set(`{id}/{request}/{table.concat(answer.values, ",")}/{answer.text}`)
	local s = table.clone(store.session:peek())
	s.ask = nil
	store.session:set(s)
end
local function request(id: string, header: string, question: string, pages: number?)
	ui.command {
		id = id,
		title = id,
		run = function()
			local s = table.clone(store.session:peek())
			s.ask = {
				request = id,
				kind = "question",
				question = {
					header = header, text = question, multi = false, page = 1, pages = pages or 1,
					options = { { label = "Accept", value = "Accept" }, { label = "Decline", value = "Decline" } },
				},
			}
			store.session:set(s)
		end,
	}
end
request("access_app", "cua_repl asks", 'Allow Computer Use to use "Zeron"?')
request("access_docs", "documents asks", "Allow access to the selected workspace for this task?")
request("other_question", "Question", "Choose how to handle the invitation.")
request("paged_question", "service asks", "Choose an invitation.", 2)
return root
