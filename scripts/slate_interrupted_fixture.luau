-- The chat page with turns Zeron cut off, a computer that sleeps on command,
-- and a chat that stops when it's told to.
local root = require("./chat_fixture")
local store = require("@app/screens/chat/store") :: any
local sessions = require("@account/sessions")
local Interrupted = require("@ds/interrupted") :: any
Interrupted.GRACE = 0
local made = ui.now()

-- A computer that sleeps on command: `wall` goes on through it, `run` doesn't.
local after_sleep = require("@app/screens/shell/after_sleep") :: any
local lanes = require("@app/screens/chat/lanes") :: any
local clock = { wall = os.time(), run = 0 }
local seen = true
after_sleep.wall = function(): number return clock.wall end
after_sleep.run = function(): number return clock.run end
after_sleep.shown = function(): boolean return seen end
local function awake(n: number)
	clock.wall += n
	clock.run += n
	after_sleep.tick()
end

local log = ui.state("cut_log", "")
local works: (string) -> ()
local row: (string, (any) -> ()) -> ()
local reply: () -> ()
local answers = false
local change: ((any) -> ()) -> ()
store.send = function(req: any): any
	log:set(`{log:peek()}send:{req.session}:{req.text}\n`)
	if req.session == "s2" then
		store.messages:push { id = req.message_id, role = "user", text = req.text, copy = req.text }
	end
	works(req.session)
	if answers and req.session == "s2" then
		reply()
	end
	return { after = function(_, ok) ok() end }
end
store.interrupt = function(id: string)
	log:set(`{log:peek()}stop:{id}\n`)
	ui.after(300, function()
		row(id, function(c) c.status, c.working_since = nil, nil end)
		if id == "s2" then
			local s = table.clone(store.session:peek())
			s.running = false
			store.session:set(s)
		end
	end)
end

local function command(id: string, f: () -> ())
	ui.command { id = id, title = id, run = f }
end
local function session(change: (any) -> ())
	local s = table.clone(store.session:peek())
	s.device, s.state = sessions.here:peek(), "ready"
	change(s)
	store.session:set(s)
end

-- A chat's row in the list, by id.
row = function(id: string, change: (any) -> ())
	local now = table.clone(sessions.now:peek() :: any)
	now.chats = table.clone(now.chats)
	for i, c in now.chats do
		if c.id == id then
			local next_row = table.clone(c)
			next_row.device = now.here
			change(next_row)
			now.chats[i] = next_row
		end
	end
	sessions.now:set(now)
end
local turns = 0
works = function(id: string)
	turns += 1
	row(id, function(c) c.status, c.working_since = "working", clock.wall - turns end)
end
-- (Zeron marks a chat failed until it's seen: the one that's open reads as idle.)
local function fails(id: string)
	row(id, function(c) c.status, c.working_since, c.updated = if id == "s2" then nil else "failed", nil, clock.wall end)
end
-- Its session not heard from yet: a chat at work reads as idle too.
command("unheard", function() row("s2", function(c) c.status = nil end) end)
command("heard", function() row("s2", function(c) c.status = "working" end) end)
-- Stopped by hand, or finished.
command("stops", function()
	session(function(s) s.running = false end)
	row("s2", function(c) c.status, c.working_since = nil, nil end)
	change(function(m) m.streaming, m.worked = false, clock.wall - m.started end)
end)

local n = 0
local function cut(id: string, note: string, words: string?)
	command(id, function()
		n += 1
		session(function(s) s.running = false end)
		local said = words or "I found the cause and I'm changing the two places that read it."
		store.messages:push { id = `cut-prompt-{n}`, role = "user", text = "Fix the sidebar", copy = "Fix the sidebar" }
		store.messages:push {
			id = `cut-{n}`, role = "assistant", text = `{said}\n\n> {note}`, copy = said,
			blocks = {
				{ id = `cut-{n}-body`, kind = "text", text = said },
				{ id = `cut-{n}-note`, kind = "text", text = `> {note}` },
			},
		}
	end)
end
cut("cut_shutdown", "Run interrupted by engine shutdown")
cut("cut_resuming", "Run interrupted by engine restart — resuming")
cut("cut_answer", "Run interrupted by engine restart while it waited for your answer — send a message to continue")
cut("cut_tries", "Run interrupted by engine restart — not resumed automatically after 3 tries in a row; send a message to continue")
cut("cut_failed", "Run interrupted by engine restart, and couldn't be resumed (no such folder). Send a message to continue.")
cut("quoted", "Run interrupted by engineers on Friday")

-- As if Zeron had opened half a second ago.
command("just_opened", function() Interrupted.GRACE = ui.now() - made + 500 end)
command("resumes", function() session(function(s) s.running = true end) end)
command("carries_on", function()
	store.messages:push {
		id = `after-{n}`, role = "assistant", text = "Both places are changed.", copy = "Both places are changed.",
		blocks = { { id = `after-{n}-body`, kind = "text", text = "Both places are changed." } },
	}
end)
command("elsewhere", function() session(function(s) s.device = "a-box-that-is-off" end) end)

-- A reply being written.
local writing = 0
reply = function()
	writing += 1
	session(function(s) s.running = true end)
	store.messages:push {
		id = `quiet-{writing}`, role = "assistant", text = "Looking.", streaming = true, started = clock.wall - 90,
		blocks = { { id = "quiet-body", kind = "text", text = "Looking." } },
	}
end
command("writes", function()
	works("s2")
	reply()
	awake(15)
end)
-- Every message is answered, from here on.
command("answers", function() answers = true end)
change = function(f: (any) -> ())
	local i = store.messages:index_of("id", `quiet-{writing}`)
	local m = table.clone(store.messages:at(i))
	m.blocks = table.clone(m.blocks)
	f(m)
	store.messages:set_key({ i }, m)
end
command("writes_more", function()
	change(function(m) table.insert(m.blocks, { id = "quiet-more", kind = "text", text = "Found it." }) end)
end)
command("thinks", function()
	change(function(m) table.insert(m.blocks, { id = "quiet-thought", kind = "tools", summary = "Thought process", live = true, tools = { { id = "th", kind = "thought", verb = "Thought process", call = "Weighing it", prose = true, live = true } } }) end)
	awake(15)
end)
command("runs_step", function()
	change(function(m) table.insert(m.blocks, { id = "quiet-step", kind = "tools", summary = "Ran 1 command", live = true, tools = { { id = "t", kind = "exec", verb = "Ran", target = "sleep 600", live = true } } }) end)
end)
-- As Zeron ends a Claude reply whose computer went to sleep.
command("claude_ends", function()
	session(function(s) s.running = false end)
	fails("s2")
	change(function(m)
		m.streaming, m.worked = false, clock.wall - m.started
		table.insert(m.blocks, { id = "quiet-end", kind = "text", text = "> Claude had a server error — try again." })
	end)
end)
-- Claude losing its connection as the computer sleeps, and trying again by
-- itself in the same reply: Zeron says each.
command("claude_retries", function()
	change(function(m)
		table.insert(m.blocks, { id = "quiet-end", kind = "text", text = "> Claude had a server error — try again." })
		table.insert(m.blocks, { id = "quiet-retry", kind = "text", text = "> The Claude API could not be reached — still retrying (attempt 3 of 9)." })
	end)
end)
command("retries_alone", function()
	change(function(m) table.insert(m.blocks, { id = "quiet-retry", kind = "text", text = "> The Claude API is overloaded — still retrying (attempt 3 of 10)." }) end)
end)
command("claude_gives_up", function()
	session(function(s) s.running = false end)
	fails("s2")
	change(function(m)
		m.streaming, m.worked = false, clock.wall - m.started
		table.insert(m.blocks, { id = "quiet-over", kind = "text", text = "> Claude returned an unspecified error." })
	end)
end)
-- The reply as the host hands a long one over once it's settled: its blocks
-- kept there, in runs (src/chat.rs `set_aside`), a run ending on the first line.
local runs: { [string]: { any } } = {}
Interrupted.run = function(id: string, key: string): { any }
	return runs[`{id}:{key}`] or {}
end
command("settles_long", function()
	session(function(s) s.running = false end)
	row("s2", function(c) c.status, c.working_since = nil, nil end)
	change(function(m)
		m.streaming, m.worked = false, m.worked or clock.wall - m.started
		local out, from = {}, 1
		for i, b in m.blocks do
			if b.id == "quiet-end" or i == #m.blocks then
				local run = table.move(m.blocks, from, i, 1, {})
				runs[`{m.id}:{run[1].id}`] = run
				table.insert(out, { key = run[1].id, n = #run, guess = 60, sum = "1" })
				from = i + 1
			end
		end
		m.runs, m.blocks = out, nil
	end)
end)
command("delegates", function() row("s2", function(c) c.running_subagents = 1 end) end)

-- The computer: asleep an hour, awake for nine seconds or fifteen; the window
-- covered; a timer that comes an hour late with the computer awake.
command("sleeps", function()
	clock.wall += 3600
	awake(3)
end)
-- The same, with a little more written before the connection went.
command("sleeps_writing", function()
	clock.wall += 3600
	change(function(m) table.insert(m.blocks, { id = "quiet-dark", kind = "text", text = "One more." }) end)
	awake(3)
end)
-- Awake, and not looked at yet.
command("sleeps_unseen", function() clock.wall += 3600 end)
command("looks", function() awake(3) end)
-- Its session not heard from: a reply at work reads as cut off.
command("session_unheard", function() session(function(s) s.running = false end) end)
command("awake_9", function() awake(9) end)
command("awake_15", function() awake(15) end)
command("awake_120", function() for _ = 1, 8 do awake(15) end end)
command("covered", function() seen = false end)
command("late", function() awake(3600) end)

-- A chat that isn't open, read through a view of its own.
local away: { any } = {}
lanes.watch = function(slot: string, id: string?)
	local view = lanes.view(slot)
	view.session:set(if id then { id = id, state = "ready" } else nil)
	view.messages:set(if id then away else {})
	log:set(`{log:peek()}look:{id or "-"}\n`)
end
local function other(id: string, blocks: { any }, status: string)
	command(id, function()
		away = { { id = "away", role = "assistant", text = "", started = clock.wall - 90, blocks = blocks } }
		if status == "works" then works("s1") else fails("s1") end
	end)
end
other("other_works", { { id = "a", kind = "text", text = "Looking." } }, "works")
other("other_ends", { { id = "a", kind = "text", text = "> Claude had a server error — try again." } }, "fails")
other("other_limit", { { id = "a", kind = "text", text = "> Codex usage limit reached." } }, "fails")
return root
