-- What a chat's composer shows of its session beyond its draft, and what's done with it, for one chat by its id: what the agent asks (a question, an approval), th

local store = require("@app/screens/chat/store")
local Carried = require("@app/screens/chat/carried")
local ComposerAtoms = require("@ds/composer_atoms")
local T = require("@ds/transcript")

local M = {}

export type Edits = {
	id: () -> string?,
	text: State<string>,
	atoms: State<{ any }>?,
	editing: State<{ item: string, aside: string, aside_cargo: { any }?, aside_atoms: { any }? }?>,
	focus: () -> (),
	say: (tone: string, key: string) -> (),
	cargo: (() -> { any })?,
	set_cargo: (({ any }) -> ())?,
}

local chips = 0
local function chips_of(attachments: { any }?): { any }
	local out = {}
	for _, a in attachments or {} do
		chips += 1
		table.insert(out, {
			id = `queued-file-{chips}`,
			kind = a.kind,
			name = a.name,
			src = a.src,
			path = a.path,
			on_host = true,
		})
	end
	return out
end

function M.queue_edits(e: Edits): { [string]: any }
	local function finish(action: string)
		local now = e.editing:peek()
		local id = e.id()
		if not now or not id then
			return
		end
		local raw_words = e.text:peek()
		local words = if e.atoms then ComposerAtoms.encode(raw_words, ComposerAtoms.live(e.atoms)) else raw_words
		local files = if e.cargo then Carried.pack(e.cargo(), "", "").attachments else nil
		ui.batch(function()
			e.editing:set(nil)
			if e.atoms then
				ComposerAtoms.apply(e.text, e.atoms, now.aside, now.aside_atoms or {})
			else
				e.text:set(now.aside)
			end
			if e.set_cargo and now.aside_cargo then
				e.set_cargo(now.aside_cargo)
			end
		end)
		store.queue_finish(id, now.item, action, if action == "commit" then words else nil, if action == "commit" then files else nil):after(function() end, function(err: any)
			local why = err and err.message
			e.say("danger", if why == "conflict" then "chat.composer.edit_conflict" elseif why == "too_large" then "chat.composer.file_too_large" else "chat.composer.edit_not_saved")
		end)
	end
	return {
		finish = finish,
		on_queue_edit = function(item: string)
			local id = e.id()
			if not id or e.editing:peek() then
				return
			end
			store.queue_edit(id, item):after(function(got: any)
				ui.batch(function()
					e.editing:set {
						item = item,
						aside = e.text:peek(),
						aside_cargo = if e.cargo then e.cargo() else nil,
						aside_atoms = if e.atoms then ComposerAtoms.live(e.atoms) else nil,
					}
					e.text:set(if got then got.text else "")
					if e.atoms then
						e.atoms:set({})
					end
					if e.set_cargo then
						e.set_cargo(chips_of(if got then got.attachments else nil))
					end
				end)
				e.focus()
			end, function(err: any)
				e.say("warning", if err and err.message == "locked" then "chat.composer.edit_locked" else "chat.composer.edit_unavailable")
			end)
		end,
		on_queue_save = function()
			finish("commit")
		end,
		on_queue_cancel = function()
			finish("cancel")
		end,
	}
end

export type Bind = {
	id: () -> string?,
	session: () -> any,
	chosen: State<{ [string]: boolean }>,
	asked: State<any>,
	say: ((tone: string, key: string) -> ())?,
	name: (string | () -> string?)?,
	-- Its transcript, for a finished list to leave by (below).
	messages: State<{ any }>?,
}

-- Codex exposes a fieldless MCP confirmation as one Accept/Decline
-- question. Keep its answer protocol separate from command approvals.
local function confirmation(a: any): string?
	if not a or a.kind ~= "question" then
		return nil
	end
	local q = a.question
	if not q or q.multi or (q.page or 1) ~= 1 or (q.pages or 1) ~= 1 or not q.options or #q.options ~= 2 then
		return nil
	end
	for i, label in { "Accept", "Decline" } do
		local o = q.options[i]
		if o.value ~= label or o.label ~= label or (o.detail and o.detail ~= "") then
			return nil
		end
	end
	return string.match(q.header or "", "^(.+) asks$")
end

-- A run of a long settled reply's blocks, which its row names by key alone.
function M.run_blocks(id: string, key: string): { any }?
	local ok, blocks = pcall(ui.call_sync, "chat.reply_run", { id = id, key = key })
	return if ok and type(blocks) == "table" then blocks else nil
end

-- Whether a reply holds a call that wrote the agent's list.
local function wrote_list(m: any): boolean
	local function among(tools: { any }?): boolean
		for _, t in tools or {} do
			if t.kind == "todo" then
				return true
			end
		end
		return false
	end
	local function within(blocks: { any }?): boolean
		for _, block in blocks or {} do
			if among(block.tools) then
				return true
			end
		end
		return false
	end
	if among(m.tools) or within(m.blocks) then
		return true
	end
	for _, run in m.runs or {} do
		if within(M.run_blocks(m.id, run.key)) then
			return true
		end
	end
	return false
end

-- The agent's list, until it's finished and the person has moved on: it goes
-- with the next message they send. An unfinished one stays. Zeron keeps the
-- last list a chat had for good.
local function current_list(todos: State<{ any }>, messages: State<{ any }>): State<{ any }>
	-- The person's last message, read only while there is a list.
	local asked = ui.computed(function(): string?
		if #todos:get() == 0 then
			return nil
		end
		for i = messages:len(), 1, -1 do
			local m = messages:at(i)
			if m and m.role == "user" then
				return m.id
			end
		end
		return nil
	end)
	-- The message its steps were under way in: finishing there keeps it,
	-- whichever of the session and the transcript comes first.
	local under_way: string? = nil
	return ui.computed(function(): { any }
		local list = todos:get()
		if #list == 0 then
			return list
		end
		local at = asked:get()
		for _, t in list do
			if t.state ~= "done" then
				under_way = at
				return list
			end
		end
		if at == nil or at == under_way then
			return list
		end
		local all = messages:peek()
		for i = #all, 1, -1 do
			local m = all[i]
			if m.id == at then
				return {}
			elseif m.role == "assistant" and wrote_list(m) then
				return list
			end
		end
		return list
	end)
end

function M.bind(b: Bind): { [string]: any }
	local ask = ui.computed(function(): store.Ask?
		local s = b.session()
		return if s then s.ask else nil
	end)
	local question = ui.computed(function(): any
		local a = ask:get()
		return if a and a.kind == "question" and not confirmation(a) then a.question else nil
	end)
	local approval = ui.computed(function(): any
		local a = ask:get()
		if not a then
			return nil
		end
		local source = confirmation(a)
		if source then
			return { title = (a.question :: any).text, source = source, request = a.request }
		end
		if a.kind == "approval" and a.approval then
			local view = table.clone(a.approval)
			view.request = a.request
			return view
		end
		return nil
	end)
	ui.effect(function()
		local a = ask:get()
		local now = { id = b.id(), request = if a then a.request else nil }
		local was = b.asked:peek()
		if type(was) ~= "table" or was.id ~= now.id or was.request ~= now.request then
			b.asked:set(now)
			if type(was) == "table" and was.id == now.id then
				b.chosen:set({})
			end
		end
	end)
	local function list(key: string): any
		return ui.computed(function(): { any }
			local s = b.session()
			return if s and s[key] then s[key] else {}
		end)
	end
	local queue, todos = list("queue"), list("todos")
	local function on_ask(f: (id: string, request: string) -> ())
		return function()
			local id, a = b.id(), ask:peek()
			if id and a then
				f(id, a.request)
			end
		end
	end
	return {
		ask = ask,
		question = question,
		approval = approval,
		chosen = b.chosen,
		on_pick = function(value: string)
			local q = question:peek()
			local now = table.clone(b.chosen:peek())
			if q and q.multi then
				now[value] = not now[value] or nil
			else
				now = { [value] = true }
			end
			b.chosen:set(now)
		end,
		on_answer = function(answer: any)
			local id, a = b.id(), ask:peek()
			if id and a and question:peek() then
				store.answer(id, a.request, answer)
			end
		end,
		on_close_question = on_ask(store.deny),
		on_back = on_ask(function(id: string, request: string)
			store.question_back(id, request):after(function(picked: any)
				local now: { [string]: boolean } = {}
				for _, v in picked or {} do
					now[v] = true
				end
				b.chosen:set(now)
			end, function() end)
		end),
		can_always = false,
		on_approve = function(scope: string)
			local id, a = b.id(), ask:peek()
			if id and a and confirmation(a) then
				if scope == "once" then
					store.answer(id, a.request, { values = { "Accept" }, text = "" })
				end
			elseif id and a and a.kind == "approval" then
				store.approve(id, a.request, scope)
			end
		end,
		on_deny = function()
			local id, a = b.id(), ask:peek()
			if id and a and confirmation(a) then
				store.answer(id, a.request, { values = { "Decline" }, text = "" })
			elseif id and a and a.kind == "approval" then
				store.deny(id, a.request)
			end
		end,
		queue = queue,
		on_queue_send = function(item: string)
			local id = b.id()
			if id then
				T.steer(function()
					store.queue(id, { op = "send", item = item }, function()
						if b.say then
							b.say("danger", "chat.composer.didnt_send")
						end
					end)
				end, item, if type(b.name) == "function" then b.name() else b.name)
			end
		end,
		on_queue_remove = function(item: string)
			local id = b.id()
			if id then
				store.queue(id, { op = "remove", item = item })
			end
		end,
		on_queue_reorder = function(from: number, to: number)
			local id = b.id()
			local items = queue:peek()
			if id and items[from] then
				store.queue(id, { op = "move", item = items[from].id, to = to })
			end
		end,
		todos = if b.messages then current_list(todos, b.messages) else todos,
		tasks = list("tasks"),
	}
end

return M
