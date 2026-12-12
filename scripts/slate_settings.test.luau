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
		app:click('#settings-nav >> role:tab "Activity"')
		app:frames(40)
		expect(app:has('role:button "About Archive idle chats"')).to_be(true)
		expect(app:tree(PAGE)).to_contain("Sleep")
		expect(app:error()).to_be(nil)
	end
end)
