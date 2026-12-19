-- Summarize settled edits from the tool results. Opening a path shows the
-- current file, opening its counts shows recorded patches, and Review
-- opens the latest turn in Git. Older replies keep their own patches.
local ToolDetail = require("@self/tool_detail")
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

type Patch = { id: string, diff: ToolDetail.Diff?, diff_ref: string? }
export type File = { path: string, added: number?, removed: number?, exact: boolean?, patches: { Patch }? }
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

-- The files a reply edited, in the order it first edited them. A file
-- named by its name alone (a tool's target) is the one full path that ends
-- in that name, wherever either came; with two such paths, or none, it
-- stands apart.
local function files_of(m: any, cwd: string?): { File }
	-- Each edit's path and counts, in order; then each full path by its name.
	local edits: { File } = {}
	local function add(path: any, added: any, removed: any, source: any?)
		if type(path) ~= "string" or path == "" then
			return
		end
		local name, exact = relative(path, cwd)
		local file: File = { path = name, exact = exact, added = added, removed = removed }
		if source and (type(source.diff) == "table" or (type(source.diff_ref) == "string" and source.diff_ref ~= "")) then
			file.patches = { { id = source.id, diff = source.diff, diff_ref = source.diff_ref } }
		end
		table.insert(edits, file)
	end
	local function tool(t: any)
		-- (A failed edit changed nothing.)
		if type(t) ~= "table" or (t.kind ~= "edit" and t.kind ~= "write") or t.failed then
			return
		end
		if type(t.stats) == "table" and #t.stats > 0 then
			for _, s in t.stats do
				add(s.path, s.added, s.removed, if #t.stats == 1 then t else nil)
			end
		else
			local d = t.diff
			local path = if type(d) == "table" and type(d.path) == "string" and d.path ~= "" then d.path else t.target
			add(path, t.added or (d and d.added), t.removed or (d and d.removed), t)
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
		-- The host's run checksum omits tool paths, counts and patch references.
		-- Let the mounted card's computed value cache just its file summaries.
		blocks(M.aside(m.id) or {})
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
		if e.patches then
			local patches = f.patches or {}
			table.insert(patches, e.patches[1])
			f.patches = patches
		end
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
				return `−{removed()}`
			end,
			text_size = "$font.size.md", weight = "$font.weight.regular",
			tabular = true,
			color = "$zeron.diff.removed",
		},
	}
end

local function rule(): Node
	return ui.div { h = 1, w_full = true, shrink = 0, bg = "$border.subtle", aria_hidden = true }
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

-- Fetch a deferred patch only when the person expands its row. Never
-- reconstruct a previous turn from the current contents on disk.
local function patch_view(patch: Patch, path: string): Node
	local function render(diff: ToolDetail.Diff): Node
		return ToolDetail.ToolDetail {
			embedded = true,
			tool = function()
				return { id = patch.id, kind = "edit", target = path, diff = diff }
			end,
		}
	end
	if patch.diff then return render(patch.diff) end
	local result = ui.use_state(nil :: any)
	local function failed()
		result:set(false)
	end
	local function request()
		result:set(nil)
		local ok, pending = pcall(ToolDetail.fetch, patch.diff_ref :: string)
		if ok and pending then
			pending:after(function(value: any)
				if type(value) == "table" and value.kind == "diff" then
					result:set(value)
				else
					failed()
				end
			end, failed)
		else
			failed()
		end
	end
	request()
	return ui.presence(function(): string
		local value = result:get()
		return if value then "ready" elseif value == false then "failed" else "loading"
	end, function(state: string): Node
		if state == "ready" then return render(result:peek()) end
		if state == "failed" then
			return Button {
				locale.s("ds.tool_detail.failed_full", { what = "diff" }),
				class = "edited-file-retry", tone = "ghost", size = "sm", on_click = request,
			}
		end
		return ui.text {
			locale.s("ds.tool_detail.loading_full", { what = "diff" }), px = "$space.3", py = "$space.2",
			text_size = "$font.size.sm", color = "$text.secondary",
		}
	end, { w_full = true })
end

local function file_row(f: File, live: boolean, on_open: () -> ()): Node
	local name = base(f.path)
	local folder = if #f.path > #name then string.sub(f.path, 1, #f.path - #name - 1) else ""
	local label: { [any]: any } = {
		min_w = 0, grow = 1, shrink = 1, h = 32, pl = "$space.3",
		gap = "$space.2", items = "center", justify = "start", bg = "#00000000", rounded = 0,
		FileIcon { name = name, size = 16 },
		ui.text {
			name, literal = true, tooltip = f.path, truncate = true, min_w = 0, shrink = 1,
			text_size = "$font.size.md", color = "$text.primary",
		},
		if folder ~= "" then ui.text {
			folder, literal = true, min_w = 0, shrink = 1, max_w = "45%", truncate = true,
			text_size = "$font.size.sm", color = "$text.secondary",
		} else nil,
	}
	if live then
		label.label = `Open {f.path}`
		label.on_click = on_open
		label.cursor = "pointer"
		label.focus = control.ring
		label.hover = { bg = "$hover" }
		label.active = { bg = "$pressed" }
	end
	local expanded = ui.use_state(false)
	local patches = f.patches
	local counts = if counted(f) then stat(function() return f.added or 0 end, function() return f.removed or 0 end) else nil
	local zh = ui.locale.current == "zh-Hans"
	return ui.column {
		w_full = true, min_w = 0,
		ui.row {
			class = "edited-file", w_full = true, min_w = 0, items = "center",
			if live then ui.button(label) else ui.row(label),
			if patches then ui.button {
				class = "edited-file-diff", h = 32, shrink = 0, bg = "#00000000", rounded = 0,
				gap = "$space.1", items = "center", pl = "$space.2", pr = "$space.3",
				label = function()
					if zh then return if expanded:get() then `收起差异 {f.path}` else `查看差异 {f.path}` end
					return if expanded:get() then `Hide diff for {f.path}` else `Show diff for {f.path}`
				end,
				expanded = expanded, focus = control.ring, cursor = "pointer",
				color = "$text.secondary", hover = { bg = "$hover", color = "$text.primary" },
				active = { bg = "$pressed" },
				on_click = function() expanded:set(not expanded:peek()) end,
				counts,
				git.chevron(function() return if expanded:get() then 0 else -90 end, 12),
			} elseif counts then ui.div { shrink = 0, pr = ui.raw(28, "align with counts before the disclosure"), counts } else nil,
		},
		if patches then ui.show(function() return expanded:get() end, function(): Node
			local items: { any } = { w_full = true }
			for _, patch in patches do table.insert(items, patch_view(patch, f.path)) end
			return ui.column(items)
		end) else nil,
	}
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
		return ctx ~= nil and ctx.here() and ctx.session ~= nil and ctx.session:get() ~= nil and ctx.latest() == id and git_available()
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
			local totals = ui.computed(function()
				local added, removed = 0, 0
				for _, f in files:get() do
					added += f.added or 0
					removed += f.removed or 0
				end
				return { added = added, removed = removed }
			end)
			local zh = ui.locale.current == "zh-Hans"
			local header = ui.row {
				class = "edited-files-head",
				w_full = true, items = "center", gap = "$space.2",
				pl = "$space.3", pr = "$space.2", py = "$space.2",
				ui.div { shrink = 0, color = "$text.secondary", Icon { name = "file-diff", size = 16 } },
				ui.text {
					function(): string
						local n = #files:get()
						if zh then return `已编辑 {n} 个文件` end
						return locale.format("{n, plural, one {Edited 1 file} other {Edited # files}}", { n = n })
					end,
					class = "edited-files-count", min_w = 0, shrink = 1, truncate = true,
					text_size = "$font.size.md", weight = "$font.weight.medium", color = "$text.primary",
				},
				ui.show(function(): boolean
					local t = totals:get()
					return t.added + t.removed > 0
				end, ui.row {
					class = "edited-files-total",
					stat(function() return totals:get().added end, function() return totals:get().removed end),
				}),
				ui.div { grow = 1 },
				ui.row {
					shrink = 0, gap = "$space.1", items = "center",
					-- Synara's Review pill: a hairline, no fill.
					ui.show(
						is_latest,
						ui.button {
							class = "edited-files-review",
							label = if zh then "审阅" else "Review",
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
							ui.text { if zh then "审阅" else "Review", text_size = "$font.size.sm", weight = "$font.weight.regular" },
						}
					),
					ui.button {
						class = "edited-files-fold",
						label = function(): string
							if zh then return if folded() then "展开更改的文件" else "折叠更改的文件" end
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
				if zh then return if all() then "收起" else `再显示 {#files:get() - MOST} 个文件` end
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
					return ui.each(shown, function(f: File): Node
						local live = kind == "live" and not absolute(f.path) and not unlinkable(f.path)
						return file_row(f, live, function()
							if ctx then
								open_file(ctx, id, f.path, f.exact)
							end
						end)
					end, {
						key = function(f: File): string
							local key = `{f.path}|{f.added or ""}|{f.removed or ""}|{f.exact == true}`
							for _, patch in f.patches or {} do
								key ..= `|{patch.id}:{patch.diff_ref or ""}`
							end
							return key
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
						ui.button {
							class = "edited-files-more",
							label = more_words,
							expanded = all,
							w_full = true,
							gap = "$zeron.space.tight",
							items = "center",
							justify = "start",
							px = "$space.3",
							py = "$zeron.space.tight",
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
				rounded = "$radius.lg",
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
