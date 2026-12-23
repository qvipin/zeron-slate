-- A project's tile, as every screen draws it (ds/tile): its hue, and what stands on it.

local sessions = require("@account/sessions")
local projects = require("@account/projects")
local default = require("@app/screens/shell/project_default")
local extra = require("@ds/project_art_cache")

local M = {}

export type Look = { hue: string, emoji: string?, src: string? }

M.HUES = { "violet", "indigo", "blue", "sky", "cyan", "teal", "emerald", "lime", "amber", "orange", "rose", "pink" }

local by_id = ui.computed(function(): { [string]: sessions.Project }
	local out: { [string]: sessions.Project } = {}
	for _, p in sessions.projects:get() do
		out[p.id] = p
	end
	return out
end)

function M.hue(id: string): string
	local p = by_id:get()[id]
	return if p then default.hue(p) else default.hue_of(id)
end

local files = ui.state("project_look_files", {} :: { [string]: string | false })
local artworks = ui.state("project_look_artwork", {} :: { [string]: string | false })
local asking: { [string]: boolean } = {}

-- (`version`: a search's, let go if a reload began since.)
local revisions: { [string]: number } = {}
local answers: { { map: State<{ [string]: string | false }>, key: string, value: string | false, asked: string, version: number? } } = {}
local function write_answers()
	if #answers == 0 then
		return
	end
	local got = answers
	answers = {}
	local maps: { [any]: { [string]: string | false } } = {}
	for _, a in got do
		if a.version and revisions[a.key] ~= a.version then
			continue
		end
		local next = maps[a.map]
		if not next then
			next = table.clone(a.map:peek())
			maps[a.map] = next
		end
		next[a.key] = a.value
		asking[a.asked] = nil
	end
	for map, next in maps do
		(map :: any):set(next)
	end
end
local writing = false
local function with(map: State<{ [string]: string | false }>, key: string, value: string | false, asked: string, soon: boolean?, version: number?)
	table.insert(answers, { map = map, key = key, value = value, asked = asked, version = version })
	if soon then
		ui.after(0, write_answers)
	elseif not writing then
		writing = true
		ui.after(100, function()
			writing = false
			write_answers()
		end)
	end
end

local function want_file(url: string)
	if files:peek()[url] ~= nil or asking[url] then
		return
	end
	asking[url] = true
	local ok = pcall(function()
		projects.icon_file(url):after(function(path: any)
			with(files, url, if type(path) == "string" and path ~= "" then path else false, url, true)
		end, function()
			with(files, url, false, url, true)
		end)
	end)
	if not ok then
		asking[url] = nil
	end
end

type Source = { key: string, copies: { sessions.Project } }
local sources = ui.computed(function(): { [string]: Source }
	local all = sessions.projects:get()
	local grouped = default.group_copies(all)
	local out: { [string]: Source } = {}
	for _, p in all do
		local copies = grouped[p.id] or { p }
		out[p.id] = { key = `{default.key(p)}@{copies[1].id}`, copies = copies }
	end
	return out
end)
local function source_of(p: sessions.Project): Source
	return sources:get()[p.id] or { key = p.id, copies = { p } }
end

-- A native icon can change without changing its filename. The file API
-- returns a content-addressed image, which bypasses the old decoded bitmap.
-- One above the project's own folder (a project inside a bigger repository)
-- isn't the project's to read: it's read as a chat here reads a file
-- elsewhere on this computer, a chat in the project's own folder first (a
-- worktree's may be gone), then its others, then any. `done`'s second is
-- whether it was read again: when not, `src` may still draw its old picture.
local MOST_READERS = 4
local function fresh_image(p: sessions.Project, src: string, done: (string, boolean) -> ())
	-- (Another computer's artwork comes content-addressed already.)
	if p.device ~= sessions.here:peek() then
		done(src, true)
		return
	end
	local readers: { { target: any, path: string } } = {}
	local prefix = p.path .. "/"
	if src:sub(1, #prefix) == prefix then
		table.insert(readers, { target = { space = p.id, device = p.device, root = p.path }, path = src:sub(#prefix + 1) })
	end
	local inside, own, others = {}, {}, {}
	for _, c in (sessions.now:peek() :: any).chats or {} do
		if c.device == nil or c.device == p.device then
			table.insert(if c.project ~= p.id then others elseif c.cwd == p.path then inside else own, { target = { chat = c.id, device = p.device, root = c.cwd }, path = src })
		end
	end
	for _, list in { inside, own, others } do
		for _, reader in list do
			if #readers < MOST_READERS then
				table.insert(readers, reader)
			end
		end
	end
	local api = require("@app/screens/files/api")
	local function try(i: number)
		local reader = readers[i]
		if not reader then
			done(src, false)
			return
		end
		local function on()
			try(i + 1)
		end
		api.read(reader.target, reader.path):after(function(file: any)
			if not file then
				return on()
			end
			api.image(reader.target, reader.path, file.checkout or ""):after(function(image: any)
				if image and image.src then
					done(image.src, true)
				else
					on()
				end
			end, on)
		end, on)
	end
	try(1)
end

local function want_artwork(p: sessions.Project, refresh: ((string) -> ())?)
	local source = source_of(p)
	local key, asked = source.key, `art:{source.key}`
	if not refresh and (artworks:peek()[key] ~= nil or asking[asked]) then return end
	local version = (revisions[key] or 0) + 1
	revisions[key], asking[asked] = version, true
	local function finish(src: string?, read: boolean?)
		if revisions[key] ~= version then return end
		-- (As the window opens, every project's answer comes at once: written
		-- together, as Zeron's are.)
		if not refresh then
			with(artworks, key, src or false, asked, false, version)
			return
		end
		asking[asked] = nil
		-- (Not read again: the picture it has stays, and says so.)
		if src and read == false then
			if not artworks:peek()[key] then
				artworks:set_key(key, src)
			end
			refresh("kept")
			return
		end
		artworks:set_key(key, src or false)
		if src then
			refresh("found")
		elseif p.git and p.device == sessions.here:peek() then
			extra.fetch(p, refresh)
		else
			refresh("missing")
		end
	end
	local function try(i: number)
		if revisions[key] ~= version then return end
		local copy = source.copies[i]
		if not copy then return finish(nil) end
		local ok = pcall(function()
			projects.artwork(copy, function(src: string?)
				if revisions[key] ~= version then return end
				if not src then
					try(i + 1)
				elseif refresh then
					fresh_image(copy, src, finish)
				else
					finish(src)
				end
			end)
		end)
		if not ok then try(i + 1) end
	end
	try(1)
end

local listeners: { [string]: { (string) -> () } } = {}
function M.reload(p: sessions.Project, done: (string) -> ())
	local key = source_of(p).key
	local active = listeners[key]
	if active then
		table.insert(active, done)
		return
	end
	listeners[key] = { done }
	want_artwork(p, function(result)
		local callbacks = listeners[key]
		listeners[key] = nil
		for _, callback in callbacks do callback(result) end
	end)
end

ui.effect(function()
	if sessions.state:get() ~= "ready" then
		return
	end
	for _, p in sessions.projects:get() do
		local icon = p.icon
		if icon and icon.image then
			want_file(icon.image)
		elseif not (icon and icon.emoji) then
			want_artwork(p)
		end
	end
end)

function M.file(url: string?): string?
	if not url or url == "" then
		return nil
	end
	local f = files:get()[url]
	if f == nil then
		want_file(url)
	end
	return if f then f else nil
end

function M.artwork(p: sessions.Project): string?
	local a = artworks:get()[source_of(p).key]
	if a == nil then
		want_artwork(p)
	end
	return if a then a else nil
end

function M.of(p: sessions.Project): Look
	local icon = p.icon
	local hue = (icon and icon.hue) or default.hue(p)
	if icon and icon.image then
		return { hue = hue, src = M.file(icon.image) }
	elseif icon and icon.emoji then
		return { hue = hue, emoji = icon.emoji }
	end
	return { hue = hue, src = M.artwork(p) }
end

function M.by_id(id: string?): Look?
	if not id then
		return nil
	end
	local p = by_id:get()[id]
	return if p then M.of(p) else nil
end

return M
