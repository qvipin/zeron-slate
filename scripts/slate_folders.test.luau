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

test("Slate folders keep chat pins close to short and long timestamps", function()
	local app = open()
	local function check(name)
		local tree = app:tree(selector(name))
		local stamp = box(tree, 'text "%d+m"')
		local x = tonumber(tree:match("img (%d+),%d+ 12x12"))
		-- The corner keeps at least 16 points for its status and action.
		local edge = stamp.x + stamp.w
		expect(edge - math.max(16, stamp.w) - (x + 12)).to_be(2)
		return edge
	end
	for _, density in { "folders", "full", "all" } do
		app:set_state("slate_card_density", density)
		app:frames(40)
		expect(check("Fix the build")).to_be(check("Tidy the tests"))
	end
	expect(app:error()).to_be_nil()
end)

test("Slate folders put the pin in the menu position and align icons with chats",function()
	local app = open()
	local function pin(name)
		local x = app:tree(selector(name)):match("img (%d+),%d+ 12x12")
		return tonumber(x) + 6
	end
	for _, density in {"folders","all"} do
		app:set_state("slate_card_density",density)
		app:frames(45)
		local glyph = box(app:tree(selector("Docs") .. " >> .folder-open"), "img")
		local icon = box(app:tree(selector("Fix the build")), 'button "Change icon for Atlas"')
		expect(glyph.x).to_be(icon.x)
		expect(glyph.w).to_be(icon.w)
	end
	local center = pin("Docs")
	app:hover(selector("Docs"))
	app:frames(25)
	local header = app:tree(selector("Docs"))
	local plus = box(header,'button "New chat in group"')
	local dots = box(header,'button "Section options"')
	expect(dots.x + dots.w / 2).to_be(center)
	expect(dots.x - (plus.x + plus.w)).to_be(2)
	expect(plus.y).to_be(dots.y)
	expect(plus.y + plus.h / 2).to_be(row(app,"Docs").y + row(app,"Docs").h / 2)
	expect(app:error()).to_be_nil()
end)

test("Slate folders reflect fold state independently of the project filter",function()
	local app = open()
	app:set_state("shell_sidebar_show_project_filter",true)
	app:frames(30)
	local folder = selector("Docs") .. " >> .folder-open"
	local projects = "#sidebar-project-filter >> .all-projects"
	expect(app:has(projects)).to_be(true)
	expect(app:has(folder)).to_be(true)
	for _, expanded in {false,true} do
		app:click(selector("Docs"))
		app:frames(40)
		app:hover(selector("Tidy the tests"))
		app:frames(30)
		expect(app:has(folder)).to_be(expanded)
		local mark = if expanded then ".folder-open" else ".folder-closed"
		local glyph = box(app:tree(selector("Docs") .. " >> " .. mark), "img")
		expect(glyph.x).to_be(12)
		expect(glyph.w).to_be(16)
		expect(app:has(projects)).to_be(true)
	end
	expect(app:error()).to_be_nil()
end)

test("Slate folders open and close in one frame even on repeated clicks",function()
	local app = open()
	local y = row(app,"Review").y
	for _ = 1,3 do
		app:click(selector("Docs"))
		app:frames(1)
		expect(app:has(selector("Write the docs"))).to_be(false)
		expect(gap(app,"Docs","Review")).to_be(2)
		app:click(selector("Docs"))
		app:frames(1)
		expect(gap(app,"Docs","Write the docs")).to_be(2)
		expect(row(app,"Review").y).to_be(y)
	end
	app:frames(30)
	expect(row(app,"Review").y).to_be(y)
	expect(app:error()).to_be_nil()
end)

test("Slate folders keep the selected chat in place on the first frame",function()
	local app = open()
	app:click(selector("Ship the release"))
	app:frames(40)
	app:click(selector("Docs"))
	app:frames(1)
	expect(app:has(selector("Write the docs"))).to_be(false)
	expect(gap(app,"Docs","Ship the release")).to_be(2)
	expect(gap(app,"Ship the release","Review")).to_be(2)
	app:click(selector("Docs"))
	app:frames(1)
	expect(gap(app,"Write the docs","Ship the release")).to_be(2)
	expect(app:error()).to_be_nil()
end)

test("Slate folders apply external fold changes to unpinned groups in one frame",function()
	local app = open()
	app:set_state("shell_sidebar_folded",{review=true})
	app:frames(1)
	expect(app:has(selector("Answer the review"))).to_be(false)
	app:set_state("shell_sidebar_folded",{})
	app:frames(1)
	expect(gap(app,"Review","Answer the review")).to_be(2)
	expect(app:error()).to_be_nil()
end)

test("Slate pinned cards move the pin beside Archive on hover without shifting the title", function()
	local app = mount("shell_fixture.luau")
	app:resize(1100, 800)
	app:frames(40)
	app:set_state("shell_places", { pinned = { "a1", "a3" }, sections = {} })
	local chat = selector("Fix the build")
	local function pin_end()
		return tonumber(app:tree(chat):match("img (%d+),%d+ 12x12")) + 12
	end
	for _, density in { "full", "all" } do
		app:set_state("slate_card_density", density)
		app:frames(40)
		local title = chat .. " >> .session-title"
		local before = app:tree(title)
		local clock = tonumber(app:tree(chat):match('"Working" (%d+),%d+'))
		expect(clock - pin_end()).to_be(4)
		app:hover(chat)
		app:frames(20)
		local archive = app:tree(chat .. ' >> role:button "Archive"')
		local glyph = tonumber(archive:match("img (%d+),%d+ 14x14"))
		expect(glyph - pin_end()).to_be(4)
		expect(app:tree(title)).to_be(before)
		app:hover(selector("Tidy the tests"))
		app:frames(25)
		expect(tonumber(app:tree(chat):match('"Working" (%d+),%d+')) - pin_end()).to_be(4)
	end
	expect(app:error()).to_be_nil()
end)
