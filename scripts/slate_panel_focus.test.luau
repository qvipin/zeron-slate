local function open()
	local app = mount("shell_fixture.luau")
	app:resize(1200, 800)
	app:frames(30)
	app:click('#shell-sidebar >> role:button "Fix the build"')
	app:frames(30)
	return app
end

test("Slate panel focus leaves keyboard input in the group dialog and project picker", function()
	local app = open()
	for _, modal in {
		{ command = "shell.new_group", field = 'role:textbox "Group name"' },
		{ command = "shell.new_chat_in_project", field = "#palette-search" },
	} do
		app:command(modal.command)
		app:frames(40)
		expect(app:tree(modal.field)).to_contain(" focused")
		app:command("shell.focus_composer")
		app:frames(10)
		expect(app:tree(modal.field)).to_contain(" focused")
		app:key("Escape")
		app:frames(35)
	end
	expect(app:error()).to_be_nil()
end)

test("Slate panel focus ignores launcher and tab shortcuts behind Settings", function()
	local app = open()
	app:click('#titlebar >> role:button "Panel"')
	app:frames(60)
	expect(app:has("#panel-empty")).to_be(true)
	app:command("shell.settings")
	app:frames(40)
	app:key("b")
	app:command("shell.toggle_files_tab")
	app:command("shell.toggle_terminal")
	app:frames(40)
	expect(app:has("#shell-settings")).to_be(true)
	local panel = (app:state("panel_sessions") or {})["chat:a1"]
	expect(if panel then #panel.tabs else 0).to_be(0)
	expect(app:error()).to_be_nil()
end)
