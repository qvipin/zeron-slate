-- Slate: a video's tile, one of its frames under a play mark, as a picture's
-- tile shows the picture. The frame is had once: the system's web engine
-- opens the file for the moment it takes, hands over a small JPEG and is let
-- go. What stays is that picture's file, about 12 KB.
local Icon = require("@self/icon")

local M = {}

-- As the largest tile that shows one draws it (a message's, 120 by 84), at 2x.
local W, H = 240, 168
local KEPT = 32
-- A file that opens and never answers holds up the ones after it no longer.
local MOST = 8000

-- By path: its picture, or false where none could be had.
local frames: { [string]: any } = {}
local order: { string } = {}
local came = ui.state("slate_video_frames", 0)

type Turn = { path: string, id: number }
local waiting: { Turn } = {}
local turn = ui.state("slate_video_frame_turn", nil :: Turn?)

local function next_turn()
	turn:set(table.remove(waiting, 1))
end

local function keep(path: string, frame: any)
	local at = table.find(order, path)
	if at then
		table.remove(order, at)
	end
	table.insert(order, path)
	frames[path] = frame
	while #order > KEPT do
		frames[table.remove(order, 1) :: string] = nil
	end
	came:set(came:peek() + 1)
end

-- Whether a file on this computer has a frame to show, as far as is known.
function M.shows(path: string): boolean
	came:get()
	return frames[path] ~= false
end

-- What its tile shows: its frame, or nothing until it's there.
local NOTHING = ui.bitmap(1, 1, function(): number
	return 0
end)
function M.of(path: string): any
	came:get()
	return frames[path] or NOTHING
end

-- The page is the engine's own for a video. It is stopped and silent from
-- the moment it's made, before it can sound.
local PAGE = [[(function () {
  var done = false, tries = 0;
  function tell(value) { if (!done && window.zgx) { done = true; window.zgx.postMessage(value); } }
  function hush(video) { video.muted = true; video.autoplay = false; video.pause(); }
  new MutationObserver(function () { document.querySelectorAll("video").forEach(hush); })
    .observe(document, { childList: true, subtree: true });
  document.addEventListener("play", function (e) { hush(e.target); }, true);
  function grab(video) {
    try {
      var w = video.videoWidth, h = video.videoHeight, k = Math.max(WIDE / w, HIGH / h);
      var canvas = document.createElement("canvas");
      canvas.width = WIDE; canvas.height = HIGH;
      canvas.getContext("2d").drawImage(video, (WIDE - w * k) / 2, (HIGH - h * k) / 2, w * k, h * k);
      var data = canvas.toDataURL("image/jpeg", 0.8);
      tell({ frame: data.slice(data.indexOf(",") + 1) });
    } catch (e) { tell({ failed: true }); }
  }
  var timer = setInterval(function () {
    var video = document.querySelector("video");
    if (++tries > 350) { clearInterval(timer); tell({ failed: true }); return; }
    if (!video) return;
    hush(video);
    if (video.error) { clearInterval(timer); tell({ failed: true }); return; }
    if (video.readyState < 1) return;
    clearInterval(timer);
    if (!video.videoWidth) { tell({ failed: true }); return; }
    video.addEventListener("error", function () { tell({ failed: true }); });
    video.addEventListener("seeked", function () {
      if (video.readyState >= 2) { grab(video); return; }
      video.addEventListener("loadeddata", function () { grab(video); }, { once: true });
    }, { once: true });
    // A little way in: a first frame is often black.
    video.currentTime = Math.min(1, (video.duration || 0) * 0.1);
  }, 20);
})();]]
PAGE = string.gsub(string.gsub(PAGE, "WIDE", tostring(W)), "HIGH", tostring(H))

-- A stand-in for tests, which have no web engine.
M.web = function(options: any): any
	return (ui :: any).web(options)
end
M.view = function(props: any): Node
	return (ui :: any).webview(props)
end

local function url(path: string): string
	return "file://" .. (string.gsub(path, "[^%w%-%._~/]", function(c: string): string
		return string.format("%%%02X", string.byte(c))
	end))
end

-- One point of a page, in the tile that waits for it: the engine draws no
-- page that isn't in the window.
local Reader = ui.component(function(p: { path: string, done: () -> () }): Node
	local web = M.web { profile = "ephemeral", messages = true, scripts = { { source = PAGE, main_frame_only = true } } }
	local over = false
	local function finish(frame: any)
		if not over then
			over = true
			keep(p.path, frame)
			p.done()
		end
	end
	ui.after(MOST, function()
		finish(false)
	end)
	ui.on_cleanup(function()
		over = true
		web:close()
	end)
	return ui.div {
		absolute = true,
		left = 0,
		top = 0,
		w = 1,
		h = 1,
		pointer_events = "none",
		aria_hidden = true,
		M.view {
			web = web,
			src = url(p.path),
			w = 1,
			h = 1,
			on_message = function(said: any)
				if type(said) ~= "table" or type(said.frame) ~= "string" then
					finish(false)
					return
				end
				ui.decode_image(said.frame):after(finish, function()
					finish(false)
				end)
			end,
			-- (WebKit hands a video to its player and calls the page's own
			-- load failed, 204. The file missing is the other kind.)
			on_error = function(_: string, err: string)
				if not string.find(string.lower(err), "plug%-in handled load") then
					finish(false)
				end
			end,
		},
	}
end)

local serial = 0

-- Laid over a tile that shows `M.of(path)`: has the frame read as the tile
-- comes into sight, one file at a time, and draws the play mark (`mark`, its
-- size; none while `quiet`, something else drawn over the tile).
M.Over = ui.component(function(p: { path: string, mark: number, quiet: (() -> boolean)? }): Node
	local path = p.path
	serial += 1
	local me = serial
	local seen = false
	local function leave()
		for i = #waiting, 1, -1 do
			if waiting[i].id == me then
				table.remove(waiting, i)
			end
		end
		local t = turn:peek()
		if t and t.id == me then
			next_turn()
		end
	end
	ui.on_cleanup(leave)
	return ui.overlay {
		absolute = true,
		left = 0,
		right = 0,
		top = 0,
		bottom = 0,
		items = "center",
		justify = "center",
		pointer_events = "none",
		on_visible = function(visible: boolean)
			if visible == seen then
				return
			end
			seen = visible
			if not visible then
				leave()
			elseif frames[path] == nil then
				table.insert(waiting, { path = path, id = me })
				if turn:peek() == nil then
					next_turn()
				end
			end
		end,
		ui.show(function(): boolean
			local t = turn:get()
			return t ~= nil and t.id == me
		end, function(): Node
			-- (Another tile of the same file may have had it by now.)
			if frames[path] ~= nil then
				ui.after(0, leave)
				return ui.div {}
			end
			return Reader { path = path, done = leave }
		end),
		ui.show(function(): boolean
			return p.quiet == nil or not p.quiet()
		end, ui.div {
			class = "video-mark",
			w = p.mark,
			h = p.mark,
			shrink = 0,
			items = "center",
			justify = "center",
			rounded = "$radius.full",
			bg = "$zeron.composer.chip.scrim",
			color = "$zeron.composer.chip.scrim_ink",
			Icon { name = "action-play", size = math.round(p.mark * 0.6) },
		}),
	}
end)

return M
