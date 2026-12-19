local root = require("./themes_fixture")
local values = ui.state("slate_theme_values", {} :: { [string]: any })

ui.command {
	id = "read_slate_theme",
	title = "Read Slate theme values",
	run = function()
		local out: { [string]: any } = {}
		for _, key in {
			"font.sans", "font.size.hero", "zeron.menu.blur", "zeron.window",
			"text.primary", "text.secondary", "text.tertiary",
			"zeron.dropdown.chip.ink", "zeron.dropdown.chip.ink_hover", "zeron.dropdown.chip.detail",
			"zeron.sidebar.card.recede",
		} do
			out[key] = ui.theme.get(key)
		end
		values:set(out)
	end,
}

return root
