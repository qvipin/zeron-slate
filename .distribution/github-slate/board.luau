--!strict

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local IconButton = require("@ds/icon_button").IconButton
local Text = require("@ds/text")
local Dropdown = require("@ds/dropdown")
local SearchField = require("@ds/search_field")
local FadeText = require("@ds/fade_text")
local EmptyState = require("@ds/empty_state")
local banner = require("@ds/banner")
local skeleton = require("@ds/skeleton")
local people = require("@ds/people")
local control = require("@ds/control")
local Segmented = require("@ds/segmented")
local Icon = require("@ds/icon")
local Tooltip = require("@ds/tooltip")
local dslocale = require("@ds/locale")

export type Item = {
	number: number,
	title: string,
	url: string,
	repository: string?,
	author: { login: string?, avatarUrl: string? }?,
	isDraft: boolean?,
	reviewDecision: string?,
	mergeability: string?,
	ci: { state: string? }?,
	additions: number?,
	deletions: number?,
	updatedAt: string?,
	state: string?,
	labels: any?,
}

local EVERY = "*"


local T: any = nil

local NARROW = 640

local CI: { [string]: string } = { failed = "ci_failing", pending = "ci_pending", passed = "ci_passed" }

local function status(item: Item): string
	local out = {}
	if item.isDraft then
		table.insert(out, T.s("board.status.draft"))
	end
	if item.reviewDecision == "changesRequested" then
		table.insert(out, T.s("board.status.changes"))
	end
	if item.mergeability == "conflicting" then
		table.insert(out, T.s("board.status.conflicts"))
	end
	if item.reviewDecision == "approved" then
		table.insert(out, T.s("board.status.approved"))
	end
	local ci = CI[(item.ci and item.ci.state) or ""]
	if ci then
		table.insert(out, T.s(`board.status.{ci}`))
	end
	return table.concat(out, " · ")
end

local function matches(item: Item, query: string): boolean
	local text = string.lower(`{item.title} {item.repository or ""} #{item.number} {status(item)} {(item.author and item.author.login) or ""}`)
	for word in string.gmatch(string.lower(query), "%S+") do
		if not string.find(text, word, 1, true) then
			return false
		end
	end
	return true
end

local function age(iso: string?): number?
	local y, mo, d, h, mi, se = string.match(iso or "", "^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
	if not y then
		return nil
	end
	local t = os.time({ year = tonumber(y) :: number, month = tonumber(mo) :: number, day = tonumber(d) :: number, hour = tonumber(h) :: number, min = tonumber(mi) :: number, sec = tonumber(se) :: number })
	local utc_now = os.time(os.date("!*t") :: any)
	return utc_now - t
end

local function who(login: string?, avatar: string?): people.Who
	local name = login or "someone"
	local own = if type(avatar) == "string" and string.match(avatar, "^https://avatars%.githubusercontent%.com/") then avatar else nil
	local src = own or (if login and #login <= 39 and string.match(login, "^%w[%w%-]*$") then `https://github.com/{login}.png?size=96` else nil)
	return {
		id = name,
		name = name,
		src = if src
			then function(): string?
				return src
			end
			else nil,
	}
end

local STATE_ICON: { [string]: string } = { open = "pull-request", draft = "pull-request-draft" }

local function ago_of(iso: string?): string
	local s = age(iso)
	if not s then
		return ""
	end
	s = math.max(0, s)
	if s < 60 then
		return T.s("time.just_now")
	elseif s < 3600 then
		return T.s("time.minutes", { n = s // 60 })
	elseif s < 86400 then
		return T.s("time.hours", { n = s // 3600 })
	end
	return T.s("time.days", { n = s // 86400 })
end

local function signal(icon: string, ink: string, tip: string): Node
	return ui.div { shrink = 0, role = "img", label = tip, color = ink, tooltip = Tooltip { tip }, Icon { name = icon :: any, size = 14 } }
end

local function row_body(item: Item, every: boolean): Node
	local login = item.author and item.author.login
	local state = if item.state == "CLOSED" then "closed" elseif item.isDraft then "draft" else "open"
	local ci = (item.ci and item.ci.state) or ""
	local signals: { Node } = {}
	if ci == "passed" then
		table.insert(signals, signal("check-circle", "$zeron.checks.passing", T.s("board.status.ci_passed")))
	elseif ci == "failed" then
		table.insert(signals, signal("close-circle", "$zeron.checks.failing", T.s("board.status.ci_failing")))
	elseif ci == "pending" then
		table.insert(signals, signal("clock-circle", "$zeron.checks.running", T.s("board.status.ci_pending")))
	end
	if item.reviewDecision == "approved" then
		table.insert(signals, signal("shield-check", "$zeron.review.approved", T.s("board.status.approved")))
	elseif item.reviewDecision == "changesRequested" then
		table.insert(signals, signal("user-rounded", "$zeron.review.pending", T.s("board.status.changes")))
	end
	if item.mergeability == "conflicting" then
		table.insert(signals, signal("danger-triangle", "$danger", T.s("board.status.conflicts")))
	end
	local meta: { any } = { grow = 1, min_w = 0, gap = "$zeron.space.tight", items = "center" }
	if login then
		table.insert(meta, people.face(who(login, item.author and item.author.avatarUrl), 14))
		table.insert(meta, ui.text { login, literal = true, shrink = 0, text_size = "$font.size.xs", color = "$text.tertiary" })
	end
	if every and item.repository then
		if login then
			table.insert(meta, ui.text { "·", literal = true, text_size = "$font.size.xs", color = "$text.tertiary" })
		end
		table.insert(meta, FadeText { item.repository, literal = true, shrink = 1, min_w = 0, text_size = "$font.size.xs", color = "$text.tertiary" })
	end
	if item.labels and item.labels.nodes and item.labels.nodes[1] then
		if login or (every and item.repository) then
			table.insert(meta, ui.text { "·", literal = true, text_size = "$font.size.xs", color = "$text.tertiary" })
		end
		table.insert(meta, FadeText { item.labels.nodes[1].name, literal = true, shrink = 1, min_w = 0, text_size = "$font.size.xs", color = "$text.secondary" })
	end
	return ui.row {
		w_full = true,
		px = "$space.3",
		py = ui.raw(10, "T3's row inset"),
		gap = "$space.2",
		items = "start",
		ui.div {
			shrink = 0,
			pt = 2,
			role = "img",
			label = if item.state then T.s(`issues.{state}`) else dslocale.s("ds.badge.pr.label", { n = tostring(item.number), state = state }),
			color = `$zeron.pr.{state}`,
			if item.state and state == "open" then ui.svg {
				w = 16, h = 16, tint = "currentColor", aria_hidden = true,
				code = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><circle cx="8" cy="8" r="6.25" stroke="currentColor" stroke-width="1.45" fill="none"/><circle cx="8" cy="8" r="1.8" fill="currentColor"/></svg>]],
			} else Icon { name = (if item.state then "check-circle" else STATE_ICON[state] or "pull-request") :: any, size = 16 },
		},
		ui.column {
			grow = 1,
			min_w = 0,
			gap = 2,
			ui.row {
				w_full = true,
				gap = "$zeron.space.tight",
				items = "center",
				ui.text { `#{item.number}`, literal = true, shrink = 0, font = "$font.mono", text_size = "$font.size.xs", tabular = true, color = "$text.tertiary" },
				FadeText { item.title, literal = true, shrink = 1, min_w = 0, text_size = "$font.size.md", color = "$text.primary" },
				if #signals > 0 then ui.row { gap = "$space.1", items = "center", shrink = 0, table.unpack(signals) } else nil,
				ui.div { grow = 1 },
				if (item.additions or 0) > 0 or (item.deletions or 0) > 0 then ui.div { shrink = 0, Badge.DiffStat { added = item.additions or 0, removed = item.deletions or 0 } } else nil,
			},
			ui.row {
				w_full = true,
				gap = "$zeron.space.tight",
				items = "center",
				ui.row(meta),
				ui.text { ago_of(item.updatedAt), literal = true, shrink = 0, text_size = "$font.size.xs", tabular = true, color = "$text.tertiary" },
			},
		},
	}
end

local Row = function(props: { item: Item, every: boolean, chosen: () -> boolean, on_click: () -> () }): Node
	local item = props.item
	return ui.button {
		class = "github-board-row",
		label = `#{item.number} {item.title}`,
		w_full = true,
		p = 0,
		rounded = "$radius.md",
		cursor = "pointer",
		selectable = true,
		bg = function(): string
			return if props.chosen() then "$zeron.selected.flat.bg" else "#00000000"
		end,
		hover = { bg = "$hover" },
		active = { bg = "$pressed" },
		focus = control.ring,
		on_click = props.on_click,
		row_body(item, props.every),
	}
end

return function(zeron: any, pulls: any, issues: boolean): (props: { page: any, panel: any? }) -> Node
	T = zeron
	local filters = if issues then { "assigned", "created", "open", "closed" } else { "authored", "reviewing", "all" }
	local default = filters[1]
	return ui.component(function(props: { page: any, panel: any? }): Node
		local kept = zeron.store(if issues then "issues_board" else "board", { project = nil :: string?, filter = default })
		local query = ui.use_state("")
		local repo = ui.use_state(nil :: string?)
		local items = ui.use_state({} :: { Item })
		local revision = ui.use_state(0)
		local paging = ui.use_state({ next = nil :: string?, total = nil :: number? })
		local state = ui.use_state("idle")
		local failed = ui.use_state(nil :: string?)
		local open = ui.use_state(nil :: Item?)
		local width = ui.use_state(0)
		local asked = 0
		ui.on_cleanup(function() asked += 1 end)
		local started = false
		local loading_first = false
		local more_pending = false

		local function set_items(list: { Item })
			items:set(list)
			revision:set(revision:peek() + 1)
		end

		local function repositories(projects: { [string]: any }): { [string]: { value: string, label: string } }
			local function older(a: any, b: any): boolean
				local x, y = a.p.created or math.huge, b.p.created or math.huge
				if x ~= y then
					return x < y
				end
				return a.id < b.id
			end
			local by: { [string]: { any } } = {}
			for id, p in projects do
				local key = p.repository or `project:{id}`
				by[key] = by[key] or {}
				table.insert(by[key], { id = id, p = p })
			end
			local out: { [string]: { value: string, label: string } } = {}
			for _, members in by do
				table.sort(members, older)
				local value = members[1].id
				for _, m in members do
					if m.p.here then
						value = m.id
						break
					end
				end
				local row = { value = value, label = members[1].p.name or members[1].id }
				for _, m in members do
					out[m.id] = row
				end
			end
			return out
		end
		local function speaking_for(id: string): string?
			if id == EVERY then
				return EVERY
			end
			local projects = zeron.projects()
			if next(projects) == nil then
				return id
			end
			local row = repositories(projects)[id]
			return if row then row.value else EVERY
		end

		local saved = kept:peek() or {}
		local chosen = { project = saved.project or EVERY, filter = if table.find(filters, saved.filter) then saved.filter else default }
		local project_value = ui.use_state(chosen.project :: string?)
		local filter_value = ui.use_state(chosen.filter)
		local me = ui.persist("github_me", "")

		local function load(how: { refresh: boolean?, more: boolean?, quiet: boolean? }?)
			local h = how or {}
			local r = repo:peek()
			local after = if h.more then paging:peek().next else nil
			if not r or (h.more and not after) then
				return
			end
			if h.more and loading_first then
				more_pending = true
				return
			end
			local every = r == EVERY
			asked += 1
			local mine = asked
			loading_first = not h.more
			more_pending = false
			if loading_first and not h.quiet then
				state:set("loading")
			end
			local function show_page(page: any)
				local list = if h.more then table.clone(items:peek()) else {}
				for _, item in page.items or {} do
					table.insert(list, item)
				end
				set_items(list)
				if type(page.viewer) == "string" and page.viewer ~= "" and page.viewer ~= me:peek() then
					me:set(page.viewer)
				end
				paging:set({ next = page.nextCursor, total = page.totalCount })
				failed:set(nil)
				state:set("ready")
			end
			local function finish()
				loading_first = false
				local more = more_pending
				more_pending = false
				if more and state:peek() == "ready" then
					load({ more = true })
				end
			end
			pulls.list(if every then nil else r, {
				filter = chosen.filter,
				query = if issues then query:peek() else nil,
				after = after,
				cached = if h.more or h.refresh then nil else function(page: any)
					if mine == asked then
						show_page(page)
					end
				end,
			}):after(function(page: any)
				if mine == asked then
					show_page(page)
					finish()
				end
			end, function(err: any)
				if mine ~= asked then
					return
				end
				if issues or h.more or state:peek() ~= "ready" then
					failed:set(if type(err) == "table" and err.message then tostring(err.message) else tostring(err))
					state:set("failed")
				end
				finish()
			end)
		end

		local function find_repository()
			started = true
			asked += 1
			local mine = asked
			local p = chosen.project
			loading_first = false
			more_pending = false
			repo:set(nil)
			set_items({})
			paging:set({ next = nil, total = nil })
			open:set(nil)
			state:set("loading")
			if p == EVERY then
				repo:set(EVERY)
				load()
				return
			end
			local folder = (zeron.context_of("project", p) or {}).path
			pulls.repository(folder):after(function(r: any)
				if mine ~= asked then
					return
				end
				if type(r) == "string" and r ~= "" then
					repo:set(r)
					load()
				else
					state:set("norepo")
				end
			end, function(_why: any)
				if mine == asked then
					state:set("norepo")
				end
			end)
		end

		local function choose(p: string)
			if p == chosen.project then
				return
			end
			chosen.project = p
			project_value:set(p)
			kept:set({ project = p, filter = chosen.filter })
			find_repository()
		end
		ui.effect(function()
			local p = speaking_for(chosen.project)
			if p and p ~= chosen.project then
				chosen.project = p
				project_value:set(p)
				find_repository()
			elseif p and not started then
				find_repository()
			end
		end)
		local function set_filter(f: string)
			if f == chosen.filter then
				return
			end
			chosen.filter = f
			kept:set({ project = chosen.project, filter = f })
			load()
		end
		ui.effect(function()
			local f = filter_value:get()
			if f ~= chosen.filter then
				set_filter(f)
			end
		end)

		if issues then
			local previous = query:peek()
			ui.effect(function()
				local text = query:get()
				if text == previous then return end
				previous = text
				if not repo:peek() then return end
				asked += 1
				local mine = asked
				state:set("loading")
				ui.after(250, function()
					if mine == asked then load() end
				end)
			end)
		end

		local function project_options(): { any }
			local sorted: { { value: string, label: string } } = {}
			local seen: { [string]: boolean } = {}
			for _, row in repositories(zeron.projects()) do
				if not seen[row.value] then
					seen[row.value] = true
					table.insert(sorted, row)
				end
			end
			table.sort(sorted, function(a, b)
				return string.lower(a.label) < string.lower(b.label)
			end)
			table.insert(sorted, 1, { value = EVERY, label = zeron.s("board.every") })
			return sorted
		end

		local function head(): Node
			return ui.row {
				w_full = true,
				h = 32,
				gap = "$space.3",
				items = "center",
				ui.text { zeron.t(if issues then "issues.title" else "board.title"), heading = 1, grow = 1, min_w = 0, text_size = "$font.size.xl", line_height = "$font.line.xl", weight = "$font.weight.semibold", color = "$text.primary" },
				IconButton {
					icon = "refresh",
					label = zeron.s("board.refresh"),
					size = "sm",
					tone = "quiet",
					disabled = function(): boolean
						return repo:get() == nil
					end,
					on_click = function()
						load({ refresh = true, quiet = state:peek() == "ready" })
					end,
				},
			}
		end

		local function toolbar(): Node
			local options = {}
			for _, f in filters do
				table.insert(options, { value = f, label = zeron.s(if issues then `issues.{f}` else `board.filters.{f}`) })
			end
			return ui.row {
				id = "github-board-filters",
				w_full = true,
				gap = "$space.2",
				items = "center",
				flex_wrap = true,
				ui.div {
					grow = 1,
					min_w = 220,
					SearchField { value = query, placeholder = zeron.s(if issues then "issues.search" else "board.search"), name = zeron.s(if issues then "issues.search" else "board.search"), size = "sm", w_full = true },
				},
				Dropdown {
					value = project_value,
					items = project_options,
					label = zeron.s("board.project"),
					icon = "folder",
					tone = "ghost",
					placeholder = zeron.s("board.choose_project"),
					search = zeron.s("board.search_projects"),
					on_choose = function(id: string)
						choose(id)
					end,
				},
				ui.div {
					shrink = 0,
					Segmented {
						value = filter_value,
						options = options,
						label = zeron.s("board.filter"),
						tabs = true,
					} :: any,
				},
			}
		end

		local function row(item: Item): Node
			return Row {
				item = item,
				every = chosen.project == EVERY,
				chosen = function(): boolean
					local now = open:get()
					return now ~= nil and now.url == item.url
				end,
				on_click = function(e: any?)
					-- (⌘ held, or Ctrl elsewhere: on GitHub, in the default browser.)
					if e and e.cmd then
						zeron.open_url(item.url)
						return
					end
					open:set(item)
					if props.panel then
						props.panel.open_tab {
							kind = if issues then "github-issue" else "github-pr",
							title = if item.title ~= "" then item.title else `#{item.number}`,
							icon = if issues then "inbox" else "pull-request",
							data = { url = item.url, number = item.number, project = chosen.project },
						}
					end
				end,
			}
		end

		local function rows(): Node
			return ui.presence(function(): string
				return `{chosen.filter}:{revision:get()}:{me:get()}:{query:get()}`
			end, function(_key: string): Node
				local q = query:peek()
				local shown: { Item } = {}
				for _, item in items:peek() do
					if issues or matches(item, q) then
						table.insert(shown, item)
					end
				end
				if #shown == 0 then
					local key = if chosen.project == EVERY then `every_{chosen.filter}` else chosen.filter
					return EmptyState {
						title = if q ~= "" then zeron.s("board.empty.nomatch_title", { q = q }) elseif issues then zeron.s("issues.empty") else zeron.s(`board.empty.{key}_title`),
					}
				end
				local login = me:peek()
				if chosen.filter ~= "all" or login == "" then
					local list: { Node } = {}
					for _, item in shown do
						table.insert(list, row(item))
					end
					return ui.column { w_full = true, gap = 2, table.unpack(list) }
				end
				local yours, others: { Item } = {}, {}
				for _, item in shown do
					table.insert(if item.author and item.author.login == login then yours else others, item)
				end
				local groups: { Node } = {}
				for _, g in { { key = "yours", icon = "pen", items = yours }, { key = "others", icon = "users-group-rounded", items = others } } do
					if #g.items > 0 then
						local list: { Node } = {
							ui.row {
								w_full = true,
								px = "$space.3",
								pb = "$space.1",
								gap = "$space.2",
								items = "center",
								ui.div { shrink = 0, color = "$text.tertiary", Icon { name = g.icon :: any, size = 14 } },
								ui.text { zeron.t(`board.groups.{g.key}`), text_size = "$font.size.sm", weight = "$font.weight.medium", color = "$text.tertiary" },
								ui.text { tostring(#g.items), literal = true, text_size = "$font.size.sm", tabular = true, color = "$text.tertiary", opacity = 0.7 },
								ui.div { grow = 1, h = 1, bg = "$border.subtle" },
							},
						}
						for _, item in g.items do
							table.insert(list, row(item))
						end
						table.insert(groups, ui.column { w_full = true, gap = 2, table.unpack(list) })
					end
				end
				return ui.column { w_full = true, gap = "$space.3", table.unpack(groups) }
			end, { w_full = true })
		end

		local function list(): Node
			return ui.presence(function(): string
				return state:get()
			end, function(key: string): Node
				if key == "idle" then
					return EmptyState { title = zeron.s(if issues then "issues.empty" else "board.empty.choose_title"), fill = true }
				elseif key == "loading" then
					local skeletons: { Node } = {}
					for _ = 1, 6 do
						table.insert(skeletons, skeleton.Row { lead = 16, title = 260, line = 160, trail = 48 })
					end
					return ui.column { w_full = true, gap = 2, table.unpack(skeletons) }
				elseif key == "norepo" then
					return EmptyState { title = zeron.s("board.empty.norepo_title"), fill = true }
				elseif key == "failed" then
					return banner.Callout {
						tone = "danger",
						title = zeron.s(if issues then "issues.failed" else "board.failed_title"),
						body = failed:peek() or "",
						action = {
							label = zeron.s("board.try_again"),
							on_click = function()
								load({ refresh = true })
							end,
						},
					}
				end
				return ui.column {
					id = "github-board-list",
					w_full = true,
					gap = "$space.3",
					rows(),
					ui.row {
						w_full = true,
						gap = "$space.3",
						items = "center",
						Text {
							function(): string
								local total = paging:get().total
								return if total then zeron.s("board.count", { shown = #items:get(), total = total }) else ""
							end,
							style = "caption",
							tone = "tertiary",
							grow = 1,
						},
						ui.show(
							function(): boolean
								return paging:get().next ~= nil
							end,
							Button {
								zeron.t("board.load_more"),
								tone = "ghost",
								size = "sm",
								on_click = function()
									load({ more = true })
								end,
							}
						),
					},
				}
			end, { w_full = true, grow = 1, enter = { opacity = { 0, 1 }, duration = 120 }, exit = { opacity = 0, duration = 60 }, mode = "wait" })
		end

		local function gutter(): string
			local w = width:get()
			return if w > 0 and w < NARROW then "$space.4" else "$space.6"
		end

		local function board_page(): Node
			return ui.column {
				class = "github-board",
				w_full = true,
				h_full = true,
				selectable = true,
				on_resize = function(size)

					local w = math.floor(size.w)
					if w > 0 and w ~= width:peek() then
						width:set(w)
					end
				end,
				ui.scroll {
					w_full = true,
					h_full = true,
					fade = { 16, 16 },
					fade_overflow = true,
					ui.column {
						w_full = true,
						min_h = "100%",
						items = "center",
						px = gutter,
						pt = gutter,
						pb = "$space.6",
						ui.column {
							w_full = true,
							max_w = ui.raw(1040, "a reading width for the list, T3's page narrowed for Zeron's panel beside it"),
							gap = "$space.4",
							head(),
							toolbar(),
							list(),
						},
					},
				},
			}
		end

		local locale = ui.shared("zeron.locale", "en")
		return ui.presence(function(): string
			local l = locale:get()
			return if type(l) == "string" then l else "en"
		end, function(): Node
			return board_page()
		end, { w_full = true, h_full = true })
	end)
end
