-- The chat page with a stand-in for the web engine a video plays in: what
-- the viewer asked for, and commands that answer as the engine would.
local Viewer = require("@ds/video_viewer")
local asked = ui.state("video_asked", {} :: { any })
local page: any = nil

local told = ui.state("video_told", {} :: { string })
Viewer.web = function(options: any): any
	local web = table.clone(options)
	function web.run(_: any, js: string)
		told:push(js)
	end
	function web.close(_: any)
		told:push("close")
	end
	return web
end
Viewer.view = function(props: any): Node
	page = props
	asked:push({ src = props.src, profile = props.web.profile })
	return ui.div { id = "video-page", w_full = true, h_full = true }
end

local function answer(id: string, run: () -> ())
	ui.command { id = id, title = id, run = run }
end
answer("video.sized", function()
	page.on_error("", "Plug-in handled load")
	page.on_message({ w = 1280, h = 800 })
end)
answer("video.failed", function()
	page.on_message({ failed = true })
end)
answer("video.missing", function()
	page.on_error("", "The requested URL was not found on this server.")
end)

-- And for the one that hands over a frame: `video.frame` answers with a
-- picture, `video.no_frame` that it can't.
local Frame = require("@ds/video_frame")
local reading = ui.state("video_reading", {} :: { string })
local closed = ui.state("video_readers_closed", 0)
local reader: any = nil
Frame.web = function(): any
	return { close = function()
		closed:set(closed:peek() + 1)
	end }
end
Frame.view = function(props: any): Node
	reader = props
	reading:push(props.src)
	return ui.div { class = "video-reader", w = props.w, h = props.h }
end
-- (One grey point, a PNG.)
local POINT = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
answer("video.frame", function()
	reader.on_error("", "Plug-in handled load")
	reader.on_message({ frame = POINT })
end)
answer("video.no_frame", function()
	reader.on_message({ failed = true })
end)

local ask, found = ui.state("video_ask", nil :: any), ui.state("video_found", "")
ui.effect(function()
	local q = ask:get()
	found:set(if q then Viewer.find(q.name, q.chat) or "" else "")
end)

return require("./chat_fixture")
