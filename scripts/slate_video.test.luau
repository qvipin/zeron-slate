local CLIP = "/Users/me/Movies/Screen Recording 1 at 7.56 PM.mov"
local NAME = "Screen Recording 1 at 7.56 PM.mov"

local function open(): any
	local app = mount("slate_video_fixture.luau")
	app:resize(1000, 760)
	app:command("go_s2")
	app:frames(30)
	return app
end

local function carry(app: any, path: string, name: string)
	app:set_state("chat.composer.cargo", { { id = "f1", kind = "file", name = name, path = path } })
	app:frames(10)
end

local function box(app: any, target: string): (number, number, number, number)
	local line = app:tree(target):match("[^\n]+") or ""
	local x, y, w, h = line:match("(%-?[%d%.]+),(%-?[%d%.]+) ([%d%.]+)x([%d%.]+)")
	return tonumber(x) or -1, tonumber(y) or -1, tonumber(w) or -1, tonumber(h) or -1
end

local function sized(app: any)
	local x, y, w, h = box(app, "#video-viewer-page")
	-- 1280 x 800 in a window of 1000 x 760: as large as its room lets it be.
	expect(w).to_be(920)
	expect(h).to_be(575)
	expect(x + w / 2).to_be(500)
	expect(math.abs(y + h / 2 - (40 + (760 - 40 - 72) / 2)) <= 0.5).to_be(true)
end

test("Slate plays a video attached to a draft over the window", function()
	local app = open()
	carry(app, CLIP, NAME)
	expect(app:has("#video-viewer")).to_be(false)
	app:click(`~"{NAME}"`)
	app:frames(20)
	expect(app:has("#video-viewer")).to_be(true)
	local asked = app:state("video_asked") :: { any }
	expect(#asked).to_be(1)
	expect(asked[1].src).to_be("file:///Users/me/Movies/Screen%20Recording%201%20at%207.56%20PM.mov")
	expect(asked[1].profile).to_be("ephemeral")
	app:command("video.sized")
	app:frames(5)
	sized(app)
	local _, _, _, foot = box(app, "#video-viewer-island")
	expect(foot > 0).to_be(true)
	app:key("Escape")
	app:frames(30)
	expect(app:has("#video-viewer")).to_be(false)
	-- Gone, not hidden: nothing is left to play on.
	expect(app:has("#video-page")).to_be(false)
	local told = app:state("video_told") :: { string }
	expect(told[1]).to_contain("v.pause()")
	expect(told[2]).to_be("close")
	expect(app:error()).to_be(nil)
end)

test("Slate's video closes on its button and on a press beside it", function()
	local app = open()
	carry(app, CLIP, NAME)
	app:click(`~"{NAME}"`)
	app:frames(20)
	app:click('#video-viewer >> role:button "Close"')
	app:frames(30)
	expect(app:has("#video-viewer")).to_be(false)
	app:click(`~"{NAME}"`)
	app:frames(20)
	expect(app:has("#video-viewer")).to_be(true)
	app:command("video.missing")
	app:frames(5)
	app:click("#video-viewer-scrim")
	app:frames(30)
	expect(app:has("#video-viewer")).to_be(false)
	expect(app:error()).to_be(nil)
end)

test("Slate says when a video can't be played", function()
	local app = open()
	carry(app, CLIP, NAME)
	app:click(`~"{NAME}"`)
	app:frames(20)
	app:command("video.failed")
	app:frames(5)
	expect(app:has("#video-viewer-failed")).to_be(true)
	expect(app:has("#video-viewer-page")).to_be(false)
	expect(app:error()).to_be(nil)
end)

local URL = "file:///Users/me/Movies/Screen%20Recording%201%20at%207.56%20PM.mov"

test("Slate shows a frame of a video attached to a draft", function()
	local app = open()
	carry(app, CLIP, NAME)
	-- Its chip is a picture's, not its name in a row.
	local tile = `~"{NAME}"`
	local _, _, w, h = box(app, tile)
	expect(w).to_be(56)
	expect(h).to_be(40)
	expect(app:has(".video-mark")).to_be(true)
	expect((app:state("video_reading") :: { string })[1]).to_be(URL)
	app:command("video.frame")
	app:frames(10)
	-- Had once, and the page that gave it let go.
	expect(app:has(".video-reader")).to_be(false)
	expect(app:state("video_readers_closed")).to_be(1)
	app:set_state("chat.composer.cargo", {})
	app:frames(30)
	carry(app, CLIP, NAME)
	app:frames(20)
	expect(#(app:state("video_reading") :: { string })).to_be(1)
	expect(app:has(".video-mark")).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate reads one video at a time, and stops for one taken out", function()
	local app = open()
	app:set_state("chat.composer.cargo", {
		{ id = "f1", kind = "file", name = "a.mov", path = "/v/a.mov" },
		{ id = "f2", kind = "file", name = "b.mp4", path = "/v/b.mp4" },
	})
	app:frames(20)
	expect(table.concat(app:state("video_reading") :: { string }, " ")).to_be("file:///v/a.mov")
	-- Its turn given up as it goes.
	app:set_state("chat.composer.cargo", { { id = "f2", kind = "file", name = "b.mp4", path = "/v/b.mp4" } })
	app:frames(40)
	expect(app:state("video_readers_closed")).to_be(1)
	expect(table.concat(app:state("video_reading") :: { string }, " ")).to_be("file:///v/a.mov file:///v/b.mp4")
	expect(app:error()).to_be(nil)
end)

test("Slate keeps the file's chip for a video with no frame to give", function()
	local app = open()
	carry(app, CLIP, NAME)
	app:command("video.no_frame")
	app:frames(10)
	expect(app:has(".video-mark")).to_be(false)
	local _, _, w = box(app, `~"{NAME}"`)
	expect(w > 100).to_be(true)
	app:click(`~"{NAME}"`)
	app:frames(20)
	expect(app:has("#video-viewer")).to_be(true)
	expect(app:error()).to_be(nil)
end)

test("Slate leaves other files' chips as they were", function()
	local app = open()
	carry(app, "/Users/me/notes.txt", "notes.txt")
	app:click('~"notes.txt"')
	app:frames(20)
	expect(app:has("#video-viewer")).to_be(false)
	expect(app:error()).to_be(nil)
end)

test("Slate plays a sent video from its message", function()
	local app = open()
	carry(app, CLIP, NAME)
	app:type('role:textbox "Message"', "look at this")
	app:key("Enter")
	app:frames(40)
	local sent = app:state("slate_sent_videos") :: { any }
	expect(sent[#sent].path).to_be(CLIP)
	expect(sent[#sent].chat).to_be("s2")
	local sent_tile = `#transcript >> role:button "Open {NAME}"`
	local _, _, w, h = box(app, sent_tile)
	expect(w).to_be(120)
	expect(h).to_be(84)
	app:click(sent_tile)
	app:frames(20)
	expect(app:has("#video-viewer")).to_be(true)
	local asked = app:state("video_asked") :: { any }
	expect(asked[#asked].src).to_be("file:///Users/me/Movies/Screen%20Recording%201%20at%207.56%20PM.mov")
	expect(app:error()).to_be(nil)
end)

test("Slate knows a sent video by its chat, and never guesses between two", function()
	local app = open()
	app:set_state("slate_sent_videos", {
		{ name = "demo.mp4", path = "/a/demo.mp4", chat = "s1" },
		{ name = "demo.mp4", path = "/b/demo.mp4" },
		{ name = "take_1.mov", path = "/a/Take 1.mov" },
		{ name = "take_1.mov", path = "/b/Take 1.mov" },
	})
	local function found(name: string, chat: string): string
		app:set_state("video_ask", { name = name, chat = chat })
		app:frames(2)
		return app:state("video_found") :: string
	end
	expect(found("demo.mp4", "s1")).to_be("/a/demo.mp4")
	expect(found("demo.mp4", "s2")).to_be("/b/demo.mp4")
	expect(found("0a1b2c3d-demo.mp4", "s1")).to_be("/a/demo.mp4")
	expect(found("Take 1.mov", "s2")).to_be("")
	expect(found("notes.txt", "s1")).to_be("")
	expect(app:error()).to_be(nil)
end)
