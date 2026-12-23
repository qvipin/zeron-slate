local OFF, ON = "Keep this Mac awake for Grok Bot", "Staying awake for Grok Bot while the lid is open"
local function button(label: string): string
	return `.slate-account >> role:checkbox "{label}"`
end
local function open(): any
	local app = mount("slate_keep_awake_fixture.luau")
	app:resize(1200, 800)
	app:frames(30)
	return app
end

test("Slate keeps the Mac awake for Grok Bot from the sidebar's foot", function()
	local app = open()
	-- No plugin, no button.
	expect(app:has(button(OFF))).to_be(false)
	app:command("grok.on")
	app:frames(20)
	expect(app:has(button(OFF))).to_be(true)
	app:click(button(OFF))
	app:frames(20)
	expect(app:state("awake_asked")).to_be("true ")
	expect(app:has(button(ON))).to_be(true)
	expect(app:tree(button(ON))).to_contain("checked")
	app:click(button(ON))
	app:frames(20)
	expect(app:state("awake_asked")).to_be("true false ")
	expect(app:has(button(OFF))).to_be(true)
	expect(app:error()).to_be_nil()
end)

test("Slate's cup follows the plugin's own setting, and goes with the plugin", function()
	local app = open()
	app:command("grok.settings_on")
	app:frames(20)
	expect(app:has(button(ON))).to_be(true)
	for _, gone in { "grok.no_connect", "grok.off", "grok.old" } do
		app:command("grok.settings_on")
		app:frames(20)
		expect(app:has(button(ON))).to_be(true)
		app:command(gone)
		app:frames(20)
		expect(app:has(button(ON)) or app:has(button(OFF))).to_be(false)
	end
	expect(app:state("awake_asked")).to_be("")
	expect(app:error()).to_be_nil()
end)

test("Slate's cup leaves the name whole in a narrow sidebar", function()
	local app = open()
	-- (A button whose words are its label is one line of the tree. The number
	-- alone is a line of its own.)
	local function foot(): string
		app:frames(30)
		local tree = app:tree(".slate-account")
		expect(tree).to_contain('button "1 needs you"')
		return tree
	end
	app:command("grok.settings_on")
	app:command("grok.wide")
	expect(foot()).never.to_contain('text "1"')
	app:command("grok.narrow")
	expect(foot()).to_contain('text "1"')
	app:command("grok.off")
	expect(foot()).never.to_contain('text "1"')
	expect(app:error()).to_be_nil()
end)
