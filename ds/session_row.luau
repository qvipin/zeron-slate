--!strict
-- A session's row, wherever sessions are listed: the left sidebar's
-- (ds/sidebar) and the panel home's side chats and subagents
-- (ds/panel_home). One look, from one place: a theme, a template or a
-- plugin changing it changes both.
--
-- What a row is made of (ds/sidebar builds its own frame round them, for
-- its rail and its drag; any other list takes `Row`, `Header` and `Pager`
-- whole):
--
--   SessionRow.line(text, ...)            a compact row's line: its words and
--                                         what sits at its end
--   SessionRow.label(text, strong?)       a title, faded where it's cut
--   SessionRow.hint(text)                 a quiet note ("⌘N", a time, a count)
--   SessionRow.mark(cur, strong)          its harness's mark, faint at rest
--   SessionRow.state(kind)                its state's glyph, in its hue
--   SessionRow.standing(cur)              its corner: its state, else its time
--   SessionRow.Corner { cur, hovered, jump?, action? }
--                                         the corner as a row wears it: its
--                                         action under the pointer, ⌘N while
--                                         ⌘ is held, as wide as the wider
--   SessionRow.pr_badge(pr)               its pull request
--   SessionRow.subagents(n)               subagents running under it
--   SessionRow.subagents_of(c)            how many (Slate: both kinds, no side
--                                         chats)
--   SessionRow.on_tree(body, tree, lead)  under a group: a branch off the
--                                         group's trunk
--   SessionRow.pager_lead(whole)          "Show N more"'s chevron
--   SessionRow.pager_words(says)          and its words
--   SessionRow.header_words(name, count, folded, trail?)
--                                         a group header's name, and folded
--                                         how many it holds
--   SessionRow.tile(inside, badge?)       a group's tile, a badge for the most
--                                         pressing while its rows are hidden
--
--   SessionRow.Row { … }                  a whole row, for lists outside the
--   SessionRow.Header { … }               sidebar (the sidebar's frame, at a
--   SessionRow.Pager { … }                list's own width)
--   SessionRow.Fold { open, h, body }     a group's rows, opening and closing
--                                         as the sidebar's do
--
-- A row's session (`cur`) is read through a function, so what it shows
-- follows the session in place and the row keeps its node.

local Icon = require("@self/icon")
local Mark = require("@self/mark")
local AgentMark = require("@self/agent_mark")
local status = require("@self/status")
local FadeText = require("@self/fade_text")
local Surface = require("@self/surface")
local Tile = require("@self/tile")
local tree_line = require("@self/tree_line")
local icon_button = require("@self/icon_button")
local motion = require("@self/motion")
local ContextMenu = require("@self/context_menu")
local locale = require("@self/locale")
local Badge = require("@self/badge")

local M = {}

-- A compact row's height (its leading slot's), a regular one's (two
-- lines), and how far an icon beside a name sits from its line's middle
-- (an icon is taller than a name's capitals: centred, it reads low).
M.SLOT, M.TALL, M.OPTICAL = 30, 46, -0.5

-- The session a row shows, as far as it reads it.
export type Session = {
	id: string,
	title: string,
	status: status.Kind?,
	time: (number | string)?,
	agent: Mark.Name?,
	-- An agent from the ACP registry: its harness (`acp.<id>`) and icon,
	-- drawn in its colours (ds.AgentMark) where `agent` is a built-in mark.
	harness: string?,
	agent_icon: string?,
	device: string?,
	branch: string?,
	subagents: number?,
	-- Slate: how many subagents work under it (`subagents_of`).
	at_work: number?,
	pr: { number: number, state: string?, title: string? }?,
	-- Slate: its turn's start, where the row knows it itself (a native
	-- subagent's, from its transcript: unix seconds), for its clock.
	turn_start: number?,
}

function M.line(text: Node, ...: Node?): Node
	local parts: ContainerProps = {
		w_full = true,
		h = M.SLOT,
		pr = "$space.2",
		gap = "$space.2",
		items = "center",
		text,
	}
	-- (Each in order: a nil, one not shown, leaves no gap.)
	for i = 1, select("#", ...) do
		local node = select(i, ...)
		if node then
			table.insert(parts, node)
		end
	end
	return ui.row(parts)
end

-- (`ink`: its colour at rest, where a list's titles read in another, a
-- settings page's in the primary. Slate: `size` and `line`, its text's size
-- and line height where a row's aren't the list's (Activity's cards).)
function M.label(
	text: string | () -> string,
	strong: (() -> boolean)?,
	weight: string?,
	class: string?,
	ink: string?,
	size: (string | () -> number)?,
	line: string?
): Node
	return FadeText {
		text,
		class = class,
		grow = 1,
		text_size = size or "$font.size.md",
		line_height = line,
		-- (Slate: regular, strong or not, as Synara's rows are (font-normal):
		-- a strong row stands out by its ink alone.)
		weight = weight or "$font.weight.regular",
		color = function()
			return if strong == nil or strong() then "$text.primary" else ink or "$text.secondary"
		end,
	}
end

-- (`ink`: its colour, where a list reads its times otherwise; tertiary else.
-- Slate: `size`, where its text isn't the list's xs: Activity's cards'.)
function M.hint(text: string | () -> string, ink: string?, size: string?): Node
	return ui.text {
		text,
		literal = true,
		shrink = 0,
		text_size = size or "$font.size.xs",
		-- (Sized, on its own line: 12 on 16, centred on whole points.)
		line_height = if size then "$font.line.sm" else nil,
		color = ink or "$text.tertiary",
		tabular = true,
	}
end

-- Its harness's mark, faint unless the session asks to be seen; an agent
-- from the ACP registry's, in its colours; none, a faint dot.
-- (Slate: `size`, its glyph's where a line's words are smaller or larger
-- than a row's: 14 else.)
function M.mark(cur: () -> Session, strong: () -> boolean, size: number?): Node
	-- (Keyed by the agent and whether its icon is known: built again only
	-- when either changes.)
	local function registry(): string
		local c = cur()
		local h = c.harness or ""
		if (c.agent or "") ~= "" or string.sub(h, 1, 4) ~= "acp." then
			return ""
		end
		return if c.agent_icon then `{h}\0icon` else h
	end
	return ui.div {
		opacity = function(): number
			return if strong() then 0.9 else 0.5
		end,
		ui.show(
			function(): boolean
				return registry() ~= ""
			end,
			ui.presence(registry, function(key: string): Node
				if key == "" then
					return ui.div {}
				end
				local harness = string.match(key, "^[^%z]+") or key
				return AgentMark { label = harness, seed = harness, icon = cur().agent_icon, size = size or 14, bare = true }
			end)
		),
		ui.show(
			function(): boolean
				return registry() == "" and (cur().agent or "") ~= ""
			end,
			Mark {
				name = function(): Mark.Name
					return (cur().agent or "claude") :: Mark.Name
				end :: any,
				size = size or 14,
				bare = true,
			},
			ui.show(function(): boolean
				return registry() == ""
			end, ui.div { w = 5, h = 5, rounded = "$radius.full", bg = "$text.disabled" })
		),
	}
end

-- A state, small: its glyph alone, in its hue (a state with no glyph, its
-- dot), its name a tooltip. (`flush`: as wide as its glyph, for a corner
-- that right-aligns it on the line of the times.)
function M.state(kind: status.Kind, flush: boolean?): Node
	local k = status.KINDS[kind]
	return ui.div {
		shrink = 0,
		w = if flush then nil else 16,
		h = 16,
		items = "center",
		justify = "center",
		color = `$zeron.status.{kind}`,
		tooltip = k.long,
		label = k.long,
		if k.glyph then status.StatusIcon { kind = kind, size = 14 } else status.StatusDot { kind = kind, size = 6 },
	}
end

-- When it last moved, as a corner reads it.
function M.when(s: Session): string
	local t = s.time
	if type(t) == "number" then
		return status.ago(status.since(t))
	end
	return t or ""
end

-- Slate: how long a chat has worked this turn, as T3 Code's sidebar has it
-- (its working clock: "42s", "5m", "1h 5m"), counted as T3's is, from the
-- turn's own start: the account's `working_since` (a side chat's `since`),
-- when Zeron gives it. Until it does, from when the chat is first seen
-- working, stamped here by its id for every row of it: never from when it
-- last moved (a chat quiet for hours turns working before that moves, and
-- its clock read "12h"). The sidebar tells it every chat as they change
-- (`M.settle`), whether a row of it shows or not: one seen working is
-- stamped, one not working (or gone) let go, so its next turn counts afresh
-- and nothing is kept for a chat no longer there.
local work_began: { [string]: number } = {}
local turn_from: { [string]: number } = {}
-- (The account's list, once it's there: a `require` as a row draws looks on
-- the disk each time, loaded or not.)
local account: any = nil
local function account_now(): any
	if account == nil then
		local ok, sessions = pcall(require, "@account/sessions")
		if not ok then
			return nil
		end
		account = sessions
	end
	return account.now
end
-- (The open chat's, meanwhile, as its transcript's working line counts
-- it: its streaming reply's turn, or its newest message's while it waits
-- on its reply.)
local function open_turn(id: string): number?
	local ok, store = pcall(require, "@app/screens/chat/store")
	if not ok or not store then
		return nil
	end
	local s = store.session:peek()
	if not s or s.id ~= id then
		return nil
	end
	-- (Its newest message alone: the whole transcript isn't read for it.)
	local n = store.messages:len()
	local m = (if n > 0 then store.messages:at(n) else nil) :: any
	if not m then
		return nil
	elseif m.role == "assistant" and m.streaming then
		return m.turn_from or m.started
	elseif m.role == "user" and m.waiting == "working" then
		return m.since
	end
	return nil
end
-- Slate: how many subagents work under a chat, both kinds: the harness's
-- own running (`running_subagents`) and the child chats Zeron spawned as
-- subagents at work (working, waiting or asking). Side chats aren't
-- subagents: they don't count (the shell's `subagents` adds its working
-- side chats; this is read in its place). One pass over the account's
-- chats and children, kept until the account's list is another. The shell
-- puts each row's on the row (`at_work`), so a row follows its own count
-- and not the whole account; a chat the account doesn't list keeps the
-- count it was handed.
local counted_from: any = nil
local counted: { [string]: number } = {}
function M.at_work(now: any): { [string]: number }
	if now == counted_from then
		return counted
	end
	local out: { [string]: number } = {}
	for _, c in (if now then now.chats else nil) or {} do
		out[c.id] = c.running_subagents or 0
	end
	for parent, kids in (if now then now.children else nil) or {} do
		for _, k in kids do
			local st = k.status
			if k.child_kind == "subagent" and (st == "working" or st == "waiting" or st == "input") then
				out[parent] = (out[parent] or 0) + 1
			end
		end
	end
	counted_from, counted = now, out
	return out
end
function M.subagents_of(c: any): number
	if c.at_work ~= nil then
		return c.at_work
	end
	local now = account_now()
	local n = M.at_work(if now then now:get() else nil)[c.id]
	if n ~= nil then
		return n
	end
	return c.subagents or c.running_subagents or 0
end
-- Slate: the state a row shows: its own, but its turn done with subagents
-- still at work, still at work (T3's activity runs on while its background
-- work does). One that needs you, or failed, says so whatever runs under it.
local HOLDS: { [string]: boolean } = { input = true, approval = true, failed = true, working = true }
function M.shows(c: any): string?
	if not HOLDS[c.status or ""] and M.subagents_of(c) > 0 then
		return "working"
	end
	return c.status
end
-- Slate: whether its turn's clock still runs: at work, asking, or its
-- turn done with subagents still at work (T3's activity runs on while its
-- background work does).
local function busy(c: any): boolean
	return c.status == "working" or c.status == "input"
		or M.subagents_of(c) > 0
end
-- (Each chat's turn's start off the account, read again only once its list
-- is another.)
local turns_of: any = nil
local function turns(): { [string]: number }
	local state = account_now()
	local now = if state then state:peek() else nil
	if now == turns_of then
		return turn_from
	end
	turns_of = now
	table.clear(turn_from)
	local function note(c: any, at: any)
		if type(at) == "number" and (c.status == "working" or c.status == "input") then
			turn_from[c.id] = at
		end
	end
	for _, c in (if now then now.chats else nil) or {} do
		note(c, c.working_since)
	end
	for _, kids in (if now then now.children else nil) or {} do
		for _, c in kids do
			note(c, c.working_since or c.since)
		end
	end
	return turn_from
end
local function began(c: Session): number
	local now = os.time()
	local from = turns()[c.id] or c.turn_start or open_turn(c.id)
	if type(from) == "number" then
		local at = math.min(from, now)
		-- (Kept, so the clock runs on from it once the turn's start is gone:
		-- its subagents still at work.)
		if busy(c) then
			work_began[c.id] = at
		end
		return at
	end
	local at = work_began[c.id]
	if at == nil then
		at = now
		-- (Stamped only busy: a row on its way out reads it once more.)
		if busy(c) then
			work_began[c.id] = at
		end
	end
	return at
end
-- Slate: stamp listed working chats, and let go the stamp of one whose turn
-- is over. Keep a hidden chat's while the account still has it working.
function M.settle(by_id: { [string]: Session })
	local state = account_now()
	local now = if state then state:get() :: any else nil
	-- (A stamp the account knows nothing of (a native subagent's row's) is
	-- kept, its row letting it go as its turn ends (`standing`); without an
	-- account, the list's own rows say. Asking keeps its turn's stamp: an
	-- approval doesn't start it again.)
	if next(work_began) ~= nil then
		local function look(c: any)
			if work_began[c.id] ~= nil and not busy(c) then
				work_began[c.id] = nil
			end
		end
		if now then
			for _, c in now.chats or {} do
				look(c)
			end
			for _, kids in now.children or {} do
				for _, c in kids do
					look(c)
				end
			end
		else
			for id in work_began do
				local c = by_id[id]
				if not c or not busy(c) then
					work_began[id] = nil
				end
			end
		end
	end
	for _, c in by_id do
		if busy(c) then
			began(c)
		end
	end
end
-- One tick for every clock showing (a second, on the wall's), so they all
-- turn over in the same frame; it runs only while one shows. (Its timer is
-- the effect's run's: the run that turns it off, or the next, stops it.)
-- Each look waits for the wall's next second, so there's one a second and
-- never a second missed; none while the window is hidden or covered.
local clock_tick = ui.state("slate_session_row_clock", os.time())
local clocks_shown = 0
local clock_on = ui.state("slate_session_row_clock_on", false)
local clock_run = 0
ui.effect(function()
	clock_run += 1
	if not clock_on:get() or ui.window.shown:get() == false then
		return
	end
	local run = clock_run
	local function look()
		if run ~= clock_run then
			return
		end
		clock_tick:set(os.time())
		ui.after(1000 - ui.now() % 1000 + 5, look)
	end
	look()
end)
-- T3's clock's words: seconds under a minute, minutes under an hour, then
-- hours and minutes.
local function worked(seconds: number): string
	local t = math.max(0, math.floor(seconds))
	if t < 60 then
		return locale.s("time.short.seconds", { n = t })
	end
	local m = t // 60
	if m < 60 then
		return locale.s("time.short.minutes", { n = m })
	end
	return locale.s("time.short.hours_minutes", { h = m // 60, m = m % 60 })
end
-- The clock: in working's hue, medium, its figures even.
local WorkClock = ui.component(function(props: { cur: () -> Session }): Node
	ui.on_mount(function()
		clocks_shown += 1
		if clocks_shown == 1 then
			clock_on:set(true)
		end
	end)
	ui.on_cleanup(function()
		clocks_shown -= 1
		if clocks_shown <= 0 then
			clocks_shown = 0
			clock_on:set(false)
		end
	end)
	local function text(words: string | () -> string): Node
		return ui.text {
			words,
			shrink = 0,
			text_size = "$font.size.sm",
			line_height = "$font.line.sm",
			weight = "$font.weight.medium",
			color = "$zeron.status.working",
			tabular = true,
		}
	end
	-- (As wide as its figures, its gap from the glyph T3's gap-1: no room
	-- kept for "88m", which left a short clock ("4s") standing far off.)
	return text(function(): string
		local c = props.cur()
		return worked(math.max(clock_tick:get(), os.time()) - began(c))
	end)
end)

-- Its corner at rest: its state's glyph, else how long ago it moved (in
-- `ink`, where given; the glyph `glyph_y` off the line's middle). Slate:
-- `size`, its time's text size; `clock`, working, its glyph then how long
-- it has worked this turn (T3's), its other states their glyph alone.
function M.standing(cur: () -> Session, ink: string?, glyph_y: number?, size: string?, clock: boolean?): Node
	return ui.presence(function(): string
		local c = cur()
		-- (Its turn over, its subagents too: its stamp let go.)
		if not busy(c) then
			work_began[c.id] = nil
		end
		return M.shows(c) or "time"
	end, function(kind: string): Node
		if kind == "time" then
			return M.hint(function(): string
				return M.when(cur())
			end, ink, size)
		end
		local glyph = if glyph_y
			then ui.div { y = glyph_y, M.state(kind :: status.Kind, true) }
			else M.state(kind :: status.Kind, true)
		if clock and kind == "working" then
			return ui.row { shrink = 0, gap = "$space.1", items = "center", glyph, WorkClock { cur = cur } }
		end
		return glyph
	end)
end

-- A small quiet icon button in a row's corner (`key`: its name's message).
function M.corner_button(key: string, icon: Icon.Name, on_click: (() -> ())?, args: { [string]: any }?): Node
	local button: icon_button.Props = {
		icon = icon,
		label = locale.t(key, args),
		tooltip = locale.s(key, args),
		size = "sm",
		tone = "quiet",
		on_click = on_click,
	}
	return icon_button.IconButton(button)
end

export type CornerProps = {
	cur: () -> Session,
	hovered: State<boolean>,
	-- Its jump (⌘1–9) while ⌘ is held alone; nil, none.
	jump: (() -> number?)?,
	-- What the pointer finds there (archive, unarchive); nil, the corner
	-- stays as it is under the pointer.
	action: Node?,
	-- Slate: its time's colour (Activity's rows read it a step brighter).
	ink: string?,
	-- Slate: as tall as the line it ends (its time centred on the very box
	-- the line's other words are), not 16 centred inside it; and `flush`,
	-- its action's glyph on the corner's right edge (the line every card's
	-- right end keeps), not centred on the time.
	line: number?,
	flush: boolean?,
	-- Slate: how far its glyphs (its state's, its action's) sit from the
	-- line's middle, as the line's other glyphs do (Activity's cards).
	glyph_y: number?,
	-- Slate: its time's text size (Activity's cards': sm); and `clock`,
	-- working, how long this turn has run after its glyph (T3's).
	size: string?,
	clock: boolean?,
	-- Slate: how far what's at rest stands back (a card at work's), its
	-- action and its jump's keys as they are.
	opacity: (() -> number)?,
}

-- The corner as a row wears it: its state (or time) at rest; under the
-- pointer, its action, its glyph on the state's own centre; ⌘ held alone,
-- its jump's keys in its place (as Zeron's). The two share one box as wide
-- as the wider (what's at rest stays, unseen, so its width holds): ⌘1 fits
-- where a time stood and nothing moves, and a wider Ctrl+1 widens the
-- corner, the badges before it giving way, never drawn over.
function M.Corner(props: CornerProps): Node
	local hovered = props.hovered
	local jump = props.jump or function(): number?
		return nil
	end
	local action = props.action
	local h = props.line or 16
	-- (The action's button and the glyph in it: the button's inset round
	-- its glyph is how far past the corner it reaches, `flush`.)
	local button = (ui.theme.get("zeron.icon_button.sm") :: number?) or 22
	local glyph = (ui.theme.get("zeron.icon_button.glyph.sm") :: number?) or 14
	return ui.overlay {
		shrink = 0,
		relative = true,
		min_w = 16,
		h = h,
		items = "end",
		justify = "center",
		ui.div {
			-- Slate: put out of sight, not faded: its text never sits under
			-- an opacity of its own, drawn as the line's other words are.
			invisible = function(): boolean
				return (action ~= nil and hovered:get()) or jump() ~= nil
			end,
			pointer_events = "none",
			opacity = props.opacity,
			M.standing(props.cur, props.ink, props.glyph_y, props.size, props.clock),
		},
		ui.show(
			function(): boolean
				return jump() ~= nil
			end,
			ui.div {
				class = "jump-hint",
				h = h,
				justify = "center",
				pointer_events = "none",
				M.hint(function(): string
					return ui.shortcut_text(`cmd+{jump() or ""}`)
				end, nil, props.size),
			}
		),
		if action
			then ui.show(
				function(): boolean
					return hovered:get() and jump() == nil
				end,
				-- Slate: its glyph centred on the time it stands in for, both
				-- ways, so nothing shifts as the pointer comes and goes
				-- (`flush`: its glyph's right edge on the corner's).
				if props.flush
					then ui.row {
						absolute = true,
						right = -(button - glyph) / 2,
						top = (h - button) / 2,
						y = props.glyph_y,
						h = button,
						items = "center",
						action,
					}
					else ui.row { absolute = true, left = 0, right = 0, top = (h - button) / 2, h = button, justify = "center", items = "center", action }
			)
			else nil,
	}
end

-- A pull request's mark. (Slate: the one look every pull request has,
-- ds/badge's PullRequest, Synara's PrStateChip: its state's glyph and its
-- #N in its state's colour, no wash; its number, title and state a
-- tooltip. A row's and an Activity card's alike.)
function M.pr_badge(pr: { number: number, state: string?, title: string? }, _card: boolean?): Node
	return Badge.PullRequest { state = (pr.state or "open") :: any, number = pr.number, title = pr.title, size = "sm" }
end

-- Subagents running under it (Zeron's running_pill.rs): its working dot
-- and how many (99+ past that), on a wash of the working hue; none, nothing.
-- (Slate: `card`, an Activity card's, as T3 Code's: no pill, a bot's glyph
-- and how many, quiet, regular at 12.)
function M.subagents(n: () -> number, card: boolean?): Node
	local function count(): string
		local c = n()
		return if c > 99 then "99+" else tostring(c)
	end
	if card then
		return ui.show(
			function(): boolean
				return n() > 0
			end,
			ui.row {
				shrink = 0,
				h = 16,
				gap = "$space.1",
				items = "center",
				color = "$text.secondary",
				label = function(): string
					return locale.s("ds.sidebar.subagents_running", { n = n() })
				end,
				-- (Slate: beside its count, a point lower: ds/sidebar's FIGURES_Y.)
				ui.div { y = 0.5, Icon { name = "bot", size = 14 } },
				ui.text { count, text_size = "$font.size.sm", line_height = "$font.line.sm", weight = "$font.weight.regular", color = "$text.secondary", tabular = true },
			}
		)
	end
	return ui.show(
		function(): boolean
			return n() > 0
		end,
		ui.row {
			shrink = 0,
			relative = true,
			h = 16,
			px = "$space.1",
			gap = "$space.1",
			items = "center",
			rounded = "$radius.full",
			label = function(): string
				return locale.s("ds.sidebar.subagents_running", { n = n() })
			end,
			ui.div { absolute = true, left = 0, right = 0, top = 0, bottom = 0, rounded = "$radius.full", bg = "$zeron.status.working", opacity = 0.1 },
			status.StatusDot { kind = "working", size = 5 },
			ui.text {
				function(): string
					local c = n()
					return if c > 99 then "99+" else tostring(c)
				end,
				text_size = "$font.size.xs",
				weight = "$font.weight.medium",
				color = "$zeron.status.working",
				tabular = true,
			},
		}
	)
end

-- A group's tree, as Zeron's transcript draws its tools: a hairline trunk
-- down from under the group's tile (`trunk`: how far in), and at each row
-- a rounded elbow off it toward the row. `last`: the trunk ends there.
-- `through`: outer groups' trunks going on past this row (with two levels
-- of groups, the outer one's, past an inner group's rows), by x.
export type Tree = { last: () -> boolean, trunk: () -> number, through: (() -> { number })? }
-- The elbow's radius, how far the gutter runs past it, and the break
-- between the branch's tip and what starts the row (Zeron's 6, 0, 4).
M.BEND, M.REACH, M.BREAK = 6, 0, 4
function M.gutter(t: Tree): number
	return t.trunk() + M.BEND + M.REACH
end
-- A row under its group's header: the branch off the trunk in the gutter
-- at its start, drawn over its wash. `lead_at`: where the row's mark (or
-- its words) starts past the gutter; `gap`: the list's gap under it, the
-- trunk running through it to the next row unbroken.
function M.on_tree(body: Node, now_tree: () -> Tree?, lead_at: () -> number, gap: number?): Node
	-- (A tree with no trunk now draws nothing: a row out of its group.)
	local none: Tree = { trunk = function(): number
		return 0
	end, last = function(): boolean
		return true
	end }
	local function current(): Tree
		return now_tree() or none
	end
	local t = {
		trunk = function(): number
			return current().trunk()
		end,
		last = function(): boolean
			return current().last()
		end,
		through = function(): { number }
			local th = current().through
			return if th then th() else {}
		end,
	} :: Tree
	return ui.div {
		relative = true,
		w_full = true,
		shrink = 0,
		body,
		ui.canvas {
			absolute = true,
			left = 0,
			hidden = function(): boolean
				return now_tree() == nil
			end,
			top = 0,
			bottom = -(gap or 0),
			w = function(): number
				return M.gutter(t) + lead_at()
			end,
			pointer_events = "none",
			draw = function(c, _, h)
				for _, tx in (t.through :: () -> { number })() do
					c:fill(tree_line.trunk(tx, h), "$zeron.tree")
				end
				local x = t.trunk()
				-- The branch meets the title's line where it reads (a compact
				-- row's middle), the trunk going on below unless it's last.
				c:fill(tree_line.branch {
					x = x,
					mid = M.SLOT / 2 + M.OPTICAL,
					tip = M.gutter(t) + lead_at() - M.BREAK,
					h = h,
					bend = M.BEND,
					on = not t.last(),
				}, "$zeron.tree")
			end,
		},
	}
end

-- How sessions are grouped (the sidebar's Organize): its levels in order,
-- outermost first ("project", "device"), as a list; none, one list. Kept
-- as a key where a string's wanted ("project>device"; "none"). An old
-- single choice ("project", "device", "none") reads as its one level.
M.LEVELS = { project = true, device = true }
function M.levels(v: any): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	local list: { any } = if type(v) == "table" then v elseif type(v) == "string" then string.split(v, ">") else {}
	for _, l in list do
		if type(l) == "string" and M.LEVELS[l] and not seen[l] then
			seen[l] = true
			table.insert(out, l)
		end
	end
	return out
end
function M.organize_key(v: any): string
	local levels = M.levels(v)
	return if #levels == 0 then "none" else table.concat(levels, ">")
end
-- Whether `by` groups by `level`.
function M.groups_by(by: any, level: string): boolean
	return table.find(M.levels(by), level) ~= nil
end

-- Where a session runs, as its second line says it: what its groups don't
-- (by project, its device; by device, its project; by both, nothing; one
-- list, both).
function M.where(project: string?, device: string?, by: any): string?
	local p = if M.groups_by(by, "project") then nil else project
	local d = if M.groups_by(by, "device") then nil else device
	if p and d then
		return `{p} · {d}`
	end
	return p or d
end
-- Regular's second line: where it runs (`location` shown), then its branch
-- (`branch_shown`).
function M.detail(project: string?, device: string?, branch: string?, by: any, location: boolean, branch_shown: boolean): string
	local parts: { string } = {}
	local where = M.where(project, device, by)
	if where and location then
		table.insert(parts, where)
	end
	if branch and branch_shown then
		table.insert(parts, branch)
	end
	return table.concat(parts, " · ")
end

-- Regular's second line: where it runs, and on what (its branch's glyph
-- leading while `branch` shows); there while `shown` (regular, with
-- something to say), faded in and out (`wrap`: the caller's fade, the
-- sidebar's with its rail). It sits `PULL` up under the title.
M.PULL = -8
function M.second_line(
	text: () -> string,
	branch: () -> boolean,
	shown: () -> boolean,
	wrap: ((ContainerProps, () -> boolean) -> ContainerProps)?
): Node
	local props: ContainerProps = {
		w_full = true,
		h = 14,
		pr = "$space.2",
		gap = "$space.1",
		items = "center",
		ui.show(branch, ui.div { color = "$text.tertiary", Icon { name = "git-branch", size = 11 } }),
		FadeText {
			text,
			grow = 1,
			text_size = "$font.size.xs",
			color = "$text.tertiary",
		},
	}
	if wrap then
		props = wrap(props, shown)
	else
		props.opacity = motion.tween(ui.computed(function(): number
			return if shown() then 1 else 0
		end), { duration = 160 })
	end
	return ui.row(props)
end

-- "Show N more" / "Show less": its chevron where a row's mark stands, its
-- words quiet.
function M.pager_lead(whole: () -> boolean): Node
	return ui.div {
		color = "$text.tertiary",
		ui.presence(function(): string
			return if whole() then "alt-arrow-up" else "alt-arrow-down"
		end, function(name: string): Node
			return Icon { name = name :: Icon.Name, size = 12 }
		end),
	}
end
function M.pager_words(says: () -> string): Node
	return M.line(FadeText {
		says,
		grow = 1,
		text_size = "$font.size.sm",
		color = "$text.tertiary",
	})
end
-- What a pager says: its group's rest to show, or showing them.
function M.pager_says(whole: () -> boolean, more: () -> number): () -> string
	return function(): string
		if whole() then
			return locale.s("ds.sidebar.show_less")
		end
		return locale.s("ds.sidebar.show_more", { n = more() })
	end
end

-- A group header's words: its name, and folded, how many it holds (in
-- `trail`'s place while that shows: a project's new chat under the
-- pointer).
function M.header_words(name: () -> string, count: () -> string, folded: () -> boolean, trail: Node?, trail_shown: (() -> boolean)?, hover: (() -> boolean)?): Node
	return M.line(
		-- Slate: a group's name as a quiet label (Reason's), not a title.
		FadeText {
			name,
			shrink = 1,
			min_w = 0,
			text_size = "$font.size.sm",
			-- Slate: a group is a top-level heading now, read as the section
			-- titles are: medium, a step under semibold, in their ink.
			weight = "$font.weight.medium",
			color = "$text.secondary",
		},
		-- Slate: under the pointer, its fold's chevron just after its name.
		if hover
			then ui.show(hover, ui.div {
				shrink = 0,
				ml = -2,
				pt = 1,
				color = "$text.tertiary",
				ui.presence(function(): string
					return if folded() then "alt-arrow-right" else "alt-arrow-down"
				end, function(icon: string): Node
					return Icon { name = icon :: Icon.Name, size = 12 }
				end),
			})
			else nil,
		ui.div { grow = 1 },
		ui.row {
			shrink = 0,
			items = "center",
			ui.show(function(): boolean
				return folded() and not (trail_shown ~= nil and trail_shown())
			end, M.hint(count)),
			-- Slate: its glyph's edge on the line of the chats' times.
			if trail and trail_shown then ui.show(trail_shown, ui.div { mr = -4, trail }) else trail,
		}
	)
end

export type SectionProps = {
	icon: Node?,
	title: string | Message | () -> string,
	-- Folds (a click on it; folded, how many it holds at its end).
	open: (() -> boolean)?,
	count: (() -> number)?,
	-- A live summary takes the count's place, even while expanded.
	summary: (() -> string)?,
	hovered: State<boolean>?,
	on_toggle: (() -> ())?,
	id: string?,
	-- Where it stands, from its list (the sidebar's: laid over its slot).
	frame: { [string]: any }?,
	-- Its row's props, wrapped before it's made (the sidebar fades it
	-- with its rail).
	wrap: ((ContainerProps) -> ContainerProps)?,
	-- At its end while `trail_shown` says (a section's "…" under the
	-- pointer, as the sidebar's own sections have it), in the place of how
	-- many it holds.
	trail: Node?,
	trail_shown: (() -> boolean)?,
	-- Slate: Activity's shelves': folded, how many it holds a step larger
	-- and brighter (T3 Code's: small, the secondary ink).
	card: boolean?,
}

-- A section's title, over its groups (Pinned, a section of yours, the
-- sidebar's "Projects"; the panel home's "Side chats"): quiet small words,
-- brighter under the pointer, no caret; folded, how many it holds.
M.TITLE = 30 -- Slate: a row's height, its highlight padded as a row's
function M.Section(props: SectionProps): Node
	local open = props.open
	local foldable = open ~= nil and props.on_toggle ~= nil
	local trail, trail_shown = props.trail, props.trail_shown
	local summary = props.summary
	local function trailing(): boolean
		return trail ~= nil and trail_shown ~= nil and trail_shown()
	end
	-- Slate: its chevron under the pointer only, as a group's is.
	local over = props.hovered or ui.use_state(false)
	local row: { [any]: any } = {
		id = props.id,
		on_hover = function(inside: boolean)
			over:set(inside)
		end,
		h = M.TITLE,
		-- Slate: on the line of the chats' titles below (a row's words' inset).
		pl = (ui.theme.get("space.2") :: number?) or 8,
		rounded = "$radius.sm",
		-- (With a trail, a step in, as the sidebar's own section's "…".)
		pr = if trail then 0 else "$space.2",
		items = "center",
		color = "$text.secondary",
		cursor = if foldable then "pointer" else nil,
		-- Slate: under the pointer, the whole bar lights as a row does.
		hover = if foldable then { color = "$text.primary", bg = "$hover" } else nil,
		active = if foldable then { bg = "$pressed" } else nil,
		on_click = if foldable then props.on_toggle else nil,
		-- Use the card's 16-point tile column and its six-point text gap.
		if props.icon then ui.div {
			class = "section-icon",
			w = 16, h = 16, shrink = 0,
			items = "center", justify = "center",
			mr = "$zeron.space.tight",
			props.icon,
		} else nil,
		FadeText {
			props.title,
			shrink = 1,
			min_w = 0,
			text_size = "$font.size.sm",
			weight = "$font.weight.medium",
		},
		-- Slate: its one mark, a chevron just after its name, saying open or
		-- folded (the count, folded, stays alone at the end).
		if foldable
			then ui.show(function(): boolean
				return over:get()
			end, ui.div {
				shrink = 0,
				pl = 6,
				pt = 1,
				color = "$text.tertiary",
				ui.presence(function(): string
					return if (open :: () -> boolean)() then "alt-arrow-down" else "alt-arrow-right"
				end, function(name: string): Node
					return Icon { name = name :: Icon.Name, size = 12 }
				end),
			})
			else nil,
		ui.div { grow = 1 },
		if foldable and props.count
			then ui.show(function(): boolean
				return not trailing() and (not (open :: () -> boolean)() or (summary ~= nil and summary() ~= ""))
			end, ui.row {
				shrink = 0,
				-- (With a trail, back on the line of a section's count without
				-- one: its trail stands a step further out than words do.)
				pr = if trail then "$space.1" else nil,
				M.hint(function(): string
					local note = if summary then summary() else ""
					return if note ~= "" then note else tostring((props.count :: () -> number)())
				end, if props.card then "$text.secondary" else nil, if props.card then "$font.size.sm" else nil),
			})
			else nil,
	}
	if trail then
		table.insert(row, ui.show(trailing, trail))
	end
	for k, v in props.frame or { w_full = true } do
		row[k] = v
	end
	if props.wrap then
		row = props.wrap(row :: any) :: any
	end
	return ui.row(row)
end

-- A group's tile (18, in a row's slot): `inside` on its hue (or the
-- chrome's quiet wash), and (`badge`) a dot for its most pressing session
-- while its rows can't be seen. `project`: a project's id, its tile then
-- `.project-icon` (ds/tile).
function M.tile(inside: Node, badge: (() -> status.Kind?)?, hue: string?, src: string?, emoji: string?, project: string?): Node
	return ui.div {
		relative = true,
		w = 18,
		h = 18,
		Tile { hue = hue, inside = inside, size = 18, src = src, emoji = emoji, project = project },
		if badge
			then ui.presence(badge, function(kind: status.Kind): Node
				return ui.div { absolute = true, right = -3, top = -3, status.StatusDot { kind = kind, size = 8 } }
			end)
			else nil,
	}
end

-- Which state needs you most: a group's badge shows its most pressing.
M.URGENCY = {
	approval = 1,
	input = 2,
	failed = 3,
	limited = 4,
	working = 5,
	waiting = 6,
	connecting = 7,
	plan = 8,
	done = 9,
} :: { [string]: number }
function M.pressing(sessions: { { status: status.Kind? } }): status.Kind?
	local best: status.Kind? = nil
	for _, s in sessions do
		if s.status and (best == nil or M.URGENCY[s.status] < M.URGENCY[best :: string]) then
			best = s.status
		end
	end
	return best
end

-- ---------------------------------------------------------------------------
-- Whole rows, for lists outside the sidebar: the sidebar's frame (a flat
-- surface, its leading slot, its words), at the list's own width.

export type FrameProps = {
	-- Panel rows share the launcher's icon column and label gap.
	panel_icon: number?,
	name: string | () -> string,
	lead: Node?,
	-- Whether its slot shows (with none, its words start at the row's
	-- inset: a session with its harness hidden).
	leads: (() -> boolean)?,
	words: Node,
	-- Its height: a number, or a function it eases to as it changes (a
	-- session row's density).
	h: (number | () -> number)?,
	hovered: State<boolean>?,
	selected: (() -> boolean)?,
	on_click: (() -> ())?,
	-- How far in it starts (under a group, past its tree's gutter).
	indent: (() -> number)?,
	class: string?,
	id: string?,
	provide: { [string]: any }?,
}

-- A row's words' inset from its edge, with no slot before them.
local function words_inset(): number
	return (ui.theme.get("space.2") :: number?) or 8
end

function M.Frame(r: FrameProps): Node
	local hovered = r.hovered or ui.use_state(false)
	local leads = r.leads
	local function slot_w(): number
		return if leads and not leads() then words_inset() else M.SLOT
	end
	local content: { any } = {
		ui.div {
			w = if r.panel_icon then r.panel_icon
				elseif leads then motion.tween(ui.computed(slot_w), { duration = 260, ease = "out(3)" }) else M.SLOT,
			ml = if r.panel_icon then "$space.2" else nil,
			mr = if r.panel_icon then "$space.3" else nil,
			h = M.SLOT,
			shrink = 0,
			items = "center",
			justify = "center",
			overflow = if leads then "hidden" else nil,
			color = "$text.secondary",
			ui.div {
				y = M.OPTICAL,
				opacity = if leads
					then function(): number
						return if leads() then 1 else 0
					end
					else nil,
				r.lead,
			},
		},
		ui.div { grow = 1, min_w = 0, h_full = true, r.words },
	}
	if r.indent then
		local indent = r.indent
		table.insert(content, 1, ui.div {
			w = function(): number
				return indent()
			end,
			hidden = function(): boolean
				return indent() <= 0
			end,
			shrink = 0,
		})
	end
	return Surface {
		id = r.id,
		class = r.class,
		provide = r.provide,
		depth = "flat",
		selected = function(): boolean
			return r.selected ~= nil and r.selected()
		end,
		on_click = r.on_click,
		on_hover = function(inside: boolean)
			hovered:set(inside)
		end,
		label = r.name,
		w_full = true,
		h = if type(r.h) == "function"
			then motion.tween(ui.computed(r.h :: () -> number), { duration = 260, ease = "out(3)" })
			else (r.h :: number?) or M.SLOT,
		shrink = 0,
		border = 0,
		overflow = "hidden",
		ui.row { w_full = true, h_full = true, items = "start", table.unpack(content) },
	}
end

export type RowProps = {
	-- The session as it stands (a function: the row follows it in place).
	cur: () -> Session,
	-- What it's read out as (else its title).
	name: (() -> string)?,
	on_click: (() -> ())?,
	selected: (() -> boolean)?,
	-- Its harness's mark leads it (the view's "Harness").
	harness: (() -> boolean)?,
	-- Under a group's trunk.
	tree: (() -> Tree?)?,
	jump: (() -> number?)?,
	class: string?,
	-- The list's gap under it (the trunk runs on through it).
	gap: number?,
	-- Its menu on a secondary click (ds/context_menu's entries; nil, none):
	-- the sidebar's session menu, where the caller has it.
	menu: (() -> { any }?)?,
	-- The sidebar's density and details: compact (a line), else regular (a
	-- second line under the title while `detail` says something: where it
	-- runs, `branch` its branch's glyph leading); its project's tile beside
	-- its title while `title_lead_shown`.
	compact: (() -> boolean)?,
	detail: (() -> string)?,
	branch: (() -> boolean)?,
	title_lead: Node?,
	title_lead_shown: (() -> boolean)?,
	-- What leads it instead of its harness's mark (a port's glyph).
	lead: Node?,
	-- What the pointer finds in its corner (archive), as the sidebar's rows.
	action: Node?,
	-- Its title in the primary ink at rest (a settings page's rows, read as
	-- its other rows are), not the sidebar's quieter one.
	primary: boolean?,
}

-- A session row's height as the sidebar's density makes it: compact, or
-- with nothing for a second line, one line; else two.
function M.row_h(compact: boolean, detail: string?): number
	if compact or detail == nil or detail == "" then
		return M.SLOT
	end
	return M.TALL
end

-- A session's row: its harness's mark, its title (strong while it's in a
-- state, or chosen), its corner.
function M.Row(props: RowProps): Node
	local cur = props.cur
	local hovered = ui.use_state(false)
	local function strong(): boolean
		local s = cur()
		return s.status ~= nil or (props.selected ~= nil and props.selected())
	end
	local harness = props.harness or function(): boolean
		return true
	end
	local function lead_at(): number
		return if harness() then (M.SLOT - 14) / 2 else words_inset()
	end
	local tree = props.tree
	local compact = props.compact or function(): boolean
		return true
	end
	local detail = props.detail or function(): string
		return ""
	end
	local function second_shown(): boolean
		return not compact() and detail() ~= ""
	end
	local title: Node = M.label(function(): string
		return cur().title
	end, strong, nil, nil, if props.primary then "$text.primary" else nil)
	if props.title_lead then
		title = ui.row {
			grow = 1,
			min_w = 0,
			gap = "$zeron.space.tight",
			items = "center",
			ui.show(props.title_lead_shown or function(): boolean
				return true
			end, ui.div { shrink = 0, y = M.OPTICAL, props.title_lead }),
			title,
		}
	end
	local body = M.Frame {
		class = props.class,
		h = function(): number
			return M.row_h(compact(), detail())
		end,
		name = props.name or function(): string
			return cur().title
		end,
		hovered = hovered,
		selected = props.selected,
		on_click = props.on_click,
		leads = harness,
		-- (A row of something else, a port's: its own glyph there.)
		lead = props.lead or M.mark(cur, strong),
		indent = if tree
			then function(): number
				local t = tree()
				return if t then M.gutter(t) else 0
			end
			else nil,
		words = ui.column {
			w_full = true,
			gap = "$zeron.space.hair",
			M.line(
				ui.row {
					class = "session-title",
					grow = 1,
					min_w = 0,
					items = "center",
					title,
				},
				M.subagents(function(): number
					return cur().subagents or 0
				end),
				M.Corner { cur = cur, hovered = hovered, jump = props.jump, action = props.action }
			),
			-- Pulled up under the title: the line's own inset is the row's.
			ui.div {
				mt = ui.raw(M.PULL, "up a row's inset, under the title"),
				M.second_line(detail, props.branch or function(): boolean
					return false
				end, second_shown),
			},
		},
	}
	-- (As the sidebar's rows take theirs: the row inside its ring.)
	local menu = props.menu
	if menu then
		body = ContextMenu {
			label = locale.t("ds.sidebar.session_actions"),
			ring = "$radius.md",
			w_full = true,
			shrink = 0,
			items = function(): any
				return menu()
			end,
			body,
		}
	end
	if tree then
		return M.on_tree(body, tree, lead_at, props.gap)
	end
	return body
end

export type HeaderProps = {
	id: string?,
	name: () -> string,
	-- Its tile's glyph (the chrome's quiet tile), or its own tile (`lead`:
	-- a project's, made with `tile`).
	icon: Icon.Name?,
	lead: ((badge: () -> status.Kind?) -> Node)?,
	count: () -> number,
	open: () -> boolean,
	on_toggle: () -> (),
	-- Its rows' most pressing state, for the tile's badge while folded.
	pressing: (() -> status.Kind?)?,
	-- Its tile shows (as a project group's follows the view's "Project
	-- icon"); hidden, the name starts at the row's inset.
	leads: (() -> boolean)?,
	-- An inner group's: its place on its outer group's trunk (indented a
	-- step, a branch to its tile).
	tree: (() -> Tree?)?,
	gap: number?,
	-- At its end under the pointer, in the place of how many it holds (a
	-- project's new chat, as the sidebar's group headers have it: `corner_button`).
	trail: Node?,
}

-- A group's header: its tile and name; a click folds it (folded, how many
-- it holds, and its tile's badge for the most pressing).
function M.Header(props: HeaderProps): Node
	local open = props.open
	local function folded(): boolean
		return not open()
	end
	local tree = props.tree
	local leads = props.leads
	local hovered = ui.use_state(false)
	local body = M.Frame {
		id = props.id,
		class = "section-header",
		hovered = hovered,
		indent = if tree
			then function(): number
				local t = tree()
				return if t then M.gutter(t) else 0
			end
			else nil,
		name = props.name,
		leads = props.leads,
		lead = (function(): Node
			local function badge(): status.Kind?
				return if folded() and props.pressing then props.pressing() else nil
			end
			if props.lead then
				return props.lead(badge)
			end
			return M.tile(Icon { name = props.icon or "folder", size = 12 }, badge)
		end)(),
		words = M.header_words(
			props.name,
			function(): string
				return tostring(props.count())
			end,
			folded,
			props.trail,
			if props.trail
				then function(): boolean
					return hovered:get()
				end
				else nil
		),
		on_click = props.on_toggle,
	}
	if tree then
		return M.on_tree(body, tree, function(): number
			return if leads == nil or leads() then (M.SLOT - 18) / 2 else words_inset()
		end, props.gap)
	end
	return body
end

export type PagerProps = {
	panel_icon: number?,
	id: string?,
	whole: () -> boolean,
	more: () -> number,
	on_click: () -> (),
	harness: (() -> boolean)?,
	tree: (() -> Tree?)?,
}

-- "Show N more" / "Show less", a group's last leaf.
function M.Pager(props: PagerProps): Node
	local says = M.pager_says(props.whole, props.more)
	local harness = props.harness or function(): boolean
		return true
	end
	local tree = props.tree
	local body = M.Frame {
		id = props.id,
		class = "group-pager",
		panel_icon = props.panel_icon,
		name = says,
		leads = harness,
		lead = M.pager_lead(props.whole),
		indent = if tree
			then function(): number
				local t = tree()
				return if t then M.gutter(t) else 0
			end
			else nil,
		words = M.pager_words(says),
		on_click = props.on_click,
	}
	if tree then
		return M.on_tree(body, tree, function(): number
			return if harness() then (M.SLOT - 14) / 2 else words_inset()
		end)
	end
	return body
end

-- How a group's rows open and close, as the sidebar's: the height eases
-- while the ink fades (going, the ink first; coming, the height first).
M.FOLD = { open = 260, close = 240, ease = motion.EASE }

export type FoldProps = {
	open: () -> boolean,
	-- How tall its rows stand, open.
	h: () -> number,
	body: Node,
}

-- A group's rows under its header: open, as tall as they are; folding,
-- easing shut (then gone from the list, nothing of them left to reach);
-- opening, easing open from nothing. (Reduce motion: at once.)
function M.Fold(props: FoldProps): Node
	local was = props.open()
	local mounted = ui.use_state(was)
	local amount = ui.use_state(if was then 1 else 0)
	local going: any = nil
	local folds = 0
	ui.effect(function()
		local on = props.open()
		if on == was then
			return
		end
		was = on
		if going then
			going:cancel()
			going = nil
		end
		if on then
			mounted:set(true)
		end
		-- (By number: a callback holding its own clip would keep both for good.)
		folds += 1
		local this = folds
		going = anime.animate(amount, motion.params({
			value = if on then 1 else 0,
			duration = if on then M.FOLD.open else M.FOLD.close,
			ease = M.FOLD.ease,
			onComplete = function()
				if folds == this then
					going = nil
				end
				if not props.open() then
					mounted:set(false)
				end
			end,
		}))
	end)
	return ui.show(
		function(): boolean
			return mounted:get()
		end,
		ui.div {
			w_full = true,
			overflow = "hidden",
			-- (Whole points: a list inside lays its rows out again at every
			-- fraction, and zgx's layout never settles on some.)
			h = function(): number
				return math.floor(props.h() * amount:get() + 0.5)
			end,
			opacity = function(): number
				return amount:get()
			end,
			-- (A list in it keeps its own height as the box eases round it:
			-- zgx 78dcac2a4, zgx-asks/list-in-easing-height.)
			props.body,
		}
	)
end

return M
