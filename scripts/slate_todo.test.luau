-- Claude's list in the tray over the composer (ds/composer_dock): its rows on
-- the header's lines, and a finished list that opens again.
local FIXTURE = "running_tray_fixture.luau"
local LIST = {
	{ id = "t1", text = "Read the sidebar", state = "done" },
	{ id = "t2", text = "Move the measure", state = "doing" },
	{ id = "t3", text = "Run the tests", state = "pending" },
}

local function open_list(list: { any }): any
	local app = mount(FIXTURE)
	app:resize(700, 600)
	app:frames(10)
	app:set_state("test_deck_todos", list)
	app:frames(30)
	app:click('role:button "Open Todo"')
	app:frames(40)
	return app
end

local function box(app: any, selector: string): { x: number, y: number, w: number, h: number }
	local x, y, w, h = app:tree(selector):match(" (%-?%d+),(%-?%d+) (%d+)x(%d+)")
	return { x = tonumber(x) :: number, y = tonumber(y) :: number, w = tonumber(w) :: number, h = tonumber(h) :: number }
end

test("a step's words start under the title's, its glyph centred under the tab's", function()
	local app = open_list(LIST)
	expect(app:state("test_running_tray")).to_be("todos")
	local tab = 'role:tab "Fold Todo"'
	local title, whole = box(app, tab .. ' >> "Todo"'), box(app, tab)
	-- The ring in its 18 pt box, after the tab's padding.
	local mark = whole.x + 8 + 9
	for _, t in LIST do
		local row = `role:listitem "{t.text}"`
		local words = box(app, `{row} >> "{t.text}"`)
		expect(words.x).to_be(title.x)
		if t.state == "done" then
			local glyph = box(app, row .. " >> role:img")
			expect(glyph.x + glyph.w / 2).to_be(mark)
			expect(glyph.y + glyph.h / 2).to_be(words.y + words.h / 2)
		end
	end
	expect(app:error()).to_be(nil)
end)

test("a list folds as it finishes, and a tap opens it again", function()
	local app = open_list(LIST)
	local done = {}
	for i, t in LIST do
		done[i] = { id = t.id, text = t.text, state = "done" }
	end
	app:set_state("test_deck_todos", done)
	app:frames(40)
	expect(app:state("test_running_tray")).to_be(nil)
	app:click('role:button "Open Todo"')
	app:frames(40)
	expect(app:state("test_running_tray")).to_be("todos")
	expect(app:has('role:listitem "Run the tests"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

-- With a chat behind it (scripts/slate_todo_fixture).
local PILL = 'role:button "Open Todo"'
local LONG = "Work out why the sidebar shifts by a point when a folder closes, then fix it everywhere"

local function steps(states: { string }, words: { string }?): any
	local list = {}
	for i, s in states do
		list[i] = { id = `todo{i - 1}`, text = if words then words[i] else `Step {i}`, state = s }
	end
	return { id = "c1", todos = list }
end

local function with_chat(states: { string }, live: boolean, words: { string }?): any
	local app = mount("slate_todo_fixture.luau")
	app:resize(700, 600)
	app:set_state("test_messages", { { id = "u1", role = "user", text = "Go" }, { id = "a1", role = "assistant", text = "" } })
	app:set_state("test_live", live)
	app:set_state("test_session", steps(states, words))
	app:frames(30)
	return app
end

test("the pill says the step under way, then that all are done", function()
	local app = with_chat({ "pending", "pending", "pending" }, true)
	expect(app:has(`{PILL} >> "Todo"`)).to_be(true)
	expect(app:has(`{PILL} >> "Step 1"`)).to_be(false)
	app:set_state("test_session", steps { "doing", "pending", "pending" })
	app:frames(20)
	expect(app:has(`{PILL} >> "Step 1"`)).to_be(true)
	expect(app:has(`{PILL} >> "Todo"`)).to_be(false)
	-- Between two steps, the one to come.
	app:set_state("test_session", steps { "done", "pending", "pending" })
	app:frames(20)
	expect(app:has(`{PILL} >> "Step 2"`)).to_be(true)
	app:set_state("test_session", steps { "done", "doing", "pending" })
	app:frames(20)
	-- Stopped there, it no longer claims to work on it.
	app:set_state("test_live", false)
	app:frames(20)
	expect(app:has(`{PILL} >> "Step 2"`)).to_be(false)
	expect(app:has(`{PILL} >> "Todo"`)).to_be(true)
	app:set_state("test_session", steps { "done", "done", "done" })
	app:frames(20)
	expect(app:has(`{PILL} >> "All done"`)).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("a long step fades inside the room the composer leaves", function()
	for _, c in { { room = 660, aside = 0, most = 440 }, { room = 480, aside = 130, most = 480 - 32 - 138 }, { room = 360, aside = 0, most = 360 - 32 } } do
		local app = with_chat({ "doing", "pending" }, true, { LONG, "Next" })
		app:set_state("test_room", c.room)
		app:set_state("test_aside", if c.aside > 0 then c.aside else nil)
		app:frames(30)
		local bar = box(app, "role:toolbar")
		expect(bar.w <= c.most).to_be(true)
		expect(bar.h).to_be(30)
		expect(app:error()).to_be(nil)
	end
end)

test("beside a running command it is its ring and count alone", function()
	local app = with_chat({ "doing", "pending" }, true)
	app:set_state("test_tasks", { { id = "x", kind = "terminal", name = "cargo test" } })
	app:frames(30)
	expect(app:has(`{PILL} >> "Step 1"`)).to_be(false)
	expect(app:has(`{PILL} >> "Todo"`)).to_be(false)
	expect(app:has(PILL)).to_be(true)
end)

test("a new list's words replace the last one's", function()
	local app = with_chat({ "doing", "pending" }, true, { "Read it", "Fix it" })
	app:click(PILL)
	app:frames(40)
	expect(app:has('role:listitem "Fix it"')).to_be(true)
	app:set_state("test_session", steps({ "doing", "pending" }, { "Measure it", "Ship it" }))
	app:frames(40)
	expect(app:has('role:listitem "Ship it"')).to_be(true)
	expect(app:has('role:listitem "Fix it"')).to_be(false)
end)

test("steps keep one pitch, their list as far from the title as from its foot", function()
	local app = with_chat({ "done", "doing", "pending" }, true)
	app:click(PILL)
	app:frames(60)
	local function middle(selector: string): number
		local b = box(app, selector)
		return b.y + b.h / 2
	end
	local title = middle('role:tab "Fold Todo" >> "Todo"')
	local y = {}
	for i = 1, 3 do
		y[i] = middle(`role:listitem "Step {i}" >> "Step {i}"`)
	end
	expect(y[2] - y[1]).to_be(28)
	expect(y[3] - y[2]).to_be(28)
	expect(math.abs((y[1] - title) - 31) <= 1).to_be(true)
end)

test("a finished list goes with the next message, an unfinished one stays", function()
	local app = with_chat({ "done", "doing" }, true)
	app:set_state("test_session", steps { "done", "done" })
	app:set_state("test_live", false)
	app:frames(30)
	expect(app:has(PILL)).to_be(true)
	local said = {
		{ id = "u1", role = "user", text = "Go" },
		{ id = "a1", role = "assistant", text = "Done", blocks = { { id = "b1", kind = "tools", tools = { { id = "t1", kind = "todo" } } } } },
		{ id = "u2", role = "user", text = "Now this" },
	}
	app:set_state("test_messages", said)
	app:frames(30)
	expect(app:has(PILL)).to_be(false)
	table.insert(said, { id = "a2", role = "assistant", text = "Sure", streaming = true })
	app:set_state("test_messages", said)
	app:frames(30)
	expect(app:has(PILL)).to_be(false)
	-- The next list shows as it's written.
	app:set_state("test_live", true)
	app:set_state("test_session", steps { "doing", "pending" })
	app:frames(30)
	expect(app:has(PILL)).to_be(true)
	table.insert(said, { id = "u3", role = "user", text = "And that" })
	app:set_state("test_messages", said)
	app:frames(30)
	expect(app:has(PILL)).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("a chat opened on a finished list keeps it only in the turn that wrote it", function()
	local call = { { id = "b1", kind = "tools", tools = { { id = "t1", kind = "todo" } } } }
	for _, c in {
		{ last = { blocks = call }, shown = true },
		{ last = { tools = call[1].tools }, shown = true },
		{ last = { runs = { { key = "r1" }, { key = "r2" } } }, shown = true },
		{ last = { blocks = { { id = "b9", kind = "text", text = "Hi" } } }, shown = false },
	} do
		local app = mount("slate_todo_fixture.luau")
		app:resize(700, 600)
		app:set_state("test_runs", { r1 = {}, r2 = call })
		app:set_state("test_session", steps { "done", "done" })
		local last = table.clone(c.last) :: any
		last.id, last.role = "a2", "assistant"
		app:set_state("test_messages", { { id = "u1", role = "user", text = "Go" }, { id = "a1", role = "assistant", blocks = call }, { id = "u2", role = "user", text = "More" }, last })
		app:frames(30)
		expect(app:has(PILL)).to_be(c.shown)
		expect(app:error()).to_be(nil)
	end
end)
