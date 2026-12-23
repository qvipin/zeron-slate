-- A new chat's composer as you come to it: whole from its first frame.
local function start(): any
	local app = mount("slate_arrive_fixture.luau")
	app:resize(1320, 900)
	app:frames(60)
	return app
end
local function branch(app: any): string
	return app:text("#composer-place-branch[1]")
end

test("New chat: the composer's footer is there with the page, and gone with it, no fade", function()
	local app = start()
	expect(app:count(".composer-tray")).to_be(1)
	app:click('#shell-sidebar >> role:button "Fix the build"')
	app:frames(2)
	expect(app:count(".composer-tray")).to_be(0)
	app:frames(60)
	app:command("shell.new_chat")
	app:frames(1)
	expect(app:count(".composer-tray")).to_be(1)
	local tray = app:tree(".composer-tray")
	expect(string.find(tray, "opacity", 1, true)).to_be_nil()
	app:frames(60)
	expect(app:tree(".composer-tray")).to_be(tray)
	expect(app:error()).to_be_nil()
end)

test("New chat: a project's branches being looked up never read as No ref", function()
	local app = start()
	app:set_state("chat_project", "one")
	app:frames(3)
	expect(branch(app)).to_be("")
	app:frames(150)
	expect(branch(app)).to_be("main")
	app:set_state("chat_project", "two")
	app:frames(3)
	expect(branch(app)).to_be("")
	app:frames(150)
	expect(branch(app)).to_be("dev")
	-- Back to the first: its branch at once, still to be looked up again.
	app:set_state("chat_project", "one")
	app:frames(60)
	expect(branch(app)).to_be("main")
	expect(app:state("chat_where_refs").state).to_be("loading")
	app:frames(150)
	expect(branch(app)).to_be("main")
	expect(app:error()).to_be_nil()
end)
