-- Keep external file contents out of the project and transcript. The
-- desktop opens a document only after the user confirms its actual path.
local ds = require("@ds")
local sessions = require("@account/sessions")
local files = require("@app/screens/files/api")
local M = {}

local documents = {
	md = true, markdown = true, txt = true, log = true, rst = true, pdf = true,
	png = true, jpg = true, jpeg = true, gif = true, webp = true,
	json = true, yaml = true, yml = true, toml = true, csv = true,
}
-- Source an editor opens. Windows runs some of these by a double click, and
-- a shell or Python file can run anywhere: those show in their folder.
local source = {
	js = true, mjs = true, cjs = true, jsx = true, ts = true, tsx = true, css = true, scss = true,
	c = true, h = true, cc = true, cpp = true, hpp = true, m = true, mm = true,
	rs = true, go = true, swift = true, kt = true, java = true, rb = true, sql = true, xml = true,
}
local function opens(name: string): boolean
	local ext = name:lower():match("%.([a-z0-9]+)$")
	if not ext then return false end
	return documents[ext] == true or (source[ext] == true and ds.Locale.platform() ~= "windows")
end

function M.local_session(s: any): boolean
	return s ~= nil and s.id ~= nil and s.state ~= "missing"
		and type(s.device) == "string" and s.device ~= "" and s.device == sessions.here:peek()
end

local function reveal_label(): string
	return ds.Locale.s("ds.links.reveal", { platform = ds.Locale.platform() })
end

-- What `path` is, for a chat on this Mac; else says why not.
type Picked = { path: string, name: string, dir: string, chat: string, device: string, document: boolean }
local function pick(s: any, path: string): Picked?
	local zh = ui.locale.current == "zh-Hans"
	if not M.local_session(s) then
		ds.toast.show { title = if zh then "只能在文件所在的设备上打开" else "Open this file on the device that hosts the chat." }
		return nil
	end
	local dir, name = path:match("^(/.*)/([^/]+)$")
	if not dir or not name or path:find("[%c\\]") or path:find("//", 1, true) or path:find("\226\128[\170-\174]") or path:find("\226\129[\166-\169]") then
		ds.toast.show { title = if zh then "文件路径无效" else "This file path cannot be opened." }
		return nil
	end
	return { path = path, name = name, dir = dir, chat = s.id, device = s.device, document = opens(name) }
end

-- In its app, or, for what an app could run, shown in its folder.
local function launch(f: Picked)
	local target = { root = f.dir, device = f.device }
	local function reveal()
		files.reveal(target, f.name):after(function() end, function()
			ds.toast.show { title = ui.t("files.workspace.not_revealed", {
				name = f.name, platform = ds.Locale.platform(),
			}), tone = "danger" }
		end)
	end
	if f.document then
		files.open_external(target, f.name):after(function() end, function()
			ds.toast.show {
				title = ui.t("files.workspace.not_opened", { name = f.name }), tone = "danger",
				action = { label = reveal_label(), run = reveal },
			}
		end)
	else
		reveal()
	end
end

-- A file whose own path was pressed (an edited files' row): at once. A link's
-- words can name another file than the one it opens, so those ask first.
function M.open(s: any, path: string)
	local f = pick(s, path)
	if f then launch(f) end
end

-- Each transcript owns its own prompt. Recheck the active chat and device
-- when the user accepts, including after a switch or reconnect.
function M.controller(session: () -> any): ((string) -> (), Node)
	local visible = ui.use_state(false)
	local selected = ui.use_state(nil :: any)
	local zh = ui.locale.current == "zh-Hans"
	local function show(path: string)
		local f = pick(session(), path)
		if not f then return end
		selected:set(f)
		visible:set(true)
	end
	local function perform()
		local f = selected:peek()
		local s = session()
		if not f or not M.local_session(s) or f.chat ~= s.id or f.device ~= s.device then return end
		launch(f)
	end
	local dialog = ds.Dialog {
		open = visible,
		title = if zh then "项目外部文件" else "File outside project",
		body = function(): string
			local f = selected:get()
			return if f then f.path else ""
		end,
		confirm = {
			label = function(): string
				local f = selected:get()
				return if f and f.document then ds.Locale.s("ds.file_viewer.binary.open_default") else reveal_label()
			end,
			on_click = perform,
		},
	}
	return show, dialog
end

return M
