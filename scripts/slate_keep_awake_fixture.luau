-- The shell with the Grok Bot plugin and its "Keep this Mac awake" setting
-- (slate_keep_awake.test.luau).
local keep_awake = require("@app/screens/shell/keep_awake") :: any
local plugins = ui.shared("plugins", {} :: any)
local settings = ui.shared("plugins.settings", {} :: { any })
local function say(status: string, values: any)
	plugins:set({ state = "ready", list = { { id = "grok-bot-integration", status = status } } })
	settings:set({ { plugin = "grok-bot-integration", name = "Grok Bot Integration", settings = {}, rows = {}, values = values } })
end
local asked = ui.state("awake_asked", "")
local real = keep_awake.set
keep_awake.set = function(on: boolean)
	asked:set(`{asked:peek()}{on} `)
	-- (The host saves it, and says so.)
	say("on", { on = true, awake = on })
end
assert(real ~= nil)
local function command(id: string, run: () -> ())
	ui.command { id = id, title = id, run = run }
end
command("grok.on", function() say("on", { on = true, awake = false }) end)
command("grok.settings_on", function() say("on", { on = true, awake = true }) end)
command("grok.no_connect", function() say("on", { on = false, awake = true }) end)
command("grok.off", function() say("off", { on = true, awake = true }) end)
command("grok.old", function() say("on", { on = true }) end)
local shell = require("./shell_fixture")
local width = require("@app/screens/shell/sidebar").options.width
command("grok.narrow", function() width:set(242) end)
command("grok.wide", function() width:set(317) end)
return shell
