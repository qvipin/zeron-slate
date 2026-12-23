local SIDE = "#shell-sidebar"
local function open(): any
	local app = mount("shell_fixture.luau")
	app:resize(1200, 1000)
	app:frames(45)
	return app
end

local function group(app: any, ids: { string }, pinned: boolean)
	app:set_state("shell_places", { pinned = {}, sections = { { id = "s1", name = "Docs", sessions = ids } } })
	app:set_state("slate_group_meta", if pinned then { s1 = { pin = 1 } } else {})
	app:frames(40)
end

local function options(app: any)
	app:hover(SIDE .. ' >> role:button "Docs"')
	app:frames(15)
	app:click(SIDE .. ' >> role:button "Section options"')
	app:frames(20)
end

test("Slate groups exempt pinned members from idle archiving until unpinned", function()
	local app = open()
	app:command("section")
	app:set_state("slate_group_meta", { later = { pin = 1 } })
	app:wait('"never shown"', { timeout_ms = 1100 })
	app:set_state("activity_archive_after", 1)
	app:frames(40)
	expect(app:state("calls")).never.to_contain("archive:b2")
	expect(app:tree(SIDE)).to_contain("Answer the review")
	app:set_state("slate_group_meta", {})
	app:set_state("activity_archive_after", 0)
	app:frames(20)
	app:set_state("activity_archive_after", 1)
	app:frames(40)
	expect(app:state("calls")).to_contain("archive:b2")
end)

test("Slate groups disable Archive all with a running pinned member", function()
	local app = open()
	app:set_state("activity_working_shelf", true)
	group(app, { "a1", "a3" }, true)
	options(app)
	expect(app:tree('role:menuitem "Archive all"')).to_contain("disabled")
	app:key("Escape")
	app:command("finish")
	app:frames(40)
	options(app)
	app:click('role:menuitem "Archive all"')
	app:frames(40)
	expect(app:state("calls")).to_contain("archive:a1")
	expect(app:state("calls")).to_contain("archive:a3")
end)

test("Slate groups recheck the entire group when Archive all is clicked", function()
	local app = open()
	group(app, { "a2", "a3" }, true)
	options(app)
	app:command("work")
	app:frames(40)
	app:click('role:menuitem "Archive all"')
	app:frames(40)
	expect(app:state("calls")).never.to_contain("archive:")
	expect(app:error()).to_be(nil)
end)

test("Slate groups ignore drops from Working onto another working row", function()
	local app = open()
	app:set_state("activity_working_shelf", true)
	app:set_state("slate_group_order", "custom")
	group(app, { "a1", "a3" }, false)
	app:command("work")
	app:frames(40)
	app:click(SIDE .. ' >> role:button "Working 2"')
	app:frames(45)
	app:drag(SIDE .. ' >> role:button "Fix the build"', SIDE .. ' >> role:button "Write the docs"')
	app:frames(45)
	local section = (app:state("shell_places") :: any).sections[1]
	expect(table.concat(section.sessions, ",")).to_be("a1,a3")
	expect(app:error()).to_be(nil)
end)

test("Slate groups make space for a custom drop between adjacent timestamp ranks", function()
	local app = open()
	app:set_state("slate_group_order", "custom")
	app:set_state("slate_chat_at", { a1 = 1800000001, a2 = 1800000000, a3 = 1799999999.9999998, b1 = 1799999998, b2 = 1799999997 })
	app:frames(40)
	app:drag(SIDE .. ' >> role:button "Answer the review"', SIDE .. ' >> role:button "Tidy the tests"')
	app:frames(45)
	local ranks = app:state("slate_chat_at") :: any
	expect(ranks.a2 > ranks.b2 and ranks.b2 > ranks.a3).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate groups switch card density in place without changing folder membership", function()
	local app = open()
	group(app, { "a2" }, false)
	local function height(title: string): number
		local row = app:tree(`{SIDE} >> role:button "{title}"`)
		return tonumber(row:match(" %d+,%d+ %d+x(%d+)")) :: number
	end
	local compact = height("Write the docs")
	local full = height("Tidy the tests")
	expect(compact < full).to_be(true)
	app:set_state("slate_card_density", "full")
	app:frames(40)
	expect(height("Write the docs")).to_be(full)
	app:set_state("slate_card_density", "all")
	app:frames(40)
	expect(height("Tidy the tests")).to_be(compact)
	expect(height("Write the docs")).to_be(compact)
	app:set_state("slate_card_density", "folders")
	app:frames(40)
	expect(height("Write the docs")).to_be(compact)
	expect(height("Tidy the tests")).to_be(full)
	expect((app:state("shell_places") :: any).sections[1].sessions[1]).to_be("a2")
	expect(app:error()).to_be(nil)
end)

-- Pinned groups share a single order with individual pins in Custom.
local function mixed(): any
	local app = open()
	app:set_state("shell_places", { pinned = { "a1", "a3", "b1" }, sections = {
		{ id = "docs", name = "Docs", sessions = { "a2" } },
		{ id = "review", name = "Review", sessions = { "b2" } },
	} })
	app:set_state("slate_group_meta", { docs = { pin = 1 }, review = { pin = 2 } })
	app:set_state("slate_group_order", "custom")
	app:frames(50)
	return app
end

local function move(app: any, from: string, to: string)
	app:drag(`{SIDE} >> role:button "{from}"`, `{SIDE} >> role:button "{to}"`)
	app:frames(50)
	expect(app:error()).to_be(nil)
end

local function order(app: any): string
	local ids = {
		["Fix the build"] = "a1", ["Tidy the tests"] = "a3", ["Ship the release"] = "b1",
		Docs = "Docs", ["Write the docs"] = "a2", Review = "Review", ["Answer the review"] = "b2",
	}
	local result = {}
	for line in app:tree(SIDE):gmatch("[^\n]+") do
		local name = line:match(' button "([^"]+)"')
		if name and ids[name] then table.insert(result, ids[name]) end
	end
	return table.concat(result, ",")
end

test("Slate groups interleave pinned chats and whole folders only in Custom order", function()
	local app = mixed()
	expect(order(app)).to_be("a1,a3,b1,Docs,a2,Review,b2")
	move(app, "Docs", "Fix the build")
	move(app, "Review", "Tidy the tests")
	expect(order(app)).to_be("Docs,a2,a1,Review,b2,a3,b1")
	move(app, "Ship the release", "Fix the build")
	expect(order(app)).to_be("Docs,a2,b1,a1,Review,b2,a3")
	local p = app:state("shell_places") :: any
	expect(table.concat(p.pinned, ",")).to_be("a1,a3,b1")
	expect(table.concat(p.sections[1].sessions, ",")).to_be("a2")
	expect(table.concat(p.sections[2].sessions, ",")).to_be("b2")
	app:set_state("slate_group_order", "recent")
	app:frames(50)
	expect(order(app)).to_be("a1,a3,b1,Docs,a2,Review,b2")
	app:set_state("slate_group_order", "custom")
	app:frames(50)
	expect(order(app)).to_be("Docs,a2,b1,a1,Review,b2,a3")
end)

test("Slate groups keep filtered pins and folded members when reordering", function()
	local app = mixed()
	app:set_state("shell_sidebar_show_project_filter", true)
	app:set_state("shell_sidebar_project", "atlas")
	app:frames(50)
	app:click(SIDE .. ' >> role:button "Docs"')
	app:frames(50)
	move(app, "Docs", "Tidy the tests")
	expect(order(app)).to_be("a1,Docs,a3")
	app:set_state("shell_sidebar_project", nil)
	app:frames(50)
	expect(order(app)).to_be("a1,Docs,a3,b1,Review,b2")
	app:click(SIDE .. ' >> role:button "Docs"')
	app:frames(50)
	expect(order(app)).to_be("a1,Docs,a2,a3,b1,Review,b2")
	move(app, "Docs", "Write the docs")
	expect(order(app)).to_be("a1,Docs,a2,a3,b1,Review,b2")
end)

test("Slate groups reconcile saved pin slots with removed and newly pinned items", function()
	local app = mixed()
	app:set_state("slate_pin_layout", { "s:old", "agroup:deleted", "s:a1", "agroup:docs", "s:a3", "agroup:docs" })
	app:frames(50)
	expect(order(app)).to_be("a1,Docs,a2,a3,b1,Review,b2")
	app:set_state("slate_group_meta", { review = { pin = 1 } })
	app:frames(50)
	expect(order(app)).to_be("a1,a3,b1,Review,b2,Docs,a2")
	expect(app:error()).to_be(nil)
end)

test("Slate groups move both directions across adjacent pinned chats", function()
	local app = mixed()
	move(app, "Fix the build", "Tidy the tests")
	expect(order(app)).to_be("a3,a1,b1,Docs,a2,Review,b2")
	move(app, "Docs", "Ship the release")
	expect(order(app)).to_be("a3,a1,Docs,a2,b1,Review,b2")
	move(app, "Docs", "Ship the release")
	expect(order(app)).to_be("a3,a1,b1,Docs,a2,Review,b2")
	expect(table.concat((app:state("shell_places") :: any).pinned, ",")).to_be("a1,a3,b1")
	-- The centre of a heading still means join. Test membership too:
	-- the same chat titles can appear in that order as separate pins.
	move(app, "Ship the release", "Docs")
	local places = app:state("shell_places") :: any
	expect(table.concat(places.pinned, ",")).to_be("a1,a3")
	expect(table.find(places.sections[1].sessions, "b1") ~= nil).to_be(true)
	expect(table.find(places.sections[1].sessions, "a2") ~= nil).to_be(true)
end)

test("Slate groups restore mixed positions after remount without writing Recent order", function()
	local app = mixed()
	move(app, "Docs", "Tidy the tests")
	move(app, "Ship the release", "Fix the build")
	expect(order(app)).to_be("b1,a1,Docs,a2,a3,Review,b2")
	local restored = mixed()
	expect(order(restored)).to_be("b1,a1,Docs,a2,a3,Review,b2")
	restored:set_state("slate_group_order", "recent")
	restored:frames(50)
	expect(order(restored)).to_be("a1,a3,b1,Docs,a2,Review,b2")
end)

test("Slate groups keep custom chat order after the last folder is unpinned", function()
	local app = mixed()
	move(app, "Ship the release", "Fix the build")
	app:set_state("slate_group_meta", {})
	app:frames(50)
	expect(order(app):sub(1, 8)).to_be("b1,a1,a3")
	move(app, "Tidy the tests", "Fix the build")
	expect(order(app):sub(1, 8)).to_be("b1,a3,a1")
	app:set_state("slate_group_order", "recent")
	app:frames(50)
	expect(order(app):sub(1, 8)).to_be("a1,a3,b1")
end)

test("Slate groups carry multiple children with their folder and keep new pin membership", function()
	local app = open()
	app:set_state("shell_places", { pinned = { "a1", "a3" }, sections = {
		{ id = "docs", name = "Docs", sessions = { "a2", "b2" } },
	} })
	app:set_state("slate_group_meta", { docs = { pin = 1 } })
	app:set_state("slate_group_order", "custom")
	app:frames(50)
	move(app, "Docs", "Tidy the tests")
	expect(order(app)).to_be("a1,Docs,a2,b2,a3,b1")
	move(app, "Ship the release", "Tidy the tests")
	local placed = app:state("shell_places") :: any
	expect(table.concat(placed.pinned, ",")).to_be("a1,a3,b1")
	expect(table.concat(placed.sections[1].sessions, ",")).to_be("a2,b2")
	expect(order(app)).to_be("a1,Docs,a2,b2,b1,a3")
	app:set_state("slate_group_order", "recent")
	app:frames(50)
	expect(order(app)).to_be("a1,a3,b1,Docs,a2,b2")
end)

test("Slate groups place the mixed rows at distinct screen positions", function()
	local app = mixed()
	move(app, "Review", "Tidy the tests")
	move(app, "Ship the release", "Fix the build")
	app:wait("#end-of-slide", { timeout_ms = 300 })
	app:frames(15)
	local previous = -1
	for _, title in { "Ship the release", "Fix the build", "Review", "Answer the review", "Tidy the tests", "Docs", "Write the docs" } do
		local row = app:tree(`{SIDE} >> role:button "{title}"`)
		local y = tonumber(row:match(" %-?%d+,(%-?%d+) %d+x%d+")) :: number
		expect(y > previous).to_be(true)
		previous = y
	end
end)

local function edit(app: any, change: (state: any) -> ())
	local state = table.clone(app:state("sessions") :: any)
	local chats = {}
	for i, c in state.chats do chats[i] = table.clone(c) end
	state.chats = chats
	change(state)
	app:set_state("sessions", state)
	app:frames(45)
end

test("Slate groups archive the whole group, whatever shelf holds a member", function()
	local app = open()
	app:set_state("activity_working_shelf", true)
	group(app, { "a1", "a3" }, false)
	-- a1 is at work, on the Working shelf: the group's row shows a3 alone.
	options(app)
	expect(app:tree('role:menuitem "Archive all"')).to_contain("disabled")
	app:key("Escape")
	app:command("finish")
	app:frames(40)
	edit(app, function(state)
		for _, c in state.chats do
			if c.id == "a1" then c.updated = os.time() - 9 * 86400 end
		end
	end)
	-- Now in Earlier: still the group's.
	options(app)
	app:click('role:menuitem "Archive all"')
	app:frames(40)
	expect(app:state("calls")).to_contain("archive:a1")
	expect(app:state("calls")).to_contain("archive:a3")
	expect(app:error()).to_be(nil)
end)

test("Slate groups made from an old chat show with it", function()
	local app = open()
	edit(app, function(state)
		for _, c in state.chats do
			if c.id == "b2" then c.updated = os.time() - 9 * 86400 end
		end
	end)
	app:click(SIDE .. ' >> role:button "Earlier 1"')
	app:frames(45)
	app:right_click(SIDE .. ' >> role:button "Answer the review"')
	app:frames(20)
	app:click('role:menuitem "Add to group"')
	app:frames(50)
	expect(app:has(SIDE .. ' >> role:button "Earlier 1"')).to_be(false)
	app:key("Enter")
	app:frames(30)
	expect(app:has(SIDE .. ' >> role:button "New group"')).to_be(true)
	expect(app:has(SIDE .. ' >> role:button "Answer the review"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate groups show a chat pinned twice once, and keep to numbers and names", function()
	local app = open()
	app:set_state("slate_group_order", "custom")
	app:set_state("shell_places", { pinned = { "a1", "a1", "b1" }, sections = {} })
	app:frames(50)
	expect(order(app):sub(1, 5)).to_be("a1,b1")
	local _, n = order(app):gsub("a1", "")
	expect(n).to_be(1)
	expect(app:error()).to_be(nil)
end)

test("Slate groups keep a pin dropped under the last one among the pins", function()
	local app = open()
	app:set_state("slate_group_order", "custom")
	app:set_state("shell_places", { pinned = { "a1", "a3", "b1" }, sections = {} })
	app:set_state("slate_pin_layout", { "s:a3", "s:a1", "s:b1" })
	app:frames(50)
	-- (The fixture says its own list again as the pins are placed.)
	edit(app, function(state)
		local only = {}
		for _, c in state.chats do
			if c.id ~= "a2" and c.id ~= "b2" then table.insert(only, c) end
		end
		state.chats, state.archived = only, {}
	end)
	expect(order(app)).to_be("a3,a1,b1")
	-- (The sidebar's middle: the list's empty foot, under its three cards.)
	app:drag(SIDE .. ' >> role:button "Fix the build"', SIDE)
	app:frames(50)
	expect(order(app)).to_be("a3,b1,a1")
	expect(table.concat((app:state("shell_places") :: any).pinned, ",")).to_be("a1,a3,b1")
	expect(app:error()).to_be(nil)
end)
