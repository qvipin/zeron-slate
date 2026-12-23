-- The shell with ⌘ held or let go by command (a test's clicks carry no
-- keys), and what a preview row sends to the default browser kept.
require("./slate_pr_stub")
local function hold(on: boolean)
	local held = ui.modifiers :: any
	held.meta:set(on)
	held.control:set(on)
end
ui.command { id = "hold_key", title = "Hold the key", run = function() hold(true) end }
ui.command { id = "let_go", title = "Let go of the key", run = function() hold(false) end }
local outside = ui.state("test_outside", "")
local browser = require("@app/screens/panel/browser_api") :: any
browser.open_externally = function(url: string)
	outside:set(url)
end
return require("./shell_fixture")
