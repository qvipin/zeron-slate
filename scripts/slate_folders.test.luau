local SIDE = "#shell-sidebar"
local function open()
	local app = mount("slate_folders_fixture.luau")
	app:resize(1200,960)
	app:frames(40)
	app:command("folders")
	app:set_state("slate_group_meta",{docs={pin=1}})
	app:frames(50)
	expect(app:error()).to_be_nil()
	return app
end

local function selector(name)
	return `{SIDE} >> role:button "{name}"`
end

local function box(tree, match)
	local x,y,w,h = tree:match(match .. " (%d+),(%d+) (%d+)x(%d+)")
	return {x=tonumber(x), y=tonumber(y), w=tonumber(w), h=tonumber(h)}
end

local function row(app,name)
	return box(app:tree(selector(name)), 'button "' .. name .. '"')
end

local function gap(app,a,b)
	local before = row(app,a)
	return row(app,b).y - before.y - before.h
end

test("Slate folders use the chat gap at every boundary and in all card densities",function()
	local app = open()
	for _, density in {"folders","full","all"} do
		app:set_state("slate_card_density",density)
		app:frames(45)
		local spacing = gap(app,"Fix the build","Tidy the tests")
		expect(spacing).to_be(2)
		expect(gap(app,"Tidy the tests","Docs")).to_be(spacing)
		expect(gap(app,"Docs","Write the docs")).to_be(spacing)
		expect(gap(app,"Write the docs","Ship the release")).to_be(spacing)
		expect(gap(app,"Ship the release","Review")).to_be(spacing)
		expect(gap(app,"Review","Answer the review")).to_be(spacing)
	end
	app:click(selector("Docs"))
	app:frames(50)
	expect(gap(app,"Docs","Review")).to_be(2)
	expect(app:error()).to_be_nil()
end)

test("Slate folders share pin, action and tile columns with chats",function()
	local app = open()
	local function pin(name)
		local x = app:tree(selector(name)):match("img (%d+),%d+ 12x12")
		return tonumber(x) + 6
	end
	for _, density in {"folders","all"} do
		app:set_state("slate_card_density",density)
		app:frames(45)
		expect(pin("Docs")).to_be(pin("Fix the build"))
		expect(pin("Docs")).to_be(pin("Tidy the tests"))
		local folder = app:tree(selector("Docs"))
		local glyph = tonumber(folder:match("img (%d+),%d+ 18x18"))
		local icon = box(app:tree(selector("Fix the build")), 'button "Change icon for Atlas"')
		expect(glyph + 9).to_be(icon.x + icon.w / 2)
	end
	local center = pin("Docs")
	app:hover(selector("Docs"))
	app:frames(25)
	local header = app:tree(selector("Docs"))
	local plus = box(header,'button "New chat in group"')
	local dots = box(header,'button "Section options"')
	expect(plus.x + plus.w / 2).to_be(center)
	expect(plus.y).to_be(dots.y)
	expect(plus.y + plus.h / 2).to_be(row(app,"Docs").y + row(app,"Docs").h / 2)
	expect(app:error()).to_be_nil()
end)
