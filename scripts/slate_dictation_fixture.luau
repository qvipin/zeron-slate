local root = require("./shell_fixture")
local owner = ui.state("test_dictation_owner", "")
local combo = ui.state("test_dictation_combo", "cmd+d")
ui.command {
	id = "check_shortcut",
	title = "Check shortcut",
	run = function()
		owner:set(ui.shortcut_owner(combo:peek()) or "")
	end,
}
return root
