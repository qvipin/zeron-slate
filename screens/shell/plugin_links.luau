-- A web link a built-in plugin can show itself: a pull request's, in the GitHub plugin's tab beside the chat, while that plugin is on and its "Open pull request l

local boundary = require("@app/screens/shell/boundary")

local M = {}

local passing = false

function M.unclaimed(open: () -> ())
	passing = true
	local ok, why = pcall(open)
	passing = false
	if not ok then
		error(why, 0)
	end
end

local settings = ui.shared("plugins.settings", {} :: { any })

function M.pull_request(url: string): (string?, number?)
	local base, number, rest = string.match(url, "^(https://github%.com/[%w%-%._]+/[%w%-%._]+/pull/(%d+))(.*)$")
	if not base or not (rest == "" or string.find(rest, "^[/?#]")) then
		return nil, nil
	end
	return base, tonumber(number)
end

-- Slate: "GitHub (Slate)", a person's copy of the GitHub plugin with Slate's
-- pull request panel, takes the links while it's on; else Zeron's own does.
local PLUGINS = { "github-slate", "github" }

local function owner(): string?
	local on: { [string]: boolean } = {}
	for _, entry in settings:peek() do
		on[entry.plugin] = entry.values ~= nil and entry.values.open_pr_links == true
	end
	for _, id in PLUGINS do
		if on[id] then
			return id
		end
	end
	return nil
end

function M.take(session: any, url: string): boolean
	local plugin = owner()
	if passing or not session or not plugin then
		return false
	end
	local address, number = M.pull_request(url)
	if not address then
		return false
	end
	local panel: any = boundary.load("@app/screens/panel")
	if not panel or not panel.open_plugin_tab then
		return false
	end
	panel.open_plugin_tab(session, {
		plugin = plugin,
		kind = "github-pr",
		title = `#{number}`,
		icon = "pull-request",
		data = { url = address, number = number, session = session.id },
	})
	return true
end

return M
