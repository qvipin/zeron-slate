--!strict
local Markdown = require("@ds/markdown")
local Button = require("@ds/button")
local IconButton = require("@ds/icon_button").IconButton
local FadeText = require("@ds/fade_text")
local git = require("@ds/git")
local EmptyState = require("@ds/empty_state")
local DetailUI = require("./detail_ui")
local locale = require("@ds/locale")
local people = require("@ds/people")
local skeleton = require("@ds/skeleton")
local banner = require("@ds/banner")

local FIELDS = [[
  number title url state updatedAt repository { nameWithOwner }
  author { login avatarUrl(size: 96) }
  labels(first: 12) { nodes { name color } }
  assignees(first: 10) { nodes { login } }
]]
local SEARCH = [[
query($q: String!, $after: String) {
  search(query: $q, type: ISSUE, first: 30, after: $after) {
    issueCount pageInfo { hasNextPage endCursor }
    nodes { ... on Issue { ]] .. FIELDS .. [[ } }
  }
}]]
local DETAIL = [[
query($owner: String!, $name: String!, $number: Int!, $after: String) {
  repository(owner: $owner, name: $name) {
    issue(number: $number) { ]] .. FIELDS .. [[
      createdAt body
      comments(first: 30, after: $after) {
        totalCount pageInfo { hasNextPage endCursor }
        nodes { id author { login avatarUrl(size: 64) } body createdAt }
      }
    }
  }
}]]

local function parse(url: string): (string?, string?, number?)
	local owner, name, n = url:match("^https://github%.com/([%w%-]+)/([%w%._%-]+)/issues/([1-9]%d*)$")
	if not n or #n > 10 or (tonumber(n) or 0) > 2147483647 or name == "." or name == ".." then
		return nil, nil, nil
	end
	return owner, name, tonumber(n)
end

local function valid(item: any): boolean
	if type(item) ~= "table" or type(item.url) ~= "string" or type(item.title) ~= "string" then return false end
	local owner, repo, n = parse(item.url)
	return owner ~= nil and n == item.number and item.repository ~= nil
		and item.repository.nameWithOwner == `{owner}/{repo}` and (item.state == "OPEN" or item.state == "CLOSED")
end

return function(zeron: any, pulls: any)
	local M = { repository = pulls.repository }
	local function detail(url: string, after: string?): any
		return pulls.task(function(resolve, reject)
			local owner, name, number = parse(url)
			if not owner then reject(zeron.s("issues.missing")) return end
			pulls.graphql(DETAIL, { owner = owner, name = name, number = number, after = after }):after(function(data: any)
				local item = data.repository and data.repository.issue
				if not valid(item) or item.url:lower() ~= url:lower() then
					reject(zeron.s("issues.missing"))
					return
				end
				resolve(item)
			end, reject)
		end)
	end

	function M.list(repository: string?, options: any): any
		local filter = options.filter
		local query = (options.query or ""):match("^%s*(.-)%s*$")
		local number = query:match("^#([1-9]%d*)$")
		return pulls.task(function(resolve, reject)
			if repository and number then
				detail(`https://github.com/{repository}/issues/{number}`, nil):after(function(item: any)
					item.repository = item.repository.nameWithOwner
					resolve({ items = {item}, totalCount = 1 })
				end, reject)
				return
			end
			local scope = if repository then `repo:{repository}` elseif filter == "assigned" or filter == "created"
				then "archived:false" else "archived:false involves:@me"
			local state = if filter == "closed" then "is:closed" else "is:open"
			local who = if filter == "assigned" then "assignee:@me" elseif filter == "created" then "author:@me" else ""
			local q = `{scope} is:issue {state} {who} sort:updated-desc {query}`
			pulls.graphql(SEARCH, { q = q, after = options.after }):after(function(data: any)
				local search = data.search
				if not search or not search.nodes then reject(zeron.s("issues.failed")) return end
				local items = {}
				for _, issue in search.nodes do
					if valid(issue) and (not repository or issue.repository.nameWithOwner:lower() == repository:lower()) then
						issue.repository = issue.repository.nameWithOwner
						table.insert(items, issue)
					end
				end
				local page = search.pageInfo or {}
				resolve({ items = items, nextCursor = if page.hasNextPage then page.endCursor else nil, totalCount = search.issueCount })
			end, reject)
		end)
	end

	local function line(text: string): Node
		return ui.text { text, literal = true, text_size = "$font.size.sm", color = "$text.secondary", w_full = true }
	end

	-- Keep the disclosure preference across issue tabs and refreshes.
	local description_open = ui.persist("github_issue_description_open", true)
	local places = require("./places")()
	local Viewer = ui.component(function(props: {tab: any}): Node
		local url = (props.tab.data or {}).url
		local owner, repo, number = parse(if type(url) == "string" then url else "")
		if not owner then return line(zeron.s("issues.missing")) end
		local current = ui.use_state(nil :: any)
		local revision = ui.use_state(0)
		local narrow = ui.use_state(false)
		-- Let short discussions size the panel so the action follows the
		-- last comment. The scroll viewport shrinks to fit longer threads.
		local content_height = ui.use_state(240)
		local place = places.key(props.tab, url)
		local tab = ui.use_state(places.of(place).tab or "summary")
		ui.effect(function()
			places.keep(place, tab:get(), nil)
		end)
		local error_text = ui.use_state(nil :: string?)
		local busy = ui.use_state(false)
		local disposed = false
		local failed_cursor: string? = nil
		ui.on_cleanup(function() disposed = true end)
		local function load(after: string?)
			if busy:peek() then return end
			busy:set(true)
			error_text:set(nil)
			detail(url, after):after(function(item: any)
				if disposed then return end
				if after and current:peek() then
					local comments = table.clone(current:peek().comments.nodes)
					for _, comment in item.comments.nodes do table.insert(comments, comment) end
					item.comments.nodes = comments
				end
				current:set(item)
				revision:add(1)
				busy:set(false)
			end, function(why: any)
				if disposed then return end
				failed_cursor = after
				error_text:set(tostring(why))
				busy:set(false)
			end)
		end
		load(nil)
		local slug = `{owner}/{repo}`
		local reference = `{slug} #{number}`
		local function who(author: any): people.Who
			local login = if author and author.login then author.login else zeron.s("people.someone")
			local avatar = author and author.avatarUrl
			local src = if type(avatar) == "string" and avatar:match("^https://avatars%.githubusercontent%.com/")
				then function(): string return avatar end else nil
			return { id = login, name = login, src = src }
		end

		local function values(list: any, field: string, prefix: string): Node?
			local rows: { Node } = {}
			for _, item in (list and list.nodes) or {} do
				if type(item[field]) == "string" then
					local name = prefix .. item[field]
					local color = if type(item.color) == "string" and item.color:match("^%x%x%x%x%x%x$") then "#" .. item.color else nil
					table.insert(rows, ui.row {
						items = "center", gap = "$zeron.space.tight", max_w = "100%", min_w = 0,
						if color then ui.div { w = 7, h = 7, shrink = 0, rounded = "$radius.full", bg = color, aria_hidden = true } else nil,
						FadeText {
							name, literal = true, tooltip = name, min_w = 0, shrink = 1,
							text_size = "$font.size.md", line_height = DetailUI.line_height, color = "$text.primary",
						},
					})
				end
			end
			if #rows == 0 then return nil end
			return ui.row { grow = 1, min_w = 0, flex_wrap = true, gap = "$zeron.space.tight", table.unpack(rows) }
		end

		local function summary(item: any): Node
			local stamp = DetailUI.epoch(item.createdAt)
			local elapsed = if stamp then os.time() - stamp else nil
			local compact = narrow:get()
			local age = if elapsed then (if compact then locale.ago_short(elapsed) else locale.ago(elapsed)) else nil
			local state = zeron.s(if item.state == "CLOSED" then "issues.closed" else "issues.open")
			local comments = item.comments or {}
			local count = comments.totalCount or #(comments.nodes or {})
			local rows: { Node } = {}
			local function fact(key: string, icon: string, label: string, value: Node?, click: (() -> ())?)
				if value then
					table.insert(rows, DetailUI.fact(`github-issue-{key}`, DetailUI.fact_icon(icon, nil), label, value, click, nil, compact))
				end
			end
			fact("repository", "folder", zeron.s("issues.repository"), ui.row {
				grow = 1, min_w = 0, items = "center", gap = "$zeron.space.tight",
				FadeText { slug, tooltip = slug, shrink = 1, min_w = 0, text_size = "$font.size.md", color = "$text.primary" },
				ui.text { `#{number}`, literal = true, shrink = 0, tabular = true, text_size = "$font.size.md", color = "$text.secondary" },
			})
			fact("assignees", "users-group-rounded", zeron.s("issues.assigned_to"), values(item.assignees, "login", "@"))
			fact("labels", "tag", zeron.s("issues.labels"), values(item.labels, "name", ""))
			fact("comments", "chat-round-line", zeron.s("viewer.facts.comments"),
				DetailUI.value_text(zeron.s("viewer.facts.comment_count", { n = count })), function()
					tab:set("activity")
				end)
			local title = DetailUI.title_block("github-issue-head", reference, item.title, who(item.author), age, state, compact)
			local facts = ui.column {
				id = "github-issue-facts", w_full = true,
				gap = if compact then "$zeron.space.hair" else "$space.1",
				table.unpack(rows),
			}
			local description = DetailUI.section("github-issue-description", zeron.s("viewer.description"), nil,
				function(): boolean return description_open:get() end,
				function(on: boolean) description_open:set(on) end,
				function(): Node
					return if item.body and item.body:match("%S") then DetailUI.prose("md", Markdown { text = item.body })
						else line(zeron.s("viewer.no_description"))
				end)
			return DetailUI.summary(title, facts, description, compact)
		end

		local function timeline(item: any): Node
			local comments = item.comments or {}
			local events: { git.Event } = {}
			for _, comment in comments.nodes or {} do
				local body = comment.body or ""
				table.insert(events, {
					kind = "comment", at = DetailUI.epoch(comment.createdAt) or os.time(),
					who = who(comment.author), body = body,
					content = if body ~= "" then DetailUI.prose("sm", Markdown { text = body }) else nil,
				})
			end
			local page = comments.pageInfo
			return ui.column {
				id = "github-issue-activity", w_full = true, gap = "$space.3", pb = "$space.3",
				if #events == 0 then EmptyState { title = zeron.s("viewer.facts.comment_count", { n = 0 }), size = "sm" }
					else git.activity(events),
				if page and page.hasNextPage and page.endCursor then Button {
					zeron.t("board.load_more"), tone = "ghost", size = "sm", disabled = busy,
					on_click = function() load(page.endCursor) end,
				} else nil,
			}
		end

		local function content(): Node
			local item = current:peek()
			if not item then
				return ui.column {
					w_full = true, gap = "$space.3", role = "status", label = zeron.s("issues.loading"),
					skeleton.Bar { w = "85%", h = 16 },
					skeleton.Bar { w = "55%", h = 16 },
					skeleton.Bar { w = "65%", h = 12 },
				}
			end
			return if tab:peek() == "activity" then timeline(item) else summary(item)
		end

		local actions = ui.row {
			gap = "$space.1", items = "center", shrink = 0,
			IconButton { icon = "refresh", size = "sm", tone = "quiet", label = zeron.s("viewer.refresh"), disabled = busy, on_click = function() load(nil) end },
			IconButton { icon = "arrow-up-right", role = "link", size = "sm", tone = "quiet", label = zeron.s("viewer.open_github"), on_click = function() zeron.open_url(url) end },
			IconButton {
				icon = "copy", size = "sm", tone = "quiet", label = zeron.s("git_history.copy_link"),
				on_click = function()
					ui.clipboard.write(url)
					zeron.toast(zeron.s("git_history.copied"))
				end,
			},
		}
		local offset = ui.use_state(0)
		ui.effect(function()
			tab:get()
			offset:set(0)
		end)
		return ui.column {
			class = "github-issue", w_full = true, shrink = 1, min_h = 0, items = "center",
			on_resize = function(size)
				local compact = size.w < 340
				if compact ~= narrow:peek() then narrow:set(compact) end
			end,
			ui.column {
				w_full = true, max_w = 712, shrink = 0, px = "$space.4", pt = "$space.3", pb = "$space.4",
				DetailUI.top_bar("github-issue-tabs", reference, tab, {
					{ value = "summary", label = zeron.s("viewer.tabs.summary") },
					{ value = "activity", label = zeron.s("viewer.tabs.activity") },
				}, actions, true),
			},
			ui.scroll {
				shrink = 1, min_h = 0, w_full = true, selectable = true, h = content_height, offset = offset,
				ui.column {
					w_full = true, px = "$space.4", gap = "$space.2", items = "center",
					on_resize = function(size)
						local h = math.ceil(size.h)
						if h > 0 and h ~= content_height:peek() then content_height:set(h) end
					end,
					ui.show(function(): boolean return error_text:get() ~= nil end, function(): Node
						return banner.Callout {
							tone = "danger", title = zeron.s("issues.failed"), body = error_text:peek() or "",
							action = { label = zeron.s("board.try_again"), on_click = function() load(failed_cursor) end },
						}
					end),
					ui.presence(function(): string?
						if not current:get() and error_text:get() then return nil end
						return `{revision:get()}:{tab:get()}:{narrow:get()}`
					end, content, { w_full = true, max_w = 680 }),
				},
			},
		}
	end)
	function M.viewer(tab: any): Node
		return Viewer { tab = tab }
	end
	return M
end
