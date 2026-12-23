local function flip(app: any, mode: string)
	app:set_state("slate_usage_display", mode)
	app:frames(30)
end

test("Slate usage settings switch and search", function()
	local app = mount("shell_fixture.luau")
	app:resize(1200, 900)
	app:frames(30)
	app:command("settings_stub.sign_in")
	app:command("shell.settings")
	app:frames(30)
	expect(app:state("slate_usage_display")).to_be("left")
	app:click('#settings-usage-display >> "Used"')
	app:frames(20)
	expect(app:state("slate_usage_display")).to_be("used")
	app:click('#settings-usage-display >> "Left"')
	app:frames(20)
	expect(app:state("slate_usage_display")).to_be("left")
	app:type("#settings-search", "usage left")
	app:frames(10)
	expect(app:has('#settings-search-results >> "Usage display"')).to_be(true)
end)

test("Slate usage provider meters", function()
	local app = mount("provider_groups_fixture.luau")
	app:resize(900, 2600)
	app:frames(30)
	local row = "#account-row-o1"
	expect(app:tree(row)).to_contain("80% left")
	expect(app:tree(row)).to_contain("60% left")
	expect(app:tree(row)).to_contain("Week left, 60%")
	flip(app, "used")
	expect(app:tree(row)).to_contain("20% used")
	expect(app:tree(row)).to_contain("40% used")
	expect(app:tree(row)).to_contain("Week used, 40%")
end)

test("Slate usage model and window percentages", function()
	local app = mount("chat_fixture.luau")
	app:resize(900, 700)
	app:frames(30)
	app:set_state("agents.on_device", { [""] = { ["claude-code"] = {
		{ id = "a1", email = "one@example.test", plan = "Max", active = true, can_switch = true, windows = { { label = "5h", used = 0.3456 }, { label = "Week", used = 0.12 } } },
		{ id = "a2", email = "two@example.test", plan = "Pro", active = false, can_switch = true, windows = { { label = "5h", used = 0 }, { label = "Week", used = 1 } } },
	} } })
	app:frames(10)
	app:click('role:button "Model"')
	app:frames(30)
	expect(app:tree("#model-picker-account")).to_contain("65.44% left")
	flip(app, "used")
	expect(app:tree("#model-picker-account")).to_contain("34.56% used")
	app:click("#model-picker-account")
	app:frames(30)
	expect(app:tree()).to_contain("5h 0% used · Week 100% used")
	flip(app, "left")
	expect(app:tree()).to_contain("5h 100% left · Week 0% left")
end)

test("Slate usage context counts and limits", function()
	local app = mount("composer_place_fixture.luau")
	app:resize(900, 360)
	app:frames(30)
	app:hover("#composer-context")
	app:wait("#composer-context-card", { timeout_ms = 1000 })
	app:frames(30)
	local card = "#composer-context-card"
	expect(app:tree(card)).to_contain("59.16% left")
	expect(app:tree(card)).to_contain("591,611 tokens remaining")
	flip(app, "used")
	expect(app:tree(card)).to_contain("40.84% used")
	expect(app:tree(card)).to_contain("408,389 tokens used")
	app:set_state("test_place_usage", { tokens = 101, window = 100 })
	app:frames(20)
	expect(app:tree(card)).to_contain("100% used")
	flip(app, "left")
	expect(app:tree(card)).to_contain("0% left")
	expect(app:tree(card)).to_contain("0 tokens remaining")
	app:set_state("test_place_usage", { window = 100 })
	app:frames(20)
	expect(app:tree(card)).to_contain("Waiting for context usage")
	expect(app:tree("#composer-context")).to_contain("Waiting for context usage")
	expect(app:tree(card)).never.to_contain("100% left")
	app:set_state("test_place_usage", { window = 100, tokens = 0 })
	app:frames(20)
	expect(app:tree(card)).to_contain("100% left")
end)

test("Slate usage sidebar and hover", function()
	local app = mount("shell_fixture.luau")
	app:resize(1200, 900)
	app:frames(30)
	app:command("settings_stub.sign_in")
	app:frames(30)
	app:set_state("agents.on_device", { [""] = { ["claude-code"] = {
		{ id = "a1", active = true, windows = { { label = "Session", used = 0.8 }, { label = "Week", used = 0.3456 } } },
	} } })
	app:frames(30)
	expect(app:has('"65.44% left"')).to_be(true)
	app:hover('"65.44% left"')
	app:wait('~"Session 20% left"', { timeout_ms = 1000 })
	expect(app:tree()).to_contain("Session 20% left · Week 65.44% left")
	flip(app, "used")
	expect(app:has('"34.56% used"')).to_be(true)
	expect(app:tree()).to_contain("Session 80% used · Week 34.56% used")
	expect(app:error()).to_be(nil)
end)

test("Slate usage side chat context follows the same mode", function()
	local app = mount("lanes_fixture.luau")
	app:resize(1200, 900)
	app:frames(30)
	app:click('#session-lanes >> role:button "Open side chat Looking at the tests"')
	app:frames(30)
	local ring = ".side-chat-tab >> #composer-context"
	expect(app:has('.side-chat-tab >> "Context left"')).to_be(true)
	app:hover(ring)
	app:wait("#composer-context-card", { timeout_ms = 1000 })
	app:frames(30)
	expect(app:tree("#composer-context-card")).to_contain("74% left")
	flip(app, "used")
	expect(app:has('.side-chat-tab >> "Context used"')).to_be(true)
	expect(app:tree("#composer-context-card")).to_contain("26% used")
	expect(app:error()).to_be(nil)
end)

test("Slate usage keeps three providers on one line at every sidebar size", function()
	local app = mount("shell_fixture.luau")
	app:resize(1050, 800)
	app:frames(30)
	app:command("settings_stub.sign_in")
	app:frames(30)
	local list, here = {}, {}
	for i, used in { 0.5234, 0.7654, 0.1234 } do
		local id = "agent" .. i
		table.insert(list, { id = id, name = id, enabled = true })
		here[id] = { { id = id, active = true, windows = { { label = "Week", used = used } } } }
	end
	app:set_state("agents", { state = "ready", list = list })
	app:set_state("agents.on_device", { [""] = here })
	for _, width in { 242, 272, 310, 400 } do
		app:set_state("shell_sidebar_width", width)
		app:frames(50)
		for _, mode in { "left", "used" } do
			flip(app, mode)
			local values = if mode == "left" then { "47.66%", "23.46%", "87.66%" } else { "52.34%", "76.54%", "12.34%" }
			-- (No room for decimals: whole numbers, inside the margin.)
			if not app:has(`~"{values[1]}"`) then
				expect(width <= 272).to_be(true)
				values = if mode == "left" then { "48%", "23%", "88%" } else { "52%", "77%", "12%" }
			end
			local y, edge = nil, 0
			for i, value in values do
				local line = app:tree(`~"{value}"`):match("[^\n]+") or ""
				local x, top, w = line:match(" (%d+),(%d+) (%d+)x%d+")
				expect(top).never.to_be_nil()
				y = y or top
				expect(top).to_be(y)
				expect(tonumber(x) > edge).to_be(true)
				edge = tonumber(x) + tonumber(w)
				expect(edge <= width - 11).to_be(true)
				if i == 3 then
					expect(line).to_contain(`{value} {mode}`)
				else
					expect(line).to_contain(`"{value}"`)
				end
			end
		end
	end
	expect(app:error()).to_be(nil)
end)

test("Slate usage shares its row evenly between any number of providers", function()
	local app = mount("shell_fixture.luau")
	app:resize(1050, 800)
	app:frames(30)
	app:command("settings_stub.sign_in")
	app:frames(30)
	flip(app, "used")
	local USED = { 0.89, 0.35, 0.07 }
	local function box(selector: string): (number, number)
		local x, w = app:tree(selector):match(" (%-?%d+),%-?%d+ (%d+)x%d+")
		return tonumber(x) :: number, tonumber(w) :: number
	end
	for _, width in { 242, 300, 400 } do
		app:set_state("shell_sidebar_width", width)
		for n = 1, 3 do
			local list, here = {}, {}
			for i = 1, n do
				local id = "agent" .. i
				table.insert(list, { id = id, name = id, enabled = true })
				here[id] = { { id = id, active = true, windows = { { label = "Week", used = USED[i] } } } }
			end
			app:set_state("agents", { state = "ready", list = list })
			app:set_state("agents.on_device", { [""] = here })
			app:frames(50)
			local bars, ends = {}, {}
			for i = 1, n do
				local percent = `{math.round(USED[i] * 100)}%`
				local said = if n < 3 or i == n then `"{percent} used"` else `"{percent}"`
				local x, w = box(said)
				ends[i] = { x, x + w }
				local meter = `role:status "Week used, {percent}"`
				if app:has(meter) then
					local bx, bw = box(meter)
					table.insert(bars, { bx, bw })
				end
			end
			-- The last word ends on the gear's edge.
			expect(math.abs(ends[n][2] - (width - 12)) <= 1).to_be(true)
			-- A bar each, or none; of one length, not a stub; and what's
			-- between two providers no more than their gap and a mark.
			expect(#bars == n or (#bars == 0 and n == 3 and width == 242)).to_be(true)
			for i, b in bars do
				expect(b[2] >= 14).to_be(true)
				expect(math.abs(b[2] - bars[1][2]) <= 1).to_be(true)
				if i > 1 then
					expect(b[1] - ends[i - 1][2] <= 12 + 16 + 5 + 1).to_be(true)
				end
			end
		end
	end
	expect(app:error()).to_be(nil)
end)

test("Slate usage keeps the workspace visible and context centered after a narrow resize", function()
	local app = mount("composer_place_fixture.luau")
	app:resize(900, 360)
	app:frames(40)
	local function bounds(sel: string): (number, number)
		local x, w = app:tree(sel):match(" (%-?%d+),%-?%d+ (%d+)x%d+")
		local start = tonumber(x) :: number
		return start, start + (tonumber(w) :: number)
	end
	for _, width in { 640, 264, 640 } do
		app:set_state("test_place_w", width)
		app:frames(50)
		local _, branch_end = bounds('role:button "Branch"')
		local model = bounds('role:button "Model"')
		local context, context_end = bounds("#composer-context")
		local send, send_end = bounds('role:button "Send message"')
		expect(branch_end <= model).to_be(true)
		expect(math.abs((context + context_end) - (send + send_end)) <= 1).to_be(true)
	end
	expect(app:error()).to_be(nil)
end)

test("Slate usage matches the shelf spacing and keeps the same clearance above the profile", function()
	local app = mount("shell_fixture.luau")
	app:resize(1100, 850)
	app:frames(35)
	app:command("settings_stub.sign_in")
	app:set_state("shell_star_banner_dismissed", true)
	app:set_state("slate_sidebar_usage", false)
	app:command("sleep_a3")
	app:frames(35)
	app:set_state("agents.on_device", { [""] = { ["claude-code"] = {
		{ id = "a1", active = true, windows = { { label = "Week", used = 0.63 } } },
	} } })
	app:frames(30)
	local function middle(selector: string): number
		local y, h = app:tree("#shell-sidebar >> " .. selector):match(" %d+,(%d+) %d+x(%d+)")
		return tonumber(y) + tonumber(h) / 2
	end
	local archived = 'role:button "Archived 1"'
	local profile = ".account-profile"
	local clearance = middle(profile) - middle(archived)
	for _, on in { true, false, true } do
		app:click('#shell-sidebar >> role:checkbox "Usage"')
		app:frames(35)
		expect(app:has('#shell-sidebar >> "37% left"')).to_be(on)
		local last = middle(archived)
		if on then
			local step = last - middle('role:button "Asleep 1"')
			expect(middle('"37% left"') - last).to_be(step)
			last = middle('"37% left"')
		end
		expect(middle(profile) - last).to_be(clearance)
	end
	expect(app:error()).to_be_nil()
end)
