-- Slate: an attached video, played over the window as a picture is shown
-- (ds/lightbox): the same scrim, the same island under it. The player is the
-- system's own, in a web page that holds nothing but the file.
local IconButton = require("@self/icon_button").IconButton
local Icon = require("@self/icon")
local glass = require("@self/glass")
local locale = require("@self/locale")
local motion = require("@self/motion")
local toast = require("@self/toast")

local M = {}

export type Item = { path: string, name: string }

-- What the system's web engine plays.
local PLAYS = { mov = true, mp4 = true, m4v = true, webm = true }

function M.is_video(name: string?): boolean
	local ext = if type(name) == "string" then string.match(string.lower(name), "%.(%w+)$") else nil
	return ext ~= nil and PLAYS[ext] == true
end

function M.url(path: string): string
	return "file://" .. (string.gsub(path, "[^%w%-%._~/]", function(c: string): string
		return string.format("%%%02X", string.byte(c))
	end))
end

-- Where the videos sent are. A message keeps only an attachment's name, so
-- the path it was sent from is kept here, by the chat it went to.
type Sent = { name: string, path: string, chat: string? }
local KEPT = 200
local sent = ui.persist("slate_sent_videos", {} :: { Sent })

-- As the engine may have named it: an upload's id before it, its spaces gone.
local function plain(name: string): string
	local base = string.match(name, "([^/\\]+)$") or name
	base = string.gsub(base, "^%x%x%x%x%x%x%x%x%-", "")
	return string.lower((string.gsub(base, "[^%w%.]+", "_")))
end

function M.remember(attachments: { any }, chat: string?)
	local list: { Sent }? = nil
	for _, a in attachments do
		local path = a.path
		if type(path) == "string" and string.sub(path, 1, 1) == "/" and M.is_video(path) and not a.on_host then
			local now = list or table.clone(sent:peek())
			for _, name in { plain(path), plain(a.name or path) } do
				for i = #now, 1, -1 do
					-- (Sent as a new chat begins, it's no chat's yet: another
					-- begun meanwhile may have sent one of the same name.)
					if now[i].name == name and now[i].chat == chat and (chat ~= nil or now[i].path == path) then
						table.remove(now, i)
					end
				end
				table.insert(now, { name = name, path = path, chat = chat })
			end
			while #now > KEPT do
				table.remove(now, 1)
			end
			list = now
		end
	end
	if list then
		sent:set(list)
	end
end

-- The new chat they went to is made: they're its own from here.
function M.went(attachments: { any }, chat: string)
	local paths: { [string]: boolean } = {}
	for _, a in attachments do
		if type(a.path) == "string" and M.is_video(a.path) then
			paths[a.path] = true
		end
	end
	if next(paths) == nil then
		return
	end
	local now = table.clone(sent:peek())
	for i, s in now do
		if s.chat == nil and paths[s.path] then
			now[i] = { name = s.name, path = s.path, chat = chat }
		end
	end
	sent:set(now)
end

-- The video of that name sent to `chat`; else the only one of that name sent
-- as a new chat began (which had no id yet). Never a guess between two.
function M.find(name: string, chat: string?): string?
	if not M.is_video(name) then
		return nil
	end
	local want = plain(name)
	local new: string? = nil
	local many = false
	for _, s in sent:get() do
		if s.name == want then
			if chat ~= nil and s.chat == chat then
				return s.path
			elseif s.chat == nil then
				many = many or (new ~= nil and new ~= s.path)
				new = s.path
			end
		end
	end
	return if many then nil else new
end

local OPEN = ui.state("slate_video_open", nil :: Item?)

function M.open(item: Item)
	OPEN:set(item)
end

function M.close()
	OPEN:set(nil)
end

local function in_finder(item: Item)
	ui.call("image.reveal", { path = item.path }):after(nil, function(err: any)
		toast.show { title = locale.s("ds.lightbox.reveal_failed", { platform = locale.platform() }), body = tostring(err), tone = "danger" }
	end)
end

local function in_player(item: Item)
	local dir, name = string.match(item.path, "^(.*)/([^/]+)$")
	if dir and name then
		ui.call("files.open_external", { target = { root = if dir == "" then "/" else dir }, path = name }):after(nil, function(err: any)
			toast.show { title = ui.t("files.workspace.not_opened", { name = item.name }):get(), body = tostring(err), tone = "danger" }
		end)
	end
end

-- The page is the engine's own for a video, but for this: the video fills it,
-- and it says how large the video is, or that it can't be played.
local PAGE = [[(function () {
  var tries = 0;
  function tell(value) { if (window.zgx) window.zgx.postMessage(value); }
  // A press in the page gives it the keys. Escape still closes the viewer,
  // but for a video full screen, which it brings back first.
  document.addEventListener("keydown", function (e) {
    var video = document.querySelector("video");
    var full = document.fullscreenElement || (video && video.webkitDisplayingFullscreen);
    if (e.key === "Escape" && !full) { e.preventDefault(); tell({ close: true }); }
  }, true);
  var timer = setInterval(function () {
    var video = document.querySelector("video");
    if (++tries > 500) { clearInterval(timer); tell({ failed: true }); return; }
    if (!video) return;
    if (!document.getElementById("slate-video")) {
      var style = document.createElement("style");
      style.id = "slate-video";
      style.textContent = "html,body{margin:0;background:#000;overflow:hidden}" +
        "video{position:fixed;inset:0;width:100vw!important;height:100vh!important;" +
        "max-width:none!important;max-height:none!important;object-fit:contain}";
      (document.head || document.documentElement).appendChild(style);
    }
    if (video.error) { clearInterval(timer); tell({ failed: true }); }
    else if (video.readyState >= 1) { clearInterval(timer); tell({ w: video.videoWidth, h: video.videoHeight }); }
  }, 20);
})();]]

local function n(token: string, fallback: number): number
	local v = ui.theme.get(token)
	return if type(v) == "number" then v else fallback
end

local function window_size(): { width: number, height: number }
	local size = (ui :: any).window.size:get()
	return { width = math.max(1, size.width), height = math.max(1, size.height) }
end

-- A stand-in for tests, which have no web engine.
M.web = function(options: any): any
	return (ui :: any).web(options)
end
M.view = function(props: any): Node
	return (ui :: any).webview(props)
end

local Stage = ui.component(function(p: { item: Item }): Node
	local item = p.item
	local size = ui.use_state(nil :: { w: number, h: number }?)
	local failed = ui.use_state(false)
	local web = M.web { profile = "ephemeral", messages = true, scripts = { { source = PAGE, main_frame_only = true } } }

	ui.on_cleanup(function()
		web:run("document.querySelectorAll('video').forEach(function (v) { v.pause(); v.removeAttribute('src'); v.load(); })")
		-- (Let go now: else the page, and the process behind it, stay until
		-- the script's next full collection.)
		web:close()
	end)

	-- Its own size, or as much of it as the window has room for.
	local function box(): { w: number, h: number }
		local window, own = window_size(), size:get()
		local inset, foot = n("zeron.lightbox.inset", 40), n("zeron.lightbox.foot", 72)
		local room_w, room_h = math.max(1, window.width - inset * 2), math.max(1, window.height - inset - foot)
		if not own then
			-- Out of sight until its size is known: it would jump to it.
			return { w = 1, h = 1 }
		end
		local w, h = math.max(1, own.w), math.max(1, own.h)
		local k = math.min(1, room_w / w, room_h / h)
		return { w = math.max(math.min(320, room_w), math.round(w * k)), h = math.max(1, math.round(h * k)) }
	end

	local function button(icon: Icon.Name, label: any, words: string, on_click: () -> ()): Node
		return IconButton { icon = icon, label = label, tooltip = words, tooltip_side = "top", size = "md", on_click = on_click }
	end
	local island: ContainerProps = {
		id = "video-viewer-island",
		self = "center",
		h = n("zeron.island.control", 24) + n("zeron.island.pad", 4) * 2,
		px = "$zeron.island.pad",
		gap = "$zeron.island.gap",
		items = "center",
		role = "toolbar",
		ui.text {
			item.name,
			literal = true,
			truncate = true,
			max_w = 320,
			px = "$space.2",
			text_size = "$font.size.sm",
			weight = "$font.weight.medium",
			color = "$text.primary",
		},
		ui.div { w = 1, h = 14, mx = "$zeron.space.hair", bg = "$border.subtle", shrink = 0 },
		button("folder", locale.t("ds.lightbox.show_in_finder", { platform = locale.platform() }), locale.s("ds.lightbox.show_in_finder", { platform = locale.platform() }), function()
			in_finder(item)
		end),
		button("arrow-up-right", locale.t("ds.file_viewer.binary.open_default"), locale.s("ds.file_viewer.binary.open_default"), function()
			M.close()
			in_player(item)
		end),
		button("close", locale.t("common.close"), `{locale.s("common.close")}  {ui.shortcut_text("escape")}`, M.close),
	}
	glass.style(island, "island")

	return ui.overlay {
		id = "video-viewer",
		w_full = true,
		h_full = true,
		relative = true,
		focusable = true,
		label = item.name,
		focus = { border = 0 },
		on_mount = function(el)
			el:focus()
		end,
		on_key = function(e: KeyEvent): boolean?
			if e.key == "Escape" then
				M.close()
				return true
			end
			return nil
		end,
		ui.div {
			id = "video-viewer-scrim",
			absolute = true,
			left = 0,
			right = 0,
			top = 0,
			bottom = 0,
			bg = "$zeron.lightbox.scrim",
			backdrop_blur = "$zeron.lightbox.blur",
			aria_hidden = true,
			on_mount = function(el)
				anime.animate(el, motion.transition { opacity = { 0, 1 }, duration = 160, ease = "outCubic" } :: any)
			end,
			on_click = M.close,
		},
		ui.column {
			absolute = true,
			left = 0,
			right = 0,
			top = n("zeron.lightbox.inset", 40),
			bottom = n("zeron.lightbox.foot", 72),
			items = "center",
			justify = "center",
			pointer_events = "none",
			ui.show(function(): boolean
				return not failed:get()
			end, function(): Node
				return ui.div {
					id = "video-viewer-page",
					pointer_events = "auto",
					shrink = 0,
					w = function(): number
						return box().w
					end,
					h = function(): number
						return box().h
					end,
					M.view {
						web = web,
						src = M.url(item.path),
						w_full = true,
						h_full = true,
						on_message = function(said: any)
							if type(said) ~= "table" then
								return
							elseif said.close then
								M.close()
							elseif said.failed then
								failed:set(true)
							elseif type(said.w) == "number" and type(said.h) == "number" then
								-- (A sound alone has no picture: a bar for its controls.)
								size:set(if said.w > 0 and said.h > 0 then { w = said.w, h = said.h } else { w = 480, h = 80 })
							end
						end,
						-- (WebKit hands a video to its player and calls the page's own
						-- load failed, 204. The file missing is the other kind.)
						on_error = function(_: string, err: string)
							if not string.find(string.lower(err), "plug%-in handled load") then
								failed:set(true)
							end
						end,
					},
				}
			end),
			ui.show(failed, function(): Node
				return ui.column {
					id = "video-viewer-failed",
					items = "center",
					gap = "$space.2",
					ui.div { color = "$text.tertiary", Icon { name = "gallery", size = 24 } },
					ui.text { locale.s("ds.lightbox.not_shown_named", { name = item.name }), literal = true, text_size = "$font.size.md", color = "$text.primary" },
					ui.text { locale.t("ds.lightbox.gone"), text_size = "$font.size.sm", color = "$text.secondary" },
				}
			end),
		},
		ui.column {
			absolute = true,
			left = 0,
			right = 0,
			bottom = n("zeron.lightbox.island_inset", 16),
			items = "center",
			pointer_events = "none",
			ui.div { pointer_events = "auto", ui.row(island) },
		},
	}
end)

local hosts: { number } = {}
local serial = 0
local HOSTS = ui.state("slate_video_hosts", 0)

-- One a window draws, however many ask for it (a transcript, its composer).
M.Host = ui.component(function(): Node
	serial += 1
	local me = serial
	table.insert(hosts, me)
	ui.on_cleanup(function()
		local at = table.find(hosts, me)
		if at then
			table.remove(hosts, at)
			HOSTS:set(HOSTS:peek() + 1)
		end
	end)
	local function full(axis: string): () -> number
		return function(): number
			return (window_size() :: any)[axis]
		end
	end
	return ui.div {
		theme = { backdrop = "#00000000" },
		ui.modal {
			open = function(): boolean
				HOSTS:get()
				return OPEN:get() ~= nil and hosts[1] == me
			end,
			on_close = M.close,
			label = function(): string
				local it = OPEN:get()
				return if it then it.name else ""
			end,
			autofocus = true,
			placement = { x = "start", y = "start", inset = 0 },
			w = full("width"),
			h = full("height"),
			max_w = full("width"),
			max_h = full("height"),
			p = 0,
			gap = 0,
			rounded = 0,
			bg = "#00000000",
			border = 0,
			shadow = "$zeron.dialog.stage",
			-- (A modal keeps what it held once closed. A player kept would
			-- play on, unseen: it goes as the viewer closes.)
			build = function(): Node
				return ui.presence(function(): Item?
					return OPEN:get()
				end, function(it: Item?): Node
					return if it then Stage { item = it } else ui.div {}
				end, { w_full = true, h_full = true })
			end,
		},
	}
end)

return M
