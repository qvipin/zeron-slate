local PR = '#shell-sidebar >> role:button "Fix the build" >> role:link "Open PR #43"'
local function start(setting: boolean?)
	local app = mount("slate_pr_shell.luau")
	app:resize(1400, 900)
	app:frames(30)
	if setting ~= nil then
		app:set_state("plugins.settings", {{ plugin = "github-slate", name = "GitHub (Slate)", settings = {}, values = { open_pr_links = setting } }})
	end
	app:set_state("settings_open_links", "browser")
	app:set_state("slate_thread_prs", { a1 = { url = "https://github.com/acme/atlas/pull/43", number = 43, title = "Feature", state = "open" } })
	app:frames(40)
	return app
end

test("Linked PR actions stay in the panel even when generic links use the browser", function()
	local app = start(false)
	app:click(PR)
	app:frames(40)
	expect(app:has('#panel-strip >> role:tab "#43"')).to_be(true)
	expect(app:state("links_last")).to_be("")
	expect(app:error()).to_be_nil()
end)

test("A failed or unavailable plugin offers a deliberate browser action", function()
	for _, status in { "missing", "failed" } do
		local app = start(if status == "failed" then true else nil)
		if status == "failed" then
			app:set_state("plugins", { state = "ready", list = { { id = "github-slate", status = "on", failed = "app unavailable" } } })
			app:frames(20)
		end
		app:click(PR)
		app:frames(40)
		expect(app:state("links_last")).to_be("")
		expect(app:has('#panel-strip >> role:tab "#43"')).to_be(false)
		expect(app:has('role:button "Open on GitHub"')).to_be(true)
		expect(app:error()).to_be_nil()
	end
end)

test("Opting into the GitHub viewer takes priority for PR links only", function()
	local app = start(true)
	app:click('#shell-sidebar >> role:button "Fix the build"')
	app:frames(40)
	app:command("click_pr_link")
	app:frames(40)
	expect(app:has('#panel-strip >> role:tab "#12"')).to_be(true)
	expect(app:state("links_last")).to_be("app:https://github.com/acme/atlas/pull/12/files")
	expect(app:error()).to_be_nil()
end)

test("A GitHub crash never sends an opted-in PR link to the OS", function()
	local app = start(true)
	app:set_state("plugins", { state = "ready", list = { { id = "github-slate", status = "on", failed = "unavailable" } } })
	app:click('#shell-sidebar >> role:button "Fix the build"')
	app:frames(40)
	app:command("click_pr_link")
	app:frames(40)
	expect(app:state("links_last")).to_be("app:https://github.com/acme/atlas/pull/12/files")
	expect(app:has('role:button "Open on GitHub"')).to_be(true)
	expect(app:error()).to_be_nil()
end)

test("A sidebar PR opens the visible panel when switching from Home or another conversation", function()
	for _, other in { false, true } do
		local app = start(true)
		if other then
			app:click('#shell-sidebar >> role:button "Write the docs"')
			app:frames(35)
		end
		app:click(PR)
		app:frames(45)
		expect(app:state("shell_route_path")).to_be("/session/a1")
		local panels = app:state("shell_panel_open") :: any
		expect(panels.a1).to_be(true)
		expect(panels.a2 == true).to_be(false)
		expect(app:has('#panel-strip >> role:tab "#43"')).to_be(true)
		expect(app:state("links_last")).to_be("")
		expect(app:error()).to_be_nil()
	end
end)
