local notes = require("../ds/interrupted_note")
local read = notes.read

local note = ".interrupted"
local go = '.interrupted >> role:button "Continue"'
local quiet = '.interrupted-quiet'

local function open(): any
	local app = mount("slate_interrupted_fixture.luau")
	app:resize(960, 760)
	app:command("go_s2")
	app:frames(30)
	return app
end
local function calm(app: any)
	app:wait("#nothing", { timeout_ms = 700 })
	app:frames(20)
end

test("Slate reads only the engine's own interruption lines", function()
	local function kind(text: any): string?
		local n = read(text)
		return if n then n.kind else nil
	end
	expect(kind("> Run interrupted by engine shutdown")).to_be("cut")
	expect(kind("> Run interrupted by engine restart")).to_be("cut")
	expect(kind("> Run interrupted by engine restart — resuming")).to_be("resuming")
	expect(kind("> Run interrupted by engine restart while it waited for your answer — send a message to continue")).to_be("answer")
	local tries = read("> Run interrupted by engine restart — not resumed automatically after 3 tries in a row; send a message to continue")
	expect(tries.kind).to_be("tries")
	expect(tries.detail).to_be("3")
	local failed = read("> Run interrupted by engine restart, and couldn't be resumed (no such folder (yet)). Send a message to continue.")
	expect(failed.kind).to_be("failed")
	expect(failed.detail).to_be("no such folder (yet)")
	expect(kind("> Claude had a server error — try again.")).to_be("lost")
	expect(kind("> stream disconnected before completion: error sending request")).to_be("lost")
	for _, text in { "", "> Claude had a server error — try again.\n\nmore", "Run interrupted by engine shutdown", "> Run interrupted by engineers", "> Run interrupted by engine shutdown\n\nmore", "> A quote" } do
		expect(kind(text)).to_be_nil()
	end
	expect(kind(nil)).to_be_nil()
end)

test("Slate says a chat stopped, and continues it", function()
	local app = open()
	app:command("cut_shutdown")
	calm(app)
	expect(app:error()).to_be_nil()
	expect(app:count(note)).to_be(1)
	expect(app:text(".interrupted-why")).to_be("Interrupted when Zeron closed")
	expect(app:has(".interrupted-card")).to_be(true)
	expect(app:tree("#transcript")).never.to_contain("Run interrupted by engine")
	app:click(go)
	app:frames(20)
	expect(app:state("cut_log")).to_be("send:s2:Continue where you left off.\n")
	expect(app:has(go)).to_be(false)
	expect(app:text(".interrupted-why")).to_be("Interrupted when Zeron closed")
	expect(app:error()).to_be_nil()
end)

test("Slate says a chat carried on, with nothing to press", function()
	local app = open()
	app:command("cut_shutdown")
	app:command("resumes")
	calm(app)
	expect(app:text(".interrupted-why")).to_be("Interrupted when Zeron restarted. Continuing…")
	expect(app:has(".interrupted-card")).to_be(false)
	expect(app:has(go)).to_be(false)
	app:command("carries_on")
	app:frames(20)
	expect(app:text(".interrupted-why")).to_be("Interrupted when Zeron restarted")
	expect(app:has(go)).to_be(false)
	expect(app:error()).to_be_nil()
end)

test("Slate waits for Zeron to pick a chat up before offering to", function()
	local app = open()
	app:command("just_opened")
	app:command("cut_resuming")
	app:frames(3)
	expect(app:has(go)).to_be(false)
	calm(app)
	expect(app:has(go)).to_be(true)
	app:command("elsewhere")
	app:frames(10)
	expect(app:has(go)).to_be(false)
	expect(app:error()).to_be_nil()
end)

test("Slate gives each reason in plain words and leaves other quotes alone", function()
	for id, words in {
		cut_answer = "Interrupted while waiting for your answer",
		cut_tries = "Interrupted 3 times in a row",
		cut_failed = "no such folder",
	} do
		local app = open()
		app:command(id)
		calm(app)
		expect(app:text(".interrupted-why")).to_contain(words)
		expect(app:has(go)).to_be(true)
		expect(app:error()).to_be_nil()
	end
	local app = open()
	app:command("quoted")
	calm(app)
	expect(app:has(note)).to_be(false)
end)

local function does(app: any, ...: string)
	for _, id in { ... } do
		app:command(id)
		app:frames(4)
	end
end
local asked = "send:s2:Continue where you left off.\n"
local why = ".interrupted-why"

test("Slate carries a Claude reply on by itself once the computer wakes", function()
	local app = open()
	does(app, "writes", "sleeps", "claude_ends")
	calm(app)
	expect(app:text(why)).to_be("Interrupted while your computer slept. Continuing…")
	expect(app:has(go)).to_be(false)
	expect(app:state("cut_log")).to_be("")
	does(app, "awake_15", "awake_15")
	expect(app:state("cut_log")).to_be(asked)
	calm(app)
	expect(app:text(why)).to_be("Interrupted while your computer slept")
	does(app, "awake_120", "awake_120", "awake_120", "awake_120")
	expect(app:state("cut_log")).to_be(asked)
	expect(app:error()).to_be_nil()
end)

test("Slate says a server error stopped a reply, and asks nothing by itself", function()
	local app = open()
	does(app, "writes", "claude_ends", "awake_120")
	calm(app)
	expect(app:text(why)).to_be("Interrupted by a Claude error")
	expect(app:tree("#transcript")).never.to_contain("try again")
	expect(app:state("cut_log")).to_be("")
	app:click(go)
	app:frames(20)
	expect(app:state("cut_log")).to_be(asked)
	expect(app:text(why)).to_be("Interrupted by a Claude error")
	expect(app:error()).to_be_nil()
end)

test("Slate restarts a reply left on a dead connection", function()
	local app = open()
	does(app, "writes", "sleeps")
	calm(app)
	expect(app:has(quiet)).to_be(false)
	does(app, "awake_15", "awake_15")
	calm(app)
	expect(app:text(quiet)).to_contain("Reconnecting after sleep")
	expect(app:state("cut_log")).to_be("")
	does(app, "awake_120")
	calm(app)
	-- Stopped first: a message sent to a stuck reply would wait behind it.
	expect(app:state("cut_log")).to_be("stop:s2\n" .. asked)
	expect(app:has(quiet)).to_be(false)
	expect(app:error()).to_be_nil()
	-- Cut off mid-thought: marked live, as a running command is.
	local thought = open()
	does(thought, "writes", "thinks", "sleeps", "awake_120")
	calm(thought)
	expect(thought:state("cut_log")).to_be("stop:s2\n" .. asked)
	expect(thought:error()).to_be_nil()
	local now = open()
	does(now, "writes", "sleeps", "awake_15", "awake_15")
	calm(now)
	now:click('.interrupted-quiet >> role:button "Continue now"')
	calm(now)
	does(now, "awake_120")
	calm(now)
	expect(now:state("cut_log")).to_be("stop:s2\n" .. asked)
	expect(now:error()).to_be_nil()
end)

test("Slate leaves a reply alone that writes again, runs a step or waits on others", function()
	for _, moves in { "writes_more", "runs_step", "delegates" } do
		local app = open()
		does(app, "writes", "sleeps", "awake_15", moves, "awake_120", "awake_120", "awake_120")
		calm(app)
		expect(app:has(quiet)).to_be(false)
		expect(app:state("cut_log")).to_be("")
		expect(app:error()).to_be_nil()
	end
	-- What was written as the computer slept says nothing of the wake.
	local dark = open()
	does(dark, "writes", "sleeps_writing", "awake_15", "awake_15")
	calm(dark)
	expect(dark:has(quiet)).to_be(false)
	does(dark, "awake_120", "awake_15")
	calm(dark)
	expect(dark:has(quiet)).to_be(true)
	expect(dark:state("cut_log")).to_be("")
	does(dark, "awake_120", "awake_120")
	calm(dark)
	expect(dark:state("cut_log")).to_be("stop:s2\n" .. asked)
	expect(dark:error()).to_be_nil()
	-- The line goes as soon as it writes, not at the next look.
	local app = open()
	does(app, "writes", "sleeps", "awake_15", "awake_15")
	calm(app)
	expect(app:has(quiet)).to_be(true)
	does(app, "writes_more")
	app:wait("#nothing", { timeout_ms = 1500 })
	expect(app:has(quiet)).to_be(false)
end)

test("Slate takes a chat not heard from yet for neither stopped nor finished", function()
	local app = open()
	does(app, "writes", "sleeps", "unheard", "awake_15", "awake_9", "heard", "awake_120")
	calm(app)
	expect(app:state("cut_log")).to_be("stop:s2\n" .. asked)
	expect(app:error()).to_be_nil()
	local stopped = open()
	does(stopped, "writes", "sleeps", "stops", "awake_120", "awake_120", "awake_120")
	calm(stopped)
	expect(stopped:state("cut_log")).to_be("")
	expect(stopped:error()).to_be_nil()
end)

test("Slate waits out the short wakes behind a closed lid", function()
	local app = open()
	does(app, "covered", "writes", "sleeps", "claude_ends")
	for _ = 1, 6 do
		does(app, "awake_15", "awake_9", "sleeps")
	end
	expect(app:state("cut_log")).to_be("")
	does(app, "awake_120")
	expect(app:state("cut_log")).to_be(asked)
	expect(app:error()).to_be_nil()
end)

test("Slate asks a chat three times in a row at most", function()
	local app = open()
	does(app, "answers", "writes")
	for _ = 1, 6 do
		does(app, "sleeps", "claude_ends", "awake_15", "awake_15", "awake_15")
	end
	expect(app:state("cut_log")).to_be(string.rep(asked, 3))
	expect(app:error()).to_be_nil()
end)

test("Slate takes a late timer for no sleep", function()
	local app = open()
	does(app, "writes", "late", "awake_120", "awake_120", "awake_120")
	calm(app)
	expect(app:has(quiet)).to_be(false)
	expect(app:state("cut_log")).to_be("")
	expect(app:error()).to_be_nil()
end)

test("Slate sees to chats that aren't open", function()
	local function log_of(app: any): string
		app:wait("#nothing", { timeout_ms = 900 })
		return app:state("cut_log")
	end
	local app = open()
	does(app, "other_works", "awake_15", "sleeps", "other_ends", "awake_15", "awake_15")
	expect(log_of(app)).to_be("look:s1\nlook:-\nsend:s1:Continue where you left off.\n")
	expect(app:error()).to_be_nil()
	local limit = open()
	does(limit, "other_works", "awake_15", "sleeps", "other_limit", "awake_15", "awake_15")
	expect(log_of(limit)).to_be("look:s1\nlook:-\n")
	does(limit, "awake_120", "awake_120")
	expect(log_of(limit)).to_be("look:s1\nlook:-\n")
	-- What it held before the sleep isn't known: past Codex's own limit only.
	local silent = open()
	does(silent, "other_works", "awake_15", "sleeps", "awake_15", "awake_15")
	expect(log_of(silent)).to_be("look:s1\nlook:-\n")
	does(silent, "awake_120", "awake_120")
	expect(log_of(silent)).to_be("look:s1\nlook:-\n")
	does(silent, "awake_120")
	expect(log_of(silent)).to_contain("stop:s1\nsend:s1:Continue")
	expect(silent:error()).to_be_nil()
end)

test("Slate says one interruption once", function()
	local function ids(list: { any }): string
		local out = {}
		for _, b in list do
			table.insert(out, b.id)
		end
		return table.concat(out, " ")
	end
	local function b(id: string, text: string?): any
		return { id = id, kind = if text then "text" else "tools", text = text }
	end
	local lost, retry = "> Claude had a server error — try again.", "> The Claude API could not be reached — still retrying (attempt 3 of 9)."
	local plain = { b("a", "Hi."), b("t"), b("q", "> A quote") }
	expect(notes.fold(plain) == plain).to_be(true)
	expect(ids(notes.fold({ b("a", "Hi."), b("l", lost), b("r", retry), b("t") }))).to_be("a l t")
	expect(ids(notes.fold({ b("r", retry), b("l", lost), b("t"), b("m", lost), b("n", lost) }))).to_be("l t n")
	-- Claude busy with nothing cut off is its own to say.
	expect(ids(notes.fold({ b("a", "Hi."), b("r", retry), b("t") }))).to_be("a r t")
	-- A long reply's, cut between two runs.
	local first, second = { b("a", "Hi."), b("l", lost) }, { b("r", retry), b("t") }
	expect(ids(notes.fold(first, function(by) return if by == 1 then second else {} end))).to_be("a l")
	expect(ids(notes.fold(second, function(by) return if by == -1 then first else {} end))).to_be("t")
	expect(ids(notes.fold({ b("l", lost) }, function(by) return if by == 1 then { b("m", lost) } else {} end))).to_be("")
end)

test("Slate shows one line for a reply that lost its connection and found it", function()
	local app = open()
	does(app, "writes", "sleeps", "claude_retries")
	calm(app)
	expect(app:count(note)).to_be(1)
	expect(app:text(why)).to_be("Interrupted while your computer slept")
	expect(app:tree("#transcript")).never.to_contain("still retrying")
	does(app, "writes_more")
	calm(app)
	expect(app:count(note)).to_be(1)
	expect(app:text(why)).to_be("Interrupted while your computer slept")
	expect(app:has(".interrupted-card")).to_be(false)
	-- Hours on, its blocks the host's: the same, and nothing to press.
	does(app, "awake_120", "awake_120", "awake_120", "settles_long")
	calm(app)
	expect(app:tree("#transcript")).to_contain("Found it.")
	expect(app:count(note)).to_be(1)
	expect(app:text(why)).to_be("Interrupted while your computer slept")
	expect(app:tree("#transcript")).never.to_contain("still retrying")
	expect(app:state("cut_log")).to_be("")
	expect(app:error()).to_be_nil()
	-- Zeron's own word for it, while the chat isn't heard from, isn't added.
	local unheard = open()
	does(unheard, "writes", "sleeps", "claude_retries", "session_unheard")
	calm(unheard)
	expect(unheard:count(note)).to_be(1)
	expect(unheard:tree("#transcript")).never.to_contain('"Interrupted"')
	expect(unheard:error()).to_be_nil()
	local alone = open()
	does(alone, "writes", "retries_alone")
	calm(alone)
	expect(alone:has(note)).to_be(false)
	expect(alone:tree("#transcript")).to_contain("still retrying")
end)

test("Slate carries on a long reply, and one that ran out of tries", function()
	local app = open()
	does(app, "writes", "sleeps", "claude_retries", "claude_gives_up")
	calm(app)
	expect(app:count(note)).to_be(1)
	expect(app:text(why)).to_be("Interrupted while your computer slept. Continuing…")
	does(app, "awake_15", "awake_15")
	expect(app:state("cut_log")).to_be(asked)
	local long = open()
	does(long, "writes", "sleeps", "claude_ends", "settles_long", "awake_15", "awake_15")
	expect(long:state("cut_log")).to_be(asked)
	expect(long:error()).to_be_nil()
end)

test("Slate never says stopped of a reply it's about to pick up", function()
	local app = open()
	does(app, "writes", "sleeps_unseen", "claude_ends")
	expect(app:text(why)).to_be("Interrupted while your computer slept. Continuing…")
	expect(app:has(".interrupted-card")).to_be(false)
	does(app, "looks")
	expect(app:has(".interrupted-card")).to_be(false)
	does(app, "awake_15", "awake_15")
	expect(app:state("cut_log")).to_be(asked)
	expect(app:error()).to_be_nil()
end)
