-- Slate: the files a reply edited, under it once it settles (Synara's
-- "Edited N files" card, MessagesTimeline.tsx, EditedFileRow.tsx). Its
-- header says how many and, when the tools said, the lines added and
-- removed; Review opens Git's Changes at its Last turn scope (on the chat's
-- latest reply alone: the only turn Changes can show); its rows list each
-- file, five at most until the rest are asked for. (Zeron has no way to undo
-- a turn yet, so no Undo.)
--
--   local edited = EditedFiles.context(messages, session)   -- once a transcript
--   EditedFiles.Card(m, now, edited)                         -- in a reply, over its foot
--
-- What it lists comes from the reply's edit and write tools (ds/activity's
-- Tool): each file's path (a tool's `stats`, else its diff's, else its
-- target), first edit first, its counts summed. A file no tool gave counts
-- for shows none (Claude Code and Codex send no diffs yet). A long settled
-- reply whose blocks the host set aside (`runs`) lists its `tools` alone,
-- when it has them: its blocks aren't asked for here.

local Icon = require("@self/icon")
local FileIcon = require("@self/file_icons")
local git = require("@self/git")
local control = require("@self/control")
local locale = require("@self/locale")

local M = {}

-- Synara's MAX_VISIBLE_CHANGED_FILES: past it, the rest wait behind "Show
-- N more".
local MOST = 5

export type File = { path: string, added: number?, removed: number? }
export type Context = {
	-- The chat's latest reply (nil once a newer prompt is under way).
	latest: () -> string?,
	-- The chat shown (the session page's): the panel Review opens in. A
	-- transcript without one (a side chat's) has no Review.
	session: State<string?>?,
	-- The chat's folder, for paths under it.
	cwd: () -> string?,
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

-- A path under the chat's folder, from there; any other as it is.
local function relative(path: string, cwd: string?): string
	if type(cwd) ~= "string" or cwd == "" then
		return path
	end
	local root = string.gsub(cwd, "/+$", "")
	if root ~= "" and string.sub(path, 1, #root + 1) == root .. "/" then
		return string.sub(path, #root + 2)
	end
	return path
end

local function base(path: string): string
	return string.match(path, "([^/]+)/*$") or path
end

-- The files a reply edited, in the order it first edited them.
local function files_of(m: any, cwd: string?): { File }
	local order: { File } = {}
	local by: { [string]: File } = {}
	local function add(path: any, added: any, removed: any)
		if type(path) ~= "string" or path == "" then
			return
		end
		local p = relative(path, cwd)
		local f = by[p]
		if not f then
			f = { path = p }
			by[p] = f
			table.insert(order, f)
		end
		if type(added) == "number" or type(removed) == "number" then
			f.added = (f.added or 0) + (if type(added) == "number" then added else 0)
			f.removed = (f.removed or 0) + (if type(removed) == "number" then removed else 0)
		end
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
	if m.blocks ~= nil and m.runs == nil then
		blocks(m.blocks)
	else
		for _, t in m.tools or {} do
			tool(t)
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
			text_size = "$zeron.prose.size",
			tabular = true,
			color = "$zeron.diff.added",
		},
		ui.text {
			function(): string
				return `-{removed()}`
			end,
			text_size = "$zeron.prose.size",
			tabular = true,
			color = "$zeron.diff.removed",
		},
	}
end

local function rule(): Node
	return ui.div { h = 1, w_full = true, shrink = 0, bg = "$border", aria_hidden = true }
end

-- Whether any tool gave counts: then the header shows the totals.
local function counted(list: { File }): boolean
	for _, f in list do
		if f.added ~= nil then
			return true
		end
	end
	return false
end

-- What a transcript makes once for its replies' cards.
function M.context(messages: State<{ any }>, session: State<string?>?): Context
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
	}
end

-- Git's Changes in the chat's panel, at its Last turn scope (the plugin
-- takes `data.scope` once per opening, `opened` making each one new).
local function review(ctx: Context)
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

-- One file: its icon, its path, its counts. On the latest reply the row
-- opens Review; on an older one it's only a line.
local function file_row(f: File, first: boolean, live: boolean, on_review: () -> ()): Node
	local inner: { any } = {
		class = "edited-file",
		w_full = true,
		min_w = 0,
		gap = "$space.2",
		items = "center",
		pl = "$space.3",
		pr = "$space.2",
		py = "$zeron.space.tight",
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
			text_size = "$zeron.prose.size",
			color = "$text.primary",
			tooltip = f.path,
		},
		ui.div { grow = 1, min_w = 0 },
		if f.added ~= nil
			then stat(function(): number
				return f.added or 0
			end, function(): number
				return f.removed or 0
			end)
			else nil,
	}
	local row: Node
	if live then
		inner.label = `Review changes to {f.path}`
		inner.bg = "#00000000"
		inner.hover = { bg = "$zeron.secondary.hover" }
		inner.active = { bg = "$zeron.secondary.active" }
		inner.focus = control.ring
		inner.cursor = "pointer"
		inner.on_click = on_review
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
		return ctx ~= nil and ctx.session ~= nil and ctx.session:get() ~= nil and ctx.latest() == id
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
							text_size = "$zeron.prose.size",
							color = "$text.primary",
						},
						ui.show(
							function(): boolean
								return counted(files:get())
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
							ui.text { "Review", text_size = "$zeron.prose.size" },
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
				-- (Pressable only on the latest reply: built again as that moves.)
				ui.presence(function(): string
					return if is_latest() then "live" else "still"
				end, function(kind: string): Node
					return ui.each(shown, function(f: File, i: number): Node
						return file_row(f, i == 1, kind == "live", on_review)
					end, {
						key = function(f: File): string
							return `{f.path}|{f.added or ""}|{f.removed or ""}`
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
							ui.text { more_words, text_size = "$zeron.prose.size" },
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
