ui.theme.strict("warn")
local ds = require("@ds")
ds.setup()
local Activity = require("@ds/activity")
local detail = require("@ds/tool_detail")
local fetched = ui.state("calls_fetched", 0)
detail.fetch = function(ref)
	assert(ref == "saved-output")
	fetched:add(1)
	return { after = function(_, done) done({ kind = "output", lines = { "Remote result" } }) end }
end
local tools = ui.state("calls_rows", {
	{ id = "call_k3qH9L1xG42Qna7PS3K3e", kind = "exec", verb = "Used", target = "zeron.zeron_discover", call = "zeron · zeron_discover" },
	{ id = "call_J7srrf1k9", kind = "exec", verb = "Used", target = "zeron.list_harnesses", call = "zeron · list_harnesses" },
	{ id = "call_C8Y4T3Zf2", kind = "exec", verb = "Used", target = "zeron.list_models", call = "zeron · list_models" },
	{ id = "call_4", kind = "exec", verb = "Used", target = "example.lookup", call = 'example · lookup\n{\n  "query": "workspace"\n}', output = "Found 2 matches" },
	{ id = "call_5", kind = "exec", verb = "Used", target = "example.fetch", call = "example · fetch", output_ref = "saved-output" },
	{ id = "call_6", kind = "exec", verb = "Used", target = "ToolSearch" },
	{ id = "call_7", kind = "exec", verb = "Used", target = "example.failure", call = "example · failure", failed = true, output = "Request timed out" },
	{ id = "call_8", kind = "exec", verb = "Ran", target = "zeron [redacted]" },
} :: { any })
ui.command { id = "duplicates", title = "Eight calls", run = function()
	local repeated = {}
	for i = 1, 8 do
		table.insert(repeated, { id = `call_{i}`, kind = "exec", verb = "Used",
			target = "zeron.zeron_discover", call = "zeron · zeron_discover" })
	end
	tools:set(repeated)
end }
ui.command { id = "long_input", title = "Long arguments", run = function()
	tools:set_key({ 4, "call" }, "example · lookup\n[\n" .. string.rep('  "record",\n', 60) .. '  "end"\n]')
end }
ui.command { id = "result", title = "Tool finished", run = function()
	tools:set_key({ 1, "output" }, "Available tools")
end }
ui.command { id = "dark", title = "Dark", run = function() ui.theme.follow_system(false) ui.theme.current:set("zeron-dark") end }
ui.command { id = "light", title = "Light", run = function() ui.theme.follow_system(false) ui.theme.current:set("zeron-light") end }
return ui.scroll {
	w_full = true, h_full = true, bg = "$zeron.window",
	ui.column {
		w_full = true, p = "$space.4",
		Activity {
			key = "calls",
			summary = function() return "Called 8 tools" end,
			tools = function() return tools:get() end,
		},
	},
}
