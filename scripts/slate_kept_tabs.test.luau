local function open(): any
	local app = mount("slate_kept_tabs_fixture.luau")
	app:resize(1300, 800)
	app:frames(30)
	return app
end
local function go(app: any, title: string)
	app:click(`#shell-sidebar >> role:button "{title}"`)
	app:frames(40)
end
local function run(app: any, ...: string)
	for _, id in { ... } do
		app:command(id)
		app:frames(40)
	end
end
-- A chat's tabs, the one it is on marked.
local function tabs(app: any, key: string?): string
	local s = (app:state("panel_sessions") or {})[key or "chat:a1"]
	if not s then
		return "none"
	end
	local out = {}
	for _, t in s.tabs do
		table.insert(out, (if t.id == s.active then "*" else "") .. (t.plugin_kind or t.kind))
	end
	return table.concat(out, " ")
end

test("Slate shows a chat's panel on the tab it was left on", function()
	local app = open()
	go(app, "Fix the build")
	run(app, "fixture.git", "fixture.pr", "fixture.site")
	app:click('#panel-strip >> role:tab "#12"')
	app:frames(30)
	go(app, "Write the docs")
	go(app, "Fix the build")
	expect(tabs(app)).to_be("git *github-pr browser")
	expect(app:has(".plugin-github-slate")).to_be(true)
	expect(app:has(".plugin-git")).to_be(false)
	expect(app:error()).to_be_nil()
end)

test("Slate keeps each chat's panel tabs, and the one it was on, for the next launch", function()
	local app = open()
	go(app, "Fix the build")
	run(app, "fixture.git", "fixture.pr", "fixture.site")
	app:click('#panel-strip >> role:tab "#12"')
	app:frames(60)
	run(app, "fixture.relaunch")
	go(app, "Write the docs")
	expect(tabs(app)).to_be("none")
	expect(tabs(app, "chat:a2")).to_be("none")
	-- Back in the chat: they're there, and nothing is built until it opens.
	go(app, "Fix the build")
	expect(tabs(app)).to_be("git *github-pr browser")
	expect(app:has(".plugin-tab")).to_be(false)
	app:command("shell.toggle_files")
	app:frames(60)
	expect(app:has(".plugin-github-slate")).to_be(true)
	-- A new tab beside them, and closing them all, are kept as well.
	run(app, "fixture.elsewhere", "fixture.relaunch")
	go(app, "Write the docs")
	expect(tabs(app, "chat:a2")).to_be("*browser")
	expect(app:error()).to_be_nil()
end)

test("Slate opens a tab beside those kept, before the chat has been shown again", function()
	local app = open()
	go(app, "Write the docs")
	run(app, "fixture.elsewhere", "fixture.relaunch")
	go(app, "Fix the build")
	run(app, "fixture.elsewhere")
	expect(tabs(app, "chat:a2")).to_be("*browser")
	expect(app:error()).to_be_nil()
end)

test("Slate leaves out what can't come back: terminals, blank pages and what a tab holds itself", function()
	local app = open()
	go(app, "Fix the build")
	run(app, "fixture.site", "fixture.git", "fixture.blank", "fixture.big", "fixture.terminal")
	expect(tabs(app)).to_be("browser git browser other *terminal")
	app:frames(40)
	run(app, "fixture.relaunch")
	go(app, "Write the docs")
	go(app, "Fix the build")
	-- (The one shown before the terminal, of those that are.)
	expect(tabs(app)).to_be("browser *git")
	-- The browser's history off, no address stays.
	run(app, "fixture.relaunch", "fixture.no_history")
	app:frames(40)
	go(app, "Write the docs")
	go(app, "Fix the build")
	expect(tabs(app)).to_be("*git")
	expect(app:error()).to_be_nil()
end)

test("Slate keeps an empty panel empty", function()
	local app = open()
	go(app, "Fix the build")
	run(app, "fixture.git")
	app:hover('#panel-strip >> role:tab "Changes"')
	app:frames(20)
	app:click('#panel-strip >> role:tab "Changes" >> role:button "Close Tab"')
	app:frames(80)
	run(app, "fixture.relaunch")
	go(app, "Write the docs")
	go(app, "Fix the build")
	expect(tabs(app)).to_be("none")
	expect(app:error()).to_be_nil()
end)
