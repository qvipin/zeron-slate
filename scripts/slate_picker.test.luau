local function open(model: string): any
	local app = mount("chat_fixture.luau")
	app:resize(900, 760)
	app:frames(30)
	app:set_state("private_text_hidden", false)
	app:set_state("chat.catalog", {
		state = "ready",
		complete = true,
		harnesses = {
			{ id = "claude-code", label = "Claude", mark = "claude" },
			{ id = "codex", label = "Codex", mark = "openai" },
			{ id = "pi", label = "Pi", mark = "pi" },
		},
		models = {
			{ value = "sonnet", label = "Sonnet", harness = "claude-code" },
			{ value = "opus", label = "Opus", harness = "claude-code", default = true, options = {
				{ id = "contextWindow", label = "Context Window", default = "1m", choices = {
					{ id = "200k", label = "200K" }, { id = "1m", label = "1M" },
				} },
			} },
			{ value = "gpt", label = "GPT", harness = "codex" },
		},
	})
	app:set_state("agents.on_device", { [""] = {
		["claude-code"] = {
			{ id = "work", email = "work@example.test", active = true, can_switch = true, windows = { { label = "Week", used = 0.76 } } },
		},
		codex = {
			{ id = "one", email = "one@example.test", active = true, can_switch = true, windows = { { label = "Week", used = 0.15 } } },
			{ id = "two", email = "two@example.test", active = false, can_switch = true, windows = {} },
		},
	} })
	app:set_state("chat_model", model)
	app:frames(10)
	app:click('role:button "Model"')
	app:frames(20)
	app:click(".folded")
	app:frames(20)
	return app
end

test("Slate picker tabs show the right usage and route account switches without switching chat models", function()
	local app = open("opus")
	expect(app:tree("#model-picker-account")).to_contain("24% left")
	expect(app:has('role:button "Context Window"')).to_be(true)
	app:click('role:tab "Codex"')
	app:frames(2)
	expect(app:tree("#model-picker-account")).to_contain("one@example.test")
	expect(app:tree("#model-picker-account")).to_contain("85% left")
	expect(app:has('role:button "Context Window"')).to_be(false)
	app:click("#model-picker-account")
	app:frames(25)
	app:click('~"two@example.test"')
	app:frames(20)
	expect(app:state("calls")).to_contain("switch_on::codex:two")
	expect(app:state("chat_model")).to_be("opus")
	expect(app:error()).to_be(nil)
end)

test("Slate picker previews the default model and drops stale rows on empty tabs", function()
	local app = open("gpt")
	app:click('role:tab "Claude"')
	app:frames(2)
	expect(app:tree("#model-picker-account")).to_contain("work@example.test")
	expect(app:has('role:button "Context Window" >> ~"1M"')).to_be(true)
	app:click('role:tab "Pi"')
	app:frames(2)
	expect(app:has("#model-picker-account")).to_be(false)
	expect(app:has('role:button "Context Window"')).to_be(false)
	app:key("Escape")
	app:frames(20)
	expect(app:state("chat_model")).to_be("gpt")
	expect(app:tree("#model-picker-account")).to_contain("one@example.test")
	expect(app:error()).to_be(nil)
end)

test("Slate picker context edits wait for an explicit model selection", function()
	local app = open("gpt")
	app:click('role:tab "Claude"')
	app:frames(15)
	app:click('role:button "Context Window"')
	app:frames(20)
	app:click('role:option ~"200K"')
	app:frames(20)
	expect(app:state("chat_model")).to_be("gpt")
	expect((app:state("chat_options") or {}).contextWindow).to_be(nil)
	expect(app:has('role:button "Context Window" >> ~"200K"')).to_be(true)
	app:click('role:option ~"Opus"')
	app:frames(20)
	expect(app:state("chat_model")).to_be("opus")
	expect((app:state("chat_options") or {}).contextWindow).to_be("200k")
	expect(app:error()).to_be(nil)
end)

test("Slate picker discards preview edits when switching tabs or choosing another model", function()
	local app = open("gpt")
	app:click('role:tab "Claude"')
	app:frames(15)
	app:click('role:button "Context Window"')
	app:frames(20)
	app:click('role:option ~"200K"')
	app:frames(20)
	app:click('role:tab "Codex"')
	app:frames(10)
	app:click('role:tab "Claude"')
	app:frames(10)
	expect(app:has('role:button "Context Window" >> ~"1M"')).to_be(true)
	app:click('role:option ~"Sonnet"')
	app:frames(20)
	expect(app:state("chat_model")).to_be("sonnet")
	expect(app:has('role:button "Context Window"')).to_be(false)
	expect((app:state("chat_options") or {}).contextWindow).to_be(nil)
	expect(app:error()).to_be(nil)
end)

test("Slate picker can refresh the local catalog without relaunching Zeron", function()
	local app = mount("shell_fixture.luau")
	app:resize(1200, 800)
	app:frames(30)
	app:set_state("settings_stub_calls", {})
	app:command("shell.refresh_models")
	app:frames(10)
	local calls = app:state("settings_stub_calls") :: { string }
	expect(calls).to_contain("chat.catalog")
	expect(calls).never.to_contain("app.relaunch")
	expect(app:error()).to_be(nil)
end)

local function box(app: any, target: string): (number, number, number, number)
	local line = app:tree(target):match("[^\n]+") or ""
	local x, y, w, h = line:match("(%-?[%d%.]+),(%-?[%d%.]+) ([%d%.]+)x([%d%.]+)")
	return tonumber(x) or -1, tonumber(y) or -1, tonumber(w) or -1, tonumber(h) or -1
end

test("Slate picker keeps its size on every frame as its tabs turn", function()
	local app = open("opus")
	local function size(): string
		local _, y, w, h = box(app, "role:dialog")
		return `{y} {w}x{h}`
	end
	local held = size()
	local _, above = box(app, 'role:tab "Codex"')
	-- Claude has an account and a context window, Codex an account, Pi
	-- neither: each turn's rows go to the list, and come back from it.
	for _, id in { "Codex", "Pi", "Claude", "Pi", "Codex", "Claude" } do
		app:click(`role:tab "{id}"`)
		for frame = 1, 30 do
			app:frames(1)
			expect(`{id} {frame}: {size()}`).to_be(`{id} {frame}: {held}`)
		end
	end
	local _, back = box(app, 'role:tab "Codex"')
	expect(back).to_be(above)
	expect(app:error()).to_be(nil)
end)

test("Slate picker's rows change over in the frame its tab is pressed", function()
	local app = open("opus")
	for _, turn in { { "Codex", "GPT", "Opus" }, { "Claude", "Opus", "GPT" } } do
		app:click(`role:tab "{turn[1]}"`)
		for frame = 0, 16 do
			expect(`{turn[1]} {frame}: {app:has(`role:option ~"{turn[2]}"`)} {app:has(`role:option ~"{turn[3]}"`)}`).to_be(`{turn[1]} {frame}: true false`)
			app:frames(1)
		end
	end
	expect(app:error()).to_be(nil)
end)

test("Slate picker's list doesn't stay lit while the pointer is on the rows under it", function()
	local app = open("opus")
	app:hover('role:option ~"Sonnet"')
	app:frames(2)
	expect(app:has('role:option ~"Sonnet" >> role:button "Star"')).to_be(true)
	app:hover('role:button "Context Window"')
	app:frames(2)
	expect(app:has('role:option >> role:button "Star"')).to_be(false)
	-- Enter lights the row it would take before it takes it.
	app:key("enter")
	app:frames(2)
	expect(app:has('role:option ~"Sonnet" >> role:button "Star"')).to_be(true)
	expect(app:has("role:dialog")).to_be(true)
	app:hover('role:option ~"Opus"')
	app:frames(2)
	expect(app:has('role:option ~"Opus" >> role:button "Star"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate picker keeps its size where the chat's own agent has no rows", function()
	local app = open("opus")
	app:set_state("chat.catalog", {
		state = "ready",
		complete = true,
		harnesses = {
			{ id = "claude-code", label = "Claude", mark = "claude" },
			{ id = "pi", label = "Pi", mark = "pi" },
		},
		models = {
			{ value = "opus", label = "Opus", harness = "claude-code" },
			{ value = "local", label = "Local", harness = "pi", efforts = { { value = "low", label = "Low" }, { value = "high", label = "High" } } },
		},
	})
	app:click('role:tab "Pi"')
	app:frames(20)
	app:click('role:option ~"Local"')
	app:frames(20)
	app:click(".folded")
	app:frames(20)
	local function height(): number
		local _, _, _, h = box(app, "role:dialog")
		return h
	end
	local held = height()
	app:click('role:tab "Claude"')
	app:frames(30)
	expect(app:has("#model-picker-account")).to_be(true)
	expect(height()).to_be(held)
	for _ = 1, 2 do
		app:click('role:tab "Pi"')
		app:frames(30)
		expect(app:has("#model-picker-account")).to_be(false)
		expect(height()).to_be(held)
		app:click('role:tab "Claude"')
		app:frames(30)
		expect(app:has("#model-picker-account")).to_be(true)
		expect(height()).to_be(held)
	end
	expect(app:error()).to_be(nil)
end)

test("Slate picker's line glides under the tab shown", function()
	local app = open("opus")
	local function off(id: string): number
		local tx, _, tw = box(app, `role:tab "{id}"`)
		local lx, _, lw = box(app, "#model-picker-underline")
		return (lx + lw / 2) - (tx + tw / 2)
	end
	expect(off("Claude")).to_be(0)
	app:click('role:tab "Pi"')
	app:frames(3)
	local between = off("Pi")
	expect(between < 0 and between > -68).to_be(true)
	app:frames(60)
	expect(math.abs(off("Pi")) < 0.01).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate picker refreshes models from the panel and stays where it was", function()
	local app = open("gpt")
	app:click('role:tab "Claude"')
	app:frames(20)
	local catalog = table.clone(app:state("chat.catalog") :: any)
	app:click("#model-picker-refresh")
	app:frames(5)
	expect(app:has('role:button "Refreshing models…"')).to_be(true)
	-- Each agent's models as they come, the last of them settling it.
	catalog.complete = false
	app:set_state("chat.catalog", catalog)
	app:frames(80)
	expect(app:has('role:button "Refreshing models…"')).to_be(true)
	catalog.models = table.clone(catalog.models)
	table.insert(catalog.models, { value = "fable", label = "Fable", harness = "claude-code" })
	catalog.complete = true
	app:set_state("chat.catalog", catalog)
	app:frames(5)
	expect(app:has('role:button "Refresh models"')).to_be(true)
	expect(app:has('role:option ~"Fable"')).to_be(true)
	expect(app:state("chat_model")).to_be("gpt")
	expect(app:error()).to_be(nil)
end)

test("Slate picker offers no refresh for another device's models", function()
	local app = open("opus")
	expect(app:has("#model-picker-refresh")).to_be(true)
	local catalog = table.clone(app:state("chat.catalog") :: any)
	catalog.device = "studio"
	app:set_state("chat.catalog", catalog)
	app:frames(5)
	expect(app:has("#model-picker-refresh")).to_be(false)
	expect(app:error()).to_be(nil)
end)

test("Slate picker's tabs turn at once with reduced motion", function()
	local app = open("opus")
	app:set_state("motion_reduce", true)
	app:frames(5)
	app:key("Escape")
	app:frames(20)
	app:key("Escape")
	app:frames(20)
	app:click('role:button "Model"')
	app:frames(20)
	app:click(".folded")
	app:frames(20)
	local _, _, _, held = box(app, "role:dialog")
	local _, own = box(app, "#model-picker-own")
	app:click('role:tab "Codex"')
	app:frames(2)
	local tx = box(app, 'role:tab "Codex"')
	local lx = box(app, "#model-picker-underline")
	expect(lx).to_be(tx + 8)
	local _, moved, _, tall = box(app, "#model-picker-own")
	expect(moved).to_be(own + 30)
	expect(tall).to_be(28)
	local _, _, _, now = box(app, "role:dialog")
	expect(now).to_be(held)
	app:set_state("motion_reduce", false)
	expect(app:error()).to_be(nil)
end)

local ON_DEVICE = {
	["claude-code"] = {
		{ id = "work", email = "work@example.test", plan = "Team", active = true, can_switch = true, windows = { { label = "Session", used = 0.19 }, { label = "Week", used = 0.79 } } },
	},
	codex = {
		{ id = "one", email = "one@example.test", plan = "Plus", active = true, can_switch = true, windows = { { label = "Week", used = 0.15 } } },
		{ id = "two", email = "two@example.test", plan = "Pro", active = false, can_switch = true, windows = { { label = "Week", used = 0.4 } } },
	},
}

local function hidden(claude: any?): any
	local app = open("opus")
	local on = table.clone(ON_DEVICE) :: any
	on["claude-code"] = claude or on["claude-code"]
	app:set_state("agents.on_device", { [""] = on })
	app:set_state("private_text_hidden", true)
	app:frames(20)
	return app
end

local function tells(app: any, text: string): boolean
	return app:tree():find(text, 1, true) ~= nil
end

local TIP = 'role:dialog "Tooltip"'

local function tooltip(app: any): string
	return if app:wait(TIP, { timeout_ms = 3000 }) then app:tree(TIP) else ""
end

local EMAIL = '#model-picker-account >> role:switch "Show email"'

test("Slate picker's only account is a line to read, with no menu to open", function()
	local app = hidden()
	expect(app:has("#model-picker-account")).to_be(true)
	expect(app:has('role:button "Account"')).to_be(false)
	app:click('#model-picker-account >> ~"Account"')
	app:frames(30)
	expect(app:has('role:listbox "Account"')).to_be(false)
	expect(tells(app, "Team · Session 81% left")).to_be(false)
	app:hover('#model-picker-account >> ~"21% left"')
	expect(tooltip(app)).to_contain("Team · Session 81% left · Week 21% left")
	-- A second account is something to pick, and brings the menu back.
	app:click('role:tab "Codex"')
	app:frames(30)
	expect(app:has('role:button "Account"')).to_be(true)
	app:click("#model-picker-account")
	app:frames(30)
	expect(app:has('role:listbox "Account"')).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate picker's only account ends its line where the chevrons under it end", function()
	local app = hidden()
	local function right(target: string): number
		local x, _, w = box(app, target)
		return x + w
	end
	-- A chevron's ink stops 4.5 short of its box (measured on a render).
	local ink = right('role:button "Context Window" >> role:img') - 4.5
	expect(math.abs(right('#model-picker-account >> ~"21% left"') - ink) <= 1).to_be(true)
	local _, _, _, own = box(app, "#model-picker-account")
	local _, _, _, other = box(app, 'role:button "Context Window"')
	expect(own).to_be(other)
	expect(app:error()).to_be(nil)
end)

test("Slate shows a blurred address under a resting pointer, and blurs it again after", function()
	local app = hidden()
	local x, y, w, h = box(app, EMAIL)
	expect(tells(app, "work@example.test")).to_be(false)
	app:hover('role:tab "Pi"')
	app:frames(5)
	app:hover(EMAIL)
	app:frames(4)
	expect(tells(app, "work@example.test")).to_be(false)
	app:frames(20)
	expect(tells(app, "work@example.test")).to_be(true)
	-- It fits: no tooltip, saying the same again over the row above.
	app:frames(90)
	expect(app:has(TIP)).to_be(false)
	-- (Its width is the address's own too, but not in a test's plain letters.)
	local x2, y2, w2, h2 = box(app, EMAIL)
	expect(`{x2 + w2} {y2} {h2}`).to_be(`{x + w} {y} {h}`)
	app:hover('role:tab "Pi"')
	app:frames(20)
	expect(tells(app, "work@example.test")).to_be(false)
	-- Blurred again it's what it was at rest, and there to stay.
	local after = app:tree(EMAIL)
	expect(after).to_contain("@")
	app:frames(60)
	expect(app:tree(EMAIL)).to_be(after)
	expect(app:error()).to_be(nil)
end)

test("Slate's address passed over quickly shows nothing, and one left half clear blurs again", function()
	local app = hidden()
	app:hover(EMAIL)
	app:frames(3)
	app:hover('role:tab "Pi"')
	app:frames(30)
	expect(tells(app, "work@example.test")).to_be(false)
	for _ = 1, 3 do
		app:hover(EMAIL)
		app:frames(9)
		expect(tells(app, "work@example.test")).to_be(true)
		app:hover('role:tab "Pi"')
		app:frames(3)
	end
	app:frames(20)
	expect(tells(app, "work@example.test")).to_be(false)
	expect(app:tree(EMAIL)).to_contain("@")
	expect(app:error()).to_be(nil)
end)

test("Slate shows an address that fits without a tooltip, whatever the text size", function()
	for _, size in { 12.5, 13, 14 } do
		local app = hidden()
		app:set_state("text_size", size)
		app:frames(10)
		app:hover(EMAIL)
		app:frames(110)
		expect(`{size} {tells(app, "work@example.test")} {app:has(TIP)}`).to_be(`{size} true false`)
		expect(app:error()).to_be(nil)
	end
end)

test("Slate gives a shown address too long for its row whole, in a tooltip", function()
	local long = "a.rather.long.address.indeed@example.test"
	local app = hidden({ { id = "work", email = long, plan = "Team", active = true, can_switch = true, windows = {} } })
	app:hover(EMAIL)
	expect(tooltip(app)).to_contain(long)
	app:hover('role:tab "Pi"')
	app:frames(60)
	expect(tells(app, long)).to_be(false)
	expect(app:error()).to_be(nil)
end)

test("Slate keeps a clicked address shown until it's clicked again", function()
	local app = hidden()
	app:click(EMAIL)
	app:frames(10)
	expect(tells(app, "work@example.test")).to_be(true)
	app:hover('role:tab "Pi"')
	app:frames(30)
	expect(tells(app, "work@example.test")).to_be(true)
	app:click(EMAIL)
	app:frames(30)
	expect(tells(app, "work@example.test")).to_be(false)
	expect(app:error()).to_be(nil)
end)

test("Slate blurs the next tab's address, whatever was shown on the last", function()
	local app = hidden()
	app:set_state("agents.on_device", { [""] = {
		["claude-code"] = ON_DEVICE["claude-code"],
		codex = { ON_DEVICE.codex[1] },
	} })
	app:frames(10)
	app:click(EMAIL)
	app:frames(20)
	expect(tells(app, "work@example.test")).to_be(true)
	app:click('role:tab "Codex"')
	for _ = 1, 30 do
		app:frames(1)
		expect(tells(app, "one@example.test")).to_be(false)
	end
	expect(app:tree("#model-picker-account")).to_contain("85% left")
	app:click('role:tab "Claude"')
	app:frames(30)
	expect(tells(app, "work@example.test")).to_be(false)
	expect(app:error()).to_be(nil)
end)

test("Slate's blurred addresses in the account menu show under the pointer, and a press still chooses", function()
	local app = hidden()
	app:click('role:tab "Codex"')
	app:frames(30)
	app:click("#model-picker-account")
	app:hover('role:tab "Pi"')
	app:frames(30)
	expect(tells(app, "two@example.test")).to_be(false)
	expect(app:has('role:switch "Show email"')).to_be(false)
	app:hover('role:option ~"Pro" >> ~"@"')
	app:frames(20)
	expect(tells(app, "two@example.test")).to_be(true)
	expect(tells(app, "one@example.test")).to_be(false)
	app:click('~"two@example.test"')
	app:frames(30)
	expect(app:state("calls")).to_contain("switch_on::codex:two")
	expect(app:error()).to_be(nil)
end)

test("Slate picker says what's wrong with its only account without a menu", function()
	local app = hidden({ { id = "work", email = "work@example.test", plan = "Team", active = true, can_switch = true, error = "Couldn't read usage", windows = {} } })
	expect(app:has('role:button "Account"')).to_be(false)
	expect(app:tree("#model-picker-account")).never.to_contain("% left")
	app:hover("#model-picker-account-trouble")
	expect(tooltip(app)).to_contain("Team · Couldn't read usage")
	expect(app:error()).to_be(nil)
end)

test("Slate picker keeps the menu for an only account that isn't in use", function()
	local app = hidden({ { id = "work", email = "work@example.test", plan = "Team", active = false, can_switch = true, windows = {} } })
	expect(app:has('role:button "Account"')).to_be(true)
	app:click("#model-picker-account")
	app:frames(30)
	expect(app:has('role:listbox "Account"')).to_be(true)
	expect(app:error()).to_be(nil)
end)
