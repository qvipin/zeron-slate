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

-- One question for many is the same answers, by link.
local batches = ui.state("test_pr_batches", 0)
pulls.fetch_many = function(prs: { any }, done: (any) -> ())
	batches:add(1)
	local out, left = {}, #prs
	for _, pr in prs do
		pulls.fetch(pr, nil, nil, function(d: any)
			out[pr.url:lower()] = d
			left -= 1
			if left == 0 then done(out) end
		end)
	end
end

-- The combined lookup is available when GitHub (Slate) is enabled.
-- Keep the PR-only stub above to cover built-in GitHub and manual PR linking.
pulls.fetch_number = function(repo: string, n: number, done: (any) -> ())
	asked:add(1)
	local function answer()
		if n == 404 then done(nil) return end
		local issue = n >= 400 or n == 77
		local path = if issue then "issues" else "pull"
		local base = if n == 405 then "other/repo" else repo
		done({
			__typename = if n == 408 then "Discussion" elseif n == 409 then "PullRequest" elseif issue then "Issue" else "PullRequest",
			url = `https://github.com/{base}/{path}/{n}`,
			number = if n == 407 then n+1 else n,
			title = if issue then `Fix issue {n}` else `Change {n}`,
			state = if n == 410 then "CLOSED" elseif n == 43 or n == 411 then "MERGED" else "OPEN",
			isDraft = n == 42, headRefName = if not issue then `work-{n}` else nil,
			baseRefName = if not issue then "main" else nil,
		})
	end
	if n == 77 then pending = answer else answer() end
end
return true
