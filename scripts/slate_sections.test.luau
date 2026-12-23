local SIDE = "#shell-sidebar"
local WORKING = SIDE .. ' >> role:button "Working 1"'
local ARCHIVED = SIDE .. ' >> role:button "Archived 1"'
local JOB = SIDE .. ' >> role:button "Fix the build"'
local OPEN_ARCHIVE = SIDE .. ' >> role:button "Archived"'
local OLD = SIDE .. ' >> role:button "Old experiment"'
local W = 'role:checkbox "Working"'
local A = 'role:checkbox "Archived"'
local MENU = 'role:button "Sidebar view options"'

local function open(): any
	local app = mount("shell_fixture.luau")
	app:resize(1200, 900)
	app:frames(40)
	return app
end

local function click(app: any, target: string)
	app:click(target)
	app:frames(45)
end

local function settings(app: any)
	app:command("settings_stub.sign_in")
	app:command("shell.settings")
	app:frames(40)
	click(app, '#settings-nav >> role:tab "Activity & Notifications"')
end

test("Slate sections can hide and restore an open archive independently of working chats", function()
	local app = open()
	expect(app:has(ARCHIVED)).to_be(true)
	expect(app:has(WORKING)).to_be(false)
	expect(app:has(JOB)).to_be(true)
	click(app, ARCHIVED)
	expect(app:has(OLD)).to_be(true)
	click(app, MENU)
	click(app, A)
	expect(app:has(OPEN_ARCHIVE)).to_be(false)
	expect(app:has(OLD)).to_be(false)
	expect(app:has(JOB)).to_be(true)
	click(app, W)
	expect(app:has(WORKING)).to_be(true)
	expect(app:has(JOB)).to_be(false)
	click(app, A)
	expect(app:has(OPEN_ARCHIVE)).to_be(true)
	expect(app:has(OLD)).to_be(true)
	expect(app:has(WORKING)).to_be(true)
	click(app, W)
	expect(app:has(WORKING)).to_be(false)
	expect(app:has(JOB)).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate sections gather running chats and release them when they finish", function()
	local app = open()
	click(app, MENU)
	click(app, W)
	app:key("Escape")
	app:frames(30)
	click(app, WORKING)
	expect(app:has(JOB)).to_be(true)
	app:command("finish")
	app:frames(45)
	expect(app:has(WORKING)).to_be(false)
	expect(app:has(SIDE .. ' >> role:button "Working"')).to_be(false)
	expect(app:has(JOB)).to_be(true)
	expect(app:has(ARCHIVED)).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate sections use the same settings in Activity and sidebar view options", function()
	local app = open()
	settings(app)
	click(app, 'role:switch "Separate working chats"')
	click(app, 'role:switch "Show archived chats"')
	app:key("Escape")
	app:frames(45)
	expect(app:has(WORKING)).to_be(true)
	expect(app:has(ARCHIVED)).to_be(false)
	click(app, MENU)
	expect(app:tree(W)).to_contain(" checked")
	expect(app:tree(A)).to_contain(" unchecked")
	click(app, W)
	click(app, A)
	app:key("Escape")
	app:frames(30)
	settings(app)
	expect(app:tree('role:switch "Separate working chats"')).to_contain(" unchecked")
	expect(app:tree('role:switch "Show archived chats"')).to_contain(" checked")
	app:type("#settings-search", "archived chats")
	app:frames(10)
	expect(app:has('#settings-search-results >> "Show archived chats"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate sections show aligned icons while folded and open", function()
	local app = open()
	app:set_state("activity_working_shelf", true)
	app:command("sleep_a3")
	app:frames(30)
	local state = table.clone(app:state("sessions") :: any)
	state.chats = table.clone(state.chats)
	for i, c in state.chats do
		if c.id == "b2" then
			local earlier = table.clone(c)
			earlier.updated = os.time() - 9 * 86400
			state.chats[i] = earlier
		end
	end
	app:set_state("sessions", state)
	app:frames(40)
	for _, title in { "Working", "Asleep", "Earlier", "Archived" } do
		local header = `{SIDE} >> role:button "{title} 1"`
		local icon = `{header} >> .section-icon`
		expect(app:has(icon)).to_be(true)
		expect(app:tree(icon .. " >> .shelf-symbol")).to_contain("12x12")
		expect(app:tree(header)).to_contain('text "' .. title .. '" 34,')
		click(app, header)
		expect(app:has(`{SIDE} >> role:button "{title}" >> .section-icon`)).to_be(true)
	end
	expect(app:error()).to_be(nil)
end)

local function archive_preview(height: number): any
	local app = open()
	app:resize(1200, height)
	app:command("archived_days")
	app:frames(45)
	click(app, SIDE .. ' >> role:button "Archived 37"')
	return app
end

test("Slate sections keep the current cards in view when the archive fits below them", function()
	local app = archive_preview(900)
	expect(app:has(JOB)).to_be(true)
	expect(app:has(SIDE .. ' >> role:button "Refactor engine RPC"')).to_be(true)
	expect(app:has(SIDE .. ' >> role:button "Theme picker polish"')).to_be(false)
	expect(app:has(SIDE .. ' >> role:button "Show 25 more"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate sections limit a crowded archive and reveal the next 25 without skipping chats", function()
	local app = archive_preview(680)
	local first = SIDE .. ' >> role:button "Port the sidebar fold"'
	expect(app:has(first)).to_be(true)
	expect(app:has(SIDE .. ' >> role:button "Draft release notes"')).to_be(true)
	expect(app:has(SIDE .. ' >> role:button "Investigate memory spike"')).to_be(false)
	click(app, SIDE .. ' >> role:button "Show 25 more"')
	app:scroll("#sidebar", 4000)
	app:frames(60)
	expect(app:has(SIDE .. ' >> role:button "Show 9 more"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate sections give a roomy archive ten rows", function()
	local app = archive_preview(1150)
	expect(app:has(SIDE .. ' >> role:button "Rename settings keys"')).to_be(true)
	expect(app:has(SIDE .. ' >> role:button "Wire the panel home"')).to_be(false)
	expect(app:has(SIDE .. ' >> role:button "Show 25 more"')).to_be(true)
end)

test("Slate sections align the archive and pager with active cards in a full sidebar", function()
	local app = archive_preview(680)
	local card = SIDE .. ' >> role:button "Answer the review"'
	local archive = SIDE .. ' >> role:button "Archived 37"'
	local first = SIDE .. ' >> role:button "Port the sidebar fold"'
	local more = SIDE .. ' >> role:button "Show 25 more"'
	local function box(selector: string): (number, number, number)
		local x, y, h = app:tree(selector):match(" (%-?%d+),(%-?%d+) %d+x(%d+)")
		return tonumber(x) :: number, tonumber(y) :: number, tonumber(h) :: number
	end
	local text = box(card .. ' >> "Borealis"')
	expect(box(archive .. ' >> "Archived"')).to_be(text)
	expect(box(first .. " >> .session-title")).to_be(text)
	expect(box(more .. ' >> "Show 25 more"')).to_be(text)
	expect(box(first .. " >> .project-icon")).to_be(box(card .. " >> .project-icon"))
	local _, top, height = box(card)
	local _, heading = box(archive)
	expect(heading - (top + height) >= 12).to_be(true)
end)

test("Slate sections keep the row gap after Working and before the profile", function()
	local app = open()
	app:command("settings_stub.sign_in")
	app:set_state("shell_star_banner_dismissed", true)
	app:set_state("slate_sidebar_usage", false)
	app:set_state("activity_working_shelf", true)
	app:command("sleep_a3")
	app:frames(40)
	click(app, WORKING)
	click(app, ARCHIVED)
	local function bounds(selector: string): (number, number)
		local y, h = app:tree(selector):match(" %d+,(%d+) %d+x(%d+)")
		return tonumber(y) :: number, tonumber(h) :: number
	end
	local function gap(a: string, b: string): number
		local y, h = bounds(a)
		return bounds(b) - y - h
	end
	local asleep = SIDE .. ' >> role:button "Asleep 1"'
	for _, density in { "full", "all" } do
		app:set_state("slate_card_density", density)
		app:frames(35)
		expect(gap(JOB, asleep)).to_be(2)
		expect(gap(asleep, OPEN_ARCHIVE)).to_be(2)
		expect(gap(OPEN_ARCHIVE, OLD)).to_be(2)
		-- The profile button starts six points below the divider.
		expect(gap(OLD, SIDE .. " >> .account-profile")).to_be(2 + 6)
	end
	click(app, OPEN_ARCHIVE)
	expect(gap(ARCHIVED, SIDE .. " >> .account-profile")).to_be(2 + 6)
	expect(app:error()).to_be(nil)
end)

test("Slate sections show a chat that needs you as that, whatever works under it", function()
	local app = open()
	local function with(status: string?)
		local state = table.clone(app:state("sessions") :: any)
		local chats = {}
		for i, c in state.chats do
			chats[i] = table.clone(c)
			if c.id == "a1" then chats[i].status = status end
		end
		state.chats = chats
		state.children = { a1 = { { id = "k9", title = "Look around", child_kind = "subagent", status = "working", device = "mac" } } }
		app:set_state("sessions", state)
		app:frames(45)
	end
	with(nil)
	expect(app:tree(JOB)).to_contain("Working")
	with("failed")
	expect(app:tree(JOB)).never.to_contain("Working")
	expect(app:tree(JOB)).to_contain("Failed")
	with("done")
	expect(app:tree(JOB)).to_contain("Working")
	app:set_state("chat.asks", { a1 = "approval" })
	app:frames(45)
	expect(app:tree(JOB)).never.to_contain("Working")
	expect(app:error()).to_be(nil)
end)

test("Slate sections show as many more as they say, the open chat among them", function()
	local app = open()
	local state = table.clone(app:state("sessions") :: any)
	local chats = {}
	for i = 1, 36 do
		chats[i] = { id = `e{i}`, title = `Old chat {i}`, project = "atlas", device = "mac", updated = os.time() - 9 * 86400 - i * 60, created = os.time() - 10 * 86400, agent = "claude" }
	end
	state.chats, state.archived = chats, {}
	app:set_state("sessions", state)
	app:set_state("shell_selected", "e11")
	app:frames(45)
	local head = SIDE .. ' >> role:button "Earlier 36"'
	click(app, head)
	expect(app:has(SIDE .. ' >> role:button "Show 25 more"')).to_be(true)
	click(app, SIDE .. ' >> role:button "Show 25 more"')
	expect(app:tree(SIDE)).never.to_contain("Show 1 more")
	expect(app:error()).to_be(nil)
end)
