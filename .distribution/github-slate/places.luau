--!strict
-- Which of its pages a pull request or an issue is on, for each panel it is
-- open in (`tab.place`: that chat's), so coming back to a chat shows the page
-- it was left on. Kept across launches, as the panel's tabs are.
local MOST = 100

type Place = { tab: string?, file: string?, at: number }

return function()
	local places = ui.persist("github_places", {} :: { [string]: Place })
	local M = {}

	function M.key(tab: any, url: any): string
		local data = tab.data or {}
		return `{tab.place or data.session or ""} {url or ""}`
	end

	function M.of(key: string): Place
		return places:peek()[key] or { at = 0 }
	end

	function M.keep(key: string, tab: string, file: string?)
		local was = M.of(key)
		if (was.tab or "summary") == tab and was.file == file then
			return
		end
		local now = table.clone(places:peek())
		now[key] = { tab = tab, file = file, at = os.time() }
		local n, oldest = 0, nil :: string?
		for k, p in now do
			n += 1
			if not oldest or p.at < now[oldest].at then
				oldest = k
			end
		end
		if n > MOST and oldest then
			now[oldest] = nil
		end
		places:set(now)
	end

	return M
end
