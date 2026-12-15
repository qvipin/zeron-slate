-- One lookup per checkout. Explicit reloads supersede any search in flight.
local art = require("@self/project_art")
local M = {}
type Project = { id: string, path: string? }
type Image = { svg: string, mono: boolean, revision: number }
local images = ui.state("slate_project_art", {} :: { [string]: Image })
local requests: { [string]: number } = {}

local function key(p: Project): string
	return p.id .. ":" .. (p.path or "")
end

function M.get(p: Project): Image?
	return images:get()[key(p)]
end

function M.searched(p: Project): boolean
	return requests[key(p)] ~= nil
end

function M.fetch(p: any, done: ((string) -> ())?)
	local k = key(p)
	if not done and requests[k] then return end
	local version = (requests[k] or 0) + 1
	requests[k] = version
	local target = { space = p.id, root = p.path, device = p.device }
	art.lookup(require("@app/screens/files/api"), target, function(image, failed)
		if requests[k] ~= version then return end
		if not failed then
			local old = images:peek()[k]
			images:set_key(k, if image then {
				svg = image.svg, mono = image.mono, revision = (if old then old.revision else 0) + 1,
			} else nil)
		end
		if done then done(if failed then "error" elseif image then "found" else "missing") end
	end)
end

return M
