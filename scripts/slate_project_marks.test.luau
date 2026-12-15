local marks = require("../ds/project_mark")
local art = require("../ds/project_art")

test("Project marks depend only on identity, even for matching names", function()
	local a = { id = "a", name = "Atlas", created = 12 }
	local b = { id = "b", name = "Atlas", created = 5 }
	local before = marks.assign({ a })
	local after = marks.assign({ b, a })
	expect(after.a).to_be(before.a)
	expect(after.a == after.b).to_be(false)
	a.name = "Another name"
	expect(marks.assign({ a }).a).to_be(before.a)
end)

test("Project marks follow the same repository across devices and checkout changes", function()
	local a = { id = "a", name = "Clone", repository = "commit:abc", created = 3 }
	local out = marks.assign({
		a,
		{ id = "b", name = "Atlas", repository = "commit:abc", created = 1 },
		{ id = "c", name = "Atlas", repository = "local:abc", created = 2 },
	})
	expect(out.a).to_be(out.b)
	expect(marks.assign({ a }).a).to_be(out.a)
	expect(out.a == out.c).to_be(false)
end)

test("Project marks keep generating new shapes for large workspaces", function()
	local many = {}
	for i = 1, 256 do
		table.insert(many, { id = `project-{i}`, name = "整理" })
	end
	local out = marks.assign(many)
	local choices = {}
	for _, p in many do
		expect(type(out[p.id])).to_be("string")
		choices[out[p.id]] = true
	end
	local count = 0
	for _ in choices do count += 1 end
	expect(count >= 250).to_be(true)
end)

test("Choose repository icons conservatively across application layouts", function()
	local one = { path = "apps/docs/public/favicon.svg" }
	local two = { path = "apps/site/public/favicon.svg" }
	expect(art.pick({ one, two })).to_be_nil()
	expect(art.pick({ one, two, { path = "app/icon.svg" } })).to_be("app/icon.svg")
	expect(art.pick({ one, { path = "public/icon.svg" } })).to_be("public/icon.svg")
	expect(art.pick({ { path = "plugins/foo/icon.svg" }, { path = "../app/icon.svg" } })).to_be_nil()
end)

test("Repository vectors use only self-contained shapes", function()
	local svg = '<svg viewBox="0 0 16 16"><circle cx="8" cy="8" r="4"/></svg>'
	local icon = art.vector(svg)
	expect(icon and icon.svg).to_be(svg)
	local themed = art.vector('<svg viewBox="0 0 4 4"><style>@media (prefers-color-scheme:dark){}</style><path d="M1 2H4"/></svg>')
	expect(themed and themed.mono).to_be(true)
	expect(themed and themed.svg:find("<style>")).to_be_nil()
	expect(art.vector('<svg viewBox="0 0 1 1"><image href="remote"/></svg>')).to_be_nil()
	expect(art.vector('<svg viewBox="0 0 1 1"><path fill="url(#grad)"/></svg>')).to_be_nil()
	expect(art.vector('<svg viewBox="0 0 1 1"><style/></svg>')).to_be_nil()
	expect(art.vector("")).to_be_nil()
end)

test("Repository artwork uses a single search, uses local SVG artwork and falls back on failure", function()
	local function answer(data)
		return { after = function(_, ok) ok(data) end }
	end
	local calls = 0
	local api = {
		search = function() calls += 1; return answer({{path="public/icon.svg"}}) end,
		read = function() return answer({ text = '<svg viewBox="0 0 4 4"><circle r="2"/></svg>' }) end,
	}
	local result = nil
	local function receive(value) result = value end
	art.lookup(api, {}, receive)
	expect(result.svg).to_contain("<circle")
	expect(calls).to_be(1)
	api.read = function() error("offline") end
	art.lookup(api, {}, receive)
	expect(result).to_be_nil()
end)

test("Project marks give way to custom emoji and artwork and return when cleared", function()
	local app = mount("slate_mark_fixture.luau")
	local function check(count: number)
		app:frames(30)
		expect(app:error()).to_be(nil)
		expect(app:count(".project-mark")).to_be(count)
	end
	check(1)
	app:set_state("mark_emoji", "🌱")
	check(0)
	app:set_state("mark_image", "assets/slate/himalaya-night.jpg")
	app:set_state("mark_emoji", "")
	check(0)
	app:set_state("mark_image", "")
	check(1)
end)

test("Local icons share one lookup while remote projects and chosen artwork skip it", function()
	local app = mount("slate_art_fixture.luau")
	app:frames(15)
	expect(app:wait(".project-art", { timeout_ms = 1500 })).to_be(true)
	app:frames(30)
	expect(app:count(".project-art")).to_be(2)
	expect(app:state("mark_searches")).to_be(1)
	expect(app:error()).to_be(nil)
end)
