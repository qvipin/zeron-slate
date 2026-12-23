local keys = require("../screens/shell/keys")

local function open(fixture: string?)
	local app = mount(fixture or "shell_fixture.luau")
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

local function tabs(app: any): string
	local panel = (app:state("panel_sessions") or {})["chat:a1"]
	local kinds = {}
	for _, t in if panel then panel.tabs else {} do
		table.insert(kinds, t.kind)
	end
	return table.concat(kinds, ",")
end

test("Slate gives ⌘T to the whole panel", function()
	expect((keys.get("shell.new_tab") :: any).key).to_be("cmd+t")
	expect((keys.get("panel.new_browser_tab") :: any).key).to_be("")
end)

test("Slate opens a new panel tab on ⌘T from anywhere in a session", function()
	local app = open()
	app:command("shell.focus_composer")
	app:frames(10)
	expect(app:has("#panel-empty")).to_be(false)
	-- Closed: it opens on the empty page, whose letters are heard at once.
	app:command("shell.new_tab")
	app:frames(60)
	expect(app:has("#panel-empty")).to_be(true)
	expect(tabs(app)).to_be("")
	app:key("f")
	app:frames(40)
	expect(tabs(app)).to_be("files")
	expect(app:has("#panel-empty")).to_be(false)
	-- From a tab: the page again, the tab kept. Again there: still one page.
	for _ = 1, 2 do
		app:command("shell.new_tab")
		app:frames(40)
		expect(app:has("#panel-empty")).to_be(true)
		expect(tabs(app)).to_be("files")
	end
	-- From a browser tab: another.
	app:key("b")
	app:frames(40)
	expect(tabs(app)).to_be("files,browser")
	app:command("shell.new_tab")
	app:frames(40)
	expect(tabs(app)).to_be("files,browser,browser")
	expect(app:has("#panel-empty")).to_be(false)
	expect(app:error()).to_be_nil()
end)

test("Slate's ⌘T opens another terminal while typing in one", function()
	local app = open("slate_new_tab_fixture.luau")
	app:command("shell.new_tab")
	app:frames(60)
	app:key("t")
	app:frames(40)
	expect(tabs(app)).to_be("terminal")
	-- Showing, the keyboard elsewhere: the page.
	app:command("shell.new_tab")
	app:frames(40)
	expect(tabs(app)).to_be("terminal")
	expect(app:has("#panel-empty")).to_be(true)
	app:key("t")
	app:frames(40)
	expect(tabs(app)).to_be("terminal,terminal")
	app:command("fixture.type_in_terminal")
	app:command("shell.new_tab")
	app:frames(40)
	expect(tabs(app)).to_be("terminal,terminal,terminal")
	expect(app:has("#panel-empty")).to_be(false)
	expect(app:error()).to_be_nil()
end)

test("Slate's ⌘T does nothing behind Settings or a dialog", function()
	local app = open()
	app:command("shell.new_group")
	app:frames(40)
	app:command("shell.new_tab")
	app:frames(20)
	expect(app:tree('role:textbox "Group name"')).to_contain(" focused")
	expect(app:has("#panel-empty")).to_be(false)
	app:key("Escape")
	app:frames(35)
	app:command("shell.settings")
	app:frames(40)
	app:command("shell.new_tab")
	app:frames(40)
	expect(app:has("#shell-settings")).to_be(true)
	expect(app:has("#panel-empty")).to_be(false)
	expect(tabs(app)).to_be("")
	expect(app:error()).to_be_nil()
end)

test("Slate says ⌘T on the panel's plus", function()
	local app = open()
	app:click('#titlebar >> role:button "Panel"')
	app:frames(60)
	app:key("f")
	app:frames(40)
	app:hover('role:button "New Tab"')
	app:wait("#nothing", { timeout_ms = 900 })
	app:frames(20)
	expect(string.find(app:tree(), "New Tab  ⌘T", 1, true) ~= nil).to_be(true)
	expect(app:error()).to_be_nil()
end)
