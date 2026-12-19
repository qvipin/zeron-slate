-- Slate uses Black Sand’s darkest neutral tone with cool layered greys,
-- neutral grey text and one restrained blue accent. Ported from the Paseo
-- "Slate" plugin. Data only (ds/palettes' shape). The theme a Slate install
-- wears by default (until you pick another).

return {
	name = "Slate",
	-- Keep Slate's type, menu geometry and contrast when changing palettes.
	tokens = {
		font = { sans = "System Font", size = { hero = 46 } },
		zeron = {
			menu = { blur = 16 },
			dropdown = {
				chip = { ink = "{text.secondary}", ink_hover = "{text.primary}", detail = "{text.tertiary}" },
			},
			sidebar = {
				card = { lift = "0 0 0 0 #00000000", recede = "alpha({text.primary}, 0.75)" },
			},
		},
	},
	dark = {
		background = "#030303",
		raised = "#0d0e11",
		text = "#d4d4d4",
		muted = "#8f8f8f",
		faint = "#6b6b6b",
		accent = "#8aabe0",
		danger = "#e07a7a",
		warning = "#d6b06b",
		success = "#86c29a",
		-- comment, keyword, string, number, type, function, property,
		-- variable, punctuation, tag, attribute, invalid
		syntax = {
			"#667086", "#8aabe0", "#a9c6a0", "#d6a878", "#86c3c7", "#b8c9ea",
			"#c5cede", "#e2e7f0", "#8b95a8", "#8aabe0", "#d6b06b", "#e07a7a",
		},
		shell = "#040405",
		card = "#050506",
		terminal = "#030303",
		-- black, red, green, yellow, blue, magenta, cyan, white, then bright
		ansi = {
			"#14171c", "#e07a7a", "#86c29a", "#d6b06b", "#8aabe0", "#b79ad6", "#86c3c7", "#c5cede",
			"#5d677b", "#ee9a9a", "#a3d6b3", "#e6c98f", "#a9c3ee", "#cdb5e6", "#a5dadd", "#f2f5fa",
		},
	},
}
