local ds = require("@ds")
ds.setup()
local emoji = ui.state("mark_emoji", "")
local image = ui.state("mark_image", "")
return ui.row {
	ds.Tile {
		project = "atlas", label = "Atlas", hue = "indigo", size = 16,
		emoji = function() return emoji:get() end,
		src = function() return image:get() end,
	},
	ds.Tile { project = "other", inside = ds.Icon { name = "folder", size = 12 }, size = 16 },
	ds.Tile { label = "Profile", size = 16 },
	ds.Tile { project = "large", label = "Atlas", size = 32 },
}
