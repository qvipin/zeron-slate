test("Slate panel centers its contents below the strip and scrolls from the top on overflow", function()
	local app = mount("panel_home_fixture.luau")
	local function span(selector: string): (number, number)
		local y, h = app:tree(selector):match(" %-?%d+,(%-?%d+) %d+x(%d+)")
		return tonumber(y) :: number, tonumber(h) :: number
	end
	local function check(overflow: boolean)
		app:frames(45)
		expect(app:error()).to_be_nil()
		local y, height = span("#panel-empty")
		local top, content = span("#panel-home-block")
		expect(content > height).to_be(overflow)
		if overflow then
			expect(top).to_be(y)
		else
			expect(math.abs((top - y) - (y + height - top - content)) <= 1).to_be(true)
		end
	end
	app:resize(964, 1190)
	check(false)
	app:click("#panel-home-subagents-head")
	check(false)
	app:click("#panel-home-subagents-head")
	app:command("many")
	check(false)
	app:resize(964, 510)
	check(true)
	app:scroll("#panel-empty", 5000)
	app:frames(40)
	local y, height = span("#panel-empty")
	local top, content = span("#panel-home-block")
	expect(math.abs(top + content - y - height) <= 1).to_be(true)
end)
