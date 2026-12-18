-- Slate: the files a reply edited, under it once it settles (Synara's
-- "Edited N files" card, MessagesTimeline.tsx, EditedFileRow.tsx). Its
-- header says how many and, when the tools said, the lines added and
-- removed; Review opens Git's Changes at its Last turn scope (on the chat's
-- latest reply alone: the only turn Changes can show); its rows list each
-- file, five at most until the rest are asked for, each opening its file in
-- the panel's file viewer, on any reply. (Zeron has no way to undo a turn
-- yet, so no Undo.)
--
--   local edited = EditedFiles.context(messages, session, open_link, folder?)   -- once a transcript
--   EditedFiles.Card(m, now, edited)                         -- in a reply, over its foot
--
-- What it lists comes from the reply's edit and write tools (ds/activity's
-- Tool): each file's path (a tool's `stats`, else its diff's, else its
-- target), first edit first, its counts summed. A file no tool gave counts
-- for shows none (Claude Code and Codex send no diffs yet), nor one whose
-- counts come to nothing. A long settled reply's blocks are the host's
-- (`runs`: src/chat.rs `set_aside` takes its blocks and tools both): asked
-- for once (`chat.reply_blocks`, as ds/transcript's `aside_blocks` asks), its
-- edits kept by its id and runs.

local Icon = require("@self/icon")
local Button = require("@self/button")
local FileIcon = require("@self/file_icons")
local git = require("@self/git")
local control = require("@self/control")
local locale = require("@self/locale")
local scratch_relative = require("@self/scratch_path")

local M = {}

-- Synara's MAX_VISIBLE_CHANGED_FILES: past it, the rest wait behind "Show
-- N more".
local MOST = 5

export type File = { path: string, added: number?, removed: number?, exact: boolean? }
export type Context = {
	-- The chat's latest reply (nil once a newer prompt is under way).
	latest: () -> string?,
	-- The chat shown (the session page's): the panel Review opens in. A
	-- transcript without one (a side chat's) has no Review.
	session: State<string?>?,
	-- The chat's folder, for paths under it.
	cwd: () -> string?,
	-- The transcript's link opener (a file's opens in the panel's file
	-- viewer): what a row opens its file with. Without one, rows are lines.
	open: ((target: string) -> ())?,
	-- Whether its rows' paths (from the page's chat's folder) are the
	-- transcript's own: a side chat elsewhere opens none.
	here: () -> boolean,
}

-- Folded cards, and cards showing all their files, by message id: one map
-- each, holding only those, not a state per message.
local FOLDED = ui.state("slate_edited_files_folded", {} :: { [string]: boolean })
local ALL = ui.state("slate_edited_files_all", {} :: { [string]: boolean })
local function flip(map: State<{ [string]: boolean }>, id: string)
	local all = table.clone(map:peek())
	all[id] = if all[id] then nil else true
	map:set(all)
end

-- The chat the page shows (screens/chat/store's): its folder, for paths.
local SHOWN = ui.shared("chat.session", nil :: any)

-- A path with forward slashes (Windows' too) and no leading `./`.
local function normal(path: string): string
	local p = string.gsub(path, "\\", "/")
	while string.sub(p, 1, 2) == "./" do
		p = string.sub(p, 3)
	end
	return p
end

-- A path under the chat's folder, from there; any other as it is. (A
-- Windows folder, `C:\...`, matched without regard to case.)
local function relative(path: string, cwd: string?): (string, boolean)
	local p = normal(path)
	if type(cwd) ~= "string" or cwd == "" then
		return p, false
	end
	local root = string.gsub(normal(cwd), "/+$", "")
	if root == "" then
		return p, false
	end
	local head = string.sub(p, 1, #root + 1)
	local want = root .. "/"
	local windows = string.match(root, "^%a:/") ~= nil
	if head == want or (windows and string.lower(head) == string.lower(want)) then
		return string.sub(p, #root + 2), true
	end
	local scratch = scratch_relative(p, root)
	if scratch then return scratch, true end
	return p, false
end

local function base(path: string): string
	local p = string.gsub(path, "\\", "/")
	return string.match(p, "([^/]+)/*$") or p
end

-- A long reply's blocks, as the host serves them (a test's host, which has
-- no chat, puts its own here).
function M.aside(id: string): { any }?
	local ok, list = pcall(ui.call_sync, "chat.reply_blocks", id)
	return if ok and type(list) == "table" then list else nil
end

-- A long reply's edit and write tools, by its id and its runs (the same
-- runs, the same tools): its blocks asked for once, not as its row is made
-- again.
local ASIDE: { [string]: { runs: string, tools: { any } } } = {}
local function aside_tools(m: any): { any }
	local runs = {}
	for _, r in m.runs do
		table.insert(runs, `{r.key}:{r.n}:{r.sum}`)
	end
	local said = `{#m.runs}|{table.concat(runs, ",")}`
	local kept = ASIDE[m.id]
	if kept and kept.runs == said then
		return kept.tools
	end
	local list = M.aside(m.id)
	local tools = {}
	local function walk(blocks: any)
		for _, b in blocks do
			for _, t in b.tools or {} do
				if t.kind == "edit" or t.kind == "write" then
					table.insert(tools, t)
				end
			end
			if b.blocks then
				walk(b.blocks)
			end
		end
	end
	if list then
		walk(list)
		-- (Kept only once had: a host that couldn't say is asked again.)
		ASIDE[m.id] = { runs = said, tools = tools }
	end
	return tools
end

-- The files a reply edited, in the order it first edited them. A file
-- named by its name alone (a tool's target) is the one full path that ends
-- in that name, wherever either came; with two such paths, or none, it
-- stands apart.
local function files_of(m: any, cwd: string?): { File }
	-- Each edit's path and counts, in order; then each full path by its name.
	local edits: { File } = {}
	local function add(path: any, added: any, removed: any)
		if type(path) ~= "string" or path == "" then
			return
		end
		local name, exact = relative(path, cwd)
		table.insert(edits, { path = name, exact = exact, added = added, removed = removed })
	end
	local function tool(t: any)
		-- (A failed edit changed nothing.)
		if type(t) ~= "table" or (t.kind ~= "edit" and t.kind ~= "write") or t.failed then
			return
		end
		if type(t.stats) == "table" and #t.stats > 0 then
			for _, s in t.stats do
				add(s.path, s.added, s.removed)
			end
		else
			local d = t.diff
			add(if type(d) == "table" and type(d.path) == "string" and d.path ~= "" then d.path else t.target, t.added, t.removed)
		end
	end
	local function blocks(list: any)
		for _, b in list do
			for _, t in b.tools or {} do
				tool(t)
			end
			if b.blocks then
				blocks(b.blocks)
			end
		end
	end
	if m.runs ~= nil then
		for _, t in aside_tools(m) do
			tool(t)
		end
	elseif m.blocks ~= nil then
		blocks(m.blocks)
	else
		for _, t in m.tools or {} do
			tool(t)
		end
	end
	local full: { [string]: { [string]: boolean } } = {}
	local named: { [string]: number } = {}
	local only: { [string]: string } = {}
	for _, e in edits do
		if string.find(e.path, "/", 1, true) then
			local b = base(e.path)
			full[b] = full[b] or {}
			if not full[b][e.path] then
				full[b][e.path] = true
				named[b] = (named[b] or 0) + 1
				only[b] = e.path
			end
		end
	end
	local order: { File } = {}
	local by: { [string]: File } = {}
	for _, e in edits do
		local p = e.path
		if not e.exact and not string.find(p, "/", 1, true) and named[p] == 1 then
			p = only[p]
		end
		local f = by[p]
		if not f then
			f = { path = p }
			by[p] = f
			table.insert(order, f)
		end
		if e.exact then f.exact = true end
		if type(e.added) == "number" or type(e.removed) == "number" then
			f.added = (f.added or 0) + (if type(e.added) == "number" then e.added else 0)
			f.removed = (f.removed or 0) + (if type(e.removed) == "number" then e.removed else 0)
		end
	end
	return order
end

-- Its lines added and removed, Synara's DiffStatLabel: the whole numbers,
-- tabular, in the diff's colours.
local function stat(added: () -> number, removed: () -> number): Node
	return ui.row {
		shrink = 0,
		gap = "$zeron.space.tight",
		items = "center",
		ui.text {
			function(): string
				return `+{added()}`
			end,
			text_size = "$font.size.md", weight = "$font.weight.regular",
			tabular = true,
			color = "$zeron.diff.added",
		},
		ui.text {
			function(): string
				return `-{removed()}`
			end,
			text_size = "$font.size.md", weight = "$font.weight.regular",
			tabular = true,
			color = "$zeron.diff.removed",
		},
	}
end

local function rule(): Node
	return ui.div { h = 1, w_full = true, shrink = 0, bg = "$border", aria_hidden = true }
end

-- Whether a file's counts show: given, and not nothing (Synara's).
local function counted(f: File): boolean
	return (f.added or 0) + (f.removed or 0) > 0
end

-- What a transcript makes once for its replies' cards.
function M.context(messages: State<{ any }>, session: State<string?>?, open: ((target: string) -> ())?, folder: (() -> string?)?): Context
	-- (The end alone: reading the whole list would copy every message.)
	local latest = ui.computed(function(): string?
		for i = messages:len(), 1, -1 do
			local m = messages:at(i)
			if m.role == "assistant" then
				return m.id
			elseif m.role == "user" then
				return nil
			end
		end
		return nil
	end)
	-- (Its folder alone: the session's record changes far more often.)
	local cwd = ui.computed(function(): string?
		local s = SHOWN:get()
		return if type(s) == "table" and type(s.cwd) == "string" then s.cwd else nil
	end)
	return {
		latest = function(): string?
			return latest:get()
		end,
		session = session,
		cwd = function(): string?
			return cwd:get()
		end,
		open = open,
		here = function(): boolean
			if not folder then
				return true
			end
			local mine, shown = folder(), cwd:get()
			if type(mine) ~= "string" or type(shown) ~= "string" then
				return false
			end
			return (string.gsub(normal(mine), "/+$", "")) == (string.gsub(normal(shown), "/+$", ""))
		end,
	}
end

-- An enabled plugin can still have failed to load in this window.
local plugins = ui.shared("plugins", { state = "loading", list = {} } :: any)
local function git_available(): boolean
	for _, plugin in plugins:get().list or {} do
		if plugin.id == "git" then
			return plugin.status == "on" and not plugin.failed
		end
	end
	return false
end

-- This opens the entire last turn in Git's Changes panel.
local function review(ctx: Context)
	if not git_available() then return end
	local session = if ctx.session then ctx.session:peek() else nil
	if not session then
		return
	end
	local ok, Panel = pcall(require, "@app/screens/panel")
	if ok and type(Panel) == "table" and Panel.open_plugin_tab then
		Panel.open_plugin_tab(session, {
			plugin = "git",
			kind = "git-changes",
			title = "Changes",
			icon = "file-diff",
			data = { session = session, scope = "turn", opened = ui.now() },
		})
	end
end

-- A path outside the chat's folder (any under it is from there by now):
-- the file viewer shows only the folder's files.
local function absolute(path: string): boolean
	return string.sub(path, 1, 1) == "/" or string.match(path, "^%a:/") ~= nil
end

-- Offer a button only for a file the chat-relative link can open.
local function unlinkable(path: string): boolean
	local padded = "/" .. path .. "/"
	return path == "" or path:sub(1, 2) == "~/" or path:find("[:%c]") ~= nil
		or padded:find("//", 1, true) ~= nil or padded:find("/./", 1, true) ~= nil
		or padded:find("/../", 1, true) ~= nil
end

-- A path as a `zeron-file:` link (screens/chat/file_links' own encoding):
-- opened as it is, whatever its name (a Makefile, say).
local function file_link(path: string): string
	return "zeron-file:" .. (string.gsub(path, "[^%w%-%._~/]", function(c: string): string
		return string.format("%%%02X", string.byte(c))
	end))
end

-- A file named alone, as found, by `<chat>|<message>|<name>`: a second
-- press opens it without looking again.
local FOUND: { [string]: string } = {}

-- A row's file in the panel's file viewer, through the transcript's link
-- opener. A file named by its name alone (Claude Code's and Codex's tools
-- say no more yet) is looked for in the chat's folder first: the file of
-- that name at its top, else the first of that name the search finds, else
-- (nothing found, or the search failed) the guess at its top. An answer that
-- comes once another chat is shown opens nothing.
local function open_file(ctx: Context, id: string, path: string, exact: boolean?)
	local open = ctx.open
	if not open then
		return
	end
	-- An absolute path already resolved to the root must not select
	-- another file of the same name from a subdirectory.
	if exact or string.find(path, "/", 1, true) then
		open(file_link(path))
		return
	end
	local s = SHOWN:peek()
	local ok, files = pcall(require, "@app/screens/files/api")
	if type(s) ~= "table" or not s.id or not ok or type(files) ~= "table" or not files.search then
		open(file_link(path))
		return
	end
	local chat = s.id
	local key = `{chat}|{id}|{path}`
	if FOUND[key] then
		open(file_link(FOUND[key]))
		return
	end
	local function still(): boolean
		local now = SHOWN:peek()
		return type(now) == "table" and now.id == chat
	end
	files.search({ chat = chat, device = s.device }, path):after(function(found: any)
		if not still() then
			return
		end
		local best: string? = nil
		for _, f in found or {} do
			if type(f) == "table" and not f.dir and type(f.path) == "string" then
				if f.path == path then
					best = f.path
					break
				end
				if not best and base(f.path) == path then
					best = f.path
				end
			end
		end
		if best then
			FOUND[key] = best
		end
		open(file_link(best or path))
	end, function()
		if still() then
			open(file_link(path))
		end
	end)
end

export type Reply = { id: string, context: Context, message: () -> any }

-- A harness can report a file name without recording a patch. Current
-- contents and the entire turn are separate from an individual edit.
function M.Inspect(now: () -> any, reply: Reply?): Node
	local ctx = if reply then reply.context else nil
	local zh = ui.locale.current == "zh-Hans"
	local function path(): (string, boolean)
		local t = now()
		if t.stats and #t.stats > 1 then return "", false end
		local name = if t.stats and t.stats[1] then t.stats[1].path else t.target
		if type(name) ~= "string" or name == "" then return "", false end
		return relative(name, if ctx then ctx.cwd() else nil)
	end
	local function can_open(): boolean
		local p = path()
		return ctx ~= nil and ctx.open ~= nil and ctx.here()
			and not absolute(p) and not unlinkable(p)
	end
	local function can_review(): boolean
		local t = now()
		return reply ~= nil and ctx ~= nil and ctx.session ~= nil and ctx.session:get() ~= nil
			and ctx.here() and ctx.latest() == reply.id and not reply.message().streaming
			and not t.failed and not t.live and git_available()
	end
	local function info(): string
		local t = now()
		if t.failed then return if zh then "文件更改失败" else "File change failed" end
		if t.live then return if zh then "正在编辑…" else "Editing…" end
		return if zh then "未记录此次更改的差异" else "No diff recorded for this change"
	end
	return ui.column {
		class = "edit-inspector",
		w_full = true,
		rule(),
		ui.column {
			w_full = true, min_w = 0, px = "$space.3", py = "$space.2", gap = "$space.1",
			ui.show(function(): boolean
				local t = now()
				-- A long target can be clipped in the header. Keep it selectable here.
				return #path() > 24 and not (t.stats and #t.stats > 0) and not t.call
			end, ui.text { function() return (path()) end, literal = true, wrap = true, font = "$font.mono", text_size = "$font.size.sm", color = "$text.primary" }),
			ui.text { info, literal = true, wrap = true, text_size = "$font.size.sm", color = "$text.secondary" },
			ui.show(function(): boolean return can_open() or can_review() end, ui.row {
				w_full = true, flex_wrap = true, gap = "$space.2", mt = "$space.1",
				ui.show(can_open, Button {
					if zh then "打开文件" else "Open file", tone = "secondary", size = "xs",
					on_click = function()
						if reply and ctx and can_open() then
							local name, exact = path()
							open_file(ctx, reply.id, name, exact)
						end
					end,
				}),
				ui.show(can_review, Button {
					if zh then "查看上轮更改" else "Review last turn", tone = "secondary", size = "xs",
					on_click = function()
						if ctx and can_review() then review(ctx) end
					end,
				}),
			}),
		},
	}
end

-- One file: its icon, its path, its counts. On any reply the row opens its
-- file in the panel's file viewer (one outside the chat's folder, or with a
-- `:` in its path, is only a line, as is every row of a transcript that
-- opens no links, or whose chat works in another folder).
-- The row under the pointer (`<message>|<path>`): its path underlined.
local HOT = ui.state("slate_edited_files_hot", "")

local function file_row(id: string, f: File, first: boolean, live: boolean, on_open: () -> ()): Node
	local me = `{id}|{f.path}`
	local inner: { any } = {
		class = "edited-file",
		w_full = true,
		min_w = 0,
		gap = "$space.2",
		items = "center",
		pl = "$space.3",
		pr = "$space.2",
		-- (Synara's 6 round the row and 4 round its button.)
		py = "$zeron.space.snug",
		ui.div {
			shrink = 0,
			opacity = ui.raw(0.7, "Synara's file icon at 70%"),
			FileIcon { name = base(f.path), size = 16 },
		},
		ui.text {
			f.path,
			literal = true,
			truncate = true,
			shrink = 1,
			min_w = 0,
			text_size = "$font.size.md", weight = "$font.weight.regular",
			color = "$text.primary",
			tooltip = f.path,
			-- (Underlined while its row is under the pointer, a pressable one.)
			underline = if live
				then function(): boolean
					return HOT:get() == me
				end
				else nil,
			underline_offset = if live then 2 else nil,
		},
		ui.div { grow = 1, min_w = 0 },
		if counted(f)
			then stat(function(): number
				return f.added or 0
			end, function(): number
				return f.removed or 0
			end)
			else nil,
	}
	local row: Node
	if live then
		inner.label = `Open {f.path}`
		inner.bg = "#00000000"
		inner.hover = { bg = "$zeron.secondary.hover" }
		inner.active = { bg = "$zeron.secondary.active" }
		inner.focus = control.ring
		inner.cursor = "pointer"
		inner.on_click = on_open
		inner.on_hover = function(inside: boolean)
			if inside then
				HOT:set(me)
			elseif HOT:peek() == me then
				HOT:set("")
			end
		end
		row = ui.button(inner)
	else
		row = ui.row(inner)
	end
	-- (A hairline over each row but the first.)
	if first then
		return row
	end
	return ui.column { w_full = true, rule(), row }
end

-- The card, in a reply over its foot: nothing while it's written, or when
-- it edited no file.
function M.Card(m: any, now: () -> any, ctx: Context?): Node
	local id = m.id
	local files = ui.computed(function(): { File }
		local n = now()
		if n.streaming then
			return {}
		end
		return files_of(n, if ctx then ctx.cwd() else nil)
	end)
	local function is_latest(): boolean
		return ctx ~= nil and ctx.session ~= nil and ctx.session:get() ~= nil and ctx.latest() == id and git_available()
	end
	local function folded(): boolean
		return FOLDED:get()[id] == true
	end
	local function all(): boolean
		return ALL:get()[id] == true
	end
	local function on_review()
		if ctx then
			review(ctx)
		end
	end
	local function any(): boolean
		return #files:get() > 0
	end
	-- (Hidden, it takes no block gap in the reply: a reply with no card
	-- stands as it did. Shown, it's made then.)
	return ui.show(
		any,
		ui.presence(function(): string?
			return if any() then "card" else nil
		end, function(): Node
			local header = ui.row {
				class = "edited-files-head",
				w_full = true,
				relative = true,
				justify = "between",
				items = "center",
				gap = "$space.3",
				px = "$space.3",
				py = "$zeron.space.tight",
				-- The person's bubble's wash at 40% (Synara's head, the user
				-- message's background mixed 40% with nothing).
				ui.div {
					absolute = true,
					left = 0,
					right = 0,
					top = 0,
					bottom = 0,
					bg = "$zeron.prose.bubble.bg",
					opacity = ui.raw(0.4, "Synara's head: the user message's wash at 40%"),
					pointer_events = "none",
					aria_hidden = true,
				},
				ui.row {
					min_w = 0,
					shrink = 1,
					gap = "$zeron.space.snug",
					items = "center",
					ui.div {
						shrink = 0,
						color = "$text.tertiary",
						Icon { name = "file-diff", size = 14 },
					},
					ui.column {
						min_w = 0,
						shrink = 1,
						ui.text {
							function(): string
								return locale.format("{n, plural, one {Edited 1 file} other {Edited # files}}", { n = #files:get() })
							end,
							class = "edited-files-count",
							truncate = true,
							text_size = "$font.size.md", weight = "$font.weight.regular",
							color = "$text.primary",
						},
						ui.show(
							function(): boolean
								local a, r = 0, 0
							for _, f in files:get() do
								a += f.added or 0
								r += f.removed or 0
							end
							return a + r > 0
							end,
							ui.row {
								class = "edited-files-total",
								stat(function(): number
									local a = 0
									for _, f in files:get() do
										a += f.added or 0
									end
									return a
								end, function(): number
									local r = 0
									for _, f in files:get() do
										r += f.removed or 0
									end
									return r
								end),
							}
						),
					},
				},
				ui.row {
					shrink = 0,
					gap = "$space.2",
					items = "center",
					-- Synara's Review pill: a hairline, no fill.
					ui.show(
						is_latest,
						ui.button {
							class = "edited-files-review",
							label = "Review",
							px = "$zeron.space.snug",
							py = "$zeron.space.hair",
							rounded = "$radius.md",
							border = 1,
							border_color = "$border",
							bg = "#00000000",
							color = "$text.primary",
							hover = { bg = "$zeron.secondary.hover" },
							active = { bg = "$zeron.secondary.active" },
							focus = control.ring,
							cursor = "pointer",
							on_click = on_review,
							ui.text { "Review", text_size = "$font.size.md", weight = "$font.weight.regular" },
						}
					),
					ui.button {
						class = "edited-files-fold",
						label = function(): string
							return if folded() then "Expand changed files" else "Collapse changed files"
						end,
						expanded = function(): boolean
							return not folded()
						end,
						p = "$space.1",
						rounded = "$radius.md",
						bg = "#00000000",
						color = "$text.tertiary",
						hover = { bg = "$zeron.secondary.hover", color = "$text.secondary" },
						active = { bg = "$zeron.secondary.active" },
						focus = control.ring,
						cursor = "pointer",
						on_click = function()
							flip(FOLDED, id)
						end,
						git.chevron(function(): number
							return if folded() then -90 else 0
						end, 14),
					},
				},
			}
			-- The footer's words: "Show N more files", or "Show less".
			local function more_words(): string
				if all() then
					return "Show less"
				end
				return locale.format("{n, plural, one {Show 1 more file} other {Show # more files}}", { n = #files:get() - MOST })
			end
			-- The rows shown: five, or all of them once asked.
			local shown = ui.computed(function(): { File }
				local list = files:get()
				if #list <= MOST or all() then
					return list
				end
				return table.move(list, 1, MOST, 1, {})
			end)
			local body = ui.column {
				class = "edited-files-rows",
				w_full = true,
				rule(),
				-- (Pressable only where its paths are the transcript's own:
				-- built again as that changes.)
				ui.presence(function(): string
					return if ctx ~= nil and ctx.open ~= nil and ctx.here() then "live" else "still"
				end, function(kind: string): Node
					return ui.each(shown, function(f: File, i: number): Node
						local live = kind == "live" and not absolute(f.path) and not unlinkable(f.path)
						return file_row(id, f, i == 1, live, function()
							if ctx then
								open_file(ctx, id, f.path, f.exact)
							end
						end)
					end, {
						key = function(f: File): string
							return `{f.path}|{f.added or ""}|{f.removed or ""}|{f.exact == true}`
						end,
						w_full = true,
					})
				end, { w_full = true }),
				ui.show(
					function(): boolean
						return #files:get() > MOST
					end,
					ui.column {
						w_full = true,
						rule(),
						ui.button {
							class = "edited-files-more",
							label = more_words,
							expanded = all,
							w_full = true,
							gap = "$zeron.space.tight",
							items = "center",
							justify = "start",
							px = "$space.3",
							py = "$space.2",
							bg = "#00000000",
							color = "$text.secondary",
							hover = { bg = "$zeron.secondary.hover", color = "$text.primary" },
							active = { bg = "$zeron.secondary.active" },
							focus = control.ring,
							cursor = "pointer",
							on_click = function()
								flip(ALL, id)
							end,
							git.chevron(function(): number
								return if all() then 0 else -90
							end, 14),
							ui.text { more_words, text_size = "$font.size.md", weight = "$font.weight.regular" },
						},
					}
				),
			}
			return ui.column {
				class = "edited-files",
				w_full = true,
				mt = ui.raw(-4, "Synara's 8 over the card: the reply's block gap less 4"),
				mb = "$space.1",
				rounded = ui.raw(10, "Synara's card corner (0.65rem)"),
				border = 1,
				border_color = "$border",
				overflow = "hidden",
				header,
				ui.show(function(): boolean
					return not folded()
				end, body),
			}
		end, { w_full = true, min_w = 0 })
	)
end

return M
