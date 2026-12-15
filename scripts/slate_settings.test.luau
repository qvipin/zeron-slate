local PAGE = "#settings-page"
local function open(theme: string, w: number): any
	local app = mount("shell_fixture.luau")
	app:resize(w, 900)
	app:command("theme_" .. theme)
	app:frames(30)
	app:command("settings_stub.sign_in")
	app:command("shell.settings")
	app:frames(35)
	return app
end

test("Slate settings help opens by hover and click without changing the control", function()
	local app = open("light", 1200)
	local help = 'role:button "About Usage display"'
	local mode = app:state("slate_usage_display")
	app:hover(help)
	app:wait('"Applies to model limits and chat context windows."', { timeout_ms = 1200 })
	expect(app:has('"Applies to model limits and chat context windows."')).to_be(true)
	app:click(help)
	app:frames(35)
	expect(app:tree('role:dialog "About Usage display"')).to_contain("Applies to model limits")
	app:key("Escape")
	app:frames(30)
	expect(app:state("shell_route_path")).to_be("/settings/general")
	expect(app:state("slate_usage_display")).to_be(mode)
	expect(app:error()).to_be(nil)
end)

test("Slate settings retain the same controls and order in both themes", function()
	for _, theme in { "light", "dark" } do
		local app = open(theme, 800)
		app:click('#settings-nav >> role:tab "General"')
		app:frames(35)
		local page = app:tree(PAGE)
		local last = 0
		for _, name in { "Language", "Close the panel with its last tab", "Send messages with", "Usage display", "Thread naming", "Hide email addresses", "Keep chats on this device", "Custom worktree location" } do
			local at = page:find(name, 1, true)
			expect(at ~= nil and at > last).to_be(true)
			last = at :: number
		end
		expect(page).to_contain("Restarts the engine")
		app:click('#settings-nav >> role:tab "Activity & Notifications"')
		app:frames(40)
		expect(app:has('role:button "About Archive idle chats"')).to_be(true)
		expect(app:tree(PAGE)).to_contain("Sleep")
		expect(app:error()).to_be(nil)
	end
end)

test("Slate settings align Account headings with the form at both widths", function()
	local app = open("dark", 1200)
	app:click('#settings-nav >> role:tab "Account"')
	app:frames(40)
	local function box(selector: string): (number, number, number)
		local first = app:tree(PAGE .. " >> " .. selector):match("[^\n]+") :: string
		local x, y, w = first:match(" (%-?%d+),(%-?%d+) (%d+)x%d+")
		return tonumber(x) :: number, tonumber(y) :: number, tonumber(w) :: number
	end
	for _, w in { 1200, 760, 1200 } do
		app:resize(w, 900)
		app:frames(40)
		-- The photo row starts inside the card's one-point border.
		local x, y, width = box("#setting-photo")
		local edge = x - 1
		local card, top, size = box("#setting-card")
		if w == 760 then
			expect(top < y and math.abs(card + size / 2 - x - width / 2) <= 1).to_be(true)
		else
			expect(card > x + width and math.abs(top - y) <= 1).to_be(true)
		end
		expect(box('role:heading "Account"')).to_be(edge)
		expect(box('role:heading "Signed in as"')).to_be(edge)
		expect(box('"How you appear to everyone in Analytical Engines."')).to_be(edge)
	end
	expect(app:error()).to_be(nil)
end)

local COMBINED = "Activity & Notifications"
local function nav(name: string): string
	return `#settings-nav >> role:tab "{name}"`
end

test("Slate settings put Activity links and notification search on a single page", function()
	local app = open("dark", 1200)
	expect(app:has(nav(COMBINED))).to_be(true)
	expect(app:has(nav("Activity"))).to_be(false)
	expect(app:has(nav("Notifications"))).to_be(false)
	app:set_state("app.link", { seq = 52, settings = "activity" })
	app:frames(40)
	expect(app:state("shell_route_path")).to_be("/settings/notifications")
	expect(app:has('role:switch "Separate working chats"')).to_be(true)
	expect(app:has('role:switch "Desktop notifications"')).to_be(true)
	app:click(nav("General"))
	app:frames(25)
	app:type("#settings-search", "task completed")
	app:frames(15)
	app:key("Enter")
	app:frames(35)
	expect(app:state("settings_search_lit")).to_be("sound_done")
	expect(app:state("shell_route_path")).to_be("/settings/notifications")
	expect(app:error()).to_be(nil)
end)

test("Slate settings retain notification retry and keep unread switches locked", function()
	local app = open("light", 1200)
	app:click(nav("General"))
	app:frames(30)
	app:command("settings_stub.refuse_next")
	app:click(nav(COMBINED))
	app:frames(40)
	local warning = "Couldn't read this computer's notification settings"
	expect(app:tree(PAGE)).to_contain(warning)
	app:click('role:switch "Desktop notifications"')
	app:frames(20)
	expect(table.find(app:state("settings_stub_calls"), "notifications.set")).to_be_nil()
	app:click('role:button "Try again"')
	app:frames(40)
	expect(app:tree(PAGE)).never.to_contain(warning)
	expect(app:error()).to_be(nil)
end)

test("Slate settings line up page titles, section headings and outer edges", function()
	local app = open("light", 1200)
	local function left(selector: string): number
		local x = app:tree(PAGE .. " >> " .. selector):match(" (%-?%d+),%-?%d+ %d+x%d+")
		return tonumber(x) :: number
	end
	app:command("archived_days")
	for _, item in {
		{ "General", "App", "#setting-language", 1 },
		{ COMBINED, "Sidebar sections", "#setting-working", 1 },
		{ "Files", "Editor", "#setting-autosave", 1 },
		{ "Archived", "Today", 'role:group "Today"', 0 },
	} do
		local name, heading, body, border = item[1], item[2], item[3], item[4]
		app:click(nav(name))
		app:frames(35)
		local edge = left(body) - border
		expect(left(`role:heading "{name}"`)).to_be(edge)
		expect(left(`role:heading "{heading}"`)).to_be(edge)
	end
	expect(app:error()).to_be(nil)
end)

test("Slate settings center the empty archive text without a decorative tile", function()
	for _, theme in { "dark", "light" } do
		local app = open(theme, 960)
		app:command("archived_none")
		app:click(nav("Archived"))
		app:frames(45)
		local function bounds(target: string): (number, number)
			local y, h = app:tree(target):match(" %-?[%d.]+,(%-?[%d.]+) [%d.]+x([%d.]+)")
			return tonumber(y) :: number, tonumber(h) :: number
		end
		local y, h = bounds("#archived-empty")
		local first = bounds('#archived-empty >> "Nothing archived"')
		local last, line = bounds('#archived-empty >> "Archive a session from its menu in the sidebar."')
		local above = first - y
		local below = y + h - last - line
		expect(math.abs(above - below) <= 2).to_be(true)
		expect(app:error()).to_be_nil()
	end
end)
