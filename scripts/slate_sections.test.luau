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
