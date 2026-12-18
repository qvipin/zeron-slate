-- Project-free chats store a portable ~/.zeron/scratch/<id> as cwd. Tools
-- can report the host's expanded absolute path. Return only the suffix for
-- this exact scratch directory; the file viewer still resolves it by chat ID.
local function relative(path: string, cwd: string?): string?
	if not cwd or not cwd:match("^~/%.zeron/scratch/[^/]+/*$") then return nil end
	local windows = path:match("^%a:/") ~= nil
	if not windows and path:sub(1, 1) ~= "/" then return nil end
	local folder = cwd:sub(2):gsub("/+$", "") .. "/"
	local name = if windows then path:lower() else path
	local start = name:find("/.zeron/scratch/", 1, true)
	if not start or name:sub(start, start + #folder - 1) ~= (if windows then folder:lower() else folder) then return nil end
	if path:find("//", 1, true) or path:find("/%.%./") or path:find("/%./") then return nil end
	local file = path:sub(start + #folder)
	return if file ~= "" then file else nil
end

return relative
