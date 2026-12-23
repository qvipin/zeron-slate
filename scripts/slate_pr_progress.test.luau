local SIDE = "#shell-sidebar"
local function open(): any
	local app = mount("slate_pr_chat.luau")
	app:resize(1000, 800)
	app:command("go_s2")
	app:frames(40)
	return app
end
local function url(n: number, repo: string?): string
	return `https://github.com/{repo or "acme/atlas"}/pull/{n}`
end
local function pr(n: number, state: string?, repo: string?): any
	return { number = n, url = url(n, repo), title = `Change {n}`, state = state or "open" }
end
local function exec(id: string, command: string, output: string?, code: number?): any
	return { kind = "exec", verb = "Ran", id = id, copy_command = command, output = output, exit_code = code }
end
local function show(app: any, tools: { any }, streaming: boolean?)
	app:set_state("chat.messages", {
		{ id = "reply", role = "assistant", text = "Done", streaming = streaming or false, tools = tools },
	})
	app:frames(30)
end
local function items(app: any): { any }
	local links = app:state("slate_thread_prs") :: any
	return if links and links.s2 then links.s2.items or {} else {}
end

local Activity = require("@screens/chat/pr_activity")
test("Thread PRs only collect URLs from unambiguous create output", function()
	local a, b = url(41), url(42)
	for _, row in {
		{ "gh pr create --fill", a, 1 },
		{ "/bin/zsh -lc 'git push && gh pr create --fill'", "remote: https://github.com/acme/atlas/pull/new/x\n" .. a, 1 },
		{ "gh pr create && gh pr create", a .. "\n" .. b, 2 },
		{ "gh pr view 41 && gh pr create", a .. "\n" .. b, 1 },
		{ "timeout 60 gh pr create -R acme/atlas", a, 1 },
		{ "gh pr create", a .. "\n" .. b, 0 },
		{ "gh pr create --dry-run", a, 0 },
		{ "gh pr create --fill", "See " .. a, 0 },
		{ "gh pr view --json url", a, 0 },
		{ "gh pr list && gh pr create", a, 0 },
		{ "gh pr create --fill", "https://github.com/acme/atlas/issues/43", 0 },
		{ "echo 'sample; gh pr create' && gh pr view", a, 0 },
		{ "cat <<'DOC'\ngh pr create\nDOC\ngh pr view", a, 0 },
		{ "cat <<'DOC'\nbody\nDOC\ngh pr create", a, 1 },
		{ "echo hello # gh pr create", a, 0 },
		{ "echo " .. a .. " && gh pr create", a, 0 },
	} do
		local links = Activity.events(row[1], row[2])
		expect(#links).to_be(row[3])
	end
end)

test("Thread PRs track completed creates while the turn is streaming and keep previous links", function()
	local app = open()
	local command = "gh pr create --head other-worktree"
	show(app, { exec("a", command, nil, nil) }, true)
	expect(#items(app)).to_be(0)
	show(app, { exec("a", command, url(41), 0) }, true)
	expect(#items(app)).to_be(1)
	expect(items(app)[1].source).to_be("created")
	show(app, { exec("a", command, url(41), 0), exec("b", command, url(42), 0) })
	expect(#items(app)).to_be(2)
	show(app, { exec("c", command, url(41), 0), exec("d", command, url(41, "acme/other"), 0) })
	expect(#items(app)).to_be(3)
	expect(items(app)[3].url).to_be(url(41, "acme/other"))
	expect(app:error()).to_be(nil)
end)

test("Thread PRs skip failed commands, example URLs and invalid lookups", function()
	local app = open()
	show(app, {
		exec("f", "gh pr create", url(17), 1),
		exec("v", "gh pr view", url(18), 0),
		exec("r", "gh pr create", url(404), 0),
		exec("e", "printf 'gh pr create'", url(19), 0),
	})
	expect(#items(app)).to_be(0)
	expect(app:state("test_pr_asked")).to_be(1)
end)

test("Thread PRs refresh after a merge and at the end of the turn", function()
	local app = open()
	local s = table.clone(app:state("chat.session") :: any)
	s.running = true
	app:set_state("chat.session", s)
	show(app, { exec("a", "gh pr create", url(41), 0) }, true)
	expect(items(app)[1].state).to_be("open")
	app:set_state("pr_test_states", { ["41"] = "CLOSED" })
	show(app, { exec("m", "gh pr close 41", "closed", 0) }, true)
	expect(items(app)[1].state).to_be("closed")
	app:set_state("pr_test_states", { ["41"] = "MERGED" })
	s.running = false
	app:set_state("chat.session", s)
	app:frames(30)
	expect(items(app)[1].state).to_be("merged")
	expect(app:error()).to_be(nil)
end)

test("Thread PRs link and unlink from transcript without replay relinking", function()
	local app = open()
	app:command("set_links")
	app:command("link_turn")
	app:frames(40)
	local link = 'role:link "https://github.com/zeronsh/example/pull/1"'
	expect(#items(app)).to_be(0)
	local function action(label: string)
		app:right_click(link)
		app:frames(30)
		app:click(`role:menuitem "{label}"`)
		app:frames(35)
	end
	action("Link to this chat")
	expect(items(app)[1].number).to_be(1)
	action("Unlink from this chat")
	expect(#items(app)).to_be(0)
	show(app, { exec("replay", "gh pr create", url(1, "zeronsh/example"), 0) })
	expect(#items(app)).to_be(0)
	app:command("link_turn")
	app:frames(30)
	action("Link to this chat")
	expect(items(app)[1].number).to_be(1)
	expect(app:error()).to_be(nil)
end)

test("Thread PRs retain the branch link on manual add and keep its dismissal", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1350, 900)
	app:frames(35)
	local card = SIDE .. ' >> role:button "Fix the build"'
	app:set_state("plugin.github-slate.github", { a1 = pr(9) })
	app:frames(20)
	expect(app:tree(card)).to_contain("Open PR #9")
	app:right_click(card)
	app:frames(20)
	app:click('"Link another pull request…"')
	app:frames(25)
	app:type('role:textbox "Pull request"', url(43))
	app:frames(40)
	app:click('role:button "Link"')
	app:frames(40)
	expect(app:tree(card)).to_contain("Open PR #9")
	expect(app:tree(card)).to_contain("+1")
	expect(#(app:state("slate_thread_prs") :: any).a1.items).to_be(2)
	expect(app:error()).to_be(nil)
end)

test("Thread PRs dismiss the branch PR once, without hiding the next PR", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1200, 900)
	app:frames(35)
	local card = SIDE .. ' >> role:button "Fix the build"'
	app:set_state("plugin.github-slate.github", { a1 = pr(9) })
	app:frames(20)
	app:right_click(card)
	app:frames(20)
	app:click('"Unlink PR #9"')
	app:frames(30)
	expect(app:tree(card)).never.to_contain("Open PR #9")
	app:set_state("plugin.github-slate.github", { a1 = pr(9, "merged") })
	app:frames(20)
	expect(app:tree(card)).never.to_contain("Open PR #9")
	app:set_state("plugin.github-slate.github", { a1 = pr(10) })
	app:frames(20)
	expect(app:tree(card)).to_contain("Open PR #10")
	expect(app:error()).to_be(nil)
end)
test("Thread PRs show open work first and unlink one specific PR from the panel", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1400, 980)
	app:frames(30)
	local card = SIDE .. ' >> role:button "Fix the build"'
	local older = pr(15, "open")
	older.order = 2
	local merged = pr(43, "merged")
	merged.order = 3
	local draft = pr(42, "draft")
	draft.order = 4
	app:set_state("slate_thread_prs", { a1 = { items = { older, merged, draft }, hidden = {} } })
	app:frames(30)
	expect(app:tree(card)).to_contain("Open PR #42")
	expect(app:tree(card)).to_contain("+2")
	app:click(card)
	app:frames(30)
	if not app:has("#panel-empty") then
		app:click('#titlebar >> role:button "Panel"')
		app:frames(40)
	end
	expect(app:tree("#panel-home-info")).to_contain("Change 43")
	app:click('role:button "Unlink acme/atlas#42"')
	app:frames(30)
	expect(app:tree(card)).to_contain("Open PR #15")
	expect(app:tree(card)).to_contain("+1")
	expect(app:tree("#panel-home-info")).never.to_contain("Change 42")
	app:click('role:button "Unlink acme/atlas#15"')
	app:frames(30)
	expect(app:tree(card)).to_contain("Open PR #43")
	expect(app:error()).to_be(nil)
end)

test("Thread PRs keep an existing single link through migration and explicit re-link", function()
	local app = open()
	app:set_state("slate_thread_prs", { s2 = pr(43, "merged") })
	app:frames(20)
	show(app, { exec("different-branch", "gh pr create", url(11), 0) })
	expect(#items(app)).to_be(2)
	expect(items(app)[1].number).to_be(43)
	expect(items(app)[2].number).to_be(11)
end)

test("Thread PRs bind delayed verification to the original chat", function()
	local app = open()
	show(app, { exec("slow", "gh pr create", url(77), 0) })
	app:command("go_s1")
	app:frames(40)
	app:command("deliver_pr")
	app:frames(40)
	expect(items(app)[1].number).to_be(77)
	expect((app:state("slate_thread_prs") :: any).s1).to_be_nil()
	expect(app:error()).to_be(nil)
end)

test("Thread PRs follow a new branch PR and refresh a background chat on completion", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1200, 960)
	app:frames(35)
	local card = SIDE .. ' >> role:button "Fix the build"'
	app:set_state("slate_thread_prs", { a1 = pr(43, "merged") })
	app:frames(20)
	local opened = pr(12)
	opened.head = "fix/build"
	app:set_state("plugin.github-slate.github", { a1 = opened })
	app:frames(35)
	expect(app:tree(card)).to_contain("Open PR #12")
	expect(app:tree(card)).to_contain("+1")
	app:set_state("pr_test_states", { ["12"] = "MERGED" })
	app:command("finish")
	app:frames(40)
	local entries = (app:state("slate_thread_prs") :: any).a1.items
	expect(#entries).to_be(2)
	expect(entries[2].state).to_be("merged")
	expect(app:error()).to_be(nil)
end)

test("Thread PRs do not resurrect a link if refresh finishes after unlink", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1200, 940)
	app:frames(25)
	local card = SIDE .. ' >> role:button "Fix the build"'
	app:set_state("slate_thread_prs", { a1 = pr(77) })
	app:frames(20)
	app:command("finish")
	app:frames(20)
	expect(app:state("test_pr_asked")).to_be(1)
	app:right_click(card)
	app:frames(20)
	app:click('"Unlink PR #77"')
	app:frames(25)
	app:command("deliver_pr")
	app:frames(25)
	expect(app:tree(card)).never.to_contain("Open PR #77")
	expect(#(app:state("slate_thread_prs") :: any).a1.items).to_be(0)
end)

test("Thread PRs prefer the tip of an open chain even when the base was added later", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1200, 940)
	app:frames(25)
	local base, tip = pr(11), pr(12)
	base.head, base.base, base.order = "feature", "main", 3
	tip.head, tip.base, tip.order = "next", "feature", 2
	app:set_state("slate_thread_prs", { a1 = { items = { tip, base }, hidden = {} } })
	app:frames(25)
	expect(app:tree(SIDE)).to_contain("Open PR #12")
end)

test("Thread PRs let the sidebar count open an older link", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1400, 900)
	app:frames(35)
	app:set_state("plugins.settings", { { plugin = "github-slate", name = "GitHub (Slate)", settings = {}, values = { open_pr_links = true } } })
	app:set_state("slate_thread_prs", { a1 = { items = { pr(43, "merged"), pr(44) }, hidden = {} } })
	app:frames(30)
	app:click('role:button "Show linked pull requests"')
	app:frames(30)
	expect(app:tree()).to_contain("Change 43")
	app:click('role:menuitem "#43  Change 43"')
	app:frames(45)
	expect(app:has('#panel-strip >> role:tab "#43"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Thread PRs bind commands from a side chat to that chat only", function()
	local app = mount("slate_pr_lanes.luau")
	app:resize(1200, 900)
	app:frames(30)
	app:click('#session-lanes >> role:button "Open side chat Looking at the tests"')
	app:frames(35)
	app:set_state("chat.lane.tab1.messages", {
		{ id = "a", role = "assistant", text = "Done", tools = { exec("c", "gh pr create", url(28), 0) } },
	})
	app:frames(30)
	local saved = app:state("slate_thread_prs") :: any
	expect(saved["side-a"].items[1].number).to_be(28)
	expect(saved["chat-1"]).to_be_nil()
	expect(app:error()).to_be(nil)
end)

test("Thread PRs keep a newer request if an older one finishes last", function()
	local app = open()
	show(app, { exec("slow", "gh pr create", url(77), 0), exec("newer", "gh pr create", url(88), 0) })
	app:command("deliver_pr")
	app:frames(20)
	local linked = items(app)
	expect(#linked).to_be(2)
	expect(linked[1].number).to_be(88)
	expect(linked[1].order > linked[2].order).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Thread PRs read only a chat's newest replies when its history lands after them", function()
	local app = open()
	local s = table.clone(app:state("chat.session") :: any)
	s.running = false
	app:set_state("chat.session", s)
	app:set_state("slate_thread_prs", { s2 = { items = { pr(12) }, hidden = {} } })
	app:frames(20)
	local function reply(i: number, command: string, output: string): any
		return { id = `r{i}`, role = "assistant", text = "Done", streaming = false, tools = { exec(`t{i}`, command, output, 0) } }
	end
	local tail = { reply(59, "gh pr merge 12", "merged"), reply(60, "ls", "") }
	app:set_state("chat.messages", tail)
	app:frames(30)
	local asked = app:state("test_pr_asked")
	local all = {}
	for i = 1, 58 do
		-- An old reply far up opened one that isn't linked any more.
		table.insert(all, reply(i, if i == 5 then "gh pr create" else "gh pr edit 12", if i == 5 then url(91) else ""))
	end
	table.insert(all, tail[1])
	table.insert(all, tail[2])
	app:set_state("chat.messages", all)
	app:frames(40)
	expect(#items(app)).to_be(1)
	expect(app:state("test_pr_asked")).to_be(asked)
	-- A new command afterwards still counts.
	table.insert(all, reply(61, "gh pr create", url(41)))
	app:set_state("chat.messages", all)
	app:frames(30)
	expect(#items(app)).to_be(2)
	expect(app:error()).to_be(nil)
end)

test("Thread PRs ask for several links at once when a turn ends", function()
	local app = mount("slate_pr_shell.luau")
	app:resize(1200, 900)
	app:frames(35)
	app:set_state("plugins.settings", { { plugin = "github-slate", name = "GitHub (Slate)", settings = {}, values = {} } })
	app:set_state("slate_thread_prs", { a1 = { items = { pr(12), pr(13), pr(14) }, hidden = {} } })
	app:frames(20)
	local batches, asked = app:state("test_pr_batches") :: number, app:state("test_pr_asked") :: number
	app:set_state("pr_test_states", { ["13"] = "MERGED" })
	app:command("finish")
	app:frames(40)
	expect(app:state("test_pr_asked")).to_be(asked + 3)
	expect(app:state("test_pr_batches")).to_be(batches + 1)
	expect((app:state("slate_thread_prs") :: any).a1.items[2].state).to_be("merged")
	expect(app:error()).to_be(nil)
end)
