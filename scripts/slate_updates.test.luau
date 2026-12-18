local function items(n: number): { any }
	local rows = {}
	for i = 1, n do
		table.insert(rows, {
			id = `here:agent-{i}`, device = "here", device_name = "here", here = true,
			kind = "agent", harness = `agent-{i}`, name = `Agent {i}`, mark = "grok",
			phase = "available", installed = `1.{i}`, latest = "2.0", connected = true,
			action = "update", active = false,
		})
	end
	return rows
end

local function review(n: number): any
	local app = mount("updates_fixture.luau")
	app:resize(860, 700)
	app:set_state("updates", { rows = items(n) })
	app:frames(20)
	app:click("#updates-button")
	app:frames(20)
	app:click("#updates-all")
	app:frames(40)
	expect(app:error()).to_be_nil()
	return app
end

local function bounds(app: any, selector: string)
	local x, y, w, h = app:tree(selector):match(" (%-?%d+),(%-?%d+) (%d+)x(%d+)")
	return { x = tonumber(x) :: number, y = tonumber(y) :: number, w = tonumber(w) :: number, h = tonumber(h) :: number }
end

test("Slate updates fit two rows, with counts and actions aligned", function()
	local app = review(2)
	local title = bounds(app, 'role:heading "Update all?"')
	local count = bounds(app, 'role:text "2 updates"')
	local version = bounds(app, '#updates-review >> "1.2 → 2.0"')
	local skip = bounds(app, 'role:button "Skip all"')
	local cancel = bounds(app, 'role:button "Cancel"')
	expect(title.y).to_be(count.y)
	expect(count.x + count.w).to_be(version.x + version.w)
	expect(skip.x + skip.w < cancel.x - 24).to_be(true)
	expect(skip.y).to_be(cancel.y)
	expect(bounds(app, "#updates-review").h < 120).to_be(true)
	expect(app:has("#updates-review-scroll")).to_be(false)
end)

test("Slate updates grow to six rows, then scroll without moving the actions", function()
	local app = review(6)
	local cancel = 'role:button "Cancel"'
	local bottom = bounds(app, cancel).y
	expect(app:has("#updates-review-scroll")).to_be(false)
	app:set_state("updates", { rows = items(12) })
	app:frames(40)
	expect(app:has("#updates-review-scroll")).to_be(true)
	expect(bounds(app, cancel).y).to_be(bottom)
	app:scroll("#updates-review-scroll", 800)
	app:frames(35)
	expect(bounds(app, '#updates-review >> "Agent 12"').y < bottom).to_be(true)
	app:set_state("updates", { rows = items(2) })
	app:frames(40)
	expect(app:has("#updates-review-scroll")).to_be(false)
	expect(bounds(app, cancel).y < bottom).to_be(true)
	expect(app:error()).to_be_nil()
end)
