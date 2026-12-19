local PR = '#panel-strip >> role:tab "#1844"'

local function open(cmd: string): any
	local app = mount("slate_tabs_fixture.luau")
	app:resize(980, 690)
	app:frames(30)
	app:command(cmd)
	app:frames(40)
	return app
end

local function width(app: any): number
	local line = app:tree(PR):match("[^\n]+") or ""
	return tonumber(line:match(" (%d+)x%d+")) or 0
end

test("Slate PR tab keeps a single icon slot on hover and closes there", function()
	local app = open("pr_link")
	-- The standalone panel has a fixed width. Keep it open after the tab closes.
	app:set_state("settings_close_panel_with_last_tab", false)
	local w = width(app)
	expect(w > 0 and w < 80).to_be(true)
	expect(app:has(PR .. ' >> role:button "Close Tab"')).to_be(false)
	app:hover(PR)
	app:frames(30)
	expect(width(app)).to_be(w)
	app:click(PR .. ' >> role:button "Close Tab"')
	app:frames(50)
	expect(app:has(PR)).to_be(false)
	expect(app:has("#panel-empty")).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate PR tab remains during panel close and is gone when the panel reopens", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1400, 900)
	app:frames(30)
	app:set_state("settings_close_panel_with_last_tab", true)
	app:set_state("plugins.settings", {
		{ plugin = "github-slate", name = "GitHub (Slate)", settings = {}, values = { open_pr_links = true } },
	})
	app:click('#shell-sidebar >> role:button "Fix the build"')
	app:frames(40)
	app:command("click_pr_link")
	app:frames(60)
	local tab = '#panel-strip >> role:tab "#12"'
	local function tabs()
		return (app:state("panel_sessions") :: any)["chat:a1"].tabs
	end
	local id = tabs()[1].id
	app:hover(tab)
	app:frames(20)
	app:click(tab .. ' >> role:button "Close Tab"')
	for _ = 1, 90 do
		app:frames(1)
		if app:state("shell_files_shown_width") <= 0.5 then
			break
		end
		expect(tabs()[1].id).to_be(id)
	end
	app:frames(20)
	expect(app:state("shell_files_shown_width")).to_be(0)
	expect(#tabs()).to_be(0)
	app:command("shell.toggle_files")
	app:frames(60)
	expect(app:has("#panel-empty")).to_be(true)
	expect(app:has(tab)).to_be(false)
	expect(#tabs()).to_be(0)
	expect(app:error()).to_be(nil)
end)

test("Slate PR tab shortens the board title, preserves metadata and matches by URL", function()
	local app = open("pr_board")
	expect(app:has(PR)).to_be(true)
	local w = width(app)
	local data = (app:state("panel_sessions") :: any)["chat:chat-1"]
	expect(data.tabs[1].title).to_contain("Hide secrets")
	app:command("pr_link")
	app:frames(30)
	expect(app:count(PR)).to_be(1)
	expect(width(app)).to_be(w)
	app:command("pr_other")
	app:frames(30)
	expect(app:count(PR)).to_be(2)
	expect(app:error()).to_be(nil)
end)

test("Slate PR tab also shortens built-in GitHub tabs and leaves Changes alone", function()
	local app = open("pr_builtin")
	expect(app:has(PR)).to_be(true)
	app:command("test.open_git")
	app:frames(30)
	expect(app:has('#panel-strip >> role:tab "Changes"')).to_be(true)
	expect(app:has(PR)).to_be(true)
	expect(app:error()).to_be(nil)
end)
