-- The shell with a terminal that can have the keyboard
-- (slate_panel_focus.test.luau).
local root = require("./shell_fixture")
local tapi = require("@app/screens/panel/terminal_api") :: any
local typing = ui.state("fixture_terminal_typing", false)
local term = tapi.term
tapi.term = function(key: string, options: any?)
	if options then
		return term(key, options)
	end
	return { focused = typing:peek() }
end
ui.command {
	id = "fixture.type_in_terminal",
	title = "Type in the terminal",
	run = function()
		typing:set(true)
	end,
}
return root
