local function click(app: any, selector: string)
	app:click(selector)
	app:frames(40)
	expect(app:error()).to_be_nil()
end

local function open(): any
	local app = mount("slate_edit_fixture.luau")
	app:resize(500, 720)
	app:frames(30)
	click(app, 'role:button "Activity"')
	return app
end

local EDIT = 'role:button "Edited src/tracker.rs"'
local FILE = 'role:button "Open file"'
local REVIEW = 'role:button "Review last turn"'

test("Slate edit opens a file and keeps last-turn review separate from the tool diff", function()
	local app = open()
	click(app, EDIT)
	expect(app:has('.edit-inspector >> "No diff recorded for this change"')).to_be(true)
	click(app, FILE)
	expect(app:state("edit_file")).to_be("zeron-file:src/tracker.rs")
	click(app, REVIEW)
	expect(app:state("edit_review")).to_be("sample:turn")
	click(app, EDIT)
	expect(app:has(".edit-inspector")).to_be(false)
end)

test("Slate edit hides review on old turns and prevents cross-folder opens", function()
	local app = open()
	app:set_state("edit_latest", "later")
	click(app, EDIT)
	expect(app:has(FILE)).to_be(true)
	expect(app:has(REVIEW)).to_be(false)
	app:set_state("edit_here", false)
	app:frames(20)
	expect(app:has(FILE)).to_be(false)
end)

test("Slate edit write calls expand and a failed Git plugin offers no dead review button", function()
	local app = open()
	app:command("broken_git")
	click(app, 'role:button "Wrote notes.md"')
	expect(app:has(FILE)).to_be(true)
	expect(app:has(REVIEW)).to_be(false)
end)

test("Slate edit shows a recorded patch directly and preserves failure details", function()
	local app = open()
	click(app, 'role:button "Edited labels.rs"')
	expect(app:has('.tool-diff >> ~"Session locked"')).to_be(true)
	expect(app:has(".edit-inspector")).to_be(false)
	click(app, 'role:button "Edited failed.rs"')
	expect(app:has('~"No matching text"')).to_be(true)
	expect(app:has(REVIEW)).to_be(false)
end)

test("Slate edit Thinking labels align with the text and clear the following row", function()
	local app = open()
	local function bounds(selector: string): (number, number, number)
		local x,y,h = app:tree(selector):match(" (%-?%d+),(%-?%d+) %d+x(%d+)")
		return tonumber(x) :: number, tonumber(y) :: number, tonumber(h) :: number
	end
	for _, selector in { 'role:button ~"Show all"', 'role:button "Show fewer lines"' } do
		local tx = bounds('"Refining session error handling"')
		local x,y,h = bounds(selector)
		local _,top = bounds(EDIT)
		expect(x + 6).to_be(tx)
		expect(top - y - h >= 8).to_be(true)
		if string.find(selector, "fewer") then
			local _,last,line = bounds('"Refining locked tracker layout"')
			expect(y - last - line >= 6).to_be(true)
		end
		click(app, selector)
	end
end)

test("Slate edit links in the transcript only offer review on the latest reply", function()
	local app = mount("slate_edit_chat.luau")
	app:resize(900, 1150)
	app:frames(45)
	click(app, 'role:button "Activity"')
	click(app, 'role:button "Edited src/last.rs"')
	expect(app:count(REVIEW)).to_be(1)
	click(app, FILE)
	expect(app:state("edit_file")).to_be("zeron-file:src/last.rs")
	click(app, 'role:button "Edited 1 file"')
	click(app, 'role:button "Edited src/first.rs"')
	expect(app:count(FILE)).to_be(2)
	expect(app:count(REVIEW)).to_be(1)
end)
