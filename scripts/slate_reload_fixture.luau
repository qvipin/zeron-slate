local root = require("./shell_fixture")
local api = require("@app/screens/files/api") :: any
local projects = require("@account/projects") :: any
local mode = ui.state("favicon_file", "missing")
local pending = nil
local function answer(data)
	return { after = function(_, ok) ui.after(0, function() ok(data) end) end }
end
local svg = {
	first = '<svg viewBox="0 0 16 16"><circle cx="8" cy="8" r="6" fill="#a78bfa"/></svg>',
	second = '<svg viewBox="0 0 16 16"><path d="M8 0 10 6 16 8 10 10 8 16 6 10 0 8 6 6Z" fill="#40c496"/></svg>',
}
projects.artwork = function(p, done)
	local file = mode:peek()
	-- (`above`: the repository's, over the project's own folder.)
	local path = if file:find("above") then "/work/public/icon.png" elseif file:find("png") then p.path .. "/public/icon.png" else nil
	ui.after(0, function() done(path) end)
end
api.search = function(target, query)
	if mode:peek() == "error" then error("offline") end
	if mode:peek() == "missing" or target.space ~= "atlas" then return answer({}) end
	return answer({{path="public/favicon.svg"}})
end
api.read = function(target, path)
	if path == "public/icon.png" then return answer({checkout="checkout"}) end
	if path == "/work/public/icon.png" then
		if not target.chat or mode:peek() == "above_lost" then return { after = function(_, _ok, no) ui.after(0, function() no("no") end) end } end
		return answer({checkout=""})
	end
	if mode:peek() == "slow" then
		return {after = function(_,ok) pending = function() ok({text=svg.first}) end end}
	end
	return answer({text=svg[mode:peek()]})
end
api.image = function(target, path, checkout)
	return answer({src = if mode:peek():find("1") then "assets/slate/himalaya-night.jpg" else "./assets/slate/himalaya-night.jpg"})
end
ui.command {id="finish_old",title="Finish initial search",run=function() if pending then pending() end end}
return root
