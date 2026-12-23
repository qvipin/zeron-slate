-- Slate: chats this computer's sleep cut off, going again once it wakes.
-- Zeron restarts a chat after a crash, a quit or an update, never after a
-- sleep. A Claude reply ends there and stays ended; a Codex one sits on a dead
-- connection until its own five-minute limit. So: the chats at work as the
-- computer slept are looked at when it wakes, and each is either going (left
-- alone), or asked to go on.
local Interrupted = require("@ds/interrupted")
local sessions = require("@account/sessions")
local store = require("@app/screens/chat/store")
local lanes = require("@app/screens/chat/lanes")

local M = {}

-- `run` stands still while the computer sleeps, `wall` doesn't: what one
-- gained on the other is the sleep. (A timer that's merely late is neither.)
M.wall = os.time
M.run = os.clock
M.shown = function(): boolean
	return ui.window.shown:peek()
end

-- Seconds. A sleep shorter than ASLEEP keeps its connections.
local LOOK, ASLEEP = 15, 30
-- How long the computer is awake before a chat is asked anything: behind a
-- closed lid it wakes for 9 s at a time (41 s at the 97th centile), and a
-- reply started then is cut off again. Less with the window in sight.
local SEEN, UNSEEN = 20, 60
-- A chat at work reads as idle after a sleep until its session is heard from.
local BLANK = 45
-- A reply that has written nothing since before the sleep, this long into the
-- wake, is on a dead connection: those that lived all wrote within 108 s, the
-- rest took 180 up. One that did write as the computer slept, or that wasn't in
-- sight to know, is given longer than Codex's own five-minute limit.
local SILENT, UNSURE = 120, 360
-- In a row, without finishing a reply: as Zeron's own restarts.
local TRIES = 3
local SLOT = "slate-after-sleep"

export type Nap = { from: number, to: number }
-- The sleeps that a chat was at work through, for its page to name.
local naps = ui.persist("slate_naps", {} :: { Nap })
local KEPT = 40
-- The chats being seen to: "looking", or "silent" once a reply has written
-- nothing since the wake.
local held = ui.state("slate_after_sleep", {} :: { [string]: string })

-- `sign`: what its reply held as the computer woke (ds/interrupted); `unsure`,
-- whether that may have been written since the sleep began.
type Cut = { since: number?, sign: string?, unsure: boolean?, quiet: boolean? }
local cuts: { [string]: Cut } = {}
-- How often a chat was asked since it last finished a reply (`turn`).
local tries: { [string]: { n: number, turn: string? } } = {}
local before: { wall: number, run: number, working: { [string]: number }, open: string?, sign: string? }? = nil
local woke = 0
local looking = false
-- Slept, and not looked at since (LOOK at most): `wakes` says when it is.
local wakes = ui.state("slate_after_sleep_wakes", 0)
local function just_woken(): boolean
	local _ = wakes:get()
	return before ~= nil and (M.wall() - before.wall) - (M.run() - before.run) >= ASLEEP
end

local function show()
	local out, was, changed = {}, held:peek(), false
	for id, cut in cuts do
		out[id] = if cut.quiet then "silent" else "looking"
		changed = changed or was[id] ~= out[id]
	end
	for id in was do
		changed = changed or out[id] == nil
	end
	if changed then
		held:set(out)
	end
end

local function drop(id: string)
	cuts[id] = nil
	show()
end
M.drop = drop

-- This computer's chats, and the side chats a person made. (A subagent's
-- parent has already been told how it ended.)
local function mine(): { [string]: any }
	local now: any = sessions.now:peek()
	local out: { [string]: any } = {}
	if now.state ~= "ready" then
		return out
	end
	for _, c in now.chats or {} do
		if c.device == now.here then
			out[c.id] = c
		end
	end
	for _, list in now.children or {} do
		for _, c in list do
			if c.device == now.here and c.child_kind == nil then
				out[c.id] = c
			end
		end
	end
	return out
end
local function since(c: any): number
	return c.working_since or c.since or 0
end
-- It waits on others, who write elsewhere.
local function waits(c: any): boolean
	return (c.running_subagents or 0) > 0 or (c.working_side_chats or 0) > 0
end

-- A chat's last reply, as its page would show it: from the page when it's
-- open, else from a view of its own for as long as it takes to read.
local function read(id: string, done: (any, any) -> ())
	local function last(messages: { any }): any
		return messages[#messages]
	end
	local open = store.session:peek()
	if open and open.id == id then
		done(last(store.messages:peek()), store.draft:peek())
		return
	end
	looking = true
	local view = lanes.view(SLOT)
	lanes.watch(SLOT, id)
	local waited = 0
	local function look()
		waited += 1
		local s = view.session:peek()
		local m = if s and s.id == id and s.state == "ready" then last(view.messages:peek()) else nil
		if m == nil and waited < 40 then
			ui.after(250, look)
			return
		end
		local draft = view.draft:peek()
		lanes.watch(SLOT, nil)
		looking = false
		done(m, draft)
	end
	ui.after(250, look)
end

-- The line a cut-off reply ends on, if this one does.
local function ended(m: any): boolean
	if not m or m.role ~= "assistant" then
		return false
	end
	local note = Interrupted.last(m)
	return note ~= nil and note.kind == "lost"
end
-- A command or a subagent at work writes nothing for as long as it takes. (A
-- thought is marked live too: that one is the model's, and stops with it.)
local function running_step(m: any): boolean
	for _, b in m.blocks or {} do
		if b.kind == "delegated" and b.live then
			return true
		end
		for _, t in b.tools or {} do
			if t.live and t.kind ~= "thought" then
				return true
			end
		end
	end
	return false
end

local function ask(id: string)
	store.send({ session = id, text = Interrupted.ASK, message_id = store.new_id() } :: any):after(function() end, function() end)
end
-- Asks a chat to go on. One still marked working is stopped first: a message
-- would wait behind the reply that's stuck.
local function go_on(id: string)
	local c = mine()[id]
	drop(id)
	if not c then
		return
	end
	local had = tries[id]
	if had == nil or had.turn ~= c.turn then
		had = { n = 0, turn = c.turn }
		tries[id] = had
	end
	if had.n >= TRIES then
		return
	end
	had.n += 1
	if c.status ~= "working" then
		ask(id)
		return
	end
	store.interrupt(id)
	local waited = 0
	local function look()
		waited += 1
		local now = mine()[id]
		if not now or (now.status == "working" and since(now) ~= since(c)) then
			return
		elseif now.status ~= "working" or waited >= 50 then
			ask(id)
		else
			ui.after(200, look)
		end
	end
	ui.after(200, look)
end

-- Not at work, nor waiting on anyone. A reply that ended in an error is
-- "failed" only until it's seen: in the chat on screen it reads as idle.
local function over(c: any): boolean
	return c.status == nil or c.status == "failed" or c.status == "done" or c.status == "woke"
end

local function see_to(id: string, cut: Cut, c: any, awake: number)
	if c == nil then
		drop(id)
	elseif over(c) then
		read(id, function(m)
			local now = mine()[id]
			if cuts[id] ~= cut or not now or not over(now) then
				return
			elseif ended(m) then
				go_on(id)
			elseif not (m and m.streaming) or M.run() - woke >= BLANK then
				-- (Finished, stopped by hand, a limit reached: its own to say.)
				drop(id)
			end
		end)
	elseif c.status == "working" then
		if (cut.since or 0) ~= since(c) or waits(c) then
			drop(id)
			return
		end
		local open = store.session:peek()
		local enough = if cut.unsure then UNSURE else SILENT
		if cut.sign and awake < enough and not (open and open.id == id) then
			return
		end
		read(id, function(m, draft)
			local now = mine()[id]
			if cuts[id] ~= cut or not now or now.status ~= "working" or not m then
				return
			end
			local sign = Interrupted.sign(m, draft)
			if running_step(m) or (cut.sign and cut.sign ~= sign) then
				drop(id)
			elseif not cut.sign then
				cut.sign, cut.unsure = sign, true
			elseif M.run() - woke >= enough then
				go_on(id)
			elseif not cut.unsure or M.run() - woke >= SILENT then
				cut.quiet = true
				show()
			end
		end)
	else
		-- (It waits on a person, or on other chats.)
		drop(id)
	end
end

function M.tick()
	local wall, run = M.wall(), M.run()
	local was = before
	local chats = mine()
	local open = store.session:peek()
	local sign: string? = nil
	if open and chats[open.id] then
		local messages = store.messages:peek()
		local m = messages[#messages]
		sign = if m then Interrupted.sign(m, store.draft:peek()) else nil
	end
	if was and (wall - was.wall) - (run - was.run) >= ASLEEP then
		woke = run
		local from = was.wall
		for id, at in was.working do
			cuts[id] = cuts[id] or { since = at }
		end
		for id, c in chats do
			-- (One that began, or fell over, since the last look.)
			if cuts[id] == nil and ((c.status == "working" and since(c) > 0 and since(c) <= from + LOOK)
				or (over(c) and (c.updated or 0) >= from - LOOK)) then
				cuts[id] = { since = since(c) }
			end
		end
		for id, cut in cuts do
			cut.sign, cut.unsure, cut.quiet = nil, nil, nil
			if open and open.id == id and sign then
				cut.sign, cut.unsure = sign, was.open ~= id or was.sign ~= sign
			end
		end
		if next(cuts) then
			local list = table.clone(naps:peek())
			local last = list[#list]
			-- The night's short wakes are one sleep.
			if last and from - last.to < 600 then
				list[#list] = { from = last.from, to = wall }
			else
				table.insert(list, { from = from, to = wall })
			end
			while #list > KEPT do
				table.remove(list, 1)
			end
			naps:set(list)
			show()
		end
		wakes:set(wakes:peek() + 1)
	end
	local working: { [string]: number } = {}
	for id, c in chats do
		if c.status == "working" then
			working[id] = since(c)
		end
	end
	before = { wall = wall, run = run, working = working, open = if open then open.id else nil, sign = sign }
	local awake = run - woke
	if next(cuts) == nil or looking or awake < (if M.shown() then SEEN else UNSEEN) then
		return
	end
	local away = sessions.connection:peek()
	if (away == "offline" or away == "reconnecting") and awake < SILENT then
		return
	end
	for id, cut in table.clone(cuts) do
		see_to(id, cut, chats[id], awake)
		if looking then
			return
		end
	end
end

-- Whether a chat is being seen to, and whether its reply has gone quiet.
function M.holds(id: string?): boolean
	if id == nil then
		return false
	end
	local woken = just_woken()
	return held:get()[id] ~= nil or (woken and before ~= nil and before.working[id] ~= nil)
end
function M.silent(id: string?): boolean
	return id ~= nil and held:get()[id] == "silent"
end

-- Whether a reply ended with the computer asleep, or just after; `on`, whether
-- it slept during one that went on.
function M.slept(m: any, on: boolean): boolean
	local from = m.started
	if type(from) ~= "number" or (type(m.worked) ~= "number" and not on) then
		return false
	end
	local to = if type(m.worked) == "number" then from + m.worked else M.wall()
	for _, nap in naps:get() do
		if from <= nap.to and to >= nap.from - LOOK and (on or to <= nap.to + SILENT) then
			return true
		end
	end
	return just_woken() and before ~= nil and to >= before.wall - LOOK
end

ui.every(LOOK * 1000, function()
	M.tick()
end)

return M
