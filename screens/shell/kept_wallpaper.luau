-- Slate: the wallpaper's picture, kept in memory while no page shows it.
--
-- Zeron gives a picture back once the window has been still a second and a
-- half and nothing shows it: a chat hides the wallpaper, and so does
-- Settings. A new chat then opened without it, until it was decoded again: a
-- flicker behind the composer. This one lies under the window's pages, as
-- large as the wallpaper is drawn, and past the window's right edge but for
-- its last point, too faint to see. That much of it showing is what loads the
-- picture and keeps it, and all there is to draw.
--
-- `Kept { width = fn, height = fn }`: the window's.

local ds = require("@ds")
local appearance = require("@app/screens/shell/appearance")

export type Props = {
	width: () -> number,
	height: () -> number,
}

local SHOWS, FAINT = 1, 0.001

return ui.component(function(props: Props): Node
	local function picture(): any
		local showing = appearance.showing:get()
		return if showing == "image" then appearance.image:get() else appearance.pictures[showing]
	end
	local function zoom(): number
		local p = picture()
		return math.clamp(if p then p.zoom or 1 else 1, ds.wallpaper.MIN_ZOOM, ds.wallpaper.MAX_ZOOM)
	end
	return ui.presence(function(): string
		local p = picture()
		return if p then p.path else ""
	end, function(path: string): Node
		if path == "" then
			return ui.div {}
		end
		return ui.image {
			id = "slate-kept-wallpaper",
			src = path,
			absolute = true,
			top = 0,
			left = function(): number
				return props.width() - SHOWS
			end,
			w = function(): number
				return props.width() * zoom()
			end,
			h = function(): number
				return props.height() * zoom()
			end,
			opacity = FAINT,
			fit = "cover",
			pointer_events = "none",
			aria_hidden = true,
		}
	end, { absolute = true, left = 0, top = 0, w_full = true, h_full = true, pointer_events = "none" } :: any)
end)
