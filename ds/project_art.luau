-- Additional repository artwork for small project icons. Native Zeron
-- artwork, uploaded images and emoji are handled by the caller first.
local M = {}
export type Art = { svg: string, mono: boolean }

-- Prefer a single top-level application over any nested application.
-- Do not treat a plugin's icon or an arbitrary asset as project artwork.
local function rank(path: string): number?
	if path:find("..", 1, true) or path:match("^/") or path:find("\\", 1, true) then return nil end
	local name = path:lower()
	for segment in name:gmatch("[^/]+") do
		if segment == "node_modules" or segment:match("^plugins") or segment == "vendor" or segment == "fixtures" then return nil end
	end
	if name == "favicon.svg" or name == "icon.svg" then return 1 end
	if name == "app/icon.svg" or name == "src/app/icon.svg" or name == "public/favicon.svg" then return 2 end
	local parent = name:match("^([^/]+)/icon%.svg$")
	if parent == "public" or parent == "assets" then return 3 end
	if name:match("/public/favicon%.svg$") or name:match("/app/icon%.svg$") then return 4 end
	return nil
end

function M.pick(found: any): string?
	local best, score = nil, 5
	if type(found) ~= "table" then return nil end
	for _, item in found do
		if item.dir or type(item.path) ~= "string" then continue end
		local priority = rank(item.path)
		if priority and priority < score then
			best, score = item.path, priority
		elseif priority == score and best ~= item.path then
			best = nil -- Ambiguous monorepo: keep the generated mark.
		end
	end
	return best
end

-- Only self-contained vector shapes, no references or embedded content.
function M.vector(text: any): Art?
	if type(text) ~= "string" or #text > 65536 then return nil end
	-- Theme-aware monochrome favicons use the current text colour.
	-- Zeron renders SVG paths, without a browser's CSS media queries.
	local mono = false
	if text:find("prefers-color-scheme", 1, true) and text:find("<style>", 1, true) then
		text = text:gsub("<style>.-</style>", "")
		mono = true
	end
	local s = string.lower(text)
	if not s:match("^%s*<svg%s") or not s:match("</svg>%s*$") or not s:find("viewbox=") then return nil end
	if s:find("<!") or s:find("<?", 1, true) or s:find("href") or s:find("url%s*%(") or s:find("%son%a+%s*=") then return nil end
	local shapes = { svg=true, g=true, path=true, circle=true, ellipse=true, rect=true, line=true, polyline=true, polygon=true }
	local drawn = false
	for tag in s:gmatch("</?([^%s/>]+)") do
		if not shapes[tag] then return nil end
		if tag ~= "svg" and tag ~= "g" then drawn = true end
	end
	return if drawn then { svg = text, mono = mono } else nil
end

function M.lookup(api: any, target: any, done: (Art?, boolean?) -> ())
	local function miss() done(nil, true) end
	local function request(call: () -> any, accept: (any) -> ())
		local ok = pcall(function() call():after(accept, miss) end)
		if not ok then miss() end
	end
	request(function() return api.search(target, "icon.svg") end, function(found)
		local path = M.pick(found)
		if not path then return done(nil, false) end
		request(function() return api.read(target, path) end, function(file)
			if not file or file.truncated then return miss() end
			done(M.vector(file.text), false)
		end)
	end)
end

return M
