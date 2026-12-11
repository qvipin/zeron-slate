-- Test host for the GitHub detail call. The UI still parses the reply,
-- debounces the input and decides when the match is safe to display.
local pulls = require("@app/screens/shell/plugin_links") :: any
local asked = ui.state("test_pr_asked", 0)
local observed = ui.state("pr_test_states", {} :: { [string]: string })
local pending: (() -> ())? = nil
ui.command {
	id = "deliver_pr",
	title = "Deliver the pending PR response",
	run = function()
		local f = pending
		pending = nil
		if f then
			f()
		end
	end,
}
pulls.fetch = function(pr: any, session: string?, project: string?, done: (any) -> ())
	asked:add(1)
	local n = pr.number
	local function answer()
		if n == 404 then
			done(nil)
		elseif n == 405 then
			done({ url = "https://github.com/other/repo/pull/405", number = n, title = "Wrong repo", state = "OPEN" })
		elseif n == 406 then
			done({ url = pr.url:gsub("/pull/", "/issues/"), number = n, title = "Issue only", state = "OPEN" })
		else
			done({ url = pr.url, number = n, title = `Change {n}`, state = observed:peek()[tostring(n)] or (if n == 43 then "MERGED" else "OPEN"), isDraft = n == 42, headRefName = `work-{n}`, baseRefName = "main" })
		end
	end
	if n == 77 then
		pending = answer
	else
		answer()
	end
end
return true
