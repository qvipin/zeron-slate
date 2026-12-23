--!strict

local zeron = require("./zeron")("github-slate")
local Badge = require("./badge")
local CardRow = require("./card_row")
local pulls = require("./pulls")(zeron)
local watch = require("./watch")(zeron, pulls)
local Viewer = require("./viewer")(zeron, pulls)
local Board = require("./board")(zeron, pulls, false)
require("./notices")(zeron, watch)

local function pr_badge(id: string, panel: any): Node
	local pr = watch.pr(id)
	return ui.show(function(): boolean
		return pr() ~= nil
	end, Badge {
		words = zeron,
		pr = pr,
		on_open = function(e: any?)
			local now = pr()
			-- (⌘ held, or Ctrl elsewhere: on GitHub, in the default browser.)
			if now and e and e.cmd then
				zeron.open_url(now.url)
			elseif now and panel then
				zeron.open({ session = id })
				panel.open_tab {
					kind = "github-pr",
					title = if now.title and now.title ~= "" then now.title else `#{now.number}`,
					icon = "pull-request",
					data = { url = now.url, number = now.number, session = id },
				}
			end
		end,
	})
end

local function badge_at(at: string): () -> Node
	return function(): Node
		local function given(name: string): any
			local ok, value = pcall(ui.use_context, name, nil)
			return if ok then value else nil
		end
		local function now(value: any): any
			if value ~= nil and type(value) ~= "string" and type(value) ~= "boolean" then
				return value:get()
			end
			return value
		end
		local id = zeron.need("session").id
		local panel = zeron.context("panel")
		local place = given("pr_place")
		local shown = given("sidebar_show_pr")
		local function here(): boolean
			local where = now(place)
			return (if type(where) == "string" then where else "title") == at and now(shown) ~= false
		end
		return ui.show(here, function(): Node
			return pr_badge(id, panel)
		end)
	end
end

zeron.place { at = ".session-title", after = badge_at("title") }
zeron.place { at = ".session-pr", after = badge_at("foot") }

zeron.place {
	at = ".session-card-end",
	after = function(): Node
		local pr = watch.pr(zeron.need("session").id)
		return ui.show(function(): boolean
			return pr() ~= nil
		end, CardRow(pr))
	end,
}

local GitSlot = require("./git_slot")(zeron, watch)
zeron.place {
	at = "slot:git.branch",
	after = GitSlot.build,
}

require("./git_history")(zeron, pulls)

zeron.place {
	at = "slot:zeron.panel.details",
	after = require("./panel_row")(zeron, watch),
}

zeron.tab("github-pr", function(tab: any): Node
	return Viewer { tab = tab }
end)

zeron.page {
	id = "pulls",
	title = zeron.t("page.pulls"),
	icon = "pull-request",
	build = function(page: any): Node
		return Board { page = page, panel = zeron.context("panel") }
	end,
}

local issues = require("./issues")(zeron, pulls)
local IssuesBoard = require("./board")(zeron, issues, true)
zeron.tab("github-issue", issues.viewer)
zeron.page {
	id = "issues",
	title = zeron.t("issues.title"),
	icon = "inbox",
	build = function(page: any): Node
		return IssuesBoard { page = page, panel = zeron.context("panel") }
	end,
}
