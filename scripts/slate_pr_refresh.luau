-- The host may also have a refresh command. Run both against a local counter.
local reads = ui.state("pr_refresh_reads", 0)
local host = ui.state("host_refreshes", 0)
ui.command { id = "refresh", title = "Refresh host", run = function() host:add(1) end }
local sdk = require("./github_slate/zeron")("github-slate")
require("./github_slate/watch")({
	command = sdk.command,
	s = function(key: string) return key end,
	sessions = function()
		reads:add(1)
		return {}
	end,
}, { cached = function() end })
return ui.div {}
