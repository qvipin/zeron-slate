-- A chat's links' context menus where they aren't the web's (ds/markdown's `link_menu`; ds/links makes the entries): a chat mentioned   Open, Copy link (its Zeron

local ds = require("@ds")
local Links = require("@ds/links")
local Pulls = require("@app/screens/shell/plugin_links")
local FileLinks = require("@app/screens/chat/file_links")
local sessions = require("@account/sessions")
local files = require("@app/screens/files/api")

local function base_name(path: string): string
	return string.match(path, "([^/]+)/?$") or path
end

return function(open: (target: string) -> (), session: () -> any?): (target: string) -> { Links.Entry }?
	return function(target: string): { Links.Entry }?
		local chat = string.match(target, "^zeron%-chat:([%w%-_]+)$")
		if chat then
			return Links.chat {
				open = function()
					open(target)
				end,
				copy = function()
					sessions.link(chat):after(function(link: any)
						if type(link) == "string" then
							Links.copy(link)
						end
					end, function()
						ds.toast.show { title = ui.t("ds.links.link_not_ready"), tone = "danger" }
					end)
				end,
			}
		end
		local s = session()
		if Links.web(target) then
			local pr = if s and s.id then Pulls.reference(target, nil) else nil
			if not pr then
				return nil
			end
			local id = s.id
			local remove = Pulls.contains(id, pr.url)
			local entries = Links.web_items(target)
			table.insert(entries, {
				label = if remove then "Unlink from this chat" else "Link to this chat",
				icon = if remove then "close" else "pull-request",
				on_select = function()
					if remove then
						Pulls.unlink(id, pr)
					else
						Pulls.resolve(id, pr, true, function()
							ds.toast.show { title = "Couldn’t verify this pull request on GitHub.", tone = "warning" }
						end)
					end
				end,
			})
			return entries
		end
		local cwd = if s then s.cwd else nil
		local r = FileLinks.resolve(target, cwd)
		if not r then
			return {}
		end
		local path = r.path
		if r.outside then
			return Links.file { path = path }
		end
		local here = s ~= nil and (s.device == nil or s.device == sessions.now:peek().here)
		local items = Links.file {
			open = function()
				open(target)
			end,
			reveal = if here and s and cwd
				then function()
					files.reveal({ chat = s.id, device = s.device, root = cwd }, path):after(function() end, function()
						ds.toast.show { title = ui.t("files.workspace.not_revealed", { name = base_name(path), platform = ds.Locale.platform() }), tone = "danger" }
					end)
				end
				else nil,
			path = if cwd then `{(string.gsub(cwd, "/+$", ""))}/{path}` else path,
		}
		-- Local HTML demos may exceed the viewer limit. Opening them with
		-- the OS requires an explicit selection, never a normal link click.
		if here and s and cwd and string.match(string.lower(path), "%.html?$") then
			table.insert(items, 2, {
				label = ds.Locale.s("ds.file_viewer.binary.open_default"),
				icon = "arrow-up-right",
				on_select = function()
					files.open_external({ chat = s.id, device = s.device, root = cwd }, path):after(function() end, function()
						ds.toast.show { title = ui.t("files.workspace.not_opened", { name = base_name(path) }), tone = "danger" }
					end)
				end,
			})
		end
		return items
	end
end
