-- Zeron's sidebar: what you're working on, and what needs you. New chat
-- and search at the top; pinned sessions; each project's sessions under it;
-- you at the foot.
--
-- Two densities, as Zeron's: compact (a line a session: its glyph, its
-- title, its time) and regular (a second line under the title: its agent,
-- device and branch). Collapsed, it slides away whole; its rail, if the app
-- shows one (`island = true`), floats at the window's bottom left.
--
-- One frame for all of it: every row has a leading slot (30 points, at the
-- same place at any width) for its glyph, and its words beside it.
-- Collapsing narrows the sidebar and each row to that slot, so nothing that
-- stays moves: the words slide under its edge (they keep their width, so
-- nothing re-truncates on the way), sessions fold into their project, and
-- each project's tile takes a badge for its most pressing session; a tile
-- opens its sessions beside the rail. Changing density grows each row and
-- fades its second line in under the first, on the same ease.
--
-- A session's slot says which agent it is; its corner, its state (the
-- working ring, a question waiting on you, an approval, a failure, work done
-- you haven't seen: its glyph, in its hue, its name a tooltip) or, with none, how long
-- ago it moved. Sessions in a state stand out; idle ones recede. Under the
-- pointer the corner becomes its archive button. Collapsed (no corner to
-- see), the slot says the state instead. Text that doesn't fit fades out.
--
-- `Sidebar { compact = state, collapsed = state, selected = state, pinned = { … }, projects = { … }, user = { … } }`
--
-- Its data may change: `projects` (and `pinned`) may be a state or a
-- function, read as it changes. Every row is its session's (or group's)
-- for as long as it is there: a session's state, title or time moving
-- reaches its row in place, and one coming or going moves the rest aside,
-- each row keeping its node (its hover, a menu open on it).

local tree_line = require("@self/tree_line")
local Icon = require("@self/icon")
local Mark = require("@self/mark")
-- Slate: your plans' usage over you (the engine's own, as Settings → Providers
-- shows it).
local agents = require("@account/agents")
local progress = require("@self/progress")
local Tooltip = require("@self/tooltip")
local status = require("@self/status")
local FadeText = require("@self/fade_text")
local island = require("@self/island")
local TitleBar = require("@self/title_bar")
local Tile = require("@self/tile")
local Surface = require("@self/surface")
local AccountRow = require("@self/account_row")
local Glass = require("@self/glass")
local Menu = require("@self/menu")
local icon_button = require("@self/icon_button")
local IconButton = icon_button.IconButton
local ContextMenu = require("@self/context_menu")
local motion = require("@self/motion")
local seam = require("@self/seam")
local locale = require("@self/locale")
-- A session's row, its corner, its group's header and pager: shared with
-- every other list of sessions (the panel home's).
local SessionRow = require("@self/session_row")
local People = require("@self/people")
local EditorMenu = require("@self/editor_menu")
local take_keyboard = require("@self/take_keyboard")

export type Session = {
	id: string,
	title: string,
	status: status.Kind?,
	busy: boolean?,
	-- When it last moved: a time (`os.time()` seconds, shown compactly: 5m,
	-- 3h, 1d, 2w), or text as it should read.
	time: (number | string)?,
	agent: Mark.Name?,
	-- Regular's second line: where it runs and on what.
	device: string?,
	branch: string?,
	-- Subagents working under it (Zeron's "● N" pill beside its corner).
	-- Slate: read through SessionRow.subagents_of: the harness's own running
	-- and Zeron's subagent children at work, by its id off the account (the
	-- shell's count here adds its working side chats, which aren't).
	subagents: number?,
	-- Slate: how many of those work under it, where the caller counted them.
	at_work: number?,
	-- Its pull request: a badge beside its corner.
	pr: PullRequest?,
	-- Linking a reference does not settle the chat when that PR merges.
	linked_pr: { url: string, number: number, title: string?, state: string? }?,
	other_prs: number?,
	hide_auto_pr: boolean?,
	-- When it was made (as `time`), for sorting by it.
	created: (number | string)?,
	-- The Activity view's (`activity` on): the shelf it's on ("working",
	-- "asleep"; nil, the list itself), and its place there (higher, nearer
	-- the top).
	shelf: string?,
	rank: number?,
	-- An archived one's project, by its id (the rest are under theirs).
	project: string?,
	-- Slate: its branch checked out in a worktree of its own (Activity's
	-- rows give it the worktree's glyph). When omitted, follow the checkout.
	worktree: boolean?,
}
export type PullRequest = { number: number, state: ("open" | "merged" | "closed" | "draft")?, title: string? }
-- (`src`: its own artwork, a picture chosen for it or its favicon, in place
-- of its initial and hue; `emoji`: a chosen emoji, on a wash of its hue.)
-- (`icon`: a group that is no folder, the chats in none, drawn as that
-- glyph on a quiet wash in place of an initial on a hue.)
-- (`empty`: the caller's word that it has no sessions but archived ones.
-- Grouped by project first, those are listed after the rest, folded into
-- one row of their own ("21 empty projects"), closed until it's opened;
-- `details.empty_projects` off, not listed at all. A project with none at
-- all, just added, isn't: a new chat starts in it. `unused` says so, and it's
-- listed with the rest, until `details.empty_projects` is off.)
export type Project = { id: string, name: string, hue: string?, src: string?, emoji: string?, icon: string?, empty: boolean?, unused: boolean?, sessions: { Session } }
-- You: your name, and an id your avatar is drawn from.
export type User = { id: string?, name: string, avatar: string? }
-- How its sessions are grouped (Zeron's Organize), as a key: its levels
-- in order, outermost first ("project", "device", "project>device",
-- "device>project"), or "none", one list (ds/session_row `levels`). The
-- view's own state holds the levels as a list (`{ "project", "device" }`;
-- an old single choice, "project", reads as its one level).
export type Organize = string
-- Which of a session's details show (Zeron's Show): its branch and where it
-- runs (regular's second line), its pull request, its harness (the agent's
-- mark leading the row), its project's icon (beside its title, where the
-- group isn't its project already).
export type Details = {
	branch: State<boolean>,
	pr: State<boolean>,
	harness: State<boolean>,
	project_icon: State<boolean>,
	location: State<boolean>,
	-- The Archived shelf at the list's end (Zeron's "Show archived"), where
	-- the caller has one.
	archived: State<boolean>?,
	-- A project filter over the list (Zeron's), where the caller has one.
	project_filter: State<boolean>?,
	-- The empty projects' fold at the end of the projects (those it says
	-- are `empty`): listed there, or (off) not at all. On unless the caller
	-- says.
	empty_projects: State<boolean>?,
	-- A folded group (or Pinned, or a section of yours) still lists its
	-- sessions in a state (working, asking, done unseen: those whose corner
	-- shows a glyph), each leaving as it settles. On unless the caller says.
	keep_active: State<boolean>?,
}
-- How grouped sessions are ordered (Zeron's Sort): the most recently
-- updated first, or the most recently made. (Pinned and sections keep the
-- order they were put in.)
export type Sort = "updated" | "created"
-- A section of your own: its name, and its sessions (by id) in the order
-- they were put there.
export type Section = { id: string, name: string, sessions: { string } }
-- Where sessions are put by hand, in order: pinned, and each section. A
-- session is in one place at most; put in one, it leaves its group.
export type Places = { pinned: { string }, sections: { Section } }
-- What may change: a list as it is, or read through a state or a function.
export type Live<T> = T | State<T> | () -> T
export type Props = {
	-- Compact (a line a session) or regular (two).
	compact: State<boolean>,
	-- Its view options (the "…" at its top opens them); each its own by
	-- default. Its rail and it share them when given the same.
	organize: State<any>?,
	-- Both levels in the view menu's order (its rows' handles reorder them;
	-- Organize is those on, in it): `{ "project", "device" }` by default.
	organize_order: State<{ string }>?,
	sort: State<Sort>?,
	details: Details?,
	-- Where sessions are put by hand (dragged, or a section made): pinned,
	-- and custom sections. By default, `pinned`'s and none.
	places: State<Places>?,
	-- This device's name: first among the devices, a laptop (the rest are
	-- remote).
	here: Live<string?>?,
	-- Collapsed, it goes (sliding away whole); `island = true` is its rail
	-- instead: a floating island of its icons, shown while it's collapsed
	-- (placed by the app over the page, at the window's bottom left).
	collapsed: State<boolean>,
	-- The most it may take (the window's fit, short of room): it narrows to
	-- this before it's hidden, laying its rows out within it.
	limit: (() -> number)?,
	-- Whether a change of width now should follow at once, not ease (the
	-- window being resized).
	direct: (() -> boolean)?,
	-- The sessions haven't been heard yet: none isn't "none" until they have.
	loading: (() -> boolean)?,
	island: boolean?,
	-- Its width open (dragging its edge resizes it, 242 to 400).
	width: State<number>?,
	-- The width a double click on its edge puts back (the theme's own else).
	default_width: number?,
	-- Its edge double-clicked, after its width is back to its default: the
	-- app re-splits what's beside it.
	on_reset: (() -> ())?,
	selected: State<string?>,
	pinned: Live<{ Session }>?,
	projects: Live<{ Project }>,
	-- (A state or a function for an account that arrives or changes.)
	user: Live<User>?,
	-- Room left at its top for a title bar laid over it (the window's
	-- buttons): it runs to the window's top edge, its hairline with it.
	top: number?,
	-- A new chat: from the top (no project), or a project's header (its id);
	-- from a device's header inside a project's (or a project's inside a
	-- device's), on that device too (its name, as the sessions have it).
	on_new: ((project: string?, device: string?) -> ())?,
	on_new_in_group: ((group: string, name: string, reveal: () -> ()) -> ())?,
	on_search: (() -> ())?,
	-- Plugins' pages ("pages.add"), each a row under Search: `{ plugin, id,
	-- title, icon? }` as a state of a list, and what choosing one does.
	pages: State<{ any }>?,
	on_page: ((page: any) -> ())?,
	on_archive: ((id: string) -> ())?,
	on_pr: ((id: string) -> ())?,
	pr_choices: ((id: string) -> { ContextMenu.Entry })?,
	-- (`dim`: how far its card stands back, where nothing round it does.)
	related: ((id: string, count: () -> number, hovered: State<boolean>, open: State<boolean>, dim: (() -> number)?) -> Node)?,
	-- The Activity view: on, one list of what needs you (each session by its
	-- `rank`, those on a `shelf` left out), pinned above it, and at its foot
	-- its shelves, folded until opened: Working, Asleep (as the sessions say)
	-- and Archived (`archived`). How it groups, sorts and sections stands
	-- aside meanwhile. Its settings open from the view menu
	-- (`on_activity_settings`).
	activity: State<boolean>?,
	-- Slate: keeping the computer awake (screens/shell/keep_awake).
	awake: AccountRow.Awake?,
	on_activity_settings: (() -> ())?,
	-- You, at its foot, chosen (your profile), and whether your profile is
	-- open (the row shows chosen).
	on_user: (() -> ())?,
	user_open: (() -> boolean)?,
	-- Settings, its button beside you: a toggle (open, it closes them), on
	-- while they're open.
	on_settings: (() -> ())?,
	settings_open: (() -> boolean)?,
	-- How its view stands, kept by the caller so a sidebar made again (the
	-- scripts reloaded, its module replaced) comes back as it was: where its
	-- list is scrolled, and what's folded (sections, groups, Pinned).
	offset: State<number>?,
	folded: State<{ [string]: boolean }>?,
	-- The groups showing all their sessions (by group key), past the first
	-- few a group shows ("Show N more"). Kept by the caller for as long as
	-- it likes (the app: until it quits).
	expanded: State<{ [string]: boolean }>?,
	-- Written: the sessions its list shows, in its order (those folded away
	-- left out), what ⌘1–9 and the next and previous session go by.
	order: State<{ string }>?,
	-- Whether the first nine of those wear their jump's keys (⌘1–⌘9) in
	-- place of their corner: while ⌘ is held alone (the caller's to say).
	jump_hints: (() -> boolean)?,
	-- Archived sessions (the most recently moved first), for the Archived
	-- shelf when `details.archived` is on; a row's Unarchive.
	archived: Live<{ Session }>?,
	-- Every project a session may be of, listed now or not: an archived
	-- one's, for its row to show (its `project`).
	known: Live<{ Project }>?,
	on_unarchive: ((id: string) -> ())?,
	-- A session renamed in its row (Zeron's inline rename): which one is
	-- being renamed (a double click on its row starts it; the caller may
	-- too), and the name it's given (trimmed, changed, not empty).
	renaming_session: State<string?>?,
	on_rename: ((id: string, title: string) -> ())?,
	-- A session's card, its row rested on (its id and the row's box in the
	-- window, to stand beside); nil, put away. (Zeron's hover card: the
	-- caller draws it, over the window, ds.SessionCard.)
	on_card: ((card: { id: string, x: number, y: number, w: number, h: number }?) -> ())?,
	-- The sessions shown are a narrowed few (a filter is on): your sections
	-- left with none of them fold away, as empty groups do.
	narrowed: (() -> boolean)?,
	-- A line between the top and the list (what the filter shows, and the
	-- way back to all of it).
	notice: Node?,
	-- (Slate: what the list is scoped to, a row of the sidebar's own under
	-- the top's: the project filter's. Unlike the notice, it runs edge to
	-- edge, as the rows above it do.)
	scope: Node?,
	-- Over you at the foot, under the list (a banner of the app's).
	tip: Node?,
	-- A session's context menu (a secondary click on its row): its entries
	-- (ds/context_menu's), nil for none.
	menu: ((id: string) -> { ContextMenu.Entry }?)?,
	-- Sessions picked out together, by id: a ⇧-click picks every one the list
	-- shows from the session open (or where the picking began) through the
	-- one clicked, and opens nothing. A plain click opens its session and
	-- lets them all go. Only sessions the list shows are ever in it (one
	-- folded away, filtered out or archived leaves it).
	marked: State<{ [string]: boolean }>?,
	-- The context menu of several of them, opened on any one: by their ids,
	-- in the list's order.
	menu_many: ((ids: { string }) -> { ContextMenu.Entry }?)?,
	-- A project group's menu, on its header (Rename…, Remove…), by its id.
	project_menu: ((id: string) -> { ContextMenu.Entry }?)?,
	on_project_icon: ((id: string) -> ())?,
}

-- Widths: Zeron's default, the inset either side, and the leading slot (a
-- compact row's height); collapsed, the slot and its insets.
-- Slate: PAD 0, rows (and their highlights) run edge to edge; EDGE is
-- the old inset, for what floats over the sidebar's corner.
local WIDE, PAD, SLOT = 256, 0, 30
local EDGE = 8
-- Slate's grid: top-level things (section titles, group tiles and names,
-- the actions' icons, you) start TOP in from the sidebar's edge; chats a
-- step (STEP) further in, their titles at TOP + STEP.
local TOP, STEP = 12, 12
-- Slate: how far a chat stands in from its heading, past where its mark
-- would line up: slight, near flush, alike under every heading.
local NUDGE = 2.5
-- Slate: the usage strip over the bottom bar, and whether it shows (yours to
-- toggle from the bar, kept).
local usage_on = ui.persist("slate_sidebar_usage", true)
-- Keep pins in this module so existing folder preferences survive upgrades.
type GroupMeta = { pin: number?, at: number?, since: number? }
local GROUP_META = ui.persist("slate_group_meta", {} :: { [string]: GroupMeta })
-- Activity collects working chats only when requested.
local working_shelf = ui.persist("slate_sidebar_working_shelf", false)
-- (Zeron's idle-archive interval, Settings → Activity's: its sweep runs only
-- while Activity is on.)
local archive_after: State<number>? = nil
-- (The shell's own Activity state, which that sweep follows.)
local shell_activity: State<boolean>? = nil
do
	-- (Required as the module loads, never inside a build: a module first
	-- required in a build has its states made there, and lost with it.)
	local ok, activity = pcall(require, "@app/screens/shell/activity")
	if ok then
		local moved = ui.persist("slate_sidebar_working_shelf_moved", false)
		if not moved:peek() then
			activity.working_shelf:set(working_shelf:peek() == true)
			moved:set(true)
		end
		working_shelf = activity.working_shelf
		activity.set_group_pin_reader(function(id: string): boolean
			local meta = GROUP_META:peek()[id]
			return meta ~= nil and meta.pin ~= nil
		end)
		archive_after = activity.archive_after
		shell_activity = activity.on
	end
end
local function working_pref(): State<boolean>
	return working_shelf
end
-- Slate: under way, as Zeron's Activity has it (screens/shell/activity's
-- UNDER_WAY): running, or waiting on work that will wake it.
local UNDER_WAY: { [string]: boolean } = { working = true, connecting = true, waiting = true }
-- How far it resizes (Zeron's: 242 to 400, 256 by default).
local MIN_W, MAX_W = 242, 400
-- A regular session row: two lines (the title's 17, a gap, the detail's 14)
-- inside a compact row's top and bottom inset.
local TALL = 46
-- Slate: Activity's rows, as T3 Code's sidebar cards (SidebarThreadRow,
-- sidebarCardHeightRem): 8 points in from the card's edge all round, a 20
-- point meta line, the title's line, and, with something to say, a third.
-- T3's lines exactly: 20, 20 and 16 tall, the title 4 below the meta
-- line and the third line 2 below the title. 60 tall, or 78.
local FEED_PAD, FEED_LINE, FEED_TITLE_GAP, FEED_GAP, FEED_FOOT = 8, 20, 4, 2, 16
local FEED_SHORT = FEED_PAD * 2 + FEED_LINE * 2 + FEED_TITLE_GAP
-- Slate: the room between one Activity card and the next, Synara's
-- (its rows in a `flex-col gap-0.5`): 2. A slim shelf row keeps the list's
-- own gap.
local FEED_ROW_GAP = 2
local FEED_TALL = FEED_SHORT + FEED_GAP + FEED_FOOT
-- Slate: an Activity card spans the row's whole width, edge to edge as
-- every other row's highlight does (New chat's, a list's), its ring a
-- point inside it; its words still on the top level's line (TOP), 8 in
-- from the ring as they are from its top and bottom.
-- (Slate, trying it: no ring, the selected card its fill alone.)
local CARD_INSET, CARD_RING = 0, 0
-- Slate: a glyph's column on a card's lines, as wide as the project's tile,
-- so the words after a glyph start where the project's name does.
local FEED_GLYPH = 16
-- Slate: Activity's quiet shelves, Asleep, Earlier and Archived, as T3 Code's
-- slim rows (SidebarThreadRow's `slim`, `flex h-9 items-center`): one line,
-- 36 tall, its project's icon, its title and its corner, nothing else.
-- Working's stay cards (T3's isCard: active, pinned, working).
local SLIM_H = 36
local ARCHIVE_MIN = 3
-- Thin static marks drawn for a 12 pt canvas. The heading still uses the
-- same leading column as a project tile, even in a narrow sidebar.
local SHELF_PATHS: { [string]: string } = {
	["ds.sidebar.working"] = "M1.25 8.25l2-4.5 M4.1 10.25l3.8-8.5 M8.75 8.25l2-4.5",
	["ds.sidebar.asleep"] = "M1 6.5h3.5L1 10h3.5 M6.25 1.75H11L6.25 6.5H11",
	["settings.archived.group.earlier"] = "M1.25 1.75v3h3 M1.4 4.5a4.75 4.75 0 1 1 .25 3.6 M6 3.5V6l1.75 1",
	["ds.sidebar.archived"] = "M1.25 1.75h9.5v2.5h-9.5z M2 4.25v5a1 1 0 0 0 1 1h6a1 1 0 0 0 1-1v-5 M4.75 6.5h2.5",
}
local function shelf_icon(title: string, size: number?): Node?
	local path = SHELF_PATHS[title]
	if not path then
		return nil
	end
	return ui.svg {
		class = "shelf-symbol",
		code = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 12 12" width="12" height="12"><path d="{path}" fill="none" stroke="currentColor" stroke-width="0.85" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
		w = size or 12,
		h = size or 12,
		shrink = 0,
		aria_hidden = true,
		tint = "currentColor",
	}
end
-- Chats outside a project keep the same icon slot as project artwork.
local function sidebar_glyph(name: string, size: number): Node
	if name ~= "chats" then
		return Icon { name = name :: Icon.Name, size = size, color = "$text.secondary" }
	end
	return ui.svg {
		class = "chats-symbol", w = size, h = size, shrink = 0, aria_hidden = true,
		color = "$text.secondary", tint = "currentColor",
		code = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" width="16" height="16"><g fill="currentColor"><rect x="1" y="2.75" width="12" height="2.25" rx="1.125"/><rect x="5.5" y="7" width="9.5" height="2.25" rx="1.125" opacity=".7"/><rect x="1" y="11.25" width="8" height="2.25" rx="1.125"/></g></svg>]],
	}
end
local SLIM: { [string]: boolean } = { asleep = true, settled = true, archived = true }
-- Slate: Activity's list motion, T3 Code's (Sidebar.motion.ts, motionTiming):
-- 150 ms on CSS `ease-out`, a shelf's fold (its height and its ink together)
-- and the rows coming and going in it alike.
local SHELF_MS = 150
-- Slate: Activity's quiet sessions (no state, the last move this long ago,
-- or their pull request merged or closed) fold under Earlier at its foot,
-- as T3 Code settles a thread after 7 days (docs/user/thread-sidebar.md).
local Earlier = require("@self/earlier")
-- A section's title (Pinned, yours, the groups'): a short row over its
-- sessions.
-- Slate: titles as tall as a row (30), so their highlight has a row's padding.
local TITLE = 30
-- A folder uses the same trailing gap as each Activity card.
local GROUP_HEAD = 28
-- Slate: the rail down a group on its folder's middle, the loose cards'
-- tiles' middle (TOP and half a tile in); its chats a step past it, their
-- tiles under its name.
local GROUP_RAIL, GROUP_INDENT = TOP + FEED_GLYPH / 2, 26
-- Slate: the room above a group's header (Reason's groups stand apart).
local GROUP_SPACE = 6
-- How far an icon beside a name sits from its line's middle (down;
-- negative, up). An icon is taller than a name's capitals, so centred it
-- hangs below the baseline and reads low: it sits half a point up.
local OPTICAL = -0.5
-- Slate: an icon beside a card's figures ("14s", "1d", a count), a point
-- lower than OPTICAL holds one beside a name: figures stand on the line,
-- with no capitals over them, and a glyph centred on the line read high
-- beside them.
local FIGURES_Y = 0.5
-- A flyout's rows: the default width's.
local FLY_ROW = WIDE - EDGE * 2
-- Where sessions with no device are listed, by device: its name in the data
-- (and its group's key), drawn in the locale's words (`named`).
local UNKNOWN = "Unknown device"
-- How tall a flyout's list stands before it scrolls: eleven compact rows and
-- a little of the next, so the cut says there is more.
local FLY_ROOM = 400
-- How everything moves: one ease.
local SLIDE = { duration = 260, ease = "out(3)" }
local FADE = { duration = 160 }
-- Rows moving aside for a dragged one, and closing up after it (Zeron's
-- TAB_SLIDE: 150 ms, easing out).
local DRAG_SLIDE = { duration = 150, ease = "out(3)" }
-- Slate: a dragged group's heading and chats, where they stood.
local GROUP_LIFTED = 0.4
-- Slate: the line where a dragged group would land (its thickness).
local GROUP_LINE = 2
-- Slate: the line's inset from the cards' edges, and the ring at its start.
local LINE_INSET, LINE_RING = 4, 8
-- Slate: how far under a group heading's middle its rail starts (its
-- folder's foot and a little room).
local RAIL_UNDER = 10
-- Slate: a group heading's folder, a tile wide; and how far in a grouped
-- card its words start (its tile on its group's name's line, the loose
-- cards' words': GROUP_INDENT + GROUPED_TOP, as TOP + a tile + its gap).
local GROUP_GLYPH = FEED_GLYPH
local GROUPED_TOP = 8

-- Same 14 pt visible width as the Chats mark, centered on the rail.
local function group_folder(expanded: boolean): Node
	local path = if expanded
		then "M13.2 7.1V6.7a2 2 0 0 0-2-2H7.7L6.4 3.2a1.5 1.5 0 0 0-1.15-.55H3.7a2 2 0 0 0-2 2v6.7a2 2 0 0 0 2 2h7.55a2 2 0 0 0 1.95-1.5l1.05-3.4a1.05 1.05 0 0 0-1-1.35H5.7a2 2 0 0 0-1.9 1.45l-1.25 4.4"
		else "M1.65 4.65a2 2 0 0 1 2-2h1.6a1.5 1.5 0 0 1 1.15.55l1.3 1.5h4.65a2 2 0 0 1 2 2v4.65a2 2 0 0 1-2 2h-8.7a2 2 0 0 1-2-2Z"
	return ui.svg {
		class = if expanded then "folder-open" else "folder-closed",
		code = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><path d="{path}" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
		tint = "currentColor", w = GROUP_GLYPH, h = GROUP_GLYPH, shrink = 0, aria_hidden = true,
	}
end

-- Slate: Activity's place to pin while a chat or group is dragged and none
-- is pinned: a card's width at the list's top, this tall.
local PIN_DROP = 40
-- Slate: how near the list's top a drag comes before the place to pin
-- opens; and how far past its foot it goes again before it shuts.
local PIN_NEAR, PIN_LEAVE = 28, 16
-- Slate: how Activity orders the list (the view menu's Order): "recent",
-- by activity (a group where its newest chat stands, one moved held there
-- till a chat of it moves again); "custom", a chat or group moved staying
-- where it was put (the rest by activity round them).
local GROUP_ORDER = ui.persist("slate_group_order", "recent")

-- Zeron owns pin membership and Recent's chat order. Custom stores its
-- own sequence of chat and folder keys, including filtered-out pins.
local PIN_LAYOUT = ui.persist("slate_pin_layout", {} :: { string })
type PinTarget = { key: string?, after: boolean? }

local function pin_layout(p: Places, meta: { [string]: GroupMeta }, saved: { string }): { string }
	local live: { [string]: boolean } = {}
	for _, id in p.pinned do live[`s:{id}`] = true end
	local folders: { string } = {}
	for _, sec in p.sections do
		if meta[sec.id] and meta[sec.id].pin then
			live[`agroup:{sec.id}`] = true
			table.insert(folders, sec.id)
		end
	end
	local out: { string } = {}
	for _, key in saved do
		if live[key] then
			live[key] = nil
			table.insert(out, key)
		end
	end
	-- Pins added through a menu or another device keep their native order.
	for _, id in p.pinned do
		local key = `s:{id}`
		if live[key] then
			live[key] = nil
			table.insert(out, key)
		end
	end
	table.sort(folders, function(a: string, b: string): boolean
		return (meta[a].pin :: number) < (meta[b].pin :: number)
	end)
	for _, id in folders do
		local key = `agroup:{id}`
		if live[key] then table.insert(out, key) end
	end
	return out
end

-- Resolve the neighbour against the full list at drop time.
local function insert_pin(p: Places, key: string, target: PinTarget): boolean
	local order = pin_layout(p, GROUP_META:peek(), PIN_LAYOUT:peek())
	local was = table.find(order, key)
	if was then table.remove(order, was) end
	local at = if target.key then table.find(order, target.key) else 1
	if not at then return false end
	if target.after then at += 1 end
	table.insert(order, at, key)
	PIN_LAYOUT:set(order)
	return true
end
-- Slate: Activity's cards compact (the view menu's Compact): two lines, its
-- project's tile and its title, then where it runs and its marks, as a
-- chat's row in Zeron's own list.
local ACT_COMPACT = ui.persist("slate_activity_compact", false)
-- (Which cards are compact (the view menu's Cards): "full", none; "folders",
-- the chats in your groups, by default; "all". Compact as it was before,
-- all.)
local CARD_DENSITY = ui.persist("slate_card_density", if ACT_COMPACT:peek() == true then "all" else "folders")
local function compact_card(grouped: boolean?): boolean
	local d = CARD_DENSITY:get()
	return d == "all" or (d == "folders" and grouped == true)
end
local FEED_COMPACT = FEED_PAD * 2 + FEED_LINE
-- Slate: with Order Custom, where each chat moved in Activity's list was
-- put (the rank it was let go at, by its id).
local CHAT_AT = ui.persist("slate_chat_at", {} :: { [string]: number })
local function chat_at_set(id: string, at: number?)
	if CHAT_AT:peek()[id] ~= at then
		local all = table.clone(CHAT_AT:peek())
		all[id] = at
		CHAT_AT:set(all)
	end
end
-- What's kept is read as it was saved, whatever wrote it: anything not of
-- its shape is dropped, so the list always builds.
do
	local function number_or_nil(v: any): boolean
		return v == nil or (type(v) == "number" and v == v and math.abs(v) < math.huge)
	end
	local function clean(state: any, good: (k: any, v: any) -> boolean)
		local was = state:peek()
		local out, changed = {}, type(was) ~= "table"
		for k, v in if changed then {} else was do
			if good(k, v) then
				if type(k) == "number" then table.insert(out, v) else out[k] = v end
			else
				changed = true
			end
		end
		if changed then
			state:set(out)
		end
	end
	clean(GROUP_META, function(k, v)
		return type(k) == "string" and type(v) == "table" and number_or_nil(v.pin) and number_or_nil(v.at) and number_or_nil(v.since)
	end)
	clean(CHAT_AT, function(k, v)
		return type(k) == "string" and v ~= nil and number_or_nil(v)
	end)
	clean(PIN_LAYOUT, function(k, v)
		return type(k) == "number" and type(v) == "string"
	end)
end
local function meta_set(id: string, m: GroupMeta?)
	local all = table.clone(GROUP_META:peek())
	all[id] = m
	GROUP_META:set(all)
end
-- How many of a group's sessions show before "Show N more" (the session
-- open, and with `keep_active` those in a state, showing past them).
local GROUP_FIRST = 5

-- Which state needs you most: a project's badge shows its most pressing.
local URGENCY: { [string]: number } = {
	approval = 1,
	input = 2,
	failed = 3,
	limited = 4,
	working = 5,
	waiting = 6,
	connecting = 7,
	plan = 8,
	woke = 9,
	done = 10,
}

-- Sessions as a place holds them: a list read once, or a function a part
-- reads through, so it follows them in place as they move (the rail's
-- tiles, as sessions are pinned or put in a section).
type Sessions = { Session } | () -> { Session }
local function listed(sessions: Sessions): { Session }
	return if type(sessions) == "function" then sessions() else sessions
end

local function pressing(sessions: { Session }): status.Kind?
	local best: status.Kind? = nil
	for _, s in sessions do
		if s.status and (best == nil or URGENCY[s.status] < URGENCY[best :: string]) then
			best = s.status
		end
	end
	return best
end

-- Slate: the account's sessions, once they're there (a `require` as a row
-- draws looks on the disk each time, loaded or not).
local account_sessions: any = nil
local function account(): any
	if account_sessions == nil then
		local ok, sessions = pcall(require, "@account/sessions")
		if ok then
			account_sessions = sessions
		end
	end
	return account_sessions
end

-- Slate: a chat's checkout where the sidebar row leaves it unsaid. (A card's
-- branch alone reads it: no archived chat's, whose row has none.)
local worktrees = ui.computed(function(): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local sessions = account()
	if sessions then
		local projects = {}
		for _, project in sessions.projects:get() do
			projects[project.id] = project
		end
		for _, chat in sessions.now:get().chats do
			local project = projects[chat.project]
			if project and chat.cwd ~= nil and chat.cwd ~= project.path then
				out[chat.id] = true
			end
		end
	end
	return out
end)

-- Slate: follow the open chat's turn even when a filter hides its row.
local function open_under_way(id: string): boolean?
	local sessions = account()
	if sessions then
		for _, chat in sessions.now:get().chats do
			if chat.id == id then
				return chat.status ~= nil and UNDER_WAY[chat.status] == true
			end
		end
	end
	return nil
end

local function list_gap(): number
	return (ui.theme.get("zeron.list.gap") :: number?) or 2
end
-- A row's words' inset from its edge, with no slot before them.
local function words_inset(): number
	return (ui.theme.get("space.2") :: number?) or 8
end

-- A small icon button in a row's corner (shown under the pointer).
local corner = SessionRow.corner_button

return ui.component(function(props: Props): Node
	local compact = props.compact
	local collapsed = props.collapsed
	-- The rail (the island instance): every row its icon alone, every
	-- group folded into its tile.
	local is_island = props.island == true
	-- The rail's measure: the theme's island (the title bar's, turned): its
	-- controls' size, its padding, the gap between its groups.
	local im = island.metrics()
	local RAIL_SLOT, RAIL_GROUP = im.control, im.group
	local function railed(): boolean
		return is_island
	end
	-- Its width open, and the width it shows: open, collapsed (the rail's,
	-- or none), or between (easing as it collapses and opens; at once while
	-- its edge is dragged).
	local wide = props.width or ui.use_state(WIDE)
	-- The width it lays out at: its own, or, short of room, its limit.
	local limit = props.limit
	local function room(): number
		return if limit then math.min(wide:get(), limit()) else wide:get()
	end
	local function room_now(): number
		return if limit then math.min(wide:peek(), limit()) else wide:peek()
	end
	local function target(): number
		if collapsed:get() then
			return 0
		end
		return room()
	end
	local shown_w = ui.use_state(target())
	local resizing = false
	local dragging = ui.use_state(false)
	local edge_over = ui.use_state(false)
	-- (Its edge dragged past an end bounces there: ds/seam.)
	local edge_drag = seam.drag()
	local from_x, from_w = 0, 0
	local easing: any = nil
	local steps = 0
	local was_folded = collapsed:peek()
	-- Its width is where it's going (`base`, which its edge dragged or the
	-- window resized moves at once) and, after a step (folding, coming
	-- back, a neighbour narrowing or freeing it), what's left of the step
	-- (`step`), easing to nothing on its own clock (Zeron's column motion,
	-- ds/motion): it glides whatever the window does meanwhile, and is over
	-- in its time.
	local base = shown_w:peek()
	local step = ui.use_state(0)
	ui.effect(function()
		local to = target()
		local folded = collapsed:get()
		local turned = folded ~= was_folded
		was_folded = folded
		-- (Asked every time, so the caller's answer follows what moved.)
		local direct = props.direct ~= nil and props.direct()
		if to == base then
			return
		end
		if resizing then
			if easing then
				easing:cancel()
				easing = nil
			end
			step:set(0)
			base = to
		elseif turned or not direct then
			local showing = base + step:peek()
			base = to
			if easing then
				easing:cancel()
				easing = nil
			end
			step:set(showing - to)
			local params = motion.column(step:peek(), 0)
			-- (By number: a callback holding its own clip would keep both for good.)
			steps += 1
			local this = steps
			params.onComplete = function()
				if steps == this then
					easing = nil
				end
			end
			easing = anime.animate(step, params)
		else
			base = to
		end
		shown_w:set(math.max(base + step:peek() + edge_drag.nudge:peek(), 0))
	end)
	-- (Following the step as it eases, and the edge's bounce.)
	ui.effect(function()
		local w = math.max(base + step:get() + edge_drag.nudge:get(), 0)
		if shown_w:peek() ~= w then
			shown_w:set(w)
		end
	end)
	local selected = props.selected
	-- Keep the selection in the caller's state. Cmd (Ctrl elsewhere)
	-- toggles individual rows and Shift extends from the last anchor.
	local marked = props.marked
	local function is_marked(id: string): boolean
		return marked ~= nil and marked:get()[id] == true
	end
	local function any_marked(): boolean
		return marked ~= nil and next(marked:get()) ~= nil
	end
	local function unmark_all()
		if marked and next(marked:peek()) ~= nil then
			marked:set({})
		end
	end
	-- What can be picked, in the order the list shows it; and where the
	-- picking began, the end every ⇧-click keeps.
	local pickable: { string } = {}
	local anchor: string? = nil
	local function mark(id: string, range: boolean, additive: boolean)
		local to = table.find(pickable, id)
		if not marked or not to then
			return
		end
		local current = marked:peek()
		local from = if next(current) ~= nil then anchor else selected:peek()
		if not range then
			local next_set = table.clone(current)
			if next(current) == nil and from and table.find(pickable, from) then
				next_set[from] = true
			end
			next_set[id] = if next_set[id] then nil else true
			anchor = id
			marked:set(next_set)
			return
		end
		-- (Not in the list, a new chat's or one folded away: from here.)
		local at = (if from then table.find(pickable, from) else nil) or to
		anchor = pickable[at]
		local through: { [string]: boolean } = if additive then table.clone(current) else {}
		for i = math.min(at, to), math.max(at, to) do
			through[pickable[i]] = true
		end
		marked:set(through)
	end
	-- (Reduce motion: there at once; ds/motion.)
	local function eased(f: () -> number, how: any): any
		return motion.tween(ui.computed(f), how)
	end
	-- What shows only at full width fades with the collapse.
	local shown_wide = eased(function(): number
		return if collapsed:get() then 0 else 1
	end, FADE)
	-- Its view options: how it groups, and what a session shows.
	local organize: State<any> = props.organize or ui.use_state({ "project" } :: any)
	-- Both levels in the order the view menu's rows stand (one off, still
	-- in its place): Organize is those on, in this order.
	local organize_order: State<{ string }> = props.organize_order or ui.use_state({ "project", "device" })
	local function full_order(v: any): { string }
		local out = SessionRow.levels(v)
		for _, l in { "project", "device" } do
			if not table.find(out, l) then
				table.insert(out, l)
			end
		end
		return out
	end
	-- (Organize set elsewhere, both on: the rows follow its order.)
	ui.effect(function()
		local on = SessionRow.levels(organize:get())
		if #on == 2 then
			local order = full_order(organize_order:peek())
			if order[1] ~= on[1] then
				organize_order:set(on)
			end
		end
	end)
	-- Its grouping as a key ("project>device"; "none"), followed or read.
	local function by_now(): Organize
		return SessionRow.organize_key(organize:get())
	end
	local function by_peek(): Organize
		return SessionRow.organize_key(organize:peek())
	end
	-- The Activity view on (followed, or read).
	-- Slate: Activity is the sidebar's one view, as T3 Code's sidebar is one
	-- list. Keep Zeron's Activity preference on for profiles that used the
	-- project view before switching to Slate.
	if props.activity then
		local on = props.activity
		ui.effect(function()
			if on:get() ~= true then
				-- (Off, Zeron's idle-archive sweep was off with it: kept off as
				-- Activity comes back on, not set archiving on its own.)
				local after = archive_after
				if after and on == shell_activity and after:peek() ~= 0 then
					after:set(0)
				end
				on:set(true)
			end
		end)
	end
	local function act_now(): boolean
		return props.activity ~= nil and props.activity:get() == true
	end
	local function act_peek(): boolean
		return props.activity ~= nil and props.activity:peek() == true
	end
	local details: Details = props.details
		or {
			branch = ui.use_state(true),
			pr = ui.use_state(true),
			harness = ui.use_state(true),
			project_icon = ui.use_state(true),
			location = ui.use_state(true),
		}
	local sort: State<Sort> = props.sort or ui.use_state("updated" :: Sort)
	-- Its data as it stands (followed where it's read).
	local function follow<T>(v: Live<T>?, empty: T): T
		if v == nil then
			return empty
		elseif type(v) == "function" then
			return (v :: any)()
		elseif type(v) == "userdata" or (type(v) == "table" and getmetatable(v :: any) ~= nil) then
			-- (A state, or a computed.)
			return (v :: any):get()
		end
		-- (A plain value or list, as it is.)
		return v :: any
	end
	-- What the data says, worked out once a change: each session's project
	-- (for its icon and its place, grouped otherwise), every session by id
	-- (under projects, and pinned ones outside any), every session under a
	-- project in the projects' order, and the devices they run on (this one
	-- first, then as they come).
	type Index = {
		projects: { Project },
		project_of: { [string]: Project },
		-- (Each project by its id, sessions or not: its tile as it is now.)
		by_project: { [string]: Project },
		by_id: { [string]: Session },
		-- (The archived ones, apart: no place lists them but their shelf.)
		archived: { [string]: Session },
		pinned_ids: { string },
		everything: { Session },
		devices: { string },
		here: string?,
	}
	local index = ui.computed(function(): Index
		local projects = follow(props.projects, {} :: { Project })
		local here: string? = follow(props.here, nil :: string?)
		local out: Index = { projects = projects, project_of = {}, by_project = {}, by_id = {}, archived = {}, pinned_ids = {}, everything = {}, devices = {}, here = here }
		for _, p in follow(props.known, {} :: { Project }) do
			out.by_project[p.id] = p
		end
		for _, s in follow(props.archived, {} :: { Session }) do
			out.archived[s.id] = s
		end
		for _, p in projects do
			out.by_project[p.id] = p
			for _, s in p.sessions do
				out.project_of[s.id] = p
				out.by_id[s.id] = s
				table.insert(out.everything, s)
			end
		end
		for _, s in follow(props.pinned, {} :: { Session }) do
			out.by_id[s.id] = s
			table.insert(out.pinned_ids, s.id)
		end
		local seen: { [string]: boolean } = {}
		if here then
			for _, s in out.everything do
				if s.device == here then
					table.insert(out.devices, here)
					seen[here] = true
					break
				end
			end
		end
		for _, s in out.everything do
			local d = s.device or UNKNOWN
			if not seen[d] then
				seen[d] = true
				table.insert(out.devices, d)
			end
		end
		return out
	end)
	-- (Slate: the working clocks' stamps follow every chat, shown or not:
	-- ds/session_row's `settle`. On its own: it follows the whole account,
	-- which the list's index doesn't.)
	ui.effect(function()
		SessionRow.settle(index:get().by_id)
	end)
	local function project_of(id: string): Project?
		local all = index:get()
		local stored = all.archived[id]
		return all.project_of[id] or (if stored and stored.project then all.by_project[stored.project] else nil)
	end
	-- A project's tile as it is now (its picture chosen again): its hue,
	-- artwork and emoji, each followed in place by the tile that shows it.
	local function look(p: Project): (() -> string?, () -> string?, () -> string?)
		local function now(): Project
			return index:get().by_project[p.id] or p
		end
		return function(): string?
			return now().hue
		end, function(): string?
			return now().src
		end, function(): string?
			return now().emoji
		end
	end
	local pinned_ids = index:peek().pinned_ids
local places: State<Places> = props.places or ui.use_state({ pinned = pinned_ids, sections = {} } :: Places)
	-- Where each session is put by hand: "pinned", or its section's id.
	local function placed_in(p: Places): { [string]: string }
		local at: { [string]: string } = {}
		for _, id in p.pinned do
			at[id] = "pinned"
		end
		for _, sec in p.sections do
			for _, id in sec.sessions do
				at[id] = sec.id
			end
		end
		return at
	end
	-- Puts a session in `list` ("pinned", a section's id; nil, back in its
	-- group) at `index` (among the rest there), out of wherever it was.
	local function place(id: string, list: string?, index: number?)
		local p = places:peek()
		-- (Slate: pinned or grouped, its place in the list is let go.)
		if list ~= nil then
			chat_at_set(id, nil)
			-- (Out of Earlier into a group, it's back in the list, as one
			-- dragged is: left there, its group would have nothing to show.)
			if act_peek() and Earlier.folded[id] then
				Earlier.restore(id)
			end
		end
		local function without(ids: { string }): { string }
			local out: { string } = {}
			for _, other in ids do
				if other ~= id then
					table.insert(out, other)
				end
			end
			return out
		end
		local function into(ids: { string }): { string }
			table.insert(ids, math.clamp(index or #ids + 1, 1, #ids + 1), id)
			return ids
		end
		local pinned = without(p.pinned)
		if list == "pinned" then
			into(pinned)
		end
		local sections: { Section } = {}
		-- Removing the last member drops its group. A deliberately empty
		-- folder created with New group survives other chats moving.
		local prune = act_peek()
		for _, sec in p.sections do
			local ids = without(sec.sessions)
			if list == sec.id then
				into(ids)
			end
			if #ids > 0 or not prune or #sec.sessions == 0 then
				table.insert(sections, { id = sec.id, name = sec.name, sessions = ids })
			elseif GROUP_META:peek()[sec.id] then
				-- (Its own place in the list goes with it.)
				meta_set(sec.id, nil)
			end
		end
		places:set({ pinned = pinned, sections = sections })
	end
	-- The sections changed: `edit` takes a copy of them and returns them.
	local function sections_edit(edit: ({ Section }) -> { Section })
		local p = places:peek()
		local copy: { Section } = {}
		for _, sec in p.sections do
			table.insert(copy, { id = sec.id, name = sec.name, sessions = table.clone(sec.sessions) })
		end
		places:set({ pinned = p.pinned, sections = edit(copy) })
	end
	-- A section being renamed (just made, or "Rename" chosen).
	local renaming = ui.use_state(nil :: string?)
	-- Slate: T3 Code's group items on a chat's menu (threadActionMenu's
	-- buildGroupMenuItems), Zeron's own "Move to" being off while Activity is
	-- on: with no group yet, "Add to group" makes one (its name typed at its
	-- heading); else "Add to group" / "Move to group" lists yours (less one
	-- already holding them all), then "New group"; in one, "Remove from
	-- group". Laid in before the menu's last block (Archive, Delete).
	-- (Its name is typed at its heading; if the heading doesn't come up in a
	-- moment (its chats all on a shelf, say), the rename is let go rather
	-- than left to take focus whenever it later does.)
	local named_at: { [string]: boolean } = {}
	local function new_group(ids: { string })
		local id = `section-{os.time()}-{math.random(1, 1e6)}`
		sections_edit(function(all: { Section }): { Section }
			table.insert(all, { id = id, name = "New group", sessions = {} })
			return all
		end)
		for _, sid in ids do
			place(sid, id)
		end
		-- (Once the menu that asked has closed and handed focus back: begun
		-- under it, its field would lose focus at once, and the name with it.)
		ui.after(0, function()
			renaming:set(id)
		end)
		ui.after(300, function()
			if renaming:peek() == id and not named_at[id] then
				renaming:set(nil)
			end
		end)
	end
	-- (Each chat's group as it stands now: read again when an item is
	-- chosen, not as the menu opened, another device having moved things.)
	local function groups_now(): ({ Section }, { [string]: string })
		local secs = places:peek().sections
		local at: { [string]: string } = {}
		for _, sec in secs do
			for _, sid in sec.sessions do
				at[sid] = sec.id
			end
		end
		return secs, at
	end
	local function with_groups(entries: { any }?, ids: { string }): { any }?
		if not entries or #ids == 0 then
			return entries
		end
		local secs, at = groups_now()
		local grouped = false
		local all_in: string? = at[ids[1]]
		for _, sid in ids do
			grouped = grouped or at[sid] ~= nil
			if at[sid] ~= all_in then
				all_in = nil
			end
		end
		local ours: { any } = {}
		local verb = if grouped then "Move to group" else "Add to group"
		local into: { any } = {}
		for _, sec in secs do
			if sec.id ~= all_in then
				local dest = sec.id
				table.insert(into, { label = sec.name, icon = "list", on_select = function()
					-- (Gone since the menu opened: nothing moves.)
					local now_secs = groups_now()
					for _, other in now_secs do
						if other.id == dest then
							for _, sid in ids do
								place(sid, dest)
							end
							return
						end
					end
				end })
			end
		end
		-- (With nowhere else to put them, it makes one, as T3's does.)
		if #into == 0 then
			-- (Its only group its own: what it offers is a new one.)
			table.insert(ours, { label = if grouped then "New group" else verb, icon = if grouped then "plus" else "list", on_select = function()
				new_group(ids)
			end })
		else
			table.insert(into, { separator = true })
			table.insert(into, { label = "New group", icon = "plus", on_select = function()
				new_group(ids)
			end })
			table.insert(ours, { label = verb, icon = "list", submenu = into })
		end
		if grouped then
			table.insert(ours, { label = "Remove from group", icon = "close", on_select = function()
				-- (Only those in a group now: one pinned since stays pinned.)
				local _, now_at = groups_now()
				for _, sid in ids do
					if now_at[sid] then
						place(sid, nil)
					end
				end
			end })
		end
		-- Before the block Archive opens (the separator before it), however
		-- many entries plugins add after it; else before the last separator.
		local before = 0
		for i, e in entries do
			if type(e) == "table" and e.icon == "archive-minimalistic" then
				for k = i - 1, 1, -1 do
					local prev = entries[k]
					if type(prev) == "table" and prev.separator then
						before = k
						break
					end
				end
				break
			end
		end
		if before == 0 then
			for i, e in entries do
				if type(e) == "table" and e.separator then
					before = i
				end
			end
		end
		local out: { any } = {}
		for i, e in entries do
			if i == before then
				for _, g in ours do
					table.insert(out, g)
				end
			end
			table.insert(out, e)
		end
		if before == 0 then
			for _, g in ours do
				table.insert(out, g)
			end
		end
		return out
	end
	-- A session being dragged: which, from which list and where in it, and
	-- the room it takes (its row and the gap after it). Where it would land:
	-- a list, and where among the rest there.
	type Drag = { id: string, list: string, index: number, h: number }
	type Over = { list: string, index: number, pin: PinTarget? }
	local drag = ui.use_state(nil :: Drag?)
	local over = ui.use_state(nil :: Over?)
	-- How far down its row a dragged session was grabbed: the preview keeps
	-- that point under the pointer, and a drop lands the row where the
	-- preview was.
	local grab_dy = 0
	-- (The session being renamed in its row: the caller's, else its own.)
	local session_renaming: State<string?> = props.renaming_session or ui.use_state(nil :: string?)
	-- Each section's fold, by its id.
	local folded = props.folded or ui.use_state({} :: { [string]: boolean })
	-- The groups showing all their sessions, by key.
	local expanded = props.expanded or ui.use_state({} :: { [string]: boolean })
	-- Whether a folded place still lists its sessions in a state.
	local keep_active: State<boolean> = details.keep_active or ui.use_state(true)
	-- The first nine sessions the list shows, by id: their jump (⌘1–⌘9).
	local slots = ui.use_state({} :: { [string]: number })
	local function hinting(): boolean
		return props.jump_hints ~= nil and props.jump_hints() and not railed()
	end
	-- Regular's second line: where it runs (what its group doesn't say),
	-- then its branch, as the view shows them (ds/session_row's rule, the
	-- panel home's lists' too).
	local function detail(s: Session, by: Organize): string
		local p = project_of(s.id)
		return SessionRow.detail(if p then p.name else nil, s.device, s.branch, by, details.location:get(), details.branch:get())
	end
	-- Slate: an Activity row's third line, what it says: the device it runs
	-- on (where that's another), its branch, its subagents, its pull request
	-- and its harness, each as the view shows them. (T3 Code's bottom line,
	-- which folds with nothing on it.)
	-- (This device's name through a computed of its own: a row's height
	-- wakes when it changes, not with every session's.)
	local here_now = ui.computed(function(): string?
		return index:get().here
	end)
	-- (Slate: where it runs while Location shows, this device's too: with
	-- devices of your own and in the cloud, which one a chat is on matters.)
	local function feed_device(s: Session): string?
		if not details.location:get() or s.device == nil or s.device == "" then
			return nil
		end
		return s.device
	end
	local function feed_branch(s: Session): string?
		return if details.branch:get() and s.branch ~= nil and s.branch ~= "" then s.branch else nil
	end
	-- Only location, branch and PR details need a footer. Otherwise the
	-- related chats button and harness fit at the end of the title.
	local function feed_foot(s: Session): boolean
		return feed_device(s) ~= nil
			or feed_branch(s) ~= nil
			or (details.pr:get() and (s.pr ~= nil or s.linked_pr ~= nil))
	end
	-- A session's height: regular, two lines while it has a second to show.
	-- (Slate: `feed`, an Activity row's, whatever the density: two lines, or
	-- three with its third; `slim`, a quiet shelf's, its one line, T3's h-9.)
	local function session_h(s: Session, by: Organize, feed: boolean?, slim: boolean?, grouped: boolean?): number
		if feed and slim then
			return SLIM_H
		elseif feed then
			if compact_card(grouped) then
				return FEED_COMPACT + (if feed_foot(s) then FEED_GAP + FEED_FOOT else 0)
			end
			return if feed_foot(s) then FEED_TALL else FEED_SHORT
		end
		if compact:get() or detail(s, by) == "" then
			return SLOT
		end
		return TALL
	end
	-- Where the pointer is (window height) as a drag moves over the list,
	-- for scrolling it near its ends; and whether a section is being
	-- dragged (a session's drag is `drag`).
	local drag_y: number? = nil
	local held = ui.use_state(false)
	-- A session's drag starting and ending (the list's, below).
	local start_drag: (Drag) -> ()
	local end_drag: () -> ()
	-- The list's scroll position, and its element.
	local list_offset = props.offset or ui.use_state(0)
	local list_view = ui.ref()
	-- Slate: Activity's shelf opening or closing while the list stands at
	-- its end (`at_end`, the list's, below; all of it in view counts): the
	-- end held as its rows grow or go (`docked`, until its fold settles),
	-- so the foot stays put and the shelf grows up from it however long
	-- the list, never only past the view's foot. Opening, never so far that
	-- its heading leaves the view's top.
	-- (Slate: Earlier's and Archived's rows are the list's own, T3 Code's
	-- slim rows, paged as T3's Settled is: no body of their own sized to
	-- the room over the shelves.)
	-- (All of it in one table, `hold`: the component has no locals to
	-- spare; Zeron's Luau gives each one a register, 200 at most.)
	type Hold = {
		shown_rank: { [string]: number },
		docked: { key: string, opening: boolean, till: number }?,
		at_end: () -> boolean,
		open_in: { id: string, settled: boolean }?,
		-- Slate: the list's height, as its own resize says it, a plain state:
		-- read where the list's shape and heights are worked out, where a
		-- ref's box would settle the layout mid-update (a drag over the list
		-- asks for them, and the engine panics: RefCell already borrowed).
		view_h: State<number>,
		archive_room: number,
		-- Slate: a group of yours being dragged (its id); where it would land
		-- (`line`: the line's place in the list, nil where the place to pin
		-- shows it; `land`: what a drop there does); the rank each of the
		-- list's blocks stood at as it was built (by its first row's key);
		-- and the drag begun and ended (where the place to pin is to hand).
		gdrag: State<string?>,
		gline: State<number?>,
		land: { pin: boolean?, before: string?, after: string?, at: number? }?,
		grank: { [string]: number },
		gpend: string?,
		gstart: (id: string) -> (),
		gend: () -> (),
		gover: (sh: any, heights: { number }, top_y: number, y: number) -> (),
		near_top: (cy: number) -> (),
		-- Slate: with Order Custom, where a dragged chat would land in the
		-- list (a rank between the blocks it's let go between), and the
		-- working out of it.
		chat_at: number?,
		-- Slate: a group drag's landing, followed (for its card's badge);
		-- the list's ranks as a drag began (nothing moves under it while
		-- it's held); what a drop would do, in a word, and its tone.
		gland: State<any>,
		frozen: { [string]: number }?,
		verb: () -> (string?, string?),
		snapshot: () -> (),
		badge: () -> Node,
		chat_land: (sh: any, heights: { number }, cy: number, chat: string) -> (number?, number?),
		folder_version: number,
		rail_ink: (group: string?) -> string,
		gdrop: () -> (),
		-- Slate: a chat as the account has it now, whatever the list's filter
		-- and shelves hide; and whether it's gone (deleted, not only hidden).
		-- (`open_busy`: whether the open one is under way.)
		open_busy: State<boolean>?,
		live: (id: string) -> any,
		gone: (id: string) -> boolean,
	}
	local hold: Hold = {
		live = function(id: string): any
			local sessions = account()
			if sessions then
				for _, c in sessions.now:peek().chats do
					if c.id == id then
						return c
					end
				end
			end
			return index:peek().by_id[id]
		end,
		gone = function(_: string): boolean
			return false
		end,
		folder_version = 0,
		shown_rank = {},
		docked = nil,
		at_end = function(): boolean
			return false
		end,
		open_in = nil,
		view_h = ui.use_state(0),
		archive_room = 0,
		gdrag = ui.use_state(nil :: string?),
		gline = ui.use_state(nil :: number?),
		land = nil,
		grank = {},
		gpend = nil,
		gstart = function() end,
		gend = function() end,
		gover = function() end,
		near_top = function() end,
		chat_at = nil,
		gland = ui.use_state(nil :: any),
		frozen = nil,
		verb = function(): (string?, string?)
			return nil, nil
		end,
		snapshot = function() end,
		badge = function(): Node
			return ui.div {}
		end,
		chat_land = function(): (number?, number?)
			return nil, nil
		end,
		rail_ink = function(): string
			return "$border.strong"
		end,
		gdrop = function() end,
	}

	-- A scroll's edge fades: each as deep as there is more past it that way
	-- (up to `depth`, 12 by default), easing out as an end comes. (`over`:
	-- how far its content runs past its view.)
	local function edge_fades(offset: State<number>, over: () -> number, depth: number?): () -> { number }
		local d = depth or 12
		return function(): { number }
			local o = offset:get()
			return { math.min(o, d), math.min(math.max(0, over() - o), d) }
		end
	end

	-- How things come and go, so nothing is ever seen half cut: going, what
	-- a place holds fades out quickly, then its place closes; coming, the
	-- place opens, then what it holds fades in once there is room. (Each way
	-- its own timing, so an effect plays it rather than a tween.)
	local GO = 90
	local COME, COME_AFTER = 180, 140
	-- (Closing waits out the fade, so nothing is cut while it can be seen.)
	local CLOSE, CLOSE_AFTER = 240, GO
	local OPEN = 260
	-- (The empty projects' fold: its tiles fly as it opens and closes, so it
	-- moves in one stroke, quicker, its height and ink together.)
	local FLY = 200
	-- What fades with `shown`: away at once, back in once there is room.
	-- (Its props, `props`, changed in place and returned.)
	local function fades(props: ContainerProps, shown: () -> boolean): ContainerProps
		local el: Element? = nil
		local was = shown()
		ui.effect(function()
			local on = shown()
			if on == was then
				return
			end
			was = on
			if el then
				local opacity: Tween = if on then { to = 1, duration = COME, delay = COME_AFTER } else { to = 0, duration = GO }
				anime.animate(el, { opacity = opacity })
			end
		end)
		props.opacity = if was then 1 else 0
		props.on_mount = function(e: Element)
			el = e
		end
		return props
	end
	-- A place that folds: as tall as `tall` says while `shown`, else `low`
	-- (none, by default); what it holds fading first as it goes, last as it
	-- comes. (`fade = false`: what it holds fades on its own.) `together`:
	-- its fade runs with its fold (the last thing in a list, with nothing
	-- after it to slide in its place: a quick fade first and the fold after
	-- would read as a blink).
	local function folds(
		props: ContainerProps,
		shown: () -> boolean,
		tall: () -> number,
		low: number?,
		fade: boolean?,
		together: boolean?
	): ContainerProps
		local el: Element? = nil
		local rest = low or 0
		local fading = fade ~= false
		-- What it was built as: it starts there, and moves only when that
		-- changes. (Built again unseen, its rows made afresh as the list comes
		-- back into view, it would otherwise grow from nothing as it shows.)
		local was_on = shown()
		local was_h = if was_on then tall() else rest
		ui.effect(function()
			local on = shown()
			local h = if on then tall() else rest
			if on == was_on and h == was_h then
				return
			end
			was_on, was_h = on, h
			local target = el
			if not target then
				return
			end
			if together then
				local opacity: Tween? = if fading
					then { to = if on then 1 else 0, duration = if on then OPEN else CLOSE, ease = SLIDE.ease }
					else nil
				anime.animate(target, motion.params({
					h = { to = h, duration = if on then OPEN else CLOSE, ease = SLIDE.ease },
					opacity = opacity,
				}))
			elseif on then
				local opacity: Tween? = if fading then { to = 1, duration = COME, delay = COME_AFTER } else nil
				anime.animate(target, motion.params({
					h = { to = h, duration = OPEN, ease = SLIDE.ease },
					opacity = opacity,
				}))
			else
				local opacity: Tween? = if fading then { to = 0, duration = GO } else nil
				anime.animate(target, motion.params({
					opacity = opacity,
					h = { to = h, duration = CLOSE, delay = CLOSE_AFTER, ease = SLIDE.ease },
				}))
			end
		end)
		local on = shown()
		props.h = if on then tall() else rest
		props.opacity = if on or not fading then 1 else 0
		props.overflow = "hidden"
		props.shrink = 0
		props.on_mount = function(e: Element)
			el = e
		end
		return props
	end
	-- The rail's flyouts: one open at a time (opening one closes the rest).
	local flyouts: { State<boolean> } = {}
	local function show(open: State<boolean>)
		for _, other in flyouts do
			if other ~= open then
				other:set(false)
			end
		end
		open:set(true)
	end
	-- A flyout's state. `hovered`: its icon's hover, put out as it closes
	-- (the flyout took the pointer as it opened, so the icon never heard it
	-- leave).
	local function flyout_state(hovered: State<boolean>): State<boolean>
		local open = ui.use_state(false)
		table.insert(flyouts, open)
		ui.effect(function()
			if not open:get() then
				hovered:set(false)
			end
		end)
		return open
	end
	-- A click opens it (closing any other), or closes it.
	local function toggle(open: State<boolean>)
		if open:peek() then
			open:set(false)
		else
			show(open)
		end
	end

	-- A row: its slot, then its words (clipped as the row narrows to its
	-- slot, fading). `hovered` is the row's own; collapsed, the slot carries
	-- `name` as a tooltip. `h`: a session row's height (as its density and
	-- details make it), eased as it changes. `leads`: whether its slot shows
	-- (with none, its words start at the row's edge: a session with its
	-- harness hidden). `wide`: full width whatever the sidebar's (a flyout's
	-- rows).
	type Row = {
		-- Slate: its contents' inset from the edge (else EDGE).
		edge: number?,
		-- Slate: its lead centred on the whole row (a chat's mark on its one
		-- line or between its two), not on the first line's slot.
		center_lead: boolean?,
		-- Slate: chosen, a raised card (the selected surface, lifted, its
		-- corners rounded), not the flat wash: Activity's rows.
		card: boolean?,
		lead: Node?,
		words: Node,
		-- (A function for a name that changes: a section's, renamed.)
		name: string | () -> string,
		h: (() -> number)?,
		leads: (() -> boolean)?,
		-- How far in its slot and words start (a session under its group,
		-- past the tree's gutter); its wash still runs its full width.
		indent: (() -> number)?,
		wide: boolean?,
		-- Space already used by a grouped card's indent.
		less: number?,
		selected: (() -> boolean)?,
		-- Open, but not what's selected (others are picked out): the quiet wash.
		current: (() -> boolean)?,
		hovered: State<boolean>?,
		on_click: ((e: ClickEvent) -> ())?,
		-- (What plugins place by, and what's under them: ids, never records.)
		class: string?,
		provide: { [string]: any }?,
		-- Its box, read for where a session's card stands beside it.
		ref: Ref?,
		-- A press on it, with its count (a double click's second is 2).
		on_press: ((e: PointerEvent) -> ())?,
	}
	local function row(r: Row): Node
		local hovered = r.hovered or ui.use_state(false)
		local is_selected = r.selected
		local function narrow(): boolean
			return not r.wide and railed()
		end
		-- A flyout's row: its own width. The rail's: its icon. A sidebar's:
		-- the open width, less its insets (it keeps it as the sidebar slides
		-- away from over it).
		-- Slate: the row runs edge to edge (its wash full width), its
		-- contents back EDGE in from it, where they stood.
		local function indent(): number
			local inner = if r.wide or railed() then 0 else (r.edge or EDGE)
			return inner + (if r.indent then r.indent() else 0)
		end
		-- Slate: a card (Activity's) stands CARD_INSET in from either edge,
		-- its ring inside that: what's inside it is that much narrower.
		local card = r.card == true and not r.wide
		local card_in = if card then CARD_INSET + CARD_RING else 0
		local function width(): number
			if r.wide then
				return FLY_ROW
			elseif railed() then
				return RAIL_SLOT
			end
			return room() - PAD * 2 - (r.less or 0) - (if card then CARD_INSET * 2 else 0)
		end
		local height = if railed() and not r.wide then RAIL_SLOT elseif r.h then eased(r.h, SLIDE) else SLOT
		-- Its slot: the rail's own size there; closed, the words' inset.
		local slot = if railed() and not r.wide then RAIL_SLOT else SLOT
		local leads = r.leads
		local function slot_w(): number
			if leads and not leads() then
				return words_inset()
			end
			return slot
		end
		-- Its words. (The rail's: its icon alone; no words to keep,
		-- invisible, over the page.)
		local function words(): Node?
			if railed() and not r.wide then
				return nil
			end
			local box: ContainerProps = {
				-- Its words at the open width (on the rail, clipped as it
				-- narrows, not re-laid out).
				w = function(): number
					-- (Slate: EDGE kept clear at its right end too; a card's
					-- words run to its ring, its lines' own inset the same as
					-- its left's.)
					if card then
						return room() - PAD * 2 - (r.less or 0) - card_in * 2 - indent() - slot_w()
					end
					return (if r.wide then FLY_ROW else room() - PAD * 2 - indent() - EDGE - (r.less or 0)) - slot_w()
				end,
				h_full = true,
				shrink = 0,
				r.words,
			}
			if not r.wide then
				fades(box, function(): boolean
					return not narrow()
				end)
			end
			return ui.div(box)
		end
		local content = {
			ui.div {
				w = if leads then eased(slot_w, SLIDE) else slot,
				h = if r.center_lead and not (railed() and not r.wide) then height else slot,
				shrink = 0,
				items = "center",
				justify = "center",
				overflow = if leads then "hidden" else nil,
				color = "$text.secondary",
				-- (Beside its words, centred where they read; alone on the
				-- rail, on its box.)
				ui.div {
					y = if railed() and not r.wide then 0 else OPTICAL,
					if leads
						then ui.div(fades({ r.lead }, leads))
						else r.lead,
				},
			},
			words(),
		}
		-- (Indented, a gutter first, inside its wash.)
		if true then
			table.insert(content, 1, ui.div {
				w = function(): number
					return indent()
				end,
				-- (None now, none at all: no gap for it either.)
				hidden = function(): boolean
					return indent() <= 0
				end,
				shrink = 0,
			})
		end
		local body: Node
		if r.wide then
			-- In a flyout, a menu's row, as the dropdown's: concentric with its
			-- panel (the panel's radius less its inset), the menu's selected
			-- fill, a wash under the pointer.
			body = ui.row {
				label = r.name,
				w = width,
				h = height,
				shrink = 0,
				items = "start",
				overflow = "hidden",
				rounded = "$radius.sm",
				cursor = "pointer",
				bg = function()
					if is_selected and is_selected() then
						return "$zeron.menu.selected"
					end
					return if hovered:get() then "$hover" else "#00000000"
				end,
				active = { bg = "$pressed" },
				on_hover = function(inside: boolean)
					hovered:set(inside)
				end,
				on_click = r.on_click,
				table.unpack(content),
			}
		else
			-- A sidebar's row: the design system's flat surface (its wash under
			-- the pointer, its selected fill winning over hover and press).
			body = Surface {
				depth = if r.card then "raised" else "flat",
				selected = function(): boolean
					return is_selected ~= nil and is_selected()
				end,
				current = r.current,

				on_click = r.on_click,
				on_hover = function(inside: boolean)
					-- (Slate: not while something's dragged over it: its actions
					-- in its time's place would read as a place to drop.)
					hovered:set(inside and drag:peek() == nil and hold.gdrag:peek() == nil)
				end,
				label = r.name,
				w = width,
				h = height,
				shrink = 0,
				-- (Slate: a card's ring, clear at rest, the selected ring when
				-- chosen; drawn inside it, so its row's box never cuts it. Its
				-- lift, which the row's box would cut, is its own token's.)
				border = if card then CARD_RING else 0,
				shadow = if card then "$zeron.sidebar.card.lift" else nil,
				ml = if card then ui.raw(CARD_INSET, "a card clear of the sidebar's edges") else nil,
				-- On the rail, an island's control: the title bar's corner.
				-- (Slate: a card's, every row's: radius.sm.)
				rounded = if railed() then "$radius.md" elseif card then "$radius.sm" else nil,
				-- (The rail's doesn't clip: a tile's badge hangs past its corner.)
				overflow = if railed() then "visible" else "hidden",
				ui.row {
					w = function(): number
						return if railed() then RAIL_SLOT else room() - PAD * 2 - (r.less or 0) - card_in * 2
					end,
					h_full = true,
					shrink = 0,
					items = "start",
					table.unpack(content),
				},
			}
		end
		-- Collapsed, the slot alone shows: its name as a tooltip. (A tooltip
		-- is a string, read as it is built: a name that changes makes the
		-- tooltip's own empty box again, never the row.)
		local function tip(name: string): Node
			return ui.div {
				absolute = true,
				left = 0,
				top = 0,
				w = SLOT,
				h = SLOT,
				tooltip = name,
				tooltip_delay = 150,
				pointer_events = "none",
			}
		end
		local name = r.name
		return ui.div {
			class = r.class,
			provide = r.provide,
			relative = true,
			shrink = 0,
			ref = r.ref,
			on_press = r.on_press,
			body,
			ui.show(narrow, if type(name) == "function" then ui.presence(name, tip) else tip(name)),
		}
	end

	-- A row's line, its title and a quiet note: the shared row's
	-- (ds/session_row), so every list of sessions reads alike.
	local line = SessionRow.line
	local label = SessionRow.label
	local hint = SessionRow.hint

	-- A session as it stands now: `s` while there's no newer.
	-- (Through a computed of its own: the row's bindings wake when its
	-- session's table changes, not whenever any session's does. A caller
	-- that keeps a session's table while it's the same keeps them asleep.)
	local function now_of(s: Session): () -> Session
		local last = s
		local row = ui.computed(function(): Session
			local all = index:get()
			last = all.by_id[s.id] or all.archived[s.id] or last
			return last
		end)
		return function(): Session
			return row:get()
		end
	end
	-- A session's agent: its mark, faint unless the session asks to be seen.
	-- (`cur`: its row's own `now_of`, where the row has one: one computed a
	-- row, not one for each of its parts, each woken by any session's change.)
	local function agent(s: Session, strong: () -> boolean, cur: (() -> Session)?, size: number?): Node
		return SessionRow.mark(cur or now_of(s), strong, size)
	end
	-- A session's slot: its agent; collapsed, its state (if it has one, its
	-- corner unseen).
	local function session_glyph(s: Session, strong: () -> boolean, row: (() -> Session)?): Node
		local cur = row or now_of(s)
		-- (On the rail, its state's glyph, one of its kind.)
		return ui.div {
			-- (Its glyph follows its state in place: ds/status.)
			ui.show(
				function(): boolean
					return railed() and cur().status ~= nil
				end,
				status.StatusIcon {
					kind = function(): status.Kind
						return (cur().status or "working") :: status.Kind
					end,
					size = 16,
				}
			),
			ui.show(function(): boolean
				return not railed() or cur().status == nil
			end, agent(s, strong, cur)),
		}
	end
	-- A session's corner: its state (a glyph of its kind), else its time.
	local function standing(s: Session): Node
		return SessionRow.standing(now_of(s))
	end

	local pr_badge = SessionRow.pr_badge
	local subagents_pill = SessionRow.subagents

	-- A session's row, as its group (`by`) shows it. In a flyout (`wide`),
	-- full width and its agent in its slot whatever the sidebar's width, and
	-- a pick closes it (`on_pick`).
	-- (`list`: the sidebar's list it stands in, "pinned", a section's id or a
	-- group's key, and `index`, where in it: draggable there.)
	-- A group's tree, as Zeron's transcript draws its tools (transcript.rs,
	-- `activity_rail`): a hairline trunk down from under the group's tile
	-- (`trunk`: how far in), and at each session a rounded elbow off it
	-- toward the row, which starts a little past the elbow's end. `last`:
	-- the trunk ends at that one.
	type Tree = SessionRow.Tree
	-- Slate: no tree lines; a group's chats start under its tile.
	-- The same either way: with harness marks on, the mark stands in a
	-- tile's column, under its group's tile; with them off, the title
	-- starts there instead.
	local function chat_indent(): number
		return TOP - (SLOT - 18) / 2 - EDGE
	end
	local gutter = function(_t: Tree): number
		-- (A group's "Show N more", its chevron where its chats' marks stand.)
		return chat_indent() + NUDGE
	end
	-- Where a session's row starts, from its gutter: its harness's mark
	-- (14, centred in its slot); hidden, its words (its project's icon, or
	-- its title), at their inset.
	local function lead_at(): number
		return if details.harness:get() then (SLOT - 14) / 2 else words_inset()
	end
	-- (`tree`: under a group's header, a branch off its trunk; `last`, the
	-- trunk ending at it.)
	-- (In the sidebar's list, `list_now` and `tree_of` follow the row as it
	-- moves between lists, the row staying itself.)
	-- (Slate: `feed`, a row of the Activity view's list, as T3 Code's;
	-- `slim`, one of its quiet shelves', T3's slim row.)
	type Place = { grouped: boolean?, feed: boolean?, slim: boolean?, wide: boolean?, on_pick: (() -> ())?, list: string?, list_now: (() -> string)?, by_now: (() -> Organize)?, at: (() -> number)?, tree: Tree?, tree_of: (() -> Tree?)? }
	-- A row under its group's header (`tree_of`: its tree as it stands;
	-- nil, out of any): a branch off the group's trunk (ds/session_row).
	local function on_tree(body: Node, now_tree: () -> Tree?): Node
		return body
	end
	-- A session's card (Zeron's hover card, shell/session_hover_card.rs):
	-- the pointer resting on a row 550 ms, the caller shows its card beside
	-- it (`on_card`, told the row's box; nil, none); within 400 ms of one
	-- going, the next shows at once. A press, a scroll or a rename puts it
	-- away (and the next waits its full rest); on the rail, in a flyout,
	-- none.
	local DWELL, WARM = 550, 400
	local card_shown: string? = nil
	local card_waiting: string? = nil
	local card_cancel: (() -> ())? = nil
	local card_gone_at = -math.huge
	local function card_hide(cold: boolean?)
		if card_cancel then
			card_cancel()
			card_cancel = nil
		end
		card_waiting = nil
		if card_shown then
			card_shown = nil
			card_gone_at = if cold then -math.huge else ui.now()
			if props.on_card then
				props.on_card(nil)
			end
		elseif cold then
			card_gone_at = -math.huge
		end
	end
	local function card_rest(id: string, el: Ref)
		if not props.on_card or card_shown == id or card_waiting == id then
			return
		end
		if card_cancel then
			card_cancel()
			card_cancel = nil
		end
		local function show()
			card_cancel, card_waiting = nil, nil
			local box = el:peek()
			if session_renaming:peek() ~= nil or not box or box.x == nil then
				return
			end
			card_shown = id
			if props.on_card then
				props.on_card({ id = id, x = box.x or 0, y = box.y or 0, w = box.width or 0, h = box.height or 0 })
			end
		end
		if card_shown ~= nil or ui.now() - card_gone_at < WARM then
			show()
		else
			card_waiting = id
			card_cancel = ui.after(DWELL, show)
		end
	end
	local function card_leave(id: string)
		if card_waiting == id then
			card_hide()
		elseif card_shown == id then
			card_hide()
		end
	end
	-- (Scrolled, or a row being renamed: away.)
	ui.effect(function()
		list_offset:get()
		session_renaming:get()
		card_hide(true)
	end)

	local function session_row(s: Session, by: Organize, place: Place?): Node
		local in_flyout = place ~= nil and place.wide == true
		-- Slate: in the Activity view, a card of three lines (T3 Code's).
		local feed = place ~= nil and place.feed == true and not in_flyout
		-- Slate: on Asleep, Earlier or Archived, T3 Code's slim row: one
		-- line, no card. (Its key says so: a chat moving between a card and
		-- a slim row is made again, as T3 keys its row by its variant.)
		local slim = feed and (place :: Place).slim == true
		-- Where it stands now: whether on the Archived shelf (Unarchive under
		-- the pointer, no drag), and how its list is grouped. A row moved to
		-- another list (archived, brought back, dragged) keeps its node.
		local list_now = if place then place.list_now else nil
		local list_by = if place then place.by_now else nil
		local on_shelf = ui.computed(function(): boolean
			return (if list_now then list_now() elseif place then place.list else nil) == "archived"
		end)
		local by_here = ui.computed(function(): Organize
			return if list_by then list_by() else by
		end)
		local on_pick = if place then place.on_pick else nil
		local hovered = ui.use_state(false)
		-- Its jump (1–9) while ⌘ is held alone and it's among the first nine
		-- shown; nil otherwise (a flyout's and the shelf's rows have none).
		local function jump(): number?
			if in_flyout or not hinting() or on_shelf:get() then
				return nil
			end
			return slots:get()[s.id]
		end
		-- Its card, as the pointer rests on it or leaves (not on the rail,
		-- nor in a flyout).
		local card_ref = ui.ref()
		local related_open = ui.use_state(false)
		if not in_flyout then
			local was = false
			ui.effect(function()
				local on = hovered:get() and not railed() and not related_open:get()
				if on and not was then
					card_rest(s.id, card_ref)
				elseif was and not on then
					card_leave(s.id)
				end
				was = on
			end)
			ui.on_cleanup(function()
				card_leave(s.id)
			end)
		end
		-- The session as it stands: what the row shows of it follows it.
		local cur = now_of(s)
		local function second_line(): boolean
			return not compact:get() and detail(cur(), by_here:get()) ~= ""
		end
		-- Regular's second line: where it runs, and on what (its branch's
		-- glyph leading while the branch shows).
		local second = if feed
			then nil
			else SessionRow.second_line(function(): string
				return detail(cur(), by_here:get())
			end, function(): boolean
				return details.branch:get() and cur().branch ~= nil
			end, second_line, fades)
		-- Slate: bright when chosen, or when it has news for you (it asks,
		-- failed, finished); not while it's only at work (working, waiting,
		-- connecting), whose dot already says so.
		local QUIET = { working = true, waiting = true, connecting = true }
		-- Whether it's open, and whether it can be picked out with others (in
		-- the list itself, off the shelf) and is.
		-- (Slate: only the chosen one, not every chat of a split.)
		local function is_open(): boolean
			return selected:get() == s.id
		end
		local function markable(): boolean
			return marked ~= nil and not in_flyout and not on_shelf:get()
		end
		local function picked(): boolean
			return markable() and is_marked(s.id)
		end
		local function strong(): boolean
			if is_open() or picked() then
				return true
			end
			local now = cur().status
			return now ~= nil and not QUIET[now]
		end
		-- Slate: how far a card at work and quiet stands back until the pointer
		-- comes (T3's opacity-70 on a receding working row). On its parts, not
		-- on the card: faded as one, the whole card is drawn afresh with each
		-- frame of its spinner.
		local function dim(): number
			local st = cur().status
			return if not strong() and st ~= nil and UNDER_WAY[st] and not hovered:get() and session_renaming:get() ~= s.id then 0.7 else 1
		end
		-- Its title, or (renamed in its row) a field over it: the title
		-- selected, ↩ or leaving it keeps a changed name, Esc keeps the old.
		local function editing(): boolean
			return not in_flyout and session_renaming:get() == s.id
		end
		local draft = ui.use_state(s.title)
		local function rename_done(keep: boolean)
			if session_renaming:peek() ~= s.id then
				return
			end
			session_renaming:set(nil)
			local v = string.match(draft:peek(), "^%s*(.-)%s*$") or ""
			if keep and v ~= "" and v ~= cur().title and props.on_rename then
				props.on_rename(s.id, v)
			end
		end
		local title: Node = ui.show(
			editing,
			ui.input(EditorMenu.on({
				value = draft,
				label = locale.t("ds.sidebar.session_name"),
				placeholder = locale.t("ds.sidebar.session_name"),
				grow = 1,
				min_w = 0,
				h = 20,
				px = 0,
				border = 0,
				bg = "#00000000",
				focus = { border = 0, outline = 0 },
				text_size = "$font.size.md",
				weight = "$font.weight.medium",
				color = "$text.primary",
				select_on_focus = true,
				on_key = function(e): boolean
					if e.key == "Enter" then
						rename_done(true)
						return true
					elseif e.key == "Escape" then
						rename_done(false)
						return true
					end
					return false
				end,
				on_blur = function()
					rename_done(true)
				end,
				on_mount = function(el)
					draft:set(cur().title)
					take_keyboard(function(): any
						return el
					end, function(): boolean
						return session_renaming:peek() == s.id
					end)
				end,
			})),
			-- (Slate: an Activity card's, T3 Code's: 14 on a 20 line, a step
			-- over the list's text, following the text size; receding, the
			-- text's own ink at three quarters.)
			-- (A slim row's, T3's slim title: as large, in the secondary ink
			-- until it asks to be seen or the pointer comes.)
			if slim
				then label(function(): string
					return cur().title
				end, function(): boolean
					return strong() or hovered:get()
				end, nil, nil, "$text.secondary", function(): number
					return ((ui.theme.get("font.size.md") :: number?) or 13) + 1
				end, "$font.line.lg")
				elseif feed then label(function(): string
					return cur().title
				end, strong, nil, nil, "$zeron.sidebar.card.recede", function(): number
					return ((ui.theme.get("font.size.md") :: number?) or 13) + 1
				end, "$font.line.lg")
				else label(function(): string
					return cur().title
				end, strong, nil)
		)
		-- Its project's tile beside its title, while its list isn't grouped by
		-- project (made again only for another project).
		-- Its project's tile as it is now (keyed by the project's id).
		local function tile_now(_: string): Node
			local p = project_of(s.id)
			if not p then
				return ui.div {}
			end
			if p.icon then
				return sidebar_glyph(p.icon, FEED_GLYPH)
			end
			local hue, src, emoji = look(p)
			local tile = Tile { label = p.name, hue = hue, src = src, emoji = emoji, size = FEED_GLYPH, project = p.id }
			local edit = props.on_project_icon
			if not edit or not feed or in_flyout then return tile end
			return ui.button {
				label = ui.t("settings.projects.icon_of", { name = p.name }),
				tooltip = locale.s("settings.projects.change_icon_tip"),
				w = FEED_GLYPH, h = FEED_GLYPH, shrink = 0, p = 0,
				rounded = "$radius.sm", cursor = "pointer",
				hover = { opacity = 0.8 }, focus = { outline = 1, outline_offset = 2, outline_color = "$focus.ring" },
				on_click = function(e: ClickEvent)
					if markable() and (e.shift or e.cmd) then
						mark(s.id, e.shift, e.cmd)
						return
					end
					card_hide(true)
					edit(p.id)
				end,
				tile,
			}
		end
		-- (Slate: an Activity row's tile is on its meta line instead.)
		local function tiled(): string?
			if feed or not details.project_icon:get() or SessionRow.groups_by(by_here:get(), "project") then
				return nil
			end
			local p = project_of(s.id)
			return if p then p.id else nil
		end
		title = ui.row {
			grow = 1,
			min_w = 0,
			gap = "$zeron.space.tight",
			items = "center",
			ui.show(function(): boolean
				return tiled() ~= nil
			end, function(): Node
				return ui.presence(tiled, tile_now, { shrink = 0, y = OPTICAL })
			end),
			title,
		}
		-- `.session-title`: the row's title, what plugins place beside (a
		-- badge after it stays in the row, outside the title's fade).
		title = ui.row {
			class = "session-title",
			-- Keep a long shelf title clear of the timestamp and hover action.
			mr = if slim then "$space.1" else nil,
			grow = 1,
			min_w = 0,
			items = "center",
			opacity = if feed or slim then dim else nil,
			title,
		}
		-- Its state (or time) at rest; under the pointer, archive (on the
		-- shelf, unarchive); ⌘ held alone, its jump's keys.
		-- (Slate: `card`, an Activity card's: as tall as its meta line, its
		-- action flush with the card's right line.)
		local function corner_of(ink: string?, card: boolean?): Node
			return SessionRow.Corner {
				cur = cur,
				opacity = if card then dim else nil,
				hovered = hovered,
				jump = jump,
				ink = ink,
				line = if card then FEED_LINE else nil,
				flush = card,
				glyph_y = if card then FIGURES_Y else nil,
				-- (Slate: a card's time at 12, and, working, T3's clock.)
				size = if card then "$font.size.sm" else nil,
				clock = card,
				action = ui.show(
					function(): boolean
						return on_shelf:get()
					end,
					function(): Node
						return corner("ds.sidebar.unarchive", "inbox", function()
							if props.on_unarchive then
								props.on_unarchive(s.id)
							end
						end)
					end,
					function(): Node
						return corner("ds.sidebar.archive", "archive-minimalistic", function()
							if props.on_archive then
								props.on_archive(s.id)
							end
						end)
					end
				),
			}
		end
		-- Slate: an Activity row, as T3 Code's sidebar card (SidebarThreadRow's
		-- default layout): a meta line, its project's tile and its project's
		-- name, pinned's glyph then its state else its time at its end
		-- (the status in the time's place); its title under it, medium and
		-- bright unless it recedes (`strong`, T3's shouldRecedeSidebarThread);
		-- and a third line, where it runs and its branch, then its subagents,
		-- its pull request and its harness's mark at its end, folding away with
		-- nothing else to say, the mark then at the title's end (`feed_foot`,
		-- which its height reads too).
		local function feed_words(): Node
			local function pinned(): boolean
				return (if list_now then list_now() else (place :: Place).list) == "pinned"
			end
			-- Keep the title stable while Archive replaces the clock. Move
			-- only the pin into the space held by the hidden timestamp.
			local function end_of_line(): Node
				local trailing = ui.ref()
				local pin_size = 12
				return ui.row {
					ref = trailing, shrink = 0, items = "center",
					gap = function(): any
						-- Give the spinner the same gap on both sides.
						return if SessionRow.shows(cur()) == "working" then "$space.1" else "$zeron.space.hair"
					end,
					ui.show(pinned, ui.div {
						shrink = 0, y = FIGURES_Y, color = "$text.tertiary", opacity = dim,
						x = function(): number
							if not hovered:get() or jump() ~= nil then return 0 end
							local glyph = (ui.theme.get("zeron.icon_button.glyph.sm") :: number?) or 14
							local gap = (ui.theme.get("space.1") :: number?) or 4
							local width = trailing.width
							return if width then math.max(0, width - pin_size - glyph - gap) else 0
						end,
						Icon { name = "pin", size = pin_size },
					}),
					corner_of("$text.secondary", true),
				}
			end
			local function project_name(): string
				local p = project_of(s.id)
				return if p then p.name else ""
			end
			-- (The line, and a compact card's marks, made only for the cards that
			-- show them.)
			local function meta(): Node return ui.row {
				w_full = true,
				h = FEED_LINE,
				pr = "$space.2",
				gap = "$zeron.space.tight",
				items = "center",
				ui.show(function(): boolean
					return details.project_icon:get() and project_of(s.id) ~= nil
				end, function(): Node
					return ui.presence(function(): string
						local p = project_of(s.id)
						return if p then p.id else ""
					end, tile_now, { shrink = 0, opacity = dim })
				end),
				FadeText {
					project_name,
					opacity = dim,
					shrink = 1,
					min_w = 0,
					-- (T3's text-xs: 12 on a 16 line.)
					text_size = "$font.size.sm",
					line_height = "$font.line.sm",
					color = "$text.secondary",
				},
				ui.div { grow = 1 },
				end_of_line(),
			} end
			local function has_footer(): boolean
				return feed_foot(cur())
			end
			local function related(ink: (() -> number)?): Node
				local function count(): number
					return SessionRow.subagents_of(cur())
				end
				return if props.related then props.related(s.id, count, hovered, related_open, ink) else subagents_pill(count, true)
			end
			-- Compact cards put the same pin and corner on the title line.
			local head = ui.row {
				w_full = true,
				h = FEED_LINE,
				mt = function(): any
					return if compact_card(place ~= nil and place.grouped) then 0 else ui.raw(FEED_TITLE_GAP, "T3's room above a card's title")
				end :: any,
				pr = "$space.2",
				gap = "$zeron.space.tight",
				items = "center",
				ui.show(function(): boolean
					return compact_card(place ~= nil and place.grouped) and details.project_icon:get() and project_of(s.id) ~= nil
				end, function(): Node
					return ui.presence(function(): string
						local p = project_of(s.id)
						return if p then p.id else ""
					end, tile_now, { shrink = 0, opacity = dim })
				end),
				title,
				ui.show(function(): boolean
					return not has_footer()
				end, function(): Node
					return related(dim)
				end),
				ui.show(function(): boolean
					return details.harness:get() and not has_footer()
				end, function(): Node
					return ui.div { shrink = 0, opacity = dim, agent(s, strong, cur) }
				end),
				ui.show(function(): boolean
					return compact_card(place ~= nil and place.grouped)
				end, end_of_line),
			}
			-- (Each text gives way as the line crowds, and keeps no more than it
			-- needs: T3's sidebarRowItemFlexClassName.)
			local function quiet(text: () -> string, glyph: () -> string): Node
				return ui.row {
					shrink = 1,
					min_w = 0,
					gap = "$zeron.space.tight",
					items = "center",
					-- (Its glyph centred in the tile's column, over a line's
					-- middle as the tile's is.)
					-- (T3's: its glyph 14 in the secondary ink, a bare branch's
					-- 12; its words 12 on a 16 line.)
					ui.presence(glyph, function(name: string): Node
						-- Both Git marks have a heavier left stem. Center their ink
						-- on the project tile and the lowercase branch name.
						local git_mark = name == "git-branch" or name == "worktree"
						return ui.div {
							w = FEED_GLYPH,
							shrink = 0,
							items = "center",
							x = if git_mark then 0.5 else 0,
							y = if git_mark then 0.5 else OPTICAL,
							color = "$text.secondary",
							Icon { name = name :: Icon.Name, size = if name == "git-branch" then 12 else 14 },
						}
					end, { shrink = 0 }),
					FadeText { text, shrink = 1, min_w = 0, text_size = "$font.size.sm", line_height = "$font.line.sm", color = "$text.secondary" },
				}
			end
			local foot = ui.show(
				has_footer,
				ui.row {
					w_full = true,
					h = FEED_FOOT,
					mt = ui.raw(FEED_GAP, "T3's room above a card's third line"),
					pr = "$space.2",
					gap = "$zeron.space.tight",
					items = "center",
					opacity = dim,
					ui.show(function(): boolean
						return feed_device(cur()) ~= nil
					end, quiet(function(): string
						return feed_device(cur()) or ""
					end, function(): string
						return if cur().device == here_now:get() then "laptop" else "remote-server"
					end)),
					ui.show(function(): boolean
						return feed_branch(cur()) ~= nil
					end, quiet(function(): string
						return feed_branch(cur()) or ""
					end, function(): string
						local row = cur()
						local worktree = row.worktree
						if worktree == nil then
							worktree = worktrees:get()[row.id]
						end
						return if worktree then "worktree" else "git-branch"
					end)),
					-- `.session-pr`: where a plugin's pull request badge goes on an
					-- Activity card, right after the branch it was opened from
					-- (Synara's: the branch and its pull request read as one).
					-- Keep the branch watcher mounted even while a manual link
					-- or a dismissal takes precedence over its badge.
					ui.row {
						hidden = function(): boolean return cur().hide_auto_pr == true end,
						shrink = 0,
						items = "center",
						y = FIGURES_Y,
						ui.div { class = "session-pr" },
					},
					ui.show(function(): boolean
						return details.pr:get() and cur().linked_pr ~= nil
					end, function(): Node
						return ui.presence(function(): string
							local pr = cur().linked_pr
							return if pr then `{pr.url}:{pr.state or ""}:{pr.title or ""}` else ""
						end, function(): Node
							local pr = cur().linked_pr
							if not pr then
								return ui.div {}
							end
							return ui.row {
								role = "link",
								label = `Open PR #{pr.number}`,
								cursor = "pointer",
								shrink = 0,
								y = FIGURES_Y,
								items = "center",
								gap = "$zeron.space.hair",
								color = "$text.secondary",
								tooltip = if not pr.state then pr.url else nil,
								on_click = function()
									if props.on_pr then
										props.on_pr(s.id)
									end
								end,
								if pr.state then pr_badge(pr, true) else Icon { name = "pull-request", size = 12 },
								if not pr.state then ui.text { `#{pr.number}`, text_size = "$font.size.sm" } else nil,
							}
						end, { shrink = 0 })
					end),
					ui.show(function(): boolean
						return details.pr:get() and (cur().other_prs or 0) > 0
					end, function(): Node
						local anchor = ui.ref()
						return ui.button {
							ref = anchor,
							label = "Show linked pull requests",
							h = FEED_FOOT, shrink = 0, y = FIGURES_Y,
							px = "$zeron.space.hair", rounded = "$radius.sm",
							hover = { bg = "$hover" },
							focus = require("@self/control").ring,
							on_click = function()
								local el = anchor:peek()
								if el and props.pr_choices then
									require("@ds/menu_at").show({ x = el.x, y = el.y + el.height } :: any, props.pr_choices(s.id))
								end
							end,
							ui.text {
								function(): string return `+{cur().other_prs or 0}` end,
								text_size = "$font.size.xs", color = "$text.secondary", tabular = true,
							},
						}
					end),
					ui.div { grow = 1 },
					ui.show(has_footer, function(): Node
						return related()
					end),
					-- (Its pull request as it stands now: one opened after the
					-- row was made shows, as the foot's height already counts it.)
					ui.show(function(): boolean
						return details.pr:get() and cur().linked_pr == nil and cur().pr ~= nil
					end, function(): Node
						return ui.presence(function(): string
							local pr = cur().pr
							return if pr then `{pr.number}:{pr.state or ""}` else ""
						end, function(_: string): Node
							local pr = cur().pr
							return if pr then pr_badge(pr, true) else ui.div {}
						end, { shrink = 0 })
					end),
					-- (Slate: beside the subagents' count, on its figures' line.)
					ui.show(details.harness, ui.div { shrink = 0, y = FIGURES_Y, agent(s, strong, cur) }),
				}
			)
			return ui.column {
				w_full = true,
				-- (Its ring takes a point of the inset.)
				pt = ui.raw(FEED_PAD - CARD_RING, "T3's card inset, inside the card's ring"),
				ui.show(function(): boolean
					return not compact_card(place ~= nil and place.grouped)
				end, meta),
				head,
				foot,
			}
		end
		-- Slate: a quiet shelf's row (Asleep, Earlier, Archived), as T3 Code's
		-- slim row (SidebarThreadRow's `slim`): one line, its project's tile
		-- (T3's size-4 favicon, at 40% until the pointer comes or, asleep, it's
		-- the one open: T3's opacity-40, its grayscale not ours to draw), its
		-- title (aligned with the card project names) and its corner, its time as the
		-- cards' (T3's text-xs, secondary), Archive or Unarchive under the
		-- pointer. Nothing else: no project's name, no branch, no mark.
		-- (Its corner on the cards' right line, a ring's point in.)
		local function slim_words(): Node
			return ui.row {
				w_full = true,
				h = SLIM_H,
				pr = ui.raw(CARD_RING, "the cards' corner's line, inside their ring"),
				gap = "$zeron.space.tight",
				items = "center",
				ui.show(function(): boolean
					return details.project_icon:get() and project_of(s.id) ~= nil
				end, function(): Node
					return ui.div {
						shrink = 0,
						opacity = function(): number
							local here = if list_now then list_now() else (place :: Place).list
							return if hovered:get() or (is_open() and here == "asleep") then 1 else 0.4 * dim()
						end,
						ui.presence(function(): string
							local p = project_of(s.id)
							return if p then p.id else ""
						end, tile_now, { shrink = 0, y = OPTICAL }),
					}
				end),
				title,
				corner_of("$text.secondary", true),
			}
		end
		local body = row {
			class = "session-row",
			-- (Slate: and Show PR, for the GitHub plugin's badge: zeronsh/zeron#1721.)
			-- (Slate: `pr_place`, where a plugin's pull request badge goes: on
			-- an Activity card its third line, `.session-pr`, while the card
			-- has one, else after its title; on a slim shelf row nowhere, as
			-- T3's slim rows say nothing but their title and time.)
			provide = {
				session = s.id,
				sidebar_show_pr = details.pr,
				-- (A state, not a function: only values and states reach a
				-- plugin's VM.)
				pr_place = if slim then "none" elseif feed then ui.computed(function(): string
					return if cur().hide_auto_pr or feed_foot(cur()) then "foot" else "title"
				end) else nil,
			},
			ref = card_ref,
			on_press = if in_flyout
				then nil
				else function(e: PointerEvent)
					-- (A press puts its card away, the next waiting its rest.)
					card_hide(true)
					-- (Once the click is over, as Zeron's starts on the second
					-- click: nothing of the press left to take focus back.)
					-- (⇧ held, it's picked out, however many clicks.)
					if e.clicks == 2 and not e.shift and not e.cmd and props.on_rename then
						ui.after(0, function()
							session_renaming:set(s.id)
						end)
					end
				end,
			name = function(): string
				return cur().title
			end,
			h = function(): number
				return session_h(cur(), by_here:get(), feed, slim, place ~= nil and place.grouped)
			end,
			-- (Slate: a slim row no card: the flat wash and corner (radius.sm)
			-- every other row has.)
			card = feed and not slim,
			-- Slate: in one of your groups, a step narrower (its rail beside it).
			less = if place and place.grouped then GROUP_INDENT else nil,
			-- Slate: a project's chats stand a step in under it; every other
			-- list's (Pinned, a section of yours, the one list, Activity)
			-- start flush with its heading. A flyout's rows are its own list.
			indent = if in_flyout then nil else function(): number
				local list = if place and place.list_now then place.list_now() else (place and place.list) or ""
				if slim then
					-- (Slate: a slim row's words on the top level's line too.)
					return TOP - EDGE - words_inset()
				elseif feed then
					-- (Slate: Activity's words on the top level's line, past
					-- its card's inset and ring, no slot before them.)
					-- (In one of your groups, a step less inside its card: its
					-- tile on its group's name's line, the loose cards' words'.)
					return (if place and place.grouped then GROUPED_TOP else TOP) - (CARD_INSET + CARD_RING) - EDGE - words_inset()
				elseif string.sub(list, 1, 8) == "project:" then
					return chat_indent() + NUDGE
				end
				return TOP - EDGE - (SLOT - 14) / 2
			end,
			center_lead = true,
			-- (Its slot holds its harness; hidden, the slot closes.)
			-- (Activity's: none; its mark ends its third line.)
			leads = function(): boolean
				return not feed and details.harness:get()
			end,
			wide = in_flyout,
			hovered = hovered,
			lead = if feed then nil elseif in_flyout then agent(s, strong, cur) else session_glyph(s, strong, cur),
			words = if slim then slim_words() elseif feed then feed_words() else ui.column {
				w_full = true,
				gap = "$zeron.space.hair",
				line(
					title,
					if s.pr then ui.show(details.pr, pr_badge(s.pr)) else nil,
					-- (Slate: subagents of both kinds; side chats aren't counted.)
					subagents_pill(function(): number
						return SessionRow.subagents_of(cur())
					end),
					corner_of(nil)
				),
				-- Pulled up under the title: the line's own inset is the row's.
				ui.div { mt = ui.raw(-8, "up a row's inset, under the title"), second },
			},
			-- (Some picked out: they're what's selected, the one open quieter.)
			selected = function(): boolean
				if markable() and any_marked() then
					return picked()
				end
				return is_open()
			end,
			current = if marked and not in_flyout then is_open else nil,
			on_click = function(e: ClickEvent)
				if markable() and (e.shift or e.cmd) then
					mark(s.id, e.shift, e.cmd)
					return
				end
				unmark_all()
				selected:set(s.id)
				if on_pick then
					on_pick()
				end
			end,
		}
		-- Its menu, on a secondary click (the app's entries).
		if props.menu then
			local menu, menu_many = props.menu, props.menu_many
			body = ContextMenu {
				label = locale.t("ds.sidebar.session_actions"),
				ring = "$radius.md",
				w_full = true,
				shrink = 0,
				items = function()
					-- (On one of several picked out, theirs. On any other, its
					-- own, and they're let go: what it acts on is what's lit.)
					if markable() and marked and menu_many then
						local all = marked:peek()
						if all[s.id] then
							local ids: { string } = {}
							for _, id in pickable do
								if all[id] then
									table.insert(ids, id)
								end
							end
							if #ids > 1 then
								return if act_peek() then with_groups(menu_many(ids), ids) else menu_many(ids)
							end
						else
							unmark_all()
						end
					end
					local entries = menu(s.id)
					if act_peek() and list_now and list_now() == "settled" and entries then
						entries = table.clone(entries)
						table.insert(entries, 1, {
							label = "Move to Active", icon = "arrow-up",
							on_select = function()
								chat_at_set(s.id, nil)
								Earlier.restore(s.id)
							end,
						})
					end
					return if act_peek() then with_groups(entries, { s.id }) else entries
				end,
				body,
			}
		end
		-- Under its group's header: a branch off the group's trunk.
		local tree = if place then place.tree else nil
		local tree_of: (() -> Tree?)? = if place then place.tree_of else nil
		if tree_of == nil and tree then
			local fixed = tree :: Tree
			tree_of = function(): Tree?
				return fixed
			end
		end
		if tree_of then
			body = on_tree(body, tree_of :: () -> Tree?)
		end
		local list = if place then place.list else nil
		if not list then
			return body
		end
		-- In the sidebar's list: dragged by its row (lifted as a card of the
		-- menus' glass; its own place left empty as it closes up behind it).
		local at = (place :: Place).at
		local function dragged(): boolean
			local d = drag:get()
			return d ~= nil and d.id == s.id
		end
		return ui.div {
			w_full = true,
			shrink = 0,
			opacity = function(): number
				-- (Slate: a chat of a group being dragged, as its heading.)
				return if dragged() then 0 elseif hold.gdrag:get() == (if list_now then list_now() else list) then GROUP_LIFTED else 1
			end,
			on_press = function(e)
				grab_dy = e.local_y
			end,
			on_drag = function(): any
				-- (Archived: it stays on its shelf.)
				if on_shelf:peek() then
					return nil
				end
				local from = if list_now then list_now() else list :: string
				start_drag({ id = s.id, list = from, index = if at then at() else 1, h = session_h(cur(), by_here:peek(), feed, slim, place ~= nil and place.grouped) + (if feed and not slim then FEED_ROW_GAP else list_gap()) })
				return { session = s.id }
			end,
			drag_preview = function()
				-- (Slate: a slim row's, its one line as tall as its row: its
				-- project's tile and its title where they stood, on the menus'
				-- glass, round as the row is.)
				if slim then
					local p = project_of(s.id)
					local lifted: ContainerProps = {
						w = room_now() - PAD * 2,
						h = SLIM_H,
						pl = ui.raw(TOP, "where the row's words stood"),
						pr = "$space.2",
						gap = "$zeron.space.tight",
						items = "center",
						rounded = "$radius.sm",
					}
					if p and details.project_icon:peek() then
						table.insert(lifted, ui.div { shrink = 0, y = OPTICAL, tile_now(p.id) })
					end
					table.insert(lifted, label(cur().title, nil, nil, nil, nil, function(): number
						return ((ui.theme.get("font.size.md") :: number?) or 13) + 1
					end, "$font.line.lg"))
					Glass.style(lifted, "menu")
					return ui.row(lifted)
				end
				-- (Slate: an Activity row's, its meta line and its title, as tall
				-- as its row.)
				-- (Its card as the row's: inset as far, as wide, as round, its
				-- ring the glass's own point, its words where they stood.)
				if feed then
					local p = project_of(s.id)
					local lifted: ContainerProps = {
						w = room_now() - PAD * 2 - CARD_INSET * 2,
						h = session_h(cur(), by_here:peek(), true, nil, place ~= nil and place.grouped),
						ml = ui.raw(CARD_INSET, "a card clear of the sidebar's edges"),
						pl = ui.raw(TOP - CARD_INSET - CARD_RING, "where the row's words stood"),
						pt = ui.raw(FEED_PAD - CARD_RING, "T3's card inset, inside the card's ring"),
						rounded = "$radius.sm",
						-- (Its words as the card's: the project's name 12 on 16,
						-- its title 14 on 20.)
						ui.row {
							w_full = true,
							h = FEED_LINE,
							pr = "$space.2",
							items = "center",
							hint(if p then p.name else "", "$text.secondary", "$font.size.sm"),
							ui.div { grow = 1 },
							-- (Slate: what letting it go here would do.)
							hold.badge(),
						},
						ui.row {
							w_full = true,
							h = FEED_LINE,
							mt = ui.raw(FEED_TITLE_GAP, "T3's room above a card's title"),
							pr = "$space.2",
							items = "center",
							label(cur().title, strong, nil, nil, "$zeron.sidebar.card.recede", function(): number
								return ((ui.theme.get("font.size.md") :: number?) or 13) + 1
							end, "$font.line.lg"),
						},
					}
					Glass.style(lifted, "menu")
					-- (The glass's ring, a point, as the card's.)
					lifted.border = CARD_RING
					return ui.row {
						w = room_now() - PAD * 2,
						h = session_h(cur(), by_here:peek(), true, nil, place ~= nil and place.grouped),
						ui.column(lifted),
					}
				end
				local card: ContainerProps = {
					w = room_now() - PAD * 2,
					h = session_h(cur(), by_here:peek()),
					pl = ui.raw(EDGE, "where the row's contents stood"),
					items = "start",
					rounded = "$radius.md",
					ui.div {
						w = SLOT,
						h = SLOT,
						shrink = 0,
						items = "center",
						justify = "center",
						color = "$text.secondary",
						agent(s, function(): boolean
							return true
						end, cur),
					},
					line(label(cur().title)),
				}
				Glass.style(card, "menu")
				return ui.row(card)
			end,
			on_drag_end = function()
				end_drag()
			end,
			body,
		}
	end

	-- Collapsed: a group's sessions beside the rail, from its icon (`anchor`),
	-- as the sidebar shows them (compact or regular, their states, their
	-- badges); a pick closes it.
	local function fly(title: string | () -> string, sessions: Sessions, by: Organize, open: State<boolean>, anchor: Node): Node
		-- Where its list is scrolled: its own (each flyout keeps its place).
		local offset = ui.use_state(0)
		return ui.popover(Glass.style({
			open = open,
			anchor = anchor,
			label = title,
			placement = { side = "right", align = "start", offset = EDGE + 4 },
			-- Its rows' width, inside its inset and its border either side.
			w = WIDE - EDGE * 2 + 8 + 2,
			p = "$space.1",
			gap = "$zeron.list.gap",
			rounded = "$radius.lg",
			build = function()
				-- Its title on a short row, so the gap under it is the rows'.
				local function close()
					open:set(false)
				end
				-- Its rows, each with the gap under it but the last: a list, as
				-- a group can hold thousands, as tall as they are up to FLY_ROOM,
				-- and past that it scrolls, a gesture over it staying with it.
				-- (Its sessions as they stand, followed: one pinned or moved while
				-- it is open comes or goes in place.)
				type Laid = { ids: { string }, heights: { number }, total: number }
				local laid = ui.computed(function(): Laid
					local list = listed(sessions)
					local ids: { string } = {}
					local heights: { number } = {}
					local out: Laid = { ids = ids, heights = heights, total = 0 }
					for i, s in list do
						local h = session_h(s, by) + (if i < #list then list_gap() else 0)
						out.ids[i], out.heights[i] = s.id, h
						out.total += h
					end
					return out
				end)
				local function over(): boolean
					return laid:get().total > FLY_ROOM
				end
				return ui.column {
					w_full = true,
					gap = "$zeron.list.gap",
					Menu.Heading { if type(title) == "function" then title() else title },
					ui.list {
						w_full = true,
						h = function(): number
							return math.min(laid:get().total, FLY_ROOM)
						end,
						offset = offset,
						heights = function(): { number }
							return laid:get().heights
						end,
						overscroll = "contain",
						key = function(i: number): string
							return laid:peek().ids[i]
						end,
						row = function(id: string): Node
							local s = index:peek().by_id[id]
							if not s then
								return ui.div {}
							end
							return session_row(s, by, { wide = true, on_pick = close })
						end,
						fade = function(): { number }
							return if over() then { 12, 12 } else { 0, 0 }
						end,
						fade_overflow = over,
					},
				}
			end,
		}, "menu"))
	end

	-- Whether the session open is one of these.
	local function holds(sessions: Sessions): boolean
		local id = selected:get()
		for _, s in listed(sessions) do
			if s.id == id then
				return true
			end
		end
		return false
	end

	-- A section's title (wide).
	-- `open`: the section folds (a click on its title; folded, how many it
	-- holds at its end). Its title brightens under the pointer, no caret.
	local function section(title: string, open: State<boolean>?, count: (() -> number)?, card: boolean?): Node
		local foldable = open ~= nil
		-- Collapsed, no title: a little space between its group and the last.
		return ui.div(folds({
			class = "section-header",
			w_full = true,
			relative = true,
			-- (The shared section title, ds/session_row: on the sidebar's own
			-- inset, fading with its rail.)
			SessionRow.Section {
				title = locale.t(title),
				icon = shelf_icon(title),
				open = if foldable then function(): boolean
					return (open :: State<boolean>):get()
				end else nil,
				count = count,
				-- (Slate: Activity's shelves', its count as T3's.)
				card = card,
				on_toggle = if foldable
					then function()
						(open :: State<boolean>):set(not (open :: State<boolean>):peek())
					end
					else nil,
				frame = {
					absolute = true,
					left = 0,
					top = 0,
					-- Slate: words on the rows' line, the wash full width.
					pl = TOP,
					pr = EDGE + 8,
					w = function(): number
						return room() - PAD * 2
					end,
					pointer_events = function()
						return if collapsed:get() then "none" else "auto"
					end,
				},
				wrap = function(row: ContainerProps): ContainerProps
					return fades(row, function(): boolean
						return not railed()
					end)
				end,
			},
		}, function(): boolean
			return not railed()
		end, function(): number
			return TITLE
		end, 8, false))
	end

	-- A group's tile (a project's, a device's, pinned's): `inside` on its hue
	-- (a palette hue's 500, inked in its 50; or `{ bg, ink }`, tokens of its
	-- own), or the project's own artwork; and, when its sessions can't be
	-- seen, a badge for the most pressing of them.
	-- (`project`: a project's id, its tile then `.project-icon`.)
	local function group_tile(hue: (string | { bg: string, ink: string } | () -> string?)?, inside: Node?, sessions: Sessions, hidden: () -> boolean, src: (string | () -> string?)?, emoji: (() -> string?)?, project: string?): Node
		-- A bare glyph still shares the group slot and folded status badge.
		local face = if hue == nil and inside then inside else Tile {
			hue = if type(hue) == "string" or type(hue) == "function" then hue :: any else nil,
			inside = inside, size = 18, src = src, emoji = emoji, project = project,
		}
		local function badge(kind: status.Kind): Node
			return ui.div {
				absolute = true,
				right = -3,
				top = -3,
				status.StatusDot { kind = kind, size = 8 },
			}
		end
		if type(sessions) == "table" then
			local most = pressing(sessions)
			return ui.div {
				relative = true,
				w = 18,
				h = 18,
				face,
				if most then ui.show(hidden, badge(most)) else nil,
			}
		end
		-- Sessions that move: the badge follows the most pressing, a dot of
		-- each kind its own.
		return ui.div {
			relative = true,
			w = 18,
			h = 18,
			face,
			ui.presence(function(): status.Kind?
				return if hidden() then pressing(listed(sessions)) else nil
			end, badge),
		}
	end
	-- The chrome's own tile (pinned's, a device's, the list's): quiet, a
	-- wash, not a hue.
	local QUIET = { bg = "$zeron.secondary.bg", ink = "$text.secondary" }

	-- A group: its name, its tile, its sessions, and (a project's) where a
	-- new chat in it starts.
	-- (`shows_tile`: whether its header shows its tile; a project's, as
	-- the view shows project icons. The rail always does: its tile is all
	-- it shows.)
	-- (On the rail, its name and sessions are read through functions, so its
	-- tile follows them in place; `tile` takes them so its badge does.)
	type Group = {
		key: string,
		name: string | () -> string,
		tile: (hidden: () -> boolean, sessions: Sessions?) -> Node,
		sessions: Sessions,
		new_in: boolean?,
		-- A project's group: the project (a new chat in it); a device's
		-- inside a project's, its project's too.
		project: string?,
		-- A device's group: the device's name; a project's inside a
		-- device's, that device's too (a new chat in it starts there).
		device: string?,
		-- The project's name, for a device's group inside it (its new chat's
		-- tooltip).
		project_name: string?,
		shows_tile: (() -> boolean)?,
		-- Its second level's groups, with both levels on (its sessions all
		-- of theirs).
		children: { Group }?,
		-- A project's with none but archived sessions (its `empty`), at the
		-- top level: listed in the empty projects' fold.
		empty: boolean?,
		-- A project's that has never had a session (its `unused`), at the top
		-- level: listed with the rest, unless the empty projects are off.
		unused: boolean?,
	}
	-- How long ago a session moved, in seconds (its `time`: a time, or as
	-- it reads: "now", "5m", "3h", "1d", "2w"), for the most recent first.
	local UNIT: { [string]: number } = { m = 60, h = 3600, d = 86400, w = 604800 }
	local function age_at(s: Session, made: boolean?, now: number): number
		local t = if made then s.created or s.time else s.time
		if type(t) == "number" then
			return now - t
		elseif type(t) == "string" then
			local n, unit = string.match(t, "^(%d+)(%a)$")
			local count = if n then tonumber(n) else nil
			local scale = if unit then UNIT[unit] else nil
			if count and scale then
				return count * scale
			end
			return if t == "now" then 0 else math.huge
		end
		return math.huge
	end
	-- In the view's order (`sort`), leaving out those put elsewhere by hand.
	local function ordered(sessions: { Session }, placed: { [string]: string }): { Session }
		local order: { [string]: number } = {}
		local ages: { [string]: number } = {}
		local sorted: { Session } = {}
		local made = sort:peek() == "created"
		local now = os.time()
		for i, s in sessions do
			if not placed[s.id] then
				order[s.id] = i
				ages[s.id] = age_at(s, made, now)
				table.insert(sorted, s)
			end
		end
		if #sorted > 1 then
			table.sort(sorted, function(a: Session, b: Session): boolean
				local x, y = ages[a.id], ages[b.id]
				if x ~= y then
					return x < y
				end
				return order[a.id] < order[b.id]
			end)
		end
		return sorted
	end
	-- Groups the most recently active first (their newest session, as the
	-- view sorts them: updated or made), those with none after in the order
	-- given (a project's own, a device's: this one first).
	local function by_recency(groups: { Group }): { Group }
		local made = sort:peek() == "created"
		local now = os.time()
		local rank: { [Group]: number } = {}
		local newest: { [Group]: number } = {}
		for i, g in groups do
			rank[g] = i
			local first = listed(g.sessions)[1]
			newest[g] = if first then age_at(first, made, now) else math.huge
		end
		if #groups > 1 then
			table.sort(groups, function(a: Group, b: Group): boolean
				-- Slate: chats in no project (Ungrouped) always last.
				local la, lb = a.key == "project:none", b.key == "project:none"
				if la ~= lb then
					return lb
				end
				if newest[a] ~= newest[b] then
					return newest[a] < newest[b]
				end
				return rank[a] < rank[b]
			end)
		end
		return groups
	end
	-- The groups as `by` makes them (of the sessions not `placed` by hand),
	-- and the section they stand in (its title's message's key). `by` is
	-- its levels in order ("project", "device", "project>device",
	-- "device>project"; "none", one list): its first level's groups, each
	-- with its second level's inside (`children`), its sessions all of
	-- theirs (the rail's flyouts, its header's count and badge).
	local function groups_of(by: Organize, placed: { [string]: string }): ({ Group }, string)
		local ix = index:get()
		local everything, devices = ix.everything, ix.devices
		local levels = SessionRow.levels(by)
		-- One level's groups of `subset_list` (nil: all; at the top, projects with
		-- none show too, where a new chat starts), their keys under `prefix`;
		-- inside `outer`, its project or device carried (a new chat in an
		-- inner group starts in both).
		local function level_groups(level: string, subset_list: { Session }?, prefix: string, outer: Group?): { Group }
			-- (A device the sessions don't name is nowhere a chat can start.)
			local outer_device = if outer and outer.device and outer.device ~= UNKNOWN then outer.device else nil
			local groups: { Group } = {}
			if level == "project" then
				local by_proj: { [string]: { Session } }? = nil
				if subset_list ~= nil then
					local map: { [string]: { Session } } = {}
					for _, s in subset_list do
						local p = ix.project_of[s.id]
						if p then
							local bucket = map[p.id]
							if not bucket then
								bucket = {}
								map[p.id] = bucket
							end
							table.insert(bucket, s)
						end
					end
					by_proj = map
				end
				for _, p in ix.projects do
					local own: { Session }
					if by_proj ~= nil then
						local mine = by_proj[p.id]
						if not mine or #mine == 0 then
							continue
						end
						own = mine
					else
						own = ordered(p.sessions, placed)
					end
					table.insert(groups, {
						key = `{prefix}project:{p.id}`,
						name = p.name,
						sessions = own,
						new_in = true,
						project = p.id,
						device = outer_device,
						-- (Only at the top, and only while it holds none.)
						empty = if subset_list == nil and p.empty == true and #p.sessions == 0 then true else nil,
						unused = if subset_list == nil and p.unused == true and #p.sessions == 0 then true else nil,
						shows_tile = function(): boolean
							return details.project_icon:get()
						end,
						tile = function(hidden: () -> boolean, live: Sessions?): Node
							if p.icon then
								return group_tile(nil, sidebar_glyph(p.icon, 18), live or own, hidden)
							end
							local hue, src, emoji = look(p)
							return group_tile(
								function(): string?
									return hue() or "gray"
								end,
								nil,
								live or own,
								hidden,
								src,
								emoji,
								p.id
							)
						end,
					})
				end
			else
				local by_dev: { [string]: { Session } } = {}
				local source = if subset_list ~= nil then subset_list else everything
				for _, s in source do
					local dev = s.device or UNKNOWN
					local bucket = by_dev[dev]
					if not bucket then
						bucket = {}
						by_dev[dev] = bucket
					end
					table.insert(bucket, s)
				end
				for _, d in devices do
					local raw = by_dev[d]
					local on: { Session }
					if subset_list ~= nil then
						if not raw or #raw == 0 then
							continue
						end
						on = raw
					else
						on = if raw then ordered(raw, placed) else {}
					end
					-- (Inside a project's: a new chat in it, on this device.)
					local in_project = outer ~= nil and outer.project ~= nil and d ~= UNKNOWN
					table.insert(groups, {
						key = `{prefix}device:{d}`,
						name = d,
						device = d,
						new_in = if in_project then true else nil,
						project = if in_project then (outer :: Group).project else nil,
						project_name = if in_project then (outer :: Group).name :: string else nil,
						sessions = on,
						tile = function(hidden: () -> boolean, live: Sessions?): Node
							return group_tile(QUIET, Icon { name = if d == ix.here then "laptop" else "remote-server", size = 12 }, live or on, hidden)
						end,
					})
				end
			end
			return by_recency(groups)
		end
		if #levels > 0 then
			local groups = level_groups(levels[1], nil, "")
			if levels[2] then
				for _, g in groups do
					g.children = level_groups(levels[2], listed(g.sessions), `{g.key}/`, g)
				end
			end
			return groups, if levels[1] == "project" then "ds.sidebar.projects" else "ds.sidebar.devices"
		end
		local groups: { Group } = {}
		local all = ordered(everything, placed)
		table.insert(groups, {
			key = "all",
			name = "Sessions",
			sessions = all,
			tile = function(hidden: () -> boolean, live: Sessions?): Node
				return group_tile(QUIET, Icon { name = "list", size = 12 }, live or all, hidden)
			end,
		})
		return groups, "ds.sidebar.sessions"
	end
	-- Each group's fold, kept across a change of grouping (a group folded
	-- by device stays folded, back again).
	-- (Groups come and go with the data: each fold is one key of one
	-- state, its own view of it made as the group is first met.)
	-- (Beside the sections' folds, by key: `group:…`.)
	local folded_groups = folded
	local opened: { [string]: State<boolean> } = setmetatable({}, {
		__index = function(t: any, key: string): any
			local st = {
				get = function(_): boolean
					return not folded_groups:get()[`group:{key}`]
				end,
				peek = function(_): boolean
					return not folded_groups:peek()[`group:{key}`]
				end,
				set = function(_, on: boolean)
					local f = table.clone(folded_groups:peek())
					f[`group:{key}`] = if on then nil else true
					folded_groups:set(f)
				end,
			}
			rawset(t, key, st)
			return st
		end,
	}) :: any

	-- A group's name as drawn: the two the sidebar names itself (one list's,
	-- and by device, the sessions with none's) in the locale's words; the
	-- rest their project's or device's own.
	local function named(key: string, name: string): string
		if key == "all" then
			return locale.s("ds.sidebar.sessions")
		elseif key == "project:none" then
			-- Slate: chats in no project, as Reason has them.
			return "Ungrouped"
		elseif key == `device:{UNKNOWN}` or string.sub(key, -#`/device:{UNKNOWN}`) == `/device:{UNKNOWN}` then
			return locale.s("ds.sidebar.unknown_device")
		end
		return name
	end

	-- A group's new chat, under the pointer in its header's corner: in its
	-- project, and (a group with both levels' say) on its device. (`now`:
	-- the group as it stands, its project's id followed.)
	local function new_corner(g: Group, now: () -> Group): Node
		local project_name = g.project_name or g.name :: string
		local key, args = "ds.sidebar.new_chat_in", { name = project_name } :: { [string]: any }
		if g.device then
			key, args = "ds.sidebar.new_chat_in_on", { name = project_name, device = g.device }
		end
		-- Slate: in the secondary ink, not the quiet one, so it reads.
		return IconButton {
			icon = "plus",
			label = locale.t(key, args),
			tooltip = locale.s(key, args),
			size = "sm",
			color = "$text.secondary",
			hover = { color = "$text.primary" },
			on_click = function()
				if props.on_new then
					local cur = now()
					props.on_new(cur.project, cur.device)
				end
			end,
		}
	end

	-- A group's tile on the rail, its flyout of its sessions hung off it.
	local function group(g: Group, by: Organize): (Node, () -> number)
		local given = g.name
		local function name(): string
			return named(g.key, if type(given) == "function" then given() else given)
		end
		-- (A section's tile on the rail has no fold of its own.)
		local open = opened[g.key]
		local function hidden(): boolean
			return railed() or not open:get()
		end
		local hovered = ui.use_state(false)
		local flyout = flyout_state(hovered)
		local function n(): string
			return tostring(#listed(g.sessions))
		end
		local header = row {
			class = "section-header",
			provide = if g.project then { project = g.project } else nil,
			name = name,
			hovered = hovered,
			lead = g.tile(hidden, g.sessions),
			leads = if railed() then nil else g.shows_tile,
			words = line(
				-- (Its name folds it, or opens it; folded, how many it holds.)
				FadeText {
					name,
					grow = 1,
					text_size = "$font.size.md",
					-- Slate: a group's name medium, as Synara's group labels are
					-- (font-medium), standing off its chats' regular titles.
					weight = "$font.weight.medium",
					color = "$text.primary",
				},
				ui.row {
					shrink = 0,
					items = "center",
					ui.show(function(): boolean
						return not open:get() and (not hovered:get() or not g.new_in)
					end, hint(n)),
					if g.new_in
						then ui.show(
							hovered,
							-- (A project's: its name is its own.)
							new_corner(g, function(): Group
								return g
							end)
						)
						else nil,
				}
			),
			-- Collapsed, its tile stands for the session chosen in it.
			selected = function(): boolean
				return railed() and holds(g.sessions)
			end,
			on_click = function()
				if railed() then
					toggle(flyout)
				else
					open:set(not open:peek())
				end
			end,
		}
		-- Collapsed: its sessions beside the rail, the flyout hung off a mark
		-- of its own over the header's slot (not the header: a row inside a
		-- popover wouldn't fold and fade with the rest). Wide and open, under it.
		local anchor = ui.div {
			w = if railed() then RAIL_SLOT else SLOT,
			h = if railed() then RAIL_SLOT else SLOT,
			pointer_events = "none",
		}
		-- (Its sessions show in its flyout, built as it opens: none here.)
		local function tall(): number
			return SLOT
		end
		return ui.column {
			w_full = true,
			gap = 0,
			shrink = 0,
			relative = true,
			header,
			ui.div {
				absolute = true,
				left = 0,
				top = 0,
				pointer_events = "none",
				fly(name, g.sessions, by, flyout, anchor),
			},
		}, tall
	end

	-- The top: a new chat and search, each a row (collapsed, its icon).
	local top = ui.column {
		-- Where plugins add beside New chat and Search.
		hook = if is_island then "rail.actions" else "sidebar.actions",
		id = if is_island then nil else "sidebar-actions",
		w_full = true,
		gap = "$zeron.list.gap",
		shrink = 0,
		row {
			name = function(): string
				return locale.s("ds.sidebar.new_chat")
			end,
			edge = TOP - (SLOT - 18) / 2, -- (as a tile: the words on the names' line)
			lead = Icon { name = "plus", size = 16 },
			words = line(label(function(): string
				return locale.s("ds.sidebar.new_chat")
			end, nil, "$font.weight.medium"), hint(ui.shortcut_text("cmd+n"))),
			on_click = function()
				if props.on_new then
					props.on_new(nil)
				end
			end,
		},
		row {
			name = function(): string
				return locale.s("ds.sidebar.search")
			end,
			edge = TOP - (SLOT - 18) / 2, -- (as a tile: the words on the names' line)
			lead = Icon { name = "search", size = 16 },
			words = line(label(function(): string
				return locale.s("ds.sidebar.search")
			end, nil, "$font.weight.medium"), hint(ui.shortcut_text("cmd+k"))),
			on_click = props.on_search,
		},
		if props.pages
			-- (Each page's row follows it: a plugin renaming its page or
			-- changing its icon shows here in place.)
			then ui.each(props.pages, function(_: any, _i: number, now: State<any>): Node
				local function title(): string
					return now:get().title or ""
				end
				return row {
					name = title,
					class = "plugin-page-row",
					edge = TOP - (SLOT - 18) / 2, -- (as a tile: the words on the names' line)
					lead = ui.presence(function(): string
						return now:get().icon or "widget"
					end, function(icon: string): Node
						return Icon { name = icon :: any, size = 16 }
					end),
					words = line(label(title, nil, "$font.weight.medium")),
					on_click = function()
						if props.on_page then
							props.on_page(now:peek())
						end
					end,
				}
			end, {
				key = function(p: any): string
					return `{p.plugin}/{p.id}`
				end,
				w_full = true,
				gap = "$zeron.list.gap",
			})
			else nil,
	}

	-- The middle: pinned, your sections, then the groups, as one virtualized
	-- list (only the rows in view are built; a fold or a drag re-lays it
	-- out from heights it knows, building nothing offscreen). Built again,
	-- the old fading over the new, as the view's grouping or sort changes.
	local pins_open = opened["::pinned"]
	local archived_open = opened["::archived"]
	-- The Activity view's list (open until folded) and its shelves (folded
	-- until opened: kept with the folds, `folded`, as open, as the empty
	-- projects' fold is).
	local activity_open = opened["::activity"]
	local function shelf_open(key: string): State<boolean>
		local k = `::shelf:{key}`
		return {
			get = function(_): boolean
				return folded:get()[k] == true
			end,
			peek = function(_): boolean
				return folded:peek()[k] == true
			end,
			set = function(_, on: boolean)
				local f = table.clone(folded:peek())
				f[k] = if on then true else nil
				folded:set(f)
			end,
		} :: any
	end
	-- The Activity archive starts with a preview. Keep its page independent
	-- of the project view and Earlier, which start with ten rows.
	local SHELF_FIRST, SHELF_MORE = 10, 25
	local shelf_shown: { [string]: State<number> } = {
		archived = ui.use_state(SHELF_FIRST),
		["shelf:settled"] = ui.use_state(SHELF_FIRST),
		["shelf:archived"] = ui.use_state(ARCHIVE_MIN),
	}
	local groups_open = opened["::groups"]
	-- The empty projects' fold: closed until it's opened (kept with the
	-- folds, `folded`, as open: the one fold that starts closed).
	local EMPTIES = "::empty_projects"
	local empties_open: State<boolean> = {
		get = function(_): boolean
			return folded:get()[EMPTIES] == true
		end,
		peek = function(_): boolean
			return folded:peek()[EMPTIES] == true
		end,
		set = function(_, on: boolean)
			local f = table.clone(folded:peek())
			f[EMPTIES] = if on then true else nil
			folded:set(f)
		end,
	} :: any
	-- Whether the empty projects are listed (in their fold) at all.
	local function empties_shown(): boolean
		local st = (details :: any).empty_projects :: State<boolean>?
		return st == nil or st:get()
	end
	-- The sessions put in a place, in its order (any no longer known left
	-- out).
	local function sessions_of(ids: { string }): { Session }
		local out: { Session } = {}
		local by_id = index:get().by_id
		local seen: { [string]: boolean } = {}
		for _, id in ids do
			local s = by_id[id]
			if s and not seen[id] then
				seen[id] = true
				table.insert(out, s)
			end
		end
		return out
	end
	-- What the list animates (its folds opening and closing, a dragged row's
	-- place closing, the gap opening where it would land), on one clock:
	-- milliseconds, running only while something moves, at the display's
	-- rate. An animation is where it goes from and to, when, and how long,
	-- easing out.
	local clock = ui.use_state(0)
	-- (`css`: CSS `ease`, ds/motion's EASE, the column motion's curve, for
	-- rows taking new places; else easing out. Slate: `out`, CSS `ease-out`,
	-- T3 Code's list motion, Activity's.)
	type Anim = { from: number, to: number, at: number, dur: number, delay: number, on_done: (() -> ())?, css: boolean?, out: boolean? }
	-- cubic-bezier(.25, .1, .25, 1) at progress `x` (Slate: or, `out`,
	-- cubic-bezier(0, 0, .58, 1)): its time found by Newton's method
	-- (bisecting where the slope is flat), then its value.
	local function css_ease(x: number, out: boolean?): number
		local x1, y1, x2 = if out then 0 else 0.25, if out then 0 else 0.1, if out then 0.58 else 0.25
		local function bez(t: number, a: number, b: number): number
			local u = 1 - t
			return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
		end
		local t = x
		for _ = 1, 8 do
			local err = bez(t, x1, x2) - x
			if math.abs(err) < 1e-4 then
				break
			end
			local u = 1 - t
			local slope = 3 * u * u * x1 + 6 * u * t * (x2 - x1) + 3 * t * t * (1 - x2)
			if math.abs(slope) < 1e-6 then
				break
			end
			t = math.clamp(t - err / slope, 0, 1)
		end
		return bez(t, y1, 1)
	end
	local function value(a: Anim, t: number): number
		if a.dur <= 0 then
			return a.to
		end
		local p = math.clamp((t - a.at - a.delay) / a.dur, 0, 1)
		p = if a.out then css_ease(p, true) elseif a.css then css_ease(p) else 1 - (1 - p) ^ 3
		return a.from + (a.to - a.from) * p
	end
	local function still(v: number): Anim
		return { from = v, to = v, at = 0, dur = 0, delay = 0 }
	end
	local moving: { Anim } = {}
	local ticking: any = nil
	-- Each frame: what has arrived is done (its `on_done` run); with nothing
	-- left moving, the clock stops.
	local function settle()
		local t = clock:peek()
		local left: { Anim } = {}
		local arrived: { Anim } = {}
		for _, a in moving do
			if t >= a.at + a.delay + a.dur then
				table.insert(arrived, a)
			else
				table.insert(left, a)
			end
		end
		moving = left
		for _, a in arrived do
			if a.on_done then
				a.on_done()
			end
		end
		if #moving == 0 and ticking then
			ticking:cancel()
			ticking = nil
		end
	end
	-- From where `a` is now to `to`.
	local function anim(a: Anim?, to: number, dur: number, delay: number?, on_done: (() -> ())?): Anim
		-- (Reduce motion: where it goes, at once.)
		if motion.reduced_now() then
			dur, delay = 0, 0
		end
		local t = clock:peek()
		local n: Anim = { from = if a then value(a, t) else to, to = to, at = t, dur = dur, delay = delay or 0, on_done = on_done }
		table.insert(moving, n)
		if not ticking then
			ticking = anime.animate(clock, {
				value = clock:peek() + 1e7,
				duration = 1e7,
				ease = "linear",
				onUpdate = settle,
			})
		end
		return n
	end

	-- A place's fold (pinned's, a section's, the groups', a group's): open
	-- or not, its rows' height and their ink each easing (going, the ink
	-- fades first, then the place closes; coming, it opens, then the ink
	-- fades in; `together`, both at once, for the last place, with nothing
	-- after it to slide up), and whether its rows are in the list at all
	-- (still there while it closes).
	-- (`dur`: one duration both ways, for a fold played together; else
	-- OPEN and CLOSE. Slate: `out`, on T3 Code's ease-out, Activity's shelves.)
	type Fold = { key: string, is_open: () -> boolean, write: (boolean) -> (), h: Anim, o: Anim, present: boolean, together: boolean, dur: number?, out: boolean? }
	local shape = ui.use_state(0)
	local folds_by: { [string]: Fold } = {}
	local function fold_of(key: string, is_open: () -> boolean, write: (boolean) -> (), together: boolean?, dur: number?): Fold
		local f = folds_by[key]
		if not f then
			local on = is_open()
			f = { key = key, is_open = is_open, write = write, h = still(if on then 1 else 0), o = still(if on then 1 else 0), present = on, together = together == true, dur = dur }
			folds_by[key] = f
		end
		return f
	end
	local function fold_set(f: Fold, on: boolean)
		-- Activity folders paint the header, connector and cards in one
		-- layout. No animation clock or second rebuild at the end of a fold.
		if act_peek() and string.sub(f.key, 1, 4) == "sec:" then
			f.present = on
			f.h = still(if on then 1 else 0)
			f.o = f.h
			hold.folder_version += 1
			ui.batch(function()
				if f.is_open() ~= on then f.write(on) end
				shape:set(shape:peek() + 1)
			end)
			return
		end
		-- (Slate: an Activity shelf's, `docked`: whether the list stood at
		-- its end, read before anything moves.)
		local shelf = string.match(f.key, "^shelf:(.*)$")
		local was_end = shelf ~= nil and hold.at_end()
		if shelf == "archived" and on then
			-- Size once at opening so new activity doesn't move the pager.
			local slots = math.max(ARCHIVE_MIN + 1, math.floor(hold.archive_room / (SLIM_H + list_gap())))
			local count = if props.archived then #follow(props.archived, {} :: { Session }) else 0
			-- Reserve a row for Show more only if another page is needed.
			local page = if count <= slots then slots else slots - 1
			shelf_shown[f.key]:set(math.min(page, SHELF_FIRST))
		end
		f.write(on)
		-- (Its rows take their places again as it starts and as it settles:
		-- while it moves, those past what shows stand in as one; see
		-- `build_shape`.)
		shape:set(shape:peek() + 1)
		local open, close = f.dur or OPEN, f.dur or CLOSE
		if on then
			f.present = true
			f.h = anim(f.h, 1, open, 0, function()
				shape:set(shape:peek() + 1)
			end)
			f.o = anim(f.o, 1, if f.together then open else COME, if f.together then 0 else COME_AFTER)
			-- (Its height on the column motion's CSS ease, ds/motion: into
			-- place with no overshoot, as it opens so it closes.)
			f.h.css = true
		else
			f.o = anim(f.o, 0, if f.together then close else GO)
			f.h = anim(f.h, 0, close, if f.together then 0 else CLOSE_AFTER, function()
				if not f.is_open() and f.present then
					f.present = false
					-- Slate: closed, a paged shelf (Earlier, Archived) opens
					-- again at its first page, not every row it had shown.
					local paged = shelf_shown[f.key]
					if paged then
						paged:set(if shelf == "archived" then ARCHIVE_MIN else SHELF_FIRST)
					end
				end
				shape:set(shape:peek() + 1)
			end)
			f.h.css = true
		end
		-- (Slate: an Activity shelf's on T3's ease-out instead, ink too.)
		f.h.out, f.o.out = f.out, f.out
		if shelf then
			hold.docked = if was_end then { key = shelf, opening = on, till = f.h.at + f.h.delay + f.h.dur } else nil
		end
	end
	-- The folds, by key: pinned, the groups, each group, each section.
	local function pinned_fold(): Fold
		return fold_of("pinned", function(): boolean
			return pins_open:peek()
		end, function(on: boolean)
			pins_open:set(on)
		end)
	end
	local function archived_fold(): Fold
		return fold_of("archived", function(): boolean
			return archived_open:peek()
		end, function(on: boolean)
			archived_open:set(on)
		end)
	end
	local function groups_fold(): Fold
		return fold_of("groups", function(): boolean
			return groups_open:peek()
		end, function(on: boolean)
			groups_open:set(on)
		end, true)
	end
	local function empties_fold(): Fold
		return fold_of("empties", function(): boolean
			return empties_open:peek()
		end, function(on: boolean)
			empties_open:set(on)
		end, true, FLY)
	end
	local function activity_fold(): Fold
		return fold_of("activity", function(): boolean
			return activity_open:peek()
		end, function(on: boolean)
			activity_open:set(on)
		end)
	end
	local function shelf_fold(key: string): Fold
		local st = shelf_open(key)
		local f = fold_of(`shelf:{key}`, function(): boolean
			return st:peek()
		end, function(on: boolean)
			st:set(on)
		end, true, SHELF_MS)
		-- Slate: T3 Code's motion (Sidebar.motion.ts): its rows' height and
		-- ink together, SHELF_MS on ease-out, the heading staying put.
		f.out = true
		return f
	end
	local function group_fold(key: string): Fold
		local st = opened[key]
		return fold_of(key, function(): boolean
			return st:peek()
		end, function(on: boolean)
			st:set(on)
		end)
	end
	local function section_fold(id: string): Fold
		return fold_of(`sec:{id}`, function(): boolean
			return not folded:peek()[id]
		end, function(on: boolean)
			local f = table.clone(folded:peek())
			f[id] = if on then nil else true
			folded:set(f)
		end)
	end
	-- A group's sessions past its first few: shown ("Show N more") or not.
	local function more_fold(key: string): Fold
		return fold_of(`more:{key}`, function(): boolean
			return expanded:peek()[key] == true
		end, function(on: boolean)
			local e = table.clone(expanded:peek())
			e[key] = if on then true else nil
			expanded:set(e)
		end)
	end
	-- A section folded or opened from outside (the caller's `folded`: on
	-- another device, say), or the empty projects': its fold plays as a
	-- click's would.
	ui.effect(function()
		local f = folded:get()
		for key, fold in folds_by do
			local id = string.match(key, "^sec:(.*)$")
			if id and (fold.h.to == 1) == (f[id] == true) then
				fold_set(fold, not f[id])
			elseif key == "empties" and (fold.h.to == 1) ~= (f[EMPTIES] == true) then
				fold_set(fold, f[EMPTIES] == true)
			end
		end
	end)
	-- A fold as `section` takes one (its title reads it, and a click on it
	-- sets it).
	local function fold_switch(f: () -> Fold, st: State<boolean>): any
		return {
			get = function(): boolean
				return st:get()
			end,
			peek = function(): boolean
				return st:peek()
			end,
			set = function(_, on: boolean)
				fold_set(f(), on)
			end,
		}
	end

	-- A drag's gaps (where it would land, opening; where it would have,
	-- closing), and its own place closing behind it while it's over
	-- somewhere that would take it.
	type Gap = { list: string, index: number, h: number, a: Anim, closing: boolean }
	local drag_zone: Fold? = nil
	local gaps: { Gap } = {}
	local leaving: Anim = still(0)
	local gaps_shape = ui.use_state(0)
	local function gaps_changed()
		gaps_shape:set(gaps_shape:peek() + 1)
	end
	-- Rows sliding to where a drop put them, from where they stood (the
	-- dropped one from where its preview was), by key: each eases its offset
	-- to nothing as the list takes its new shape at once. (`slid` tells the
	-- rows a slide began.)
	local slides: { [string]: Anim } = {}
	local slid = ui.use_state(0)
	local function set_over(o: Over?)
		local cur = over:peek()
		if cur == nil and o == nil then return end
		if cur and o and cur.list == o.list and cur.index == o.index then
			local a, b = cur.pin, o.pin
			if a == b or (a and b and a.key == b.key and a.after == b.after) then return end
		end
		over:set(o)
		local d = drag:peek()
		if not d then
			return
		end
		local keep: Gap? = nil
		for _, g in gaps do
			if o and g.list == o.list and g.index == o.index then
				keep = g
			elseif not g.closing then
				g.closing = true
				local gone = g
				g.a = anim(g.a, 0, DRAG_SLIDE.duration, 0, function()
					if gone.closing then
						local kept: { Gap } = {}
						for _, other in gaps do
							if other ~= gone then
								table.insert(kept, other)
							end
						end
						gaps = kept
						gaps_changed()
					end
				end)
			end
		end
		if o and o.list ~= "regular" and not o.pin then
			if keep then
				keep.closing = false
				keep.a = anim(keep.a, 1, DRAG_SLIDE.duration)
			else
				-- Slate: in Activity, as tall as the row will stand where it
				-- lands: a quiet shelf's slim row, else its card (not the height
				-- it had where it came from).
				local h = d.h
				if act_peek() and not railed() then
					local s = index:peek().by_id[d.id] or index:peek().archived[d.id]
					if SLIM[o.list] then
						h = SLIM_H + list_gap()
					elseif s then
						local into_group = false
						for _, sec in places:peek().sections do
							into_group = into_group or sec.id == o.list
						end
						h = session_h(s, "none", true, nil, into_group) + FEED_ROW_GAP
					end
				end
				table.insert(gaps, { list = o.list, index = o.index, h = h, a = anim(still(0), 1, DRAG_SLIDE.duration), closing = false })
			end
		end
		-- A line marks a mixed pin drop. Keep the source at full height
		-- so the target cannot slide out from under the pointer.
		leaving = anim(leaving, if o and not o.pin then 1 else 0, DRAG_SLIDE.duration)
		gaps_changed()
	end
	-- What a drag brings into the list (Pinned's drop zone while nothing is
	-- pinned, your sections a filter hid) opens from nothing, as a fold
	-- does, and only once the drag has started: zgx measures where the row
	-- was grabbed as it starts, and the preview keeps that point under the
	-- pointer, so the list must be as it was then. (Rows that sprang down by
	-- the zone's height as it started left the preview that far from the
	-- pointer.) A drag that ends before then leaves nothing behind.
	local starting: Drag? = nil
	start_drag = function(d: Drag)
		starting = d
		ui.after(0, function()
			if starting ~= d then
				return
			end
			starting = nil
			gaps = {}
			leaving = still(0)
			drag_zone = {
				key = "drag-zone",
				is_open = function(): boolean
					return true
				end,
				write = function() end,
				-- (Slate: in Activity shut till the drag nears the list's top;
				-- elsewhere open as it starts, as Zeron's.)
				h = if act_peek() then still(0) else anim(still(0), 1, DRAG_SLIDE.duration),
				o = if act_peek() then still(0) else anim(still(0), 1, DRAG_SLIDE.duration),
				present = true,
				together = true,
			};
			(drag_zone :: any).opened = not act_peek()
			hold.frozen = table.clone(hold.grank)
			drag:set(d)
			gaps_changed()
		end)
	end
	end_drag = function()
		starting = nil
		gaps = {}
		drag_zone = nil
		hold.chat_at = nil
		hold.frozen = nil
		hold.gline:set(nil)
		leaving = still(0)
		over:set(nil)
		drag:set(nil)
		drag_y = nil
		gaps_changed()
	end
	-- Slate: a group of yours dragged by its heading: as a chat's drag, the
	-- list as it was till the drag has started (then its place to pin there,
	-- shut till it nears the list's top), its block let go of where it
	-- lands (`gover`, `gdrop`).
	hold.gstart = function(id: string)
		hold.gpend = id
		ui.after(0, function()
			if hold.gpend ~= id then
				return
			end
			hold.gpend = nil
			drag_zone = {
				key = "drag-zone",
				is_open = function(): boolean
					return true
				end,
				write = function() end,
				-- (Slate: in Activity shut till the drag nears the list's top;
				-- elsewhere open as it starts, as Zeron's.)
				h = if act_peek() then still(0) else anim(still(0), 1, DRAG_SLIDE.duration),
				o = if act_peek() then still(0) else anim(still(0), 1, DRAG_SLIDE.duration),
				present = true,
				together = true,
			};
			(drag_zone :: any).opened = not act_peek()
			hold.frozen = table.clone(hold.grank)
			hold.gdrag:set(id)
			gaps_changed()
		end)
	end
	-- Slate: the place to pin opening as a drag comes near the list's top,
	-- and shutting as it goes back down past it, so a drag anywhere else
	-- isn't met by it.
	-- (A group's rail: the accent's while a dragged chat would join it.)
	hold.rail_ink = function(group: string?): string
		local o = over:get()
		return if group ~= nil and o ~= nil and o.list == group and drag:get() ~= nil then "$accent" else "$border.strong"
	end
	-- Slate: with Order Custom, every chat and group in the list kept where
	-- it stands as one is first moved (new chats coming in over them, newest
	-- first, as T3's unarranged threads do).
	hold.snapshot = function()
		local chats = table.clone(CHAT_AT:peek())
		local metas = table.clone(GROUP_META:peek())
		local changed = false
		for key, r in hold.frozen or hold.grank do
			local cid = string.match(key, "^s:(.+)$")
			local gid = string.match(key, "^agroup:(.+)$")
			if cid and chats[cid] ~= r then
				chats[cid] = r
				changed = true
			elseif gid and (metas[gid] == nil or (metas[gid].at ~= r and metas[gid].pin == nil)) then
				metas[gid] = { at = r, since = os.time() }
				changed = true
			end
		end
		if changed then
			CHAT_AT:set(chats)
			GROUP_META:set(metas)
		end
	end
	-- Slate: what a drop where it's held would do, for the lifted card's
	-- badge (T3's drop verb): its word, and its tone ("accent", "danger",
	-- "quiet": where it's held keeps nothing).
	hold.verb = function(): (string?, string?)
		local custom = GROUP_ORDER:get() == "custom"
		local gid = hold.gdrag:get()
		if gid then
			local l = hold.gland:get()
			if not l then
				return nil, nil
			end
			local pinned = (GROUP_META:peek()[gid] or {}).pin ~= nil
			if l.pin then
				return if pinned then "Move" else "Pin", "accent"
			end
			if pinned then
				return "Unpin", "accent"
			end
			return if custom then "Move" else "Sorted by recent", if custom then "accent" else "quiet"
		end
		local d = drag:get()
		local o = over:get()
		if not d or not o then
			return nil, nil
		end
		if o.list == "pinned" then
			return if d.list == "pinned" then "Move" else "Pin", "accent"
		elseif o.list == "archived" then
			return "Archive", "danger"
		elseif o.list == "regular" then
			hold.gline:get()
			if d.list == "pinned" then
				return "Unpin", "accent"
			end
			for _, sec in places:peek().sections do
				if sec.id == d.list then
					return "Remove from group", "accent"
				end
			end
			if custom then
				return if hold.chat_at ~= nil then "Move" else nil, "accent"
			end
			return "Sorted by recent", "quiet"
		end
		for _, sec in places:peek().sections do
			if sec.id == o.list then
				if d.list == sec.id then
					return nil, nil
				end
				return `Move to {sec.name}`, "accent"
			end
		end
		return nil, nil
	end
	-- Slate: the lifted card's badge, at its line's end: the drop's word in
	-- its tone, on a tint of it, a hairline round it (T3's drop verb).
	hold.badge = function(): Node
		local function word(): string?
			local w = hold.verb()
			return w
		end
		local function tone(): string
			local _, t = hold.verb()
			return if t == "danger" then "$danger" elseif t == "quiet" then "$text.tertiary" else "$accent"
		end
		return ui.show(function(): boolean
			return word() ~= nil
		end, ui.row {
			class = "drop-verb",
			shrink = 0,
			h = 18,
			px = "$space.1",
			items = "center",
			rounded = "$radius.sm",
			border = 1,
			border_color = tone,
			color = tone,
			ui.text {
				function(): string
					return word() or ""
				end,
				literal = true,
				text_size = "$font.size.xs",
				weight = "$font.weight.medium",
				color = tone,
			},
		})
	end
	hold.near_top = function(cy: number)
		if not drag_zone or not act_peek() then
			return
		end
		local z = drag_zone :: any
		local near = cy < (if z.opened then PIN_DROP + FEED_ROW_GAP + PIN_LEAVE else PIN_NEAR)
		if near ~= z.opened then
			z.opened = near
			z.h = anim(z.h, if near then 1 else 0, DRAG_SLIDE.duration)
			z.o = anim(z.o, if near then 1 else 0, DRAG_SLIDE.duration)
			gaps_changed()
		end
	end
	hold.gend = function()
		hold.gpend = nil
		hold.land = nil
		hold.frozen = nil
		hold.gland:set(nil)
		over:set(nil)
		drag_zone = nil
		drag_y = nil
		ui.batch(function()
			hold.gline:set(nil)
			hold.gdrag:set(nil)
		end)
		gaps_changed()
	end

	-- The list's rows, in order: what each is, its key (rows follow their
	-- keys; a key says what a row shows that can't change in place, so a
	-- title whose count changes is built again), the place a drop on it
	-- goes to ("pinned", a section's id, or "regular": back to its group),
	-- the folds it sits in, and its height before them (with the gap after
	-- it). A session's `index` is its place among its list's rows (the one
	-- dragged left out).
	type Item = {
		kind: string,
		key: string,
		place: string,
		chain: { Fold },
		base: () -> number,
		s: Session?,
		by: Organize?,
		list: string?,
		index: number?,
		last: boolean?,
		trunk: (() -> number)?,
		g: Group?,
		sec: Section?,
		n: number?,
		title: string?,
		text: string?,
		fold: (() -> Fold)?,
		open: State<boolean>?,
		gap: Gap?,
		-- A row arriving (0 to 1) or leaving (1 to 0, kept in the list as it
		-- was, `leaving`, until it's gone): its height and ink.
		grow: Anim?,
		leaving: boolean?,
		-- Outer groups' trunks running on past it (two levels of groups).
		through: (() -> { number })?,
		-- A pager's own key, where it isn't its group's sessions' (an outer
		-- group's inner groups: `{key}/groups`).
		pkey: string?,
		-- The empty projects' row: the projects (their tiles stack on it).
		gs: { Group }?,
		-- Slate: a session on one of Activity's quiet shelves, T3 Code's slim
		-- row (keyed `slim:`, not `s:`).
		slim: boolean?,
		-- Slate: a chat in one of your groups in Activity's list (its card a
		-- step in, on its group's rail), and a group's heading's chats.
		grouped: boolean?,
		members: { Session }?,
		shelf: boolean?,
		-- Slate: how many more a press of "Show N more" shows.
		step: number?,
	}
	type Shape = { items: { Item }, at: { [string]: number }, counts: { [string]: number } }
	-- Slate: the rank a chat under way holds in Activity's list while it
	-- stays in place (`working_shelf` off), by its id. Made afresh each
	-- build from the last one's, so only chats still under way in Activity's
	-- list keep theirs (another view, or gone, and it's let go).
	local held_rank: { [string]: number } = {}
	-- (On its own, so the list isn't built again with every word the account
	-- has of any chat.)
	hold.open_busy = ui.computed(function(): boolean
		local id = selected:get()
		return id ~= nil and open_under_way(id) == true
	end)
	hold.gone = function(id: string): boolean
		local sessions = account()
		local now = if sessions then sessions.now:peek() else nil
		if not now or now.state ~= "ready" or hold.live(id) then
			return false
		end
		for _, c in now.archived or {} do
			if c.id == id then
				return false
			end
		end
		return true
	end
	local function build_shape(by: Organize, act: boolean?): Shape
		shape:get()
		gaps_shape:get()
		local p = places:get()
		local d = drag:get()
		-- (Slate: a group of yours dragged, the place to pin there too while
		-- none is pinned.)
		local gd = hold.gdrag:get()
		local placed = placed_in(p)
		local items: { Item } = {}
		local counts: { [string]: number } = {}
		local gap_after = list_gap()
		-- (Slate: the Activity view's rows are its cards, their own height.)
		local feed = act == true and not railed()
		local on_shelf = false
		local function add(it: Item)
			it.shelf = on_shelf
			table.insert(items, it)
		end
		local function gap_rows(list: string, index: number, chain: { Fold }, place: string)
			for _, g in gaps do
				if g.list == list and g.index == index then
					add({ kind = "gap", key = `gap:{list}:{index}`, place = place, chain = chain, gap = g, base = function(): number
						return 0
					end })
				end
			end
		end
		-- Whether a session stays in its list with its place folded: it's in a
		-- state (its corner a glyph), and folded places keep
		-- those (`keep_active`).
		local keep = keep_active:get()
		-- (The session open shows in its group however far down it is.)
		local open_id = selected:get()
		local function peeks(s: Session): boolean
			return keep and s.status ~= nil
		end
		-- Each session's folds in a place folding at `f` (inside `outer`): its
		-- own, kept in the list as `f` folds when it peeks; nil, not in the
		-- list now (folded away).
		local function folding(outer: { Fold }, f: Fold): (s: Session) -> { Fold }?
			local inside = table.clone(outer)
			table.insert(inside, f)
			return function(s: Session): { Fold }?
				if peeks(s) then
					return outer
				end
				return if f.present then inside else nil
			end
		end
		-- A list's sessions (`list` its key, `place` where a drop on them
		-- goes), with the gaps among them. `chain_of`: a session's folds (nil,
		-- not in the list now), else `chain`'s. `tail`: a row follows them on
		-- their trunk (a group's "Show N more"), so none ends it.
		local function sessions_rows(
			list: string,
			all: { Session },
			row_by: Organize,
			chain: { Fold },
			place: string,
			trunk: (() -> number)?,
			chain_of: ((s: Session) -> { Fold }?)?,
			tail: boolean?,
			grouped: boolean?
		)
			local sessions: { Session } = {}
			local chains: { [string]: { Fold } } = {}
			for _, s in all do
				local c = if chain_of then chain_of(s) else chain
				if c then
					table.insert(sessions, s)
					chains[s.id] = c
				end
			end
			local j = 0
			-- (Its own local: the captured one isn't narrowed in here.)
			local moving = d
			-- (Slate: Activity's Asleep, Earlier and Archived, slim rows.)
			local slim = feed and SLIM[list] == true
			for i, s in sessions do
				local dragged = moving ~= nil and moving.id == s.id
				if not dragged then
					j += 1
					-- (Slate: a group's chats stand by rank, not by where one
					-- is let go: no gap opens among them.)
					if not grouped then
						gap_rows(list, j, chain, place)
					end
				end
				add({
					kind = "session",
					-- (By the session alone: moved to another list, a row is the
					-- same node, as it slides from where it was let go. Slate: a
					-- slim row's its own, made again as a card becomes one.)
					key = if slim then `slim:{s.id}` elseif grouped then `g:{s.id}` else `s:{s.id}`,
					slim = slim,
					grouped = grouped,
					place = place,
					chain = chains[s.id],
					s = s,
					by = row_by,
					list = list,
					index = if dragged then j + 1 else j,
					last = i == #sessions and not tail,
					trunk = trunk,
					base = function(): number
						return session_h(s, row_by, feed, slim, grouped) + (if feed and not slim then FEED_ROW_GAP else gap_after)
					end,
				})
			end
			if not grouped then
				gap_rows(list, j + 1, chain, place)
			end
			counts[list] = j
		end
		local function title_h(): number
			return TITLE + gap_after
		end
		local function room(chain: { Fold }, place: string, key: string)
			add({ kind = "room", key = `room:{key}`, place = place, chain = chain, base = function(): number
				return (ui.theme.get("zeron.space.hair") :: number?) or 2
			end })
		end
		local function drop_row(chain: { Fold }, place: string, text: string)
			add({ kind = "drop", key = `drop:{place}`, place = place, chain = chain, text = text, base = function(): number
				return 40 + gap_after
			end })
		end

		-- The list's rows as they're laid out (every place's added).
		local function finish(): Shape
			-- A place folding or unfolding moves only the rows that can show:
			-- those past a list's height into it stand in as one row, so the
			-- list (whose rows all shrink together) never finds a thousand tiny
			-- ones in view and builds them all.
			local t = clock:peek()
			-- (As the list stands now, not followed: every frame of the
			-- sidebar's edge dragged or the window resized would build this
			-- again, for every row. Slate: its height as its resize said it,
			-- not its ref's box, which would settle the layout mid-update.)
			local view = hold.view_h:peek() + 2 * SLOT
			if view < 600 then
				view = 600
			end
			local seen: { [Fold]: boolean } = {}
			for _, it in items do
				for _, f in it.chain do
					seen[f] = true
				end
			end
			for f in seen do
				if t < f.h.at + f.h.delay + f.h.dur then
					local kept: { Item } = {}
					local run, inside, rest, rest_chain, rest_place = 0, false, 0, nil :: { Fold }?, nil :: string?
					-- (Slate: standing in for a group's chats, it's the group's.)
					local rest_grouped: boolean? = nil
					-- (A row not of `f` among them ends a run of them, and more
					-- may follow it: a session in a state, kept as its place
					-- folds. Each run stands in as a row of its own: its own
					-- key, its own height. The count leads the key: a fold's key
					-- can end in a name of the person's, like `device:mac:2`,
					-- but never starts with a digit.)
					local spans = 0
					local function stand_in()
						spans += 1
						local h = rest
						table.insert(kept, { kind = "rest", key = if spans == 1 then `rest:{f.key}` else `rest:{spans}:{f.key}`, place = rest_place :: string, chain = rest_chain :: { Fold }, grouped = rest_grouped, base = function(): number
							return h
						end })
						inside, rest, rest_chain, rest_place, rest_grouped = false, 0, nil, nil, nil
					end
					for _, it in items do
						local holds = table.find(it.chain, f) ~= nil
						if holds and run >= view then
							rest += it.base()
							if not rest_chain then
								local upto: { Fold } = {}
								for _, c in it.chain do
									table.insert(upto, c)
									if c == f then
										break
									end
								end
								rest_chain = upto
								rest_place = it.place
								rest_grouped = it.grouped
							end
							inside = true
						else
							if inside and not holds then
								stand_in()
							end
							if holds then
								run += it.base()
							end
							table.insert(kept, it)
						end
					end
					if inside then
						stand_in()
					end
					items = kept
				end
			end
			local at: { [string]: number } = {}
			for i, it in items do
				at[it.key] = i
			end
			return { items = items, at = at, counts = counts }
		end

		-- Pinned: while it has any, or while a session is dragged (to be
		-- pinned there).
		local pins = sessions_of(p.pinned)
		-- (A place there for the drag alone opens with its zone.)
		local function zoned(chain: { Fold }, for_drag: boolean): { Fold }
			if for_drag and drag_zone then
				local out = { drag_zone :: Fold }
				for _, f in chain do
					table.insert(out, f)
				end
				return out
			end
			return chain
		end
		-- Slate: Activity's pinned (its cards, `feed`) as T3 Code's: no
		-- heading, no fold, no rule or room after them, only their cards at
		-- the list's top, the next card a card's gap under the last, each
		-- marked by its pin (Sidebar.tsx's pinned-header and pinned-divider
		-- are SidebarListMarkers' SidebarDragBoundary: 0 tall, a label shown
		-- only while a thread is dragged). Dragged with none pinned yet, the
		-- place to pin it opens as in every view.
		local gm = GROUP_META:get()
		local pinned_sec: { [string]: boolean } = {}
		for _, sec in p.sections do
			if feed and gm[sec.id] and gm[sec.id].pin then
				pinned_sec[sec.id] = true
			end
		end
		if feed then
			-- Slate: a chat or group not pinned being dragged, the place to
			-- pin at the list's top, over any pinned, as T3's pinned boundary
			-- shows while a thread is dragged: opening as the drag starts, lit
			-- while it's over it (a drop there, the first pinned).
			if (d ~= nil and d.list ~= "pinned") or (gd ~= nil and not pinned_sec[gd]) then
				add({ kind = "pindrop", key = "drop:pinned", place = "pinned", chain = zoned({}, true), base = function(): number
					return PIN_DROP + FEED_ROW_GAP
				end })
			end
			if #pins > 0 then
				sessions_rows("pinned", pins, "none", {}, "pinned")
			end
		elseif #pins > 0 or d ~= nil or (gd ~= nil and next(pinned_sec) == nil) then
			local f = pinned_fold()
			local for_drag = #pins == 0
			add({ kind = "title", key = "title:pinned", place = "pinned", chain = zoned({}, for_drag), title = "ds.sidebar.pinned", n = #pins, fold = pinned_fold, open = pins_open, base = title_h })
			sessions_rows("pinned", pins, "none", { f }, "pinned", nil, folding({}, f))
			if f.present then
				if #pins == 0 then
					drop_row(zoned({ f }, for_drag), "pinned", "ds.sidebar.drop_to_pin")
				end
				room(zoned({ f }, for_drag), "pinned", "pinned")
			end
		end
		-- Pinned folders stay together with their chats. In Recent they
		-- follow individual pins. In Custom each has its own slot (a
		-- shelf's too, archived ones aside: pinned, it's always there),
		-- newest first, as the list's groups stand.
		if next(pinned_sec) ~= nil then
			local pg: { Section } = {}
			for _, sec in p.sections do
				if pinned_sec[sec.id] then
					table.insert(pg, sec)
				end
			end
			table.sort(pg, function(a: Section, b: Section): boolean
				return (gm[a.id].pin :: number) < (gm[b.id].pin :: number)
			end)
			local by_id = index:get().by_id
			for _, sec in pg do
				local own: { Session } = {}
				for _, sid in sec.sessions do
					local s = by_id[sid]
					if s and placed[sid] == sec.id then
						table.insert(own, s)
					end
				end
				table.sort(own, function(a: Session, b: Session): boolean
					local x, y = a.rank or 0, b.rank or 0
					if x ~= y then
						return x > y
					end
					return a.id < b.id
				end)
				if #own > 0 or #sec.sessions == 0 then
					local gf = section_fold(sec.id)
					add({ kind = "agroup", key = `agroup:{sec.id}`, place = sec.id, chain = {}, sec = sec, n = #own, members = own, base = function(): number
						return GROUP_HEAD + FEED_ROW_GAP
					end })
					sessions_rows(sec.id, own, "none", { gf }, sec.id, nil, function(s: Session): { Fold }?
						if s.id == open_id then
							return {}
						end
						return if gf.present then { gf } else nil
					end, nil, true)
				end
			end
		end
		if feed and GROUP_ORDER:get() == "custom" and (#pins > 0 or next(pinned_sec)) then
			-- Reorder whole blocks before building the row index and keyboard
			-- order. A folded group's selected child travels with its heading.
			local blocks: { [string]: { Item } } = {}
			local mixed: { Item } = {}
			for _, it in items do
				if it.kind == "pindrop" then
					table.insert(mixed, it)
				else
					local key = if it.grouped then `agroup:{it.place}` else it.key
					blocks[key] = blocks[key] or {}
					table.insert(blocks[key], it)
				end
			end
			for _, key in pin_layout(p, gm, PIN_LAYOUT:get()) do
				if blocks[key] then
					for _, it in blocks[key] do table.insert(mixed, it) end
				end
			end
			items = mixed
		end
		-- The Activity view: one list (every session not pinned, the one back
		-- last first), then its shelves at the list's foot, each folded until
		-- opened: Working, Asleep, Earlier, Archived. No sections, no groups.
		local was_held, was_shown = held_rank, hold.shown_rank
		held_rank, hold.shown_rank = {}, {}
		if act then
			local list: { Session } = {}
			local shelved: { [string]: { Session } } = { working = {}, asleep = {}, settled = {} }
			-- Slate: settled, as T3 Code settles a thread on its own: nothing
			-- under way or waiting on you (no state), and its pull request merged
			-- or closed, or nothing new for a week. (The time as the list is
			-- built, not followed: one crossing the week moves with the list's
			-- next change.)
			local now_t = os.time()
			local enabled = Earlier.enabled:get()
			local restored = Earlier.restored:get()
			-- (The one open stays where it was as it opened, `hold.open_in`:
			-- in the list, it never settles out from under you as you read it;
			-- picked idle in Earlier, it stays until it next sets to work.)
			if hold.open_in and hold.open_in.id ~= open_id then
				hold.open_in = nil
			end
			if open_id then
				local row = index:get().by_id[open_id]
				if (row and row.status ~= nil) or hold.open_busy:get() then
					hold.open_in = { id = open_id, settled = false }
				end
			end
			local function settled(s: Session): boolean
				local back = restored[s.id]
				if not enabled or (back and now_t - back < Earlier.delay) then
					if s.id == open_id then hold.open_in = { id = s.id, settled = false } end
					return false
				end
				local pr = s.pr
				local natural = s.status == nil
					and ((pr ~= nil and (pr.state == "merged" or pr.state == "closed")) or (type(s.time) == "number" and now_t - s.time >= Earlier.delay))
				if s.id ~= open_id then
					return natural
				end
				local o = hold.open_in
				if not o then
					o = { id = s.id, settled = natural }
					hold.open_in = o
				end
				-- (Set to work, it leaves Earlier as any does.)
				return s.status == nil and (o :: { id: string, settled: boolean }).settled
			end
			-- Slate: Zeron's Working preference, off by default here. On, chats
			-- under way fold into Working unless asleep.
			local gather = working_pref():get()
			local function shelf_of(s: Session): string?
				if s.shelf == "asleep" then
					return "asleep"
				end
				-- Keep the open chat under its folder through the first send.
				-- Other running chats still follow the Working preference.
				if s.id == open_id and placed[s.id] ~= nil then
					return nil
				end
				if gather and s.status ~= nil and UNDER_WAY[s.status] then
					return "working"
				end
				return if s.shelf == "working" then nil else s.shelf
			end
			-- Slate: staying in place, a chat under way keeps the place it had as
			-- it set to work (its rank then), not climbing to the top with each
			-- move it makes; done, or asking for you, it takes its own again
			-- (the top, as it came back). (`held`, kept between builds.)
			local function rank_of(s: Session): number
				if s.status == nil or not UNDER_WAY[s.status] then
					return if s.shelf == "asleep" then s.rank or 0 else math.max(s.rank or 0, restored[s.id] or 0)
				end
				-- (Asleep keeps Zeron's own order, soonest awake first.)
				if gather or s.shelf == "asleep" then
					return s.rank or 0
				end
				local r = was_held[s.id] or was_shown[s.id] or s.rank or 0
				held_rank[s.id] = r
				return r
			end
			local ranks: { [string]: number } = {}
			-- (Slate: a chat pinned or grouped since, from its menu or a key,
			-- its old place in the list let go, after the build; one deleted,
			-- too.)
			local stale: { string } = {}
			for cid in CHAT_AT:get() do
				if placed[cid] ~= nil or (index:get().by_id[cid] == nil and hold.gone(cid)) then
					table.insert(stale, cid)
				end
			end
			if #stale > 0 then
				ui.after(0, function()
					for _, cid in stale do
						chat_at_set(cid, nil)
					end
				end)
			end
			for _, s in index:get().everything do
				ranks[s.id] = rank_of(s)
				if placed[s.id] == "pinned" or pinned_sec[placed[s.id] or ""] then
					continue
				end
				local sh = shelf_of(s)
				local on = if sh then shelved[sh] elseif settled(s) then shelved.settled else nil
				if on == nil and (s.status == nil or not UNDER_WAY[s.status]) then
					hold.shown_rank[s.id] = ranks[s.id]
				end
				table.insert(on or list, s)
			end
			Earlier.folded = {}
			for _, s in shelved.settled do
				Earlier.folded[s.id] = true
			end
			local function ranked(all: { Session }): { Session }
				table.sort(all, function(a: Session, b: Session): boolean
					local x, y = ranks[a.id] or 0, ranks[b.id] or 0
					if x ~= y then
						return x > y
					end
					return a.id < b.id
				end)
				return all
			end
			-- Slate: no "Activity" heading over it (the list is the view); with
			-- nothing to fold it, it stays open.
			local lf = activity_fold()
			if not lf.present then
				ui.after(0, function()
					if not lf.present then
						fold_set(lf, true)
					end
				end)
			end
			if lf.present then
				-- Slate: your sections, as T3 Code's thread groups: in the one
				-- list, each a block where its newest chat would stand (its
				-- heading, then its chats, newest first, a step in), folding
				-- under its heading; the chats of none in runs between.
				-- (Pinned, a group's chats are Pinned's; on a shelf, the
				-- shelf's: the block holds the rest.)
				local sec_by: { [string]: Section } = {}
				for _, sec in p.sections do
					sec_by[sec.id] = sec
				end
				local all = ranked(list)
				local members: { [string]: { Session } } = {}
				for _, s in all do
					local sec = sec_by[placed[s.id] or ""]
					if sec then
						members[sec.id] = members[sec.id] or {}
						table.insert(members[sec.id], s)
					end
				end
				local run: { Session } = {}
				local runs = 0
				local function flush()
					if #run > 0 then
						runs += 1
						sessions_rows(if runs == 1 then "activity" else `activity:{runs}`, run, "none", { lf }, "regular")
						run = {}
					end
				end
				-- Slate: each group where its newest chat would stand, or, moved
				-- (GROUP_META's `at`), at the rank it was let go at, till one of
				-- its chats moves again; the list's chats and groups in rank
				-- order, each block's rank kept for a group's drag to land by.
				type Block = { rank: number, n: number, s: Session?, sec: Section? }
				local blocks: { Block } = {}
				local placed_group: { [string]: boolean } = {}
				-- (Each rank a millisecond under the one before it, so chats of
				-- the same second still have room between them for one let go
				-- there, room enough to halve again and again.)
				for i, s in all do
					local sec = sec_by[placed[s.id] or ""]
					local raw = ranks[s.id] or 0
					local frozen = if d ~= nil or gd ~= nil then hold.frozen else nil
					if not sec then
						-- (Slate: with Order Custom, a chat moved where it was put;
						-- while a drag is held, where it stood as it began.)
						local held = if GROUP_ORDER:get() == "custom" then CHAT_AT:get()[s.id] else nil
						local r = held or (raw - i * 1e-3)
						if frozen and frozen[`s:{s.id}`] then
							r = frozen[`s:{s.id}`]
						end
						table.insert(blocks, { rank = r, n = i, s = s })
					elseif not placed_group[sec.id] then
						placed_group[sec.id] = true
						local r = raw - i * 1e-3
						local m = gm[sec.id]
						-- (With Order Custom, a group moved where it was put.)
						if m and m.at and GROUP_ORDER:get() == "custom" then
							r = m.at
						end
						if frozen and frozen[`agroup:{sec.id}`] then
							r = frozen[`agroup:{sec.id}`]
						end
						table.insert(blocks, { rank = r, n = i, sec = sec })
					end
				end
				-- A newly created folder has no chat to supply its rank yet.
				-- Keep empty folders above regular chats until filled or moved.
				-- A folder whose chats are on a shelf is not empty.
				local top = 0
				for _, block in blocks do
					top = math.max(top, block.rank)
				end
				for i, sec in p.sections do
					if #sec.sessions == 0 and not pinned_sec[sec.id] then
						local meta = gm[sec.id]
						local custom = if meta and GROUP_ORDER:get() == "custom" then meta.at else nil
						local frozen = if d or gd then hold.frozen else nil
						local rank = (frozen and frozen[`agroup:{sec.id}`]) or custom or (top + #p.sections - i + 1)
						members[sec.id] = {}
						table.insert(blocks, { rank = rank, n = #all + i, sec = sec })
					end
				end
				table.sort(blocks, function(a: Block, b: Block): boolean
					if a.rank ~= b.rank then
						return a.rank > b.rank
					end
					return a.n < b.n
				end)
				hold.grank = {}
				-- Repeated midpoint drops can exhaust the precision of a timestamp.
				-- Space the sorted drag targets before finding a midpoint. Only a
				-- committed custom drop saves the adjusted ranks via snapshot().
				local previous = math.huge
				for _, b in blocks do
					if previous - b.rank < 1e-5 then
						b.rank = previous - 1e-3
					end
					previous = b.rank
					local sec = b.sec
					if b.s then
						hold.grank[`s:{b.s.id}`] = b.rank
						table.insert(run, b.s)
					elseif sec then
						hold.grank[`agroup:{sec.id}`] = b.rank
						flush()
						local own = members[sec.id]
						local gf = section_fold(sec.id)
						add({ kind = "agroup", key = `agroup:{sec.id}`, place = sec.id, chain = { lf }, sec = sec, n = #own, members = own, base = function(): number
							return GROUP_HEAD + FEED_ROW_GAP
						end })
						-- (The one open shows though its group is folded, as T3's
						-- reveals it, the fold kept as you left it.)
						-- (Folded once its fold has played, the rest out of the list.)
						sessions_rows(sec.id, own, "none", { lf, gf }, sec.id, nil, function(s: Session): { Fold }?
							if s.id == open_id then
								return { lf }
							end
							return if gf.present then { lf, gf } else nil
						end, nil, true)
					end
				end
				flush()
			end
			-- Slate: Earlier's and Archived's rows, the list's own (slim rows),
			-- as T3 Code's Settled lists them: a preview, then a
			-- "Show N more" adding SHELF_MORE (N as T3 says it: the next page,
			-- or what's left), the list scrolling on past them as it does for
			-- everything else.
			-- (The one open, further down than that, after them, one fewer
			-- left to show: T3's `routeSettled`, deriveThreadListShelves.)
			local function paged(key: string, all: { Session }, f: Fold, place: string)
				local n = math.min(#all, shelf_shown[f.key]:get())
				local rows = { table.unpack(all, 1, n) }
				local step = SHELF_MORE
				if open_id then
					for i = n + 1, #all do
						if all[i].id == open_id then
							table.insert(rows, all[i])
							-- (In the next page, that page is one longer.)
							if i <= n + SHELF_MORE + 1 then
								step += 1
							end
							break
						end
					end
				end
				sessions_rows(key, rows, "none", { f }, place)
				if #all > #rows then
					add({ kind = "more", key = `more:{key}`, place = place, chain = { f }, n = math.min(#all - #rows, SHELF_MORE), step = step, base = function(): number
						return (if feed then SLIM_H else SLOT) + gap_after
					end })
				end
			end
			local shelves = {
				{ key = "working", title = "ds.sidebar.working", sessions = ranked(shelved.working) },
				{ key = "asleep", title = "ds.sidebar.asleep", sessions = ranked(shelved.asleep) },
				-- (Slate: T3's Settled, under the archive's own word for older.)
				{ key = "settled", title = "settings.archived.group.earlier", sessions = ranked(shelved.settled) },
			}
			local stored: { Session } = if props.archived and (not details.archived or details.archived:get())
				then follow(props.archived, {} :: { Session })
				else {}
			-- Leave a gap between active cards and the first section, even
			-- when both share a full scrolling list.
			if feed and #shelved.working + #shelved.asleep + #shelved.settled + #stored > 0 then
				add({ kind = "spacer", key = "spacer", place = "regular", chain = {}, base = function(): number
					return (ui.theme.get("space.3") :: number?) or 12
				end })
			end
			-- Status shelves are computed from the chats. A drop here cannot
			-- change that status and must leave the chat in its folder.
			on_shelf = true
			for _, one in shelves do
				if #one.sessions > 0 then
					local key = one.key
					local f = shelf_fold(key)
					add({ kind = "title", key = `title:{key}`, place = "regular", chain = {}, title = one.title, n = #one.sessions, fold = function(): Fold
						return shelf_fold(key)
					end, open = shelf_open(key), base = title_h })
					if f.present then
						-- (Slate: Earlier, paged; the rest, all their rows.)
						if key == "settled" then
							paged(key, one.sessions, f, "regular")
						else
							sessions_rows(key, one.sessions, "none", { f }, "regular")
						end
					end
				end
			end
			-- Archived: paged, as Earlier is.
			if #stored > 0 then
				local af = shelf_fold("archived")
				add({ kind = "title", key = "title:archived", place = "archived", chain = {}, title = "ds.sidebar.archived", n = #stored, fold = function(): Fold
					return shelf_fold("archived")
				end, open = shelf_open("archived"), base = title_h })
				if af.present then
					paged("archived", stored, af, "archived")
				end
			end
			return finish()
		end
		-- Your sections.
		local narrow = props.narrowed ~= nil and props.narrowed()
		for _, sec in p.sections do
			local own = sessions_of(sec.sessions)
			-- (Narrowed to none of its sessions: no place for it, but while a
			-- session is dragged, which may go there.)
			if narrow and #own == 0 and d == nil then
				continue
			end
			local for_drag = narrow and #own == 0
			local f = section_fold(sec.id)
			add({ kind = "own", key = `own:{sec.id}`, place = sec.id, chain = zoned({}, for_drag), sec = sec, n = #own, base = title_h })
			sessions_rows(sec.id, own, "none", { f }, sec.id, nil, folding({}, f))
			if f.present then
				if #own == 0 then
					drop_row(zoned({ f }, for_drag), sec.id, "ds.sidebar.drop_sessions")
				else
					room({ f }, sec.id, sec.id)
				end
			end
		end
		-- The groups.
		local all_groups = groups_of(by, placed)
		-- (Projects with none but archived sessions: after the rest, in a
		-- fold of their own; or, not shown, nowhere.)
		local gs: { Group } = {}
		local empties: { Group } = {}
		local show_empties = empties_shown()
		for _, g in all_groups do
			if g.unused and not show_empties then
				continue
			end
			if not g.empty then
				table.insert(gs, g)
			elseif show_empties then
				table.insert(empties, g)
			end
		end
		local gf = groups_fold()
		-- Slate: no heading over them. Grouped, the groups are the top level
		-- themselves (each project, and Ungrouped, a heading of its own);
		-- as one list ("none"), its chats sit under the actions, no
		-- "Sessions" over them.
		if not gf.present then
			-- (Folded away under the old title: open again, nothing to fold it.)
			ui.after(0, function()
				if not gf.present then
					fold_set(gf, true)
				end
			end)
		end
		if gf.present then
			-- A group's header, then what's under it: its sessions (its first
			-- few, then "Show N more"), or with two levels on, its inner
			-- groups', each indented a step, on its trunk. `chain`: the
			-- header's folds; `only_peeks`: its group folded away above it,
			-- only those in a state (and their groups) still listed;
			-- `outer`: the trunk it hangs off (an inner group's).
			local base = { gf }
			local function emit_group(g: Group, chain: { Fold }, only_peeks: boolean, outer: (() -> number)?)
				local f = group_fold(g.key)
				add({ kind = "group", key = `group:{g.key}`, place = "regular", chain = chain, g = g, trunk = outer, base = function(): number
					return GROUP_SPACE + SLOT + gap_after
				end })
				-- Its own trunk: down from its tile's middle, past its indent.
				local function trunk(): number
					local from = if outer then outer() + SessionRow.BEND + SessionRow.REACH else 0
					return from + (if g.shows_tile == nil or g.shows_tile() then SLOT / 2 else 12.5)
				end
				local inside = table.clone(chain)
				table.insert(inside, f)
				local open_now = f.present and not only_peeks
				if g.children then
					-- Its inner groups: listed while it's open; folded, those
					-- holding a session in a state (while folds keep them).
					-- Paged as sessions are: its first few inner groups (the most
					-- recently active), then "Show N more" (the rest folded under
					-- it, `more_fold` of `{key}/groups`); those holding a session
					-- in a state, and the one holding the session open, showing
					-- past them.
					local spans: { { from: number, to: number } } = {}
					local within: { [Group]: boolean } = {}
					local past = 0
					local peeking: { [Group]: boolean } = {}
					for i, c in g.children do
						local holds_open = false
						for _, sess in listed(c.sessions) do
							if peeks(sess) then
								peeking[c] = true
							end
							if sess.id == open_id then
								holds_open = true
							end
						end
						if i <= GROUP_FIRST or holds_open or peeking[c] then
							within[c] = true
						else
							past += 1
						end
					end
					local pkey = `{g.key}/groups`
					local xf = if past > 0 then more_fold(pkey) else nil
					local paged = past > 0 and open_now
					local more_chain = table.clone(inside)
					if xf then
						table.insert(more_chain, xf)
					end
					for _, c in g.children do
						if open_now and within[c] then
							local from = #items + 1
							emit_group(c, inside, false, trunk)
							table.insert(spans, { from = from, to = #items })
						elseif open_now and xf and xf.present then
							local from = #items + 1
							emit_group(c, more_chain, false, trunk)
							table.insert(spans, { from = from, to = #items })
						elseif not open_now and peeking[c] then
							local from = #items + 1
							emit_group(c, base, true, trunk)
							table.insert(spans, { from = from, to = #items })
						end
					end
					if paged then
						add({ kind = "pager", key = `more:{pkey}`, pkey = pkey, place = "regular", chain = inside, g = g, n = past, trunk = trunk, last = true, base = function(): number
							return SLOT + gap_after
						end })
					end
					-- Its trunk ends at its last inner group's header (or its
					-- pager, after them all); it runs on past every other inner
					-- group's rows.
					for i, span in spans do
						local head = items[span.from]
						local final = i == #spans and not paged
						head.last = final
						if not final then
							for j = span.from + 1, span.to do
								local it = items[j]
								local was = it.through
								it.through = function(): { number }
									local out = if was then table.clone(was()) else {}
									table.insert(out, trunk())
									return out
								end
							end
						end
					end
					return
				end
				-- Its first few, then "Show N more" (the rest folded under it,
				-- `more_fold`); the session open, and those that peek, showing
				-- past them wherever they stand.
				local all = listed(g.sessions)
				local within: { [string]: boolean } = {}
				local past = 0
				for i, sess in all do
					if i <= GROUP_FIRST or sess.id == open_id or peeks(sess) then
						within[sess.id] = true
					else
						past += 1
					end
				end
				local xf = if past > 0 then more_fold(g.key) else nil
				local paged = past > 0 and open_now
				local shown = folding(base, f)
				sessions_rows(g.key, all, by, inside, "regular", trunk, function(sess: Session): { Fold }?
					local c = shown(sess)
					-- (Folded away above it: only those in a state.)
					if only_peeks and not peeks(sess) then
						return nil
					end
					if c ~= nil and c ~= base then
						-- (Its own fold, under its outer groups' folds.)
						c = inside
					end
					if c == nil or within[sess.id] then
						return c
					end
					if xf and xf.present then
						local more = table.clone(c)
						table.insert(more, xf)
						return more
					end
					return nil
				end, paged)
				if paged then
					add({ kind = "pager", key = `more:{g.key}`, place = "regular", chain = inside, g = g, n = past, trunk = trunk, last = true, base = function(): number
						return SLOT + gap_after
					end })
				end
			end
			for _, g in gs do
				if by == "none" then
					sessions_rows(g.key, listed(g.sessions), by, base, "regular")
				else
					emit_group(g, base, false, nil)
				end
			end
			-- The empty projects: one row saying how many, its chevron
			-- opening them under it, each a project's header as any other
			-- (its new chat, its menu); closed, none of them in the list.
			if #empties > 0 then
				local ef = empties_fold()
				add({ kind = "empties", key = "empties", place = "regular", chain = base, n = #empties, gs = empties, base = function(): number
					return TITLE + gap_after
				end })
				if ef.present then
					local inner = { gf, ef }
					for _, g in empties do
						emit_group(g, inner, false, nil)
					end
				end
			end
		end
		-- The Archived shelf, last, while it's shown and has any: its first
		-- few, and a row for more.
		local shelf: { Session } = if props.archived and details.archived and details.archived:get()
			then follow(props.archived, {} :: { Session })
			else {}
		if #shelf > 0 then
			local af = archived_fold()
			add({ kind = "title", key = "title:archived", place = "archived", chain = {}, title = "ds.sidebar.archived", n = #shelf, fold = archived_fold, open = archived_open, base = function(): number
				-- Slate: folded, it's the list's last row, over the foot: no
				-- row's gap after it. (Never shorter than its heading, which
				-- stands TITLE tall: a shorter slot cut off its wash under the
				-- pointer, and it jumped as it folded and opened.)
				return if archived_fold().present then title_h() else TITLE
			end })
			if af.present then
				local n = math.min(#shelf, shelf_shown.archived:get())
				sessions_rows("archived", { table.unpack(shelf, 1, n) }, "none", { af }, "archived")
				if #shelf > n then
					add({ kind = "more", key = "more:archived", place = "archived", chain = { af }, n = #shelf - n, base = function(): number
						return SLOT + gap_after
					end })
				end
			end
		end
		return finish()
	end

	-- Each row's height now: its own, as its folds have it (a dragged one's
	-- closing as it's held elsewhere; a gap's opening), and their sum.
	local NONE = 0.001
	local function row_ink(it: Item, t: number): number
		local o = if it.grow then value(it.grow, t) else 1
		for _, f in it.chain do
			o *= value(f.o, t)
		end
		return o
	end

	-- What a drag held at window height `y` would land in: walking the rows
	-- as they stand, the one under it says. A session's row: before it or
	-- after it, by which half; a gap: where it is; a place's title: its
	-- first place; its foot (room, or where to drop): its last. Over the
	-- groups, back to its group.
	-- Slate: with Order Custom, where a chat dragged over the list would land:
	-- the list's blocks (each group not pinned, its heading and chats; each
	-- of its own chats; the chat itself left out), before the first whose
	-- middle is under it, at a rank between the two it comes between; its
	-- line in the middle of the room they leave.
	hold.chat_land = function(sh: Shape, heights: { number }, cy: number, chat: string): (number?, number?)
		local gm = GROUP_META:peek()
		type B = { from: number, to: number, rank: number?, tail: number }
		local list: { B } = {}
		-- (Where it stands now, among them: let go there, nothing moves.)
		local own_k: number? = nil
		local cur: B? = nil
		local cur_id: string? = nil
		local top = 0
		for i, it in sh.items do
			local h = heights[i] or 0
			local tail = if it.kind == "session" and not it.slim then FEED_ROW_GAP else 0
			if it.kind == "agroup" then
				local sid = (it.sec :: Section).id
				local b: B = { from = top, to = top + h, rank = hold.grank[it.key], tail = FEED_ROW_GAP }
				cur, cur_id = b, sid
				if not (gm[sid] and gm[sid].pin) then
					table.insert(list, b)
				end
			elseif it.grouped and cur and it.place == cur_id then
				(cur :: B).to = top + h;
				(cur :: B).tail = tail
			elseif it.kind == "session" and it.place == "regular" and hold.grank[it.key] ~= nil then
				cur, cur_id = nil, nil
				if not (it.s and (it.s :: Session).id == chat) then
					table.insert(list, { from = top, to = top + h, rank = hold.grank[it.key], tail = tail })
				else
					own_k = #list + 1
				end
			else
				cur, cur_id = nil, nil
			end
			top += h
		end
		local k = #list + 1
		for j, b in list do
			if cy < (b.from + b.to) / 2 then
				k = j
				break
			end
		end
		if own_k and k == own_k then
			return nil, nil
		end
		local above, below = list[k - 1], list[k]
		local ra, rb = if above then above.rank else nil, if below then below.rank else nil
		local at: number = if ra and rb then (ra + rb) / 2 elseif rb then rb + 1 elseif ra then ra - 1 else os.time()
		local line: number? = nil
		if above and below then
			line = (above.to - above.tail + below.from) / 2
		elseif below then
			line = math.max(1, below.from - FEED_ROW_GAP / 2)
		elseif above then
			line = above.to - above.tail + FEED_ROW_GAP / 2
		end
		return at, line
	end
	local function hover_at(sh: Shape, heights: { number }, top_y: number, y: number)
		local cy = y - top_y + list_offset:peek()
		hold.near_top(cy)
		-- (Slate: with Order Custom, over the list a chat's line shows where
		-- it would go; anywhere else, none.)
		-- (Let go before its drag had quite started, it lands as well.)
		local moving_chat: Drag? = drag:peek() or starting
		local custom_chat = act_peek() and GROUP_ORDER:peek() == "custom" and moving_chat ~= nil
		local function to_list()
			if custom_chat then
				local at, line = hold.chat_land(sh, heights, cy, (moving_chat :: Drag).id)
				if at == nil then
					set_over(nil)
					return
				end
				hold.chat_at = at
				if hold.gline:peek() ~= line then
					hold.gline:set(line)
				end
			end
			set_over({ list = "regular", index = 0 })
		end
		if custom_chat then
			hold.chat_at = nil
			if hold.gline:peek() ~= nil then
				hold.gline:set(nil)
			end
		end
		local top = 0
		local hit: Item? = nil
		local dy, hh = 0, 0
		for i, it in sh.items do
			local h = heights[i] or 0
			if cy < top + h or i == #sh.items then
				hit, dy, hh = it, cy - top, h
				break
			end
			top += h
		end
		if not hit then
			set_over(nil)
			return
		end
		local it = hit :: Item
		-- The folder icon's vertical span accepts a chat. Only the padding
		-- above or below it inserts a peer in Custom order.
		local folder_edge = (GROUP_HEAD - GROUP_GLYPH) / 2
		local above_folder = it.kind == "agroup" and dy < folder_edge
		if custom_chat and not railed() then
			local function pin(key: string?, after: boolean?, line: number?)
				hold.gline:set(line)
				set_over({ list = "pinned", index = 1, pin = { key = key, after = after } })
			end
			if it.kind == "pindrop" then
				pin(nil, nil, nil)
				return
			elseif it.place == "pinned" and it.s then
				-- (Under the last of them with nothing after, after it.)
				if it.s.id == (moving_chat :: Drag).id then
					set_over(nil)
				else
					-- At the centre of a card, prefer the direction of travel.
					-- The row height includes the gap below the card.
					local mid = (hh - FEED_ROW_GAP) / 2
					local from = sh.at[`s:{(moving_chat :: Drag).id}`]
					local after = if from and math.abs(dy - mid) <= hh * 0.2 then from < sh.at[it.key] else dy >= mid
					pin(it.key, after, math.max(1, (if after then top + hh else top) - FEED_ROW_GAP / 2))
				end
				return
			elseif (it.kind == "agroup" or it.grouped) and (GROUP_META:peek()[it.place] or {}).pin and dy < hh then
				-- The middle still accepts members. The edges insert a peer
				-- even if the folder is empty or folded.
				local head = it.kind == "agroup"
				local next_row = sh.items[sh.at[it.key] + 1]
				local last = not next_row or next_row.place ~= it.place
				if above_folder then
					pin(it.key, false, math.max(1, top - FEED_ROW_GAP / 2))
					return
				elseif last and dy > (if head then GROUP_HEAD - folder_edge else hh * 0.65) then
					pin(`agroup:{it.place}`, true, top + hh - FEED_ROW_GAP / 2)
					return
				end
			end
		end
		-- Slate: with Order Custom, a chat over a group's heading's top or its
		-- last chat's foot goes between it and its neighbour, not into it.
		if custom_chat and (above_folder or (it.grouped and it.last and dy > hh * 0.65)) then
			to_list()
			return
		end
		-- Slate: below the list's last row, a group's or not, the list.
		if (it.grouped or it.kind == "agroup") and cy >= top + hh then
			to_list()
			return
		end
		if it.place == "archived" and (props.on_archive == nil or cy < top or cy >= top + hh) then
			set_over(nil)
			return
		end
		if it.place == "regular" then
			if it.shelf then
				set_over(nil)
			else
				to_list()
			end
			return
		end
		local list = it.place
		local index: number
		if it.kind == "session" then
			index = if dy < hh / 2 then it.index :: number else (it.index :: number) + 1
			local d = drag:peek()
			if d and it.s and it.s.id == d.id then
				index = it.index :: number
			end
		elseif it.kind == "gap" then
			index = (it.gap :: Gap).index
		elseif it.kind == "title" or it.kind == "own" or it.kind == "agroup" or it.kind == "pindrop" then
			index = 1
		else
			index = (sh.counts[list] or 0) + 1
		end
		set_over({ list = list, index = index })
	end
	-- Slate: where a group of yours dragged by its heading would land, the
	-- list's blocks walked as they stand (each pinned group, the pinned
	-- chats, each of the list's groups and chats; its own left out): over
	-- the pinned (its place to pin, opening as it nears the list's top, as a
	-- chat's does), pinned, before or after the pinned group it's over by
	-- which half (over the pinned chats, first); else in the list, before
	-- the first block whose middle is under it, at a rank between the two
	-- it comes between. Its line where it would go (none on the place to
	-- pin: that shows it).
	hold.gover = function(sh: Shape, heights: { number }, top_y: number, y: number)
		-- (Let go before its drag had quite started, it lands as well.)
		local moving = hold.gdrag:peek() or hold.gpend
		if not moving then
			return
		end
		local cy = y - top_y + list_offset:peek()
		hold.near_top(cy)
		local gm = GROUP_META:peek()
		-- Drop indicators sit halfway through the preceding row's gap.
		type B = { id: string?, key: string?, pin: boolean, from: number, to: number, rank: number?, tail: number }
		local pins: { B } = {}
		local list: { B } = {}
		local mixed = GROUP_ORDER:peek() == "custom" and not railed()
		local pinned_chats: B? = nil
		-- (The place to pin's foot, while it shows; its own block.)
		local zone_to: number? = nil
		local over_shelf = false
		local own: B? = nil
		local cur: B? = nil
		local top = 0
		for i, it in sh.items do
			local h = heights[i] or 0
			local tail = if it.kind == "session" and not it.slim then FEED_ROW_GAP else 0
			if it.shelf and cy >= top and cy < top + h then
				over_shelf = true
			end
			if it.kind == "agroup" then
				local sid = (it.sec :: Section).id
				local b: B = { id = sid, pin = gm[sid] ~= nil and gm[sid].pin ~= nil, from = top, to = top + h, rank = hold.grank[it.key], tail = FEED_ROW_GAP }
				cur = b
				if sid ~= moving then
					if mixed and b.pin then b.key = it.key end
					table.insert(if b.pin then pins else list, b)
				else
					own = b
				end
			elseif it.grouped and cur and it.place == cur.id then
				(cur :: B).to = top + h;
				(cur :: B).tail = tail
			elseif it.kind == "pindrop" then
				zone_to = top + h
				cur = nil
			elseif it.place == "pinned" then
				if mixed and it.s then
					table.insert(pins, { key = it.key, pin = true, from = top, to = top + h, tail = tail })
				else
					pinned_chats = { pin = true, from = zone_to or 0, to = top + h, tail = tail }
				end
				cur = nil
			elseif it.kind == "session" and it.place == "regular" and hold.grank[it.key] ~= nil then
				-- (The list's own chats; a shelf's, though theirs say
				-- "regular" too, aren't where a group goes.)
				local b: B = { pin = false, from = top, to = top + h, rank = hold.grank[it.key], tail = tail }
				cur = b
				table.insert(list, b)
			else
				cur = nil
			end
			top += h
		end
		local function between(above: B?, below: B?): number?
			if above and below then
				return (above.to - above.tail + below.from) / 2
			elseif below then
				return math.max(1, below.from - FEED_ROW_GAP / 2)
			elseif above then
				return above.to - above.tail + FEED_ROW_GAP / 2
			end
			return nil
		end
		local line: number? = nil
		local land: { pin: boolean?, before: string?, after: string?, at: number? }? = nil
		local pin_to = if pinned_chats then pinned_chats.to else nil
		if over_shelf or (own and cy >= (own :: B).from and cy < (own :: B).to) then
			-- (Over its own place: let go there, nothing moves.)
			land = nil
		elseif zone_to and cy < zone_to then
			-- (The place to pin shows where it goes: the first pinned.)
			land = { pin = true }
		elseif pin_to and cy < pin_to then
			land, line = { pin = true }, between(pinned_chats, pins[1] or list[1])
		elseif #pins > 0 and cy < pins[#pins].to then
			for k, b in pins do
				if cy < b.to then
					-- (By the pinned group it goes before or after: those a
					-- filter hides keep their places round it.)
					local mid = (b.from + b.to) / 2
					local before_target = cy < mid
					if mixed and not b.id and own and math.abs(cy - mid) <= (b.to - b.from) * 0.2 then
						before_target = own.from > b.from
					end
					local at = if before_target then k else k + 1
					local after, before = pins[at - 1], pins[at]
					land = {
						pin = true,
						before = if before then before.key or before.id else nil,
						after = if before == nil and after then after.key or after.id else nil,
					}
					line = between(after or pinned_chats, before or list[1])
					break
				end
			end
		else
			local k = #list + 1
			for j, b in list do
				if cy < (b.from + b.to) / 2 then
					k = j
					break
				end
			end
			local above, below = list[k - 1], list[k]
			local ra, rb = if above then above.rank else nil, if below then below.rank else nil
			local at: number = if ra and rb then (ra + rb) / 2 elseif rb then rb + 1 elseif ra then ra - 1 else os.time()
			land = { at = at }
			-- (By activity, the list is as its chats' moves have it: no line
			-- for a place it won't keep.)
			if GROUP_ORDER:peek() == "custom" then
				line = between(above or pins[#pins] or pinned_chats, below)
			end
		end
		hold.land = land
		local was = hold.gland:peek()
		if (was == nil) ~= (land == nil) or (was and land and (was.pin ~= land.pin or (was.at == nil) ~= (land.at == nil))) then
			hold.gland:set(land)
		end
		-- (Over the place to pin, it's lit, as for a chat.)
		set_over(if land and land.pin and line == nil then { list = "pinned", index = 1 } else nil)
		if hold.gline:peek() ~= line then
			hold.gline:set(line)
		end
	end
	-- Slate: a dragged group let go where `gover` last said: pinned (at its
	-- place among the pinned groups, theirs renumbered), or in the list at
	-- its rank from now.
	hold.gdrop = function()
		local id, land = hold.gdrag:peek() or hold.gpend, hold.land
		if not id or not land then
			return
		end
		if land.pin and GROUP_ORDER:peek() == "custom" and not railed() then
			local gm = GROUP_META:peek()
			local target = { key = land.before or land.after, after = land.after ~= nil }
			if not insert_pin(places:peek(), `agroup:{id}`, target) then return end
			if not (gm[id] and gm[id].pin) then
				local last = 0
				for _, m in gm do last = math.max(last, m.pin or 0) end
				meta_set(id, { pin = last + 1 })
			end
		elseif land.pin then
			local gm = GROUP_META:peek()
			local order: { string } = {}
			for _, sec in places:peek().sections do
				local m = gm[sec.id]
				if sec.id ~= id and m and m.pin then
					table.insert(order, sec.id)
				end
			end
			table.sort(order, function(a: string, b: string): boolean
				return (gm[a].pin :: number) < (gm[b].pin :: number)
			end)
			local at = 1
			if land.before then
				at = table.find(order, land.before) or 1
			elseif land.after then
				at = (table.find(order, land.after) or #order) + 1
			end
			table.insert(order, at, id)
			local all = table.clone(gm)
			for k, sid in order do
				all[sid] = { pin = k }
			end
			GROUP_META:set(all)
		elseif GROUP_ORDER:peek() == "custom" then
			hold.snapshot()
			meta_set(id, { at = land.at, since = os.time() })
		elseif (GROUP_META:peek()[id] or {}).pin then
			-- (By activity: unpinned, back where its newest chat stands.)
			meta_set(id, nil)
		end
	end
	-- Where a dragged section lands among yours: before or after the one
	-- whose block (its title to its foot) it's let go over, by which half.
	local function section_drop(sh: Shape, heights: { number }, top_y: number, y: number, moving_id: string)
		local cy = y - top_y + list_offset:peek()
		local top = 0
		local blocks: { { id: string, from: number, to: number } } = {}
		for i, it in sh.items do
			local h = heights[i] or 0
			if it.kind == "own" then
				table.insert(blocks, { id = (it.sec :: Section).id, from = top, to = top + h })
			elseif #blocks > 0 and it.place == blocks[#blocks].id then
				blocks[#blocks].to = top + h
			end
			top += h
		end
		local target, after = nil :: string?, false
		for _, b in blocks do
			if cy < b.to or b == blocks[#blocks] then
				target, after = b.id, cy > (b.from + b.to) / 2
				break
			end
		end
		if not target or target == moving_id then
			return
		end
		sections_edit(function(all: { Section }): { Section }
			local moved: Section? = nil
			local rest: { Section } = {}
			for _, other in all do
				if other.id == moving_id then
					moved = other
				else
					table.insert(rest, other)
				end
			end
			if not moved then
				return all
			end
			for i, other in rest do
				if other.id == target then
					table.insert(rest, if after then i + 1 else i, moved)
					break
				end
			end
			return rest
		end)
	end

	-- Pinned on the rail: one icon (as a project's tile: a badge for the
	-- most pressing, chosen while it holds the session open) opening them
	-- beside it.
	local function pin_icon(pins: Sessions): Node
		local pin_hovered = ui.use_state(false)
		local flyout = flyout_state(pin_hovered)
		local function pinned(): string
			return locale.s("ds.sidebar.pinned")
		end
		local pin = row {
			name = pinned,
			hovered = pin_hovered,
			-- A tile as a project's (its pin where a project's initial is), but
			-- quiet: pinned is the chrome's, not a project.
			lead = group_tile(QUIET, Icon { name = "pin", size = 12 }, pins, function(): boolean
				return railed()
			end),
			-- (No words: it's only on the rail.)
			words = ui.div {},
			selected = function(): boolean
				return railed() and holds(pins)
			end,
			on_click = function()
				toggle(flyout)
			end,
		}
		return fly(pinned, pins, "none", flyout, pin)
	end

	-- What an empty place says, where a drop would go (its message's key).
	local function drop_here(key: string): Node
		return ui.row {
			w_full = true,
			h = 40,
			shrink = 0,
			-- Slate: on the line every title in the sidebar reads on.
			px = ui.raw(TOP + STEP, "the chats' titles' line"),
			items = "center",
			ui.text { locale.t(key), text_size = "$font.size.sm", color = "$text.tertiary" },
		}
	end
	-- A menu's item: its glyph and its name (`danger`, in the danger ink).
	local function menu_item(icon: Icon.Name, name: string, pick: () -> (), danger: boolean?): Node
		return Menu.Row { icon = icon, label = name, danger = danger, role = "menuitem", on_click = pick }
	end
	-- A group can change while its menu is open. Check the current rows
	-- together before archiving any of them, then use that fixed list.
	-- (The section's own chats, whatever shelf or filter hides them: one at
	-- work on the Working shelf still holds its group's others.)
	local function archive_all(id: string, menu_open: State<boolean>): Node
		local function ids(): { string }
			local out: { string } = {}
			for _, sec in places:peek().sections do
				if sec.id == id then
					for _, sid in sec.sessions do
						if hold.live(sid) then
							table.insert(out, sid)
						end
					end
				end
			end
			return out
		end
		local function blocked(members: { string }): boolean
			for _, sid in members do
				local s = hold.live(sid)
				if not s or s.busy or UNDER_WAY[s.status or ""] then
					return true
				end
			end
			return #members == 0 or props.on_archive == nil
		end
		return Menu.Row {
			icon = "archive-minimalistic",
			label = locale.s("ds.sidebar.archive_all"),
			role = "menuitem",
			disabled = blocked(ids()),
			on_click = function()
				local members = ids()
				local archive = props.on_archive
				menu_open:set(false)
				if not archive or blocked(members) then
					return
				end
				for _, id in members do
					archive(id)
				end
			end,
		}
	end
	-- A dragged thing's card: the menus' glass, a row's height.
	local function lifted(h: number, ...: Node): Node
		local card: ContainerProps = {
			w = room_now() - PAD * 2,
			h = h,
			px = ui.raw(EDGE + 8, "the rows' words' line"),
			gap = "$space.2",
			items = "center",
			rounded = "$radius.md",
			...,
		}
		Glass.style(card, "menu")
		return ui.row(card)
	end

	-- A section of your own's title. A click folds it; it's renamed in place
	-- (Enter keeps the name, Escape the old one) and dragged among the
	-- others; under the pointer, its "…": rename, archive all, delete (its
	-- sessions go back to their groups). Folded, how many it holds.
	-- (`now`: the section as it stands, and how many it holds; the row is
	-- the section's for as long as it is there, renamed or refilled.)
	-- Slate: a group of yours heading its chats in Activity's list: its
	-- folder (its chevron under the pointer; the rail its chats hang off
	-- coming down from it), its name, its pin if pinned; under the pointer
	-- its "…" (rename, pin, archive all, ungroup: its chats stay in the
	-- list). A click folds it.
	local function group_title(id: string, now: () -> (Section, { Session })): Node
		local function sec_now(): Section
			local sec = now()
			return sec
		end
		local function chats(): { Session }
			local _, own = now()
			return own
		end
		local f = function(): Fold
			return section_fold(id)
		end
		local function open(): boolean
			return not folded:get()[id]
		end
		local hovered = ui.use_state(false)
		local menu_open = ui.use_state(false)
		local name = ui.use_state(sec_now().name)
		local function editing(): boolean
			return renaming:get() == id
		end
		local function rename_done(keep: boolean)
			if renaming:peek() ~= id then
				return
			end
			renaming:set(nil)
			local v = string.match(name:peek(), "^%s*(.-)%s*$") or ""
			if keep and v ~= "" and v ~= sec_now().name then
				sections_edit(function(all: { Section }): { Section }
					for _, other in all do
						if other.id == id then
							-- (At most 120 characters, cut on a character's edge.)
							local n = utf8.len(v)
							if n and n > 120 then
								v = string.sub(v, 1, (utf8.offset(v, 121) or (#v + 1)) - 1)
							end
							other.name = v
						end
					end
					return all
				end)
			else
				name:set(sec_now().name)
			end
		end
		local function new_in_group()
			local start = props.on_new_in_group
			if not start or editing() then return end
			menu_open:set(false)
			start(id, sec_now().name, function()
				if not open() then fold_set(f(), true) end
			end)
		end
		local dots = IconButton {
			icon = "more-horizontal",
			label = locale.t("ds.sidebar.section_options"),
			tooltip = ui.show(function(): boolean
				return not menu_open:get()
			end, Tooltip { locale.t("ds.sidebar.section_options") }),
			size = "sm",
			tone = "quiet",
			lit = menu_open,
			on_click = function()
				menu_open:set(true)
			end,
		}
		local menu = ui.popover(Glass.style({
			open = menu_open,
			anchor = dots,
			placement = { side = "bottom", align = "end", offset = 4 },
			w = 200,
			p = 0,
			gap = 0,
			rounded = "$radius.lg",
			build = function()
				return Menu.Group {
					if props.on_new_in_group then menu_item("plus", "New chat in group", new_in_group) else nil,
					menu_item("pen", locale.s("ds.sidebar.rename"), function()
						menu_open:set(false)
						name:set(sec_now().name)
						renaming:set(id)
					end),
					archive_all(id, menu_open),
					-- Slate: pinned, under the pinned chats, always there (last of
					-- the pinned groups); unpinned, back where its newest chat
					-- stands.
					(function(): Node
						local pinned = (GROUP_META:peek()[id] or {}).pin ~= nil
						return menu_item("pin", if pinned then "Unpin group" else "Pin group", function()
							menu_open:set(false)
							if pinned then
								meta_set(id, nil)
							else
								local top = 0
								for _, m in GROUP_META:peek() do
									if m.pin and m.pin > top then
										top = m.pin
									end
								end
								meta_set(id, { pin = top + 1 })
							end
						end)
					end)(),
					-- (T3's "Ungroup threads": the group goes, its chats stay;
					-- its place in the list with it.)
					menu_item("close", "Ungroup", function()
						menu_open:set(false)
						meta_set(id, nil)
						sections_edit(function(all: { Section }): { Section }
							local kept: { Section } = {}
							for _, other in all do
								if other.id ~= id then
									table.insert(kept, other)
								end
							end
							return kept
						end)
					end),
				}
			end,
		}, "menu"))
		return ui.column {
			w_full = true,
			h = GROUP_HEAD + FEED_ROW_GAP,
			shrink = 0,
			-- Slate: being dragged, it and its chats a step back where they
			-- stood, the lifted card under the pointer.
			opacity = function(): number
				return if hold.gdrag:get() == id then GROUP_LIFTED else 1
			end,
			ui.row {
				class = "activity-group",
				relative = true,
				-- Slate: dragged by its heading anywhere in the list, or among
				-- the pinned (hold.gover).
				on_drag = function(): any
					if editing() then
						return nil
					end
					hold.gstart(id)
					return { group = id }
				end,
				on_drag_end = function()
					hold.gend()
				end,
				drag_preview = function()
					-- (Slate: lifted as it stands: its chevron on the rail's
					-- line, its name on the cards' words' line, as tall as it,
					-- on the menus' glass.)
					local card: ContainerProps = {
						w = room_now() - PAD * 2,
						h = GROUP_HEAD,
						pl = ui.raw(TOP, "the cards' tiles' line"),
						pr = ui.raw(EDGE, "as the heading's"),
						gap = "$zeron.space.tight",
						items = "center",
						rounded = "$radius.sm",
						ui.div {
							w = GROUP_GLYPH,
							h = GROUP_GLYPH,
							shrink = 0,
							items = "center",
							justify = "center",
							color = "$text.tertiary",
							group_folder(open()),
						},
						FadeText { sec_now().name, literal = true, grow = 1, text_size = "$font.size.md", weight = "$font.weight.medium", color = "$text.primary" },
						hold.badge(),
					}
					Glass.style(card, "menu")
					return ui.row(card)
				end,
				-- (A button, as T3's heading is: its name its label.)
				role = "button",
				label = function(): string
					return sec_now().name
				end,
				w_full = true,
				h = GROUP_HEAD,
				-- Match the project icon and label columns of adjacent chats.
				pl = ui.raw(TOP, "the cards' tiles' line"),
				pr = ui.raw(EDGE, "its menu at the row's end"),
				gap = "$zeron.space.tight",
				items = "center",
				rounded = "$radius.sm",
				cursor = "pointer",
				hover = { bg = "$hover" },
				-- Slate: a chat dragged over it or its chats, the group it
				-- would join lit (its heading washed, its rail the accent's).
				bg = function(): string
					local o = over:get()
					return if o ~= nil and o.list == id and drag:get() ~= nil then "$hover" else "#00000000"
				end,
				on_hover = function(inside: boolean)
					hovered:set(inside)
				end,
				on_click = function()
					if editing() then
						return
					end
					fold_set(f(), not open())
				end,
				-- Slate: open, its chats' rail starting under its folder, on its
				-- middle (GROUP_RAIL in), the rail the cards hang off.
				ui.canvas {
					absolute = true,
					left = 0,
					top = 0,
					bottom = -FEED_ROW_GAP,
					w = GROUP_INDENT,
					pointer_events = "none",
					aria_hidden = true,
					draw = function(c, w, h)
						-- (Folded, the open chat still shows under it, on the
						-- rail: the rail comes down to it all the same.)
						local shown = open()
						if not shown then
							local here = selected:get()
							for _, chat in chats() do
								if chat.id == here then
									shown = true
									break
								end
							end
						end
						if not shown or #chats() == 0 then
							return
						end
						local from = GROUP_HEAD / 2 + RAIL_UNDER
						c:stroke(ui.path():move(GROUP_RAIL, from):line(GROUP_RAIL, h), hold.rail_ink(id), 1, { cap = "round" })
					end,
				},
				-- Slate: its folder in the loose cards' tiles' column, under the
				-- pointer its chevron in its place (Synara's hub rows), the rail
				-- coming down from it.
				ui.div {
					w = GROUP_GLYPH,
					h = GROUP_GLYPH,
					shrink = 0,
					items = "center",
					justify = "center",
					color = function(): string
						local o = over:get()
						return if o ~= nil and o.list == id and drag:get() ~= nil then "$accent" else "$text.tertiary"
					end,
					ui.presence(function(): string
						if hovered:get() then
							return if open() then "alt-arrow-down" else "alt-arrow-right"
						end
						return if open() then "folder-open" else "folder"
					end, function(icon: string): Node
						if icon == "folder-open" or icon == "folder" then
							return group_folder(icon == "folder-open")
						end
						return Icon { name = icon :: Icon.Name, size = 12 }
					end),
				},
				ui.show(
					editing,
					ui.input(EditorMenu.on({
						value = name,
						label = locale.t("ds.sidebar.section_name"),
						placeholder = locale.t("ds.sidebar.section_name"),
						grow = 1,
						h = 20,
						px = 0,
						border = 0,
						bg = "#00000000",
						focus = { border = 0, outline = 0 },
						text_size = "$font.size.md",
						weight = "$font.weight.medium",
						color = "$text.primary",
						select_on_focus = true,
						on_key = function(e): boolean
							if e.key == "Enter" then
								rename_done(true)
								return true
							elseif e.key == "Escape" then
								rename_done(false)
								return true
							end
							return false
						end,
						on_blur = function()
							rename_done(true)
						end,
						on_mount = function(el)
							named_at[id] = true
							take_keyboard(function(): any
								return el
							end, function(): boolean
								return renaming:peek() == id
							end)
						end,
					}))
				),
				ui.show(function(): boolean
					return not editing()
				end, ui.row {
					grow = 1,
					min_w = 0,
					gap = "$space.2",
					items = "center",
					FadeText {
						function(): string
							return sec_now().name
						end,
						literal = true,
						shrink = 1,
						min_w = 0,
						text_size = "$font.size.md",
						weight = "$font.weight.medium",
						color = "$text.primary",
					},
					ui.div { grow = 1 },
				}),
				-- Slate: pinned, its pin at the row's end (under the pointer, its
				-- "…" there instead), in a pinned card's pin's ink and size.
				ui.show(function(): boolean
					local m = GROUP_META:get()[id]
					return m ~= nil and m.pin ~= nil and not hovered:get() and not menu_open:get() and not editing()
				end, ui.div {
					shrink = 0,
					color = "$text.tertiary",
					y = FIGURES_Y,
					Icon { name = "pin", size = 12 },
				}),
				-- (Its "…", the popover's own anchor, under the pointer or while
				-- its menu is open: its dots ending where the count does, the
				-- button's own inset taken back. Measured.)
				ui.show(function(): boolean
					return (hovered:get() or menu_open:get()) and not editing()
				end, ui.row {
					shrink = 0,
					items = "center",
					gap = "$zeron.space.hair",
					mr = ui.raw(-5, "align the menu with the time column"),
					if props.on_new_in_group then IconButton {
						icon = "plus",
						label = "New chat in group",
						tooltip = function(): string
							return locale.s("ds.sidebar.new_chat_in", { name = sec_now().name })
						end,
						size = "sm",
						tone = "quiet",
						on_click = new_in_group,
					} else nil,
					menu,
				}),
			},
		}
	end
	-- Branch to the center of each grouped card. End the rail at the last one.
	local function on_rail(card: Node, last: () -> boolean, group: () -> string?): Node
		-- (Whether it's the group's last, kept as a plain value by an effect:
		-- read in the drawing it would have the list's whole shape worked
		-- out again mid-paint, every frame of a drag.)
		local is_last = ui.use_state(last())
		ui.effect(function()
			local v = last()
			if is_last:peek() ~= v then
				is_last:set(v)
			end
		end)
		return ui.row {
			w_full = true,
			relative = true,
			pl = ui.raw(GROUP_INDENT, "a grouped chat a step in, T3's ps-5"),
			ui.canvas {
				absolute = true,
				left = 0,
				top = 0,
				-- (On through the gap under the card, to the next card's rail:
				-- one rail down the group, unbroken.)
				bottom = -FEED_ROW_GAP,
				w = GROUP_INDENT,
				pointer_events = "none",
				aria_hidden = true,
				draw = function(c, w, h)
					local x, r = GROUP_RAIL, 5
					-- Only the vertical rail spans the gap below the card.
					local y = (h - FEED_ROW_GAP) / 2
					local path = ui.path():move(x, 0):line(x, y - r):quad(x, y, x + r, y):line(w, y)
					if not is_last:get() then
						path = path:move(x, y - r):line(x, h)
					end
					c:stroke(path, hold.rail_ink(group()), 1, { cap = "round", join = "round" })
				end,
			},
			card,
		}
	end
	local function own_title(id: string, now: () -> (Section, number)): Node
		local function sec_now(): Section
			return (now())
		end
		local f = function(): Fold
			return section_fold(id)
		end
		local function open(): boolean
			return not folded:get()[id]
		end
		local hovered = ui.use_state(false)
		local menu_open = ui.use_state(false)
		local name = ui.use_state(sec_now().name)
		local function editing(): boolean
			return renaming:get() == id
		end
		local function rename_done(keep: boolean)
			if renaming:peek() ~= id then
				return
			end
			renaming:set(nil)
			local v = string.match(name:peek(), "^%s*(.-)%s*$") or ""
			if keep and v ~= "" and v ~= sec_now().name then
				sections_edit(function(all: { Section }): { Section }
					for _, other in all do
						if other.id == id then
							other.name = string.sub(v, 1, 120)
						end
					end
					return all
				end)
			else
				name:set(sec_now().name)
			end
		end
		local dots = IconButton {
			icon = "more-horizontal",
			label = locale.t("ds.sidebar.section_options"),
			tooltip = ui.show(function(): boolean
				return not menu_open:get()
			end, Tooltip { locale.t("ds.sidebar.section_options") }),
			size = "sm",
			tone = "quiet",
			lit = menu_open,
			on_click = function()
				menu_open:set(true)
			end,
		}
		local menu = ui.popover(Glass.style({
			open = menu_open,
			anchor = dots,
			placement = { side = "bottom", align = "end", offset = 4 },
			w = 180,
			p = 0,
			gap = 0,
			rounded = "$radius.lg",
			build = function()
				return Menu.Group {
					menu_item("pen", locale.s("ds.sidebar.rename"), function()
						menu_open:set(false)
						name:set(sec_now().name)
						renaming:set(id)
					end),
					archive_all(id, menu_open),
					menu_item("trash-bin-minimalistic", locale.s("ds.sidebar.delete"), function()
						menu_open:set(false)
						sections_edit(function(all: { Section }): { Section }
							local kept: { Section } = {}
							for _, other in all do
								if other.id ~= id then
									table.insert(kept, other)
								end
							end
							return kept
						end)
					end, true),
				}
			end,
		}, "menu"))
		return ui.row {
			class = "section-header",
			w_full = true,
			h = TITLE,
			shrink = 0,
			-- Slate: as the shared section titles (Projects, Pinned) stand.
			pl = ui.raw(TOP, "the top level's line"),
			pr = ui.raw(EDGE + 4, "its menu a step further out"),
			rounded = "$radius.sm",
			gap = "$space.1",
			items = "center",
			color = "$text.secondary",
			cursor = "pointer",
			hover = { color = "$text.primary", bg = "$hover" },
			on_hover = function(inside: boolean)
				hovered:set(inside)
			end,
			on_click = function()
				if editing() then
					return
				end
				fold_set(f(), not open())
			end,
			on_drag = function()
				held:set(true)
				return { section = id }
			end,
			on_drag_end = function()
				held:set(false)
				drag_y = nil
			end,
			drag_preview = function()
				-- (A long name fades at the card's end, as on its row.)
				return lifted(TITLE, FadeText { sec_now().name, literal = true, grow = 1, text_size = "$font.size.sm", weight = "$font.weight.medium", color = "$text.secondary" })
			end,
			ui.show(
				editing,
				ui.input(EditorMenu.on({
					value = name,
					label = locale.t("ds.sidebar.section_name"),
					placeholder = locale.t("ds.sidebar.section_name"),
					grow = 1,
					h = 20,
					px = 0,
					border = 0,
					bg = "#00000000",
					focus = { border = 0, outline = 0 },
					text_size = "$font.size.xs",
					weight = "$font.weight.medium",
					color = "$text.primary",
					select_on_focus = true,
					on_key = function(e): boolean
						if e.key == "Enter" then
							rename_done(true)
							return true
						elseif e.key == "Escape" then
							rename_done(false)
							return true
						end
						return false
					end,
					on_blur = function()
						rename_done(true)
					end,
					on_mount = function(el)
						take_keyboard(function(): any
							return el
						end, function(): boolean
							return renaming:peek() == id
						end)
					end,
				})),
				FadeText {
					function(): string
						return sec_now().name
					end,
					grow = 1,
					text_size = "$font.size.sm",
					weight = "$font.weight.medium",
				}
			),
			-- (On the line of every other section's count: its "…" stands a step
			-- further out than words do.)
			ui.show(function(): boolean
				return not open() and not editing() and not hovered:get() and not menu_open:get()
			end, ui.row {
				shrink = 0,
				pr = "$space.1",
				hint(function(): string
					local _, n = now()
					return tostring(n)
				end),
			}),
			ui.show(function(): boolean
				return (hovered:get() or menu_open:get()) and not editing()
			end, menu),
		}
	end

	-- A group's header in the list: its tile and name; a click folds it
	-- (folded, how many it holds, and its tile's badge for the most pressing
	-- of them); under the pointer, a project's new chat.
	-- (`now`: the group as it stands; the row is the group's while it is
	-- there, its count and badge following its sessions.)
	-- (`tree_of`: an inner group's place on its outer group's trunk: its
	-- header indented a step, a branch to its tile.)
	local function group_head(g: Group, now: () -> Group, tree_of: (() -> Tree?)?): Node
		local function sessions(): { Session }
			return listed(now().sessions)
		end
		local open = opened[g.key]
		local hovered = ui.use_state(false)
		local function hidden(): boolean
			return not open:get()
		end
		-- (Its name as the group now has it: a project renamed.)
		local function name(): string
			local n = now().name
			return named(g.key, if type(n) == "function" then n() else n)
		end
		local header = row {
			class = "section-header",
			provide = if g.project then { project = g.project } else nil,
			name = name,
			hovered = hovered,
			lead = g.tile(hidden, sessions),
			-- Slate: its tile's edge, or its bare name (Ungrouped), on TOP.
			edge = if g.key == "project:none" then TOP - 8 else TOP - (SLOT - 18) / 2,
			-- Slate: Ungrouped is a plain label, no tile.
			leads = if g.key == "project:none" then function(): boolean
				return false
			end else g.shows_tile,
			-- Slate: with a tile, its edge on the rows' words (2 in); without
			-- one, its name on their line exactly.
			indent = function(): number
				local tiled = g.key ~= "project:none" and (g.shows_tile == nil or g.shows_tile())
				return 0
			end,
			-- (The shared header's words, ds/session_row: folded, how many;
			-- a project's new chat under the pointer, in their place.)
			words = SessionRow.header_words(
				name,
				function(): string
					return tostring(#sessions())
				end,
				hidden,
				if g.new_in then new_corner(g, now) else nil,
				if g.new_in
					then function(): boolean
						return hovered:get()
					end
					else nil,
				function(): boolean
					return hovered:get()
				end
			),
			on_click = function()
				fold_set(group_fold(g.key), not open:peek())
			end,
		}
		-- A project's: its menu on a right click (Zeron's Rename…, Remove…).
		local project, menu = g.project, props.project_menu
		if project and menu then
			header = ContextMenu {
				label = locale.t("ds.sidebar.project_actions"),
				ring = "$radius.md",
				w_full = true,
				shrink = 0,
				items = function()
					return menu(project)
				end,
				header,
			}
		end
		-- An inner group's: off its outer group's trunk, the branch reaching
		-- its tile (centred in its slot), or its name with no tile.
		if false and tree_of then
			header = SessionRow.on_tree(header, tree_of, function(): number
				return if g.shows_tile == nil or g.shows_tile() then (SLOT - 18) / 2 else words_inset()
			end, list_gap())
		end
		-- Slate: room above each group, so groups read apart.
		return ui.div { w_full = true, shrink = 0, pt = GROUP_SPACE, header }
	end

	-- The list. Its shape (which rows, in order) as the view, the places and
	-- a drag make it; its rows' heights as they stand now (read every frame
	-- something moves, and only then).
	local list_total = 0
	-- (Slate: `docked`'s test: scrolled to the end, within a point.)
	hold.at_end = function(): boolean
		local view = list_view:peek()
		local most = math.max(0, list_total - ((view and view.height) or 0))
		return list_offset:peek() >= most - 1
	end
	-- A row's height as the list lays it out (zgx's `ui.list`: a height
	-- above 0 as it is, however small; 0 or none, a point). Where rows stood,
	-- for their slides and glides, must be where the list put them: rows
	-- counted otherwise start a point or two off and move back after they
	-- land (a bounce under a fold that just closed, a dropped row's
	-- neighbours stepping back).
	local function laid_h(h: number?): number
		local x = h or 0
		return if x > 0 then x else 1
	end
	-- Its sessions in the list's order, as plugins under it read them.
	local order = ui.use_state({} :: { string })
	local live: { shape: Shape?, heights: { number } } = { shape = nil, heights = {} }
	local function the_list(by: Organize, act: boolean?): Node
		-- (A computed holds plain data: the shape, with its rows' functions,
		-- is kept beside it, the computed counting its versions for what
		-- follows it.)
		local current: Shape = { items = {}, at = {}, counts = {} }
		local version = 0
		-- Its rows take new places smoothly (a session or a group going
		-- first, rows coming or going with "Show N more"): each row that
		-- moves glides from where it stood (the column motion's curve and
		-- pace, ds/motion: 180 to 240 ms by how far); one arriving opens and
		-- fades in where it lands, one leaving closes and fades where it was
		-- (kept in the list, as it was, until it's gone). Every row stays its
		-- node: its focus, hover and an inline rename go with it. (Reduce
		-- motion: all of it at once.) Not while a drag holds the list (its
		-- own slides), nor with a fold moving (its own motion).
		-- The list as last laid out, so a new shape knows where each stood.
		local laid: { shape: Shape?, heights: { number } } = { shape = nil, heights = {} }
		local grows: { [string]: Anim } = {}
		local going: { [string]: { it: Item, after: string? } } = {}
		local pending: { [string]: number }? = nil
		-- (Slate: and a shelf's "Show N more", closing as its last page shows.)
		local GLIDES: { [string]: boolean } = { session = true, group = true, pager = true, empties = true, more = true }
		-- (Folded away, it takes each new shape at once: no row glides,
		-- comes or goes where none can see it, every frame of its motion
		-- laying out the list again.)
		local function quiet(): boolean
			local away = not is_island and collapsed:peek() and shown_w:peek() <= 0
			return drag:peek() == nil and starting == nil and not away
		end
		local function settled(it: Item, t: number): boolean
			for _, f in it.chain do
				if t < f.h.at + f.h.delay + f.h.dur then
					return false
				end
			end
			return true
		end
		local function folding(s: Shape): boolean
			for _, it in s.items do
				if it.kind == "rest" then
					return true
				end
			end
			return false
		end
		-- Where each row of `s` stood (its top, its slide's offset with it).
		local function stood(s: Shape, hs: { number }, t: number): { [string]: number }
			local out: { [string]: number } = {}
			local y = 0
			for i, it in s.items do
				local a = slides[it.key]
				out[it.key] = y + (if a then value(a, t) else 0)
				y += laid_h(hs[i])
			end
			return out
		end
		-- (Slate: Activity's rows coming and going, as "Show N more" adds them,
		-- on T3 Code's list motion: SHELF_MS, ease-out.)
		local function ease_to(a: Anim?, from: number, to: number, on_done: (() -> ())?): Anim
			local n = anim(a or still(from), to, if act then SHELF_MS else motion.BASE, 0, on_done)
			n.css = true
			n.out = act == true
			return n
		end
		-- The new shape with the rows arriving and leaving: those come in
		-- from nothing; those gone stay where they followed, closing.
		local function reshaped(old: Shape?, hs: { number }, next: Shape): Shape
			local t = clock:peek()
			if old and quiet() and not folding(old) and not folding(next) then
				local was_at = old.at
				local after: string? = nil
				for i, it in old.items do
					local key = it.key
					if next.at[key] then
						-- (Back while it was going: it comes again from where it is.)
						if going[key] then
							going[key] = nil
							grows[key] = ease_to(grows[key], 1, 1, nil)
						end
					elseif not going[key] and GLIDES[it.kind] and not it.leaving and (hs[i] or 0) > 0.5 and settled(it, t) then
						local left = table.clone(it)
						left.leaving = true
						local g: Anim
						g = ease_to(it.grow, 1, 0, function()
							if grows[key] == g then
								grows[key] = nil
								going[key] = nil
								shape:set(shape:peek() + 1)
							end
						end)
						grows[key] = g
						going[key] = { it = left, after = after }
					end
					if next.at[key] or going[key] then
						after = key
					end
				end
				for _, it in next.items do
					if not was_at[it.key] and GLIDES[it.kind] and settled(it, t) then
						local key = it.key
						local g: Anim
						g = ease_to(nil, 0, 1, function()
							if grows[key] == g then
								grows[key] = nil
							end
						end)
						grows[key] = g
					end
				end
			end
			-- Those going, each after the row it followed (one itself going,
			-- in turn); with that row nowhere, it goes at once.
			local items = table.clone(next.items)
			local placed: { [string]: boolean } = {}
			for _, it in items do
				placed[it.key] = true
			end
			local left = 0
			for key in going do
				if placed[key] then
					going[key] = nil
				else
					left += 1
				end
			end
			while left > 0 do
				local moved = false
				for key, g in going do
					if not placed[key] and (g.after == nil or placed[g.after]) then
						local at = 1
						if g.after then
							for i, it in items do
								if it.key == g.after then
									at = i + 1
									break
								end
							end
						end
						table.insert(items, at, g.it)
						placed[key] = true
						left -= 1
						moved = true
					end
				end
				if not moved then
					for key in going do
						if not placed[key] then
							going[key] = nil
							grows[key] = nil
						end
					end
					break
				end
			end
			local at: { [string]: number } = {}
			for i, it in items do
				it.grow = grows[it.key]
				at[it.key] = i
			end
			return { items = items, at = at, counts = next.counts }
		end
		local seen_folder = hold.folder_version
		local shaped = ui.computed(function(): number
			-- On a folder toggle, use the final rows directly. Only reconcile
			-- animations if another change was already in progress.
			local toggled = act and seen_folder ~= hold.folder_version
			seen_folder = hold.folder_version
			local old = if toggled then nil else laid.shape
			pending = if old and quiet() then stood(old, laid.heights, clock:peek()) else nil
			local built = build_shape(by, act == true)
			current = if toggled and not next(going) and not next(grows)
				then built
				else reshaped(old, laid.heights, built)
			version += 1
			return version
		end)
		local sh = {
			get = function(_): Shape
				shaped:get()
				return current
			end,
			peek = function(_): Shape
				shaped:peek()
				return current
			end,
		}
		-- (The list showing now's: one crossfading out leaves it be.)
		ui.effect(function()
			local s = sh:get()
			if (act == true) ~= act_peek() or (not act and by ~= by_peek()) then
				return
			end
			local ids: { string } = {}
			local shown: { string } = {}
			local picks: { string } = {}
			for _, it in s.items do
				-- (One leaving is gone already, for the keys.)
				if it.kind == "session" and not it.leaving then
					local id = (it.s :: Session).id
					table.insert(ids, id)
					local open = true
					for _, f in it.chain or {} do
						open = open and (f :: Fold).is_open()
					end
					if open then
						table.insert(shown, id)
						-- (The Archived shelf's aren't picked.)
						if it.list ~= "archived" then
							table.insert(picks, id)
						end
					end
				end
			end
			local function put(into: State<{ string }>, list: { string })
				local was = into:peek()
				local same = #was == #list
				for i = 1, if same then #list else 0 do
					if was[i] ~= list[i] then
						same = false
						break
					end
				end
				if not same then
					into:set(list)
				end
			end
			put(order, ids)
			pickable = picks
			if props.order then
				put(props.order, shown)
			end
			-- (Those picked out and no longer shown are let go.)
			local picked = if marked then marked:peek() else {}
			if marked and next(picked) ~= nil then
				local kept: { [string]: boolean } = {}
				for _, id in picks do
					kept[id] = picked[id]
				end
				for id in picked do
					if not kept[id] then
						marked:set(kept)
						break
					end
				end
			end
			-- (Their jumps: the first nine shown, as ⌘1–9 go.)
			local jumps: { [string]: number } = {}
			for i = 1, math.min(#shown, 9) do
				jumps[shown[i]] = i
			end
			local was = slots:peek()
			local same = true
			for id, n in jumps do
				same = same and was[id] == n
			end
			for id in was do
				same = same and jumps[id] ~= nil
			end
			if not same then
				slots:set(jumps)
			end
		end)
		-- Slate: measure cards and slim shelves through the row's own sizing.
		-- Cache those heights separately from the animation clock.
		local base_heights = ui.computed(function(): { number }
			local s = sh:get()
			local out = table.create(#s.items, 0) :: { number }
			for i, it in s.items do
				if it.kind ~= "gap" then
					out[i] = it.base()
				end
			end
			return out
		end)
		local heights = ui.computed(function(): { number }
			local s = sh:get()
			local bases = base_heights:get()
			local t = clock:get()
			local d = drag:get()
			local out = table.create(#s.items) :: { number }
			local total = 0
			for i, it in s.items do
				local h: number
				if it.kind == "gap" then
					local g = it.gap :: Gap
					h = g.h * value(g.a, t)
				else
					h = bases[i]
					if d and it.s and it.s.id == d.id then
						h *= 1 - value(leaving, t)
					end
				end
				for _, f in it.chain do
					h *= value(f.h, t)
				end
				if it.grow then
					h *= value(it.grow, t)
				end
				-- (Never quite none: zgx's list lays a row of 0 out a point tall,
				-- so rows under a fold just closed would sit a point low a row,
				-- then move up as it went. A hair is laid out as it is.)
				h = math.max(h, NONE)
				out[i] = h
				total += h
			end
			-- Dock the sections at the bottom when there's room. Once the
			-- list scrolls, keep the minimum gap after the last active card.
			local fill_at = s.at["spacer"]
			if fill_at then
				local view = hold.view_h:get()
				local fill = math.max(out[fill_at], view - (total - out[fill_at]))
				hold.archive_room = fill - out[fill_at]
				total += fill - out[fill_at]
				out[fill_at] = fill
			end
			-- Slate: Activity's rows stand on whole points, however their
			-- places ease (a fold, the room, a slide): each row's height is
			-- what its rounded place leaves, so the list's length stays what
			-- it was.
			if act then
				local at, was = 0, 0
				for i, h in out do
					local to = math.round(at + h)
					at += h
					if h > NONE then
						out[i] = math.max(NONE, to - was)
						was = to
					end
				end
			end
			list_total = total
			live.shape, live.heights = s, out
			laid.shape, laid.heights = s, out
			return out
		end)
		-- Slate: a shelf docked as it opens or closes (`docked`): each frame
		-- of its fold, the list held at its end, as the room above the
		-- shelves holds it while there is any; opening, no further than its
		-- heading at the view's top. Its fold settled, the list is the
		-- reader's to scroll again.
		if act then
			ui.effect(function()
				local hs = heights:get()
				local dk = hold.docked
				if not dk then
					return
				end
				local view = list_view:peek()
				local view_h = if view then view.height else nil
				if not view_h then
					return
				end
				local s = sh:peek()
				local total, head = 0, nil :: number?
				for i, h in hs do
					if s.items[i] and s.items[i].key == `title:{dk.key}` then
						head = total
					end
					total += laid_h(h)
				end
				local to = math.max(0, total - view_h)
				if dk.opening and head then
					to = math.min(to, head)
				end
				if math.abs(list_offset:peek() - to) > 0.01 then
					list_offset:set(to)
				end
				if clock:peek() >= dk.till then
					hold.docked = nil
				end
			end)
			-- (Activity left mid-fold, the hold goes with it: back, the list
			-- stands where it was left, not at its end.)
			ui.on_cleanup(function()
				hold.docked = nil
			end)
		end
		local function item_of(key: string): Item?
			local s = sh:get()
			local i = s.at[key]
			return if i then s.items[i] else nil
		end
		-- The empty projects' row (the Archived title's own frame, no
		-- caret: the whole row folds): "Empty", a stack of their tiles
		-- overlapping (as many as fit, at most EMPTY_TILES: whole tiles
		-- dropped, never the word or the count cut), and how many at the
		-- end. Its full phrase, "21 empty projects", names it and is its
		-- tooltip. Opened, each tile of the stack flies down to be its
		-- project's icon in the row under it (and back up as it closes),
		-- on the fold's own motion; the stack's tiles are made once and
		-- follow the projects in place.
		local EMPTY_TILES = 5
		local EMPTY_TILE, EMPTY_OVERLAP, EMPTY_GAP = 18, 6, 1.5
		-- What the row keeps before the stack, points: its insets, the word
		-- (an estimate, the longer of its locales'), the space, and the
		-- count's digits.
		local EMPTY_FIXED = 8 * 2 + 40 + 8 + 8
		local EMPTY_DIGIT = 7
		-- A tile's cut: a rounded square the next one's size, and a gap round it
		-- (params[0]: its centre and half-side as fractions of the width,
		-- params[1]: its corner), so the tile behind is notched to the shape of
		-- the one over it, with no shadow, whatever shows through.
		local NOTCH = ui.layer_shader([[
fn layer(input:LayerInput)->vec4<f32> {
 let w=input.size.x;
 let c=vec2(input.params[0].x*w,.5*input.size.y);
 let h=input.params[0].y*w;
 let r=input.params[0].z*w;
 let q=abs(input.p-c)-vec2(h-r);
 let d=length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-r;
 return vec4(input.color.rgb,input.color.a*smoothstep(-.5,.5,d));
}
]])
		local function empties_row(now: () -> Item): Node
			local function says(): string
				return locale.s("ds.sidebar.empty_projects", { n = now().n or 0 })
			end
			local function group_at(i: number): Group?
				return (now().gs or {})[i]
			end
			local function project_at(i: number): Project?
				local g = group_at(i)
				return if g then index:get().by_project[g.project :: string] else nil
			end
			-- How many tiles the width keeps.
			local function fit(): number
				local free = room() - PAD * 2 - EMPTY_FIXED - EMPTY_DIGIT * #tostring(now().n or 0)
				if free < EMPTY_TILE then
					return 0
				end
				return math.min(EMPTY_TILES, 1 + math.floor((free - EMPTY_TILE) / (EMPTY_TILE - EMPTY_OVERLAP)))
			end
			local function shows(i: number): boolean
				return i <= fit() and group_at(i) ~= nil
			end
			-- The fold's own motion (its height's progress, its ink): 0 closed,
			-- 1 open.
			local function flown(): number
				return value(empties_fold().h, clock:get())
			end
			local stack_ref = ui.ref()
			local STEP = EMPTY_TILE - EMPTY_OVERLAP
			-- Where tile `i` lands, from where it stands: its project's row
			-- icon (the rows' own tile slot, centred on its slot).
			local function lands(i: number): (number, number)
				local g = group_at(i)
				local sh0 = sh:peek()
				local from, to = sh0.at["empties"], if g then sh0.at[`group:{g.key}`] else nil
				local box, list = stack_ref:peek(), list_view:peek()
				if not (from and to and box and list) then
					return 0, 0
				end
				local dy = (SLOT - TITLE) / 2
				for k = from, to - 1 do
					dy += sh0.items[k].base()
				end
				local dx = list.x + PAD + (SLOT - EMPTY_TILE) / 2 - (box.x + (i - 1) * STEP)
				return dx, dy
			end
			local function tile(i: number, cut: boolean): Node
				local held: { [any]: any } = {
					shrink = 0,
					w = EMPTY_TILE,
					h = EMPTY_TILE,
					Tile {
						size = EMPTY_TILE,
						label = function(): string
							local p = project_at(i)
							return if p then p.name else ""
						end,
						hue = function(): string?
							local p = project_at(i)
							return (p and p.hue) or "gray"
						end,
						src = function(): string?
							local p = project_at(i)
							return if p then p.src else nil
						end,
						emoji = function(): string?
							local p = project_at(i)
							return if p then p.emoji else nil
						end,
						project = function(): string?
							local p = project_at(i)
							return if p then p.id else nil
						end,
					},
				}
				if cut then
					held.layer_shader = NOTCH
					local half = EMPTY_TILE / 2 + EMPTY_GAP
					local radius = ((ui.theme.get("radius.sm") :: number?) or 4) + EMPTY_GAP
					held.layer_params = {
						{ (STEP + EMPTY_TILE / 2) / EMPTY_TILE, half / EMPTY_TILE, radius / EMPTY_TILE, 0 },
						{ 0, 0, 0, 0 },
						{ 0, 0, 0, 0 },
						{ 0, 0, 0, 0 },
					}
				end
				return ui.div(held)
			end
			local function slot(i: number): Node
				return ui.show(function(): boolean
					return shows(i)
				end, ui.div {
					shrink = 0,
					ml = if i == 1 then 0 else ui.raw(-EMPTY_OVERLAP, "tiles overlap by a third"),
					-- (Flying: down to its row's icon as the fold opens, back as
					-- it closes; whole while it flies, it hands over to the
					-- row's own icon, fading in under it, over the last stretch.)
					x = function(): number
						local p = flown()
						return if p > 0 then p * (lands(i)) else 0
					end,
					y = function(): number
						local p = flown()
						if p <= 0 then
							return 0
						end
						local _, dy = lands(i)
						return p * dy
					end,
					opacity = function(): number
						return 1 - math.clamp((flown() - 0.75) / 0.25, 0, 1)
					end,
					-- (The notch only while it sits in the stack.)
					ui.show(function(): boolean
						return not (i < EMPTY_TILES and shows(i + 1)) or flown() > 0
					end, tile(i, false)),
					if i < EMPTY_TILES
						then ui.show(function(): boolean
							return shows(i + 1) and flown() <= 0
						end, tile(i, true))
						else nil,
				})
			end
			local slots: { Node } = {}
			for i = 1, EMPTY_TILES do
				table.insert(slots, slot(i))
			end
			local frame: { [any]: any } = {
				class = "empty-projects",
				role = "button",
				label = says,
				w = function(): number
					return room() - PAD * 2
				end,
				h = TITLE,
				shrink = 0,
				-- Slate: as the section titles stand, its wash full width.
				pl = ui.raw(TOP, "the top level's line"),
				pr = ui.raw(EDGE + 8, "the times' line"),
				rounded = "$radius.sm",
				items = "center",
				color = "$text.secondary",
				cursor = "pointer",
				hover = { color = "$text.primary", bg = "$hover" },
				on_click = function()
					fold_set(empties_fold(), not empties_open:peek())
				end,
				ui.text {
					locale.t("ds.sidebar.empty_projects_word"),
					shrink = 0,
					text_size = "$font.size.sm",
					weight = "$font.weight.medium",
				},
				-- (Gone from the header once they've landed in the rows.)
				ui.show(function(): boolean
					return flown() < 1 or not empties_open:get()
				end, ui.row {
					class = "empty-projects-stack",
					ref = stack_ref,
					ml = "$space.2",
					shrink = 1,
					min_w = 0,
					items = "center",
					table.unpack(slots),
				}),
				ui.div { grow = 1 },
				ui.text {
					function(): string
						return tostring(now().n or 0)
					end,
					shrink = 0,
					text_size = "$font.size.xs",
					tabular = true,
				},
				ui.presence(says, function(name: string): Node
					return ui.div { absolute = true, left = 0, top = 0, w_full = true, h_full = true, tooltip = name, tooltip_delay = 150, pointer_events = "none" }
				end),
			}
			frame.relative = true
			-- (No folding frame round it, which would clip: its tiles fly out.)
			return ui.div {
				w_full = true,
				h = TITLE,
				ui.row(fades(frame :: any, function(): boolean
					return not railed()
				end)),
			}
		end

		local function build(key: string): Node
			local it = item_of(key)
			if not it then
				return ui.div {}
			end
			local node: Node
			-- (Built once for its key: what it shows of its item that can
			-- change, it reads from the item as it stands.)
			local function now(): Item
				return item_of(key) or (it :: Item)
			end
			-- Its place on a group's tree as the item has it now (its trunk, the
			-- last on it, outer trunks running past it); nil, out of any.
			-- (`last`: always, a group's pager.)
			local function tree_at(last: boolean?): () -> Tree?
				return function(): Tree?
					local cur = item_of(key)
					local trunk = if cur then cur.trunk else nil
					if not trunk then
						return nil
					end
					return {
						trunk = trunk :: () -> number,
						last = function(): boolean
							if last then
								return true
							end
							local c = item_of(key)
							return c ~= nil and c.last == true
						end,
						through = function(): { number }
							local c = item_of(key)
							return if c and c.through then c.through() else {}
						end,
					}
				end
			end
			if it.kind == "title" then
				-- (Its title its message's key: the items are data.)
				node = section(it.title :: string, fold_switch(it.fold :: () -> Fold, it.open :: State<boolean>), function(): number
					return now().n or 0
				end, act == true)
			elseif it.kind == "own" then
				node = own_title((it.sec :: Section).id, function(): (Section, number)
					local cur = now()
					return cur.sec :: Section, cur.n or 0
				end)
			elseif it.kind == "agroup" then
				node = group_title((it.sec :: Section).id, function(): (Section, { Session })
					local cur = now()
					return cur.sec :: Section, cur.members or {}
				end)
			elseif it.kind == "group" then
				-- (An inner group's header hangs off its outer group's trunk.)
				node = group_head(it.g :: Group, function(): Group
					return now().g :: Group
				end, tree_at())
			elseif it.kind == "session" then
				local s = it.s :: Session
				local function at(): number
					local now = item_of(key)
					return if now and now.index then now.index else 1
				end
				node = session_row(s, it.by :: Organize, {
					-- (Slate: the Activity view's rows, T3 Code's cards; its
					-- quiet shelves', T3's slim rows.)
					feed = act == true and not railed(),
					slim = it.slim,
					list = it.list,
					list_now = function(): string
						local now = item_of(key)
						return if now and now.list then now.list else it.list :: string
					end,
					by_now = function(): Organize
						local now = item_of(key)
						return if now and now.by then now.by :: Organize else it.by :: Organize
					end,
					at = at,
					-- Its trunk while it sits in a group that draws one.
					tree_of = tree_at(),
					grouped = it.grouped,
				})
				-- Slate: in one of your groups in Activity's list, on its rail.
				if it.grouped then
					node = on_rail(node, function(): boolean
						local cur = item_of(key)
						return cur ~= nil and cur.last == true
					end, function(): string?
						-- (Its group as it stands: moved to another, that one's.)
						local cur = item_of(key)
						return if cur then cur.place else nil
					end)
				end
			elseif it.kind == "drop" then
				node = drop_here(it.text :: string)
			elseif it.kind == "pindrop" then
				-- Slate: the place to pin, a card's width and corners, its pin
				-- and words in the middle: quiet, a hairline round it; lit
				-- (its ring the accent's, the hover's wash, its words bright)
				-- while what's dragged would land there.
				local function lit(): boolean
					local o = over:get()
					return o ~= nil and o.list == "pinned"
				end
				local function ink(): string
					return if lit() then "$text.primary" else "$text.tertiary"
				end
				node = ui.column {
					w_full = true,
					h = PIN_DROP + FEED_ROW_GAP,
					shrink = 0,
					ui.row {
						w_full = true,
						h = PIN_DROP,
						shrink = 0,
						rounded = "$radius.sm",
						border = 1,
						border_color = function(): string
							return if lit() then "$accent" else "$border"
						end,
						bg = function(): string
							return if lit() then "$hover" else "#00000000"
						end,
						items = "center",
						justify = "center",
						gap = "$zeron.space.tight",
						ui.div { shrink = 0, color = ink, Icon { name = "pin", size = 12 } },
						ui.text { locale.t("ds.sidebar.drop_to_pin"), text_size = "$font.size.sm", color = ink },
					},
				}
			elseif it.kind == "pager" then
				-- A group's "Show N more" (its rest folded under it), and once
				-- they show, "Show less": quiet, the group's last leaf, its
				-- chevron where its sessions' marks stand.
				-- (A group's sessions' pager, or its inner groups': `pkey`.)
				local gkey = it.pkey or (it.g :: Group).key
				local function all_shown(): boolean
					return expanded:get()[gkey] == true
				end
				local says = SessionRow.pager_says(all_shown, function(): number
					return now().n or 0
				end)
				local tree_now = tree_at(true)
				node = on_tree(
					row {
						class = "group-pager",
						name = says,
						indent = function(): number
							local t = tree_now()
							return if t then gutter(t) else 0
						end,
						leads = function(): boolean
							return details.harness:get()
						end,
						lead = SessionRow.pager_lead(all_shown),
						words = SessionRow.pager_words(says),
						on_click = function()
							fold_set(more_fold(gkey), not all_shown())
						end,
					},
					tree_now
				)
			elseif it.kind == "empties" then
				-- The Archived row's own (a section's title: its height, its
				-- words, its ink) with a chevron before: "Empty", the first
				-- projects' tiles stacked, the count at its end.
				node = empties_row(now)
			elseif it.kind == "more" then
				-- "Show N more": the shelf's next few.
				-- (Slate: Activity's, Earlier's or Archived's by its own count,
				-- as T3 Code's reveal row: a slim row's height, its chevron
				-- aligned with the tiles and its text with the project names.)
				local slim = act == true and not railed()
				local shown = shelf_shown[it.chain[1].key]
				local lit = ui.use_state(false)
				local function says(): string
					return locale.s("ds.sidebar.show_more", { n = now().n or 0 })
				end
				node = row {
					name = says,
					h = if slim
						then function(): number
							return SLIM_H
						end
						else nil,
					indent = if slim
						then function(): number
							return TOP - EDGE - words_inset()
						end
						else nil,
					leads = if slim
						then function(): boolean
							return false
						end
						else nil,
					hovered = lit,
					lead = if slim then nil else Icon { name = "alt-arrow-down", size = 14 },
					words = if slim
						then ui.row {
							w_full = true,
							h = SLIM_H,
							gap = "$zeron.space.tight",
							items = "center",
							ui.div { w = FEED_GLYPH, shrink = 0, items = "center", y = OPTICAL, color = "$text.secondary", Icon { name = "alt-arrow-down", size = 16 } },
							label(says, function(): boolean
								return lit:get()
							end, nil, nil, "$text.secondary", function(): number
								return ((ui.theme.get("font.size.md") :: number?) or 13) + 1
							end, "$font.line.lg"),
						}
						else line(label(says)),
					on_click = function()
						shown:set(shown:peek() + (now().step or SHELF_MORE))
					end,
				}
			else
				node = ui.div {}
			end
			-- Each row as tall as its place in the list, clipped to it (a
			-- folding place's rows close over), its ink with its folds.
			return ui.div {
				w_full = true,
				h = function(): number
					local s = sh:get()
					local i = s.at[key]
					return if i then heights:get()[i] or 0 else 0
				end,
				y = function(): number
					slid:get()
					local a = slides[key]
					if not a then
						return 0
					end
					-- (Slate: Activity's rows glide on whole points, so a moving
					-- card's words and glyphs stay on the pixel grid, never
					-- caught between pixels as an update moves it.)
					local y = value(a, clock:get())
					return if act then math.round(y) else y
				end,
				-- (The empty projects' row lets its tiles fly out of it.)
				overflow = if it.kind == "empties" then "visible" else "hidden",
				opacity = function(): number
					local now = item_of(key)
					local t = clock:get()
					local o = if now then row_ink(now, t) else 1
					-- A row making way (gliding down as another goes first)
					-- recedes as it passes, the rising one staying whole, so
					-- the two never read as one jumble of words.
					slid:get()
					local a = slides[key]
					if a and a.css and a.from < -SLOT / 2 then
						local p = 1 - value(a, t) / a.from
						o *= 1 - 0.65 * math.sin(math.pi * math.clamp(p, 0, 1))
					end
					return o
				end,
				node,
			}
		end
		-- Where each row stands now, by key, down the list's content.
		local function positions(): { [string]: number }
			local out: { [string]: number } = {}
			local s, hs = sh:peek(), heights:peek()
			local y = 0
			for i, it in s.items do
				out[it.key] = y
				y += laid_h(hs[i])
			end
			return out
		end
		-- The list has its new shape: each row that moved slides there from
		-- where it stood (`before`).
		local function slide_from(before: { [string]: number })
			for key, y in positions() do
				local was = before[key]
				if was and math.abs(was - y) > 0.5 then
					local a = anim(still(was - y), 0, DRAG_SLIDE.duration)
					-- (On the folds' curve: a drop's slide and the place it
					-- leaves closing run together, one motion.)
					a.css = true
					a.on_done = function()
						if slides[key] == a then
							slides[key] = nil
						end
					end
					slides[key] = a
				end
			end
			-- (A drop's own slides: none of the list's after them.)
			pending = nil
			slid:set(slid:peek() + 1)
		end
		-- A new shape (not a drop's): each row that moved glides from where
		-- it stood, as far as it moved taking longer (ds/motion's column
		-- pace), on CSS `ease`.
		ui.effect(function()
			shaped:get()
			local before = pending
			if not before then
				return
			end
			pending = nil
			local moved = false
			for key, y in positions() do
				local was = before[key]
				if was and math.abs(was - y) > 0.5 then
					local a: Anim
					a = anim(still(was - y), 0, motion.duration(was - y), 0, function()
						if slides[key] == a then
							slides[key] = nil
						end
					end)
					a.css = true
					slides[key] = a
					moved = true
				end
			end
			if moved then
				slid:set(slid:peek() + 1)
			end
		end)
		local view = ui.list {
			ref = list_view,
			-- Slate: its height kept as a plain state (hold.view_h), for the
			-- shape and heights to read without settling the layout.
			on_resize = function(size: { w: number, h: number })
				if math.abs(size.h - hold.view_h:peek()) >= 0.5 then
					hold.view_h:set(size.h)
				end
			end,
			-- (Filling the box its crossfade keeps: a list is 240 tall unless
			-- told.)
			w_full = true,
			h_full = true,
			offset = list_offset,
			heights = function(): { number }
				return heights:get()
			end,
			-- (Read tracked, so rows moving with the count and heights the same
			-- (a group, or a session in one, going first) move in the list.)
			key = function(i: number): string
				return sh:get().items[i].key
			end,
			row = function(key: string): Node
				return build(key)
			end,
			fade = edge_fades(list_offset, function(): number
				heights:get()
				return math.max(0, list_total - (list_view.height or 0))
			end),
			-- Sessions dropped on it land where it shows; sections, among yours.
			drop_when = function(payload: any): boolean
				return type(payload) == "table" and (payload.session ~= nil or payload.section ~= nil or payload.group ~= nil)
			end,
			on_drag_over = function(payload: any, e)
				drag_y = e.y
				local el = list_view:peek()
				local top_y = if el then el.y else nil
				if payload.session and top_y then
					hover_at(sh:peek(), heights:peek(), top_y, e.y)
				elseif payload.group and top_y then
					hold.gover(sh:peek(), heights:peek(), top_y, e.y)
				end
			end,
			on_drag_leave = function(payload: any)
				-- (Slate: gone from the list, nothing scrolls it or draws where
				-- a drop would go.)
				drag_y = nil
				hold.chat_at = nil
				if hold.gline:peek() ~= nil then
					hold.gline:set(nil)
				end
				if payload.session then
					set_over(nil)
				elseif payload.group then
					hold.land = nil
					hold.gline:set(nil)
					set_over(nil)
				end
			end,
			on_drop = function(payload: any, e)
				local el = list_view:peek()
				local top_y = if el then el.y else nil
				-- (Slate: a group of yours, where its line was; each block then
				-- sliding from where it stood to its new place.)
				if payload.group then
					-- (Ungrouped elsewhere while it was held: nothing to move.)
					local still = false
					for _, sec in places:peek().sections do
						still = still or sec.id == payload.group
					end
					if not still then
						hold.land = nil
					elseif top_y then
						hold.gover(sh:peek(), heights:peek(), top_y, e.y)
					end
					local before = positions()
					hold.gdrop()
					hold.gend()
					slide_from(before)
					return
				end
				if payload.section then
					if top_y then
						section_drop(sh:peek(), heights:peek(), top_y, e.y, payload.section)
					end
					return
				end
				if top_y then
					hover_at(sh:peek(), heights:peek(), top_y, e.y)
				end
				local o = over:peek()
				-- Where everything stands as it's let go, the dropped row where
				-- its preview is; then the list's new shape, everything sliding
				-- to it from there in one move (the drop zone's room closing
				-- under the rows as they come up).
				local before = positions()
				if top_y then
					before[`s:{payload.session}`] = e.y - top_y + list_offset:peek() - grab_dy
					-- (Slate: and as a slim row, landing on a quiet shelf.)
					before[`slim:{payload.session}`] = before[`s:{payload.session}`]
					before[`g:{payload.session}`] = before[`s:{payload.session}`]
				end
				-- (Slate: with Order Custom, where in the list it was put.)
				local at = hold.chat_at
				local source = drag:peek() or starting
				end_drag()
				-- (Slate: deleted or archived elsewhere while it was held.)
				if not hold.live(payload.session) and not (source and source.list == "archived") then
					slide_from(before)
					return
				end
				if o and o.list ~= "archived" and source and source.list == "settled" then
					Earlier.restore(payload.session)
				end
				if o and o.list == "archived" then
					if props.on_archive then
						props.on_archive(payload.session)
					end
				elseif o and o.pin then
					local p = places:peek()
					if insert_pin(p, `s:{payload.session}`, o.pin) and not table.find(p.pinned, payload.session) then
						-- Only a new pin changes synced membership.
						place(payload.session, "pinned")
					end
				elseif o then
					place(payload.session, if o.list == "regular" then nil else o.list, o.index)
					if o.list == "regular" and at and act_peek() and GROUP_ORDER:peek() == "custom" then
						hold.snapshot()
						chat_at_set(payload.session, at)
					end
				end
				slide_from(before)
			end,
		}
		-- Slate: where a dragged chat or group would land, a line in the
		-- middle of the room between the two blocks it comes between, inset
		-- from the cards' edges, a ring at its start (Synara's tree's
		-- insertion line: never read as a card's border), over the list as it
		-- scrolls.
		local function line_top(): number
			return (hold.gline:get() or 0) - list_offset:get()
		end
		return ui.div {
			relative = true,
			w_full = true,
			h_full = true,
			view,
			ui.show(function(): boolean
				return hold.gline:get() ~= nil
			end, ui.div {
				absolute = true,
				left = 0,
				right = 0,
				top = 0,
				bottom = 0,
				pointer_events = "none",
				ui.div {
					absolute = true,
					left = LINE_INSET + LINE_RING,
					right = LINE_INSET,
					h = GROUP_LINE,
					top = function(): number
						return line_top() - GROUP_LINE / 2
					end,
					rounded = "$radius.full",
					bg = "$accent",
				},
				ui.div {
					absolute = true,
					left = LINE_INSET,
					w = LINE_RING,
					h = LINE_RING,
					top = function(): number
						return line_top() - LINE_RING / 2
					end,
					rounded = "$radius.full",
					border = GROUP_LINE,
					border_color = "$accent",
				},
			}),
		}
	end
	local REGROUP: PresenceOptions = {
		w_full = true,
		grow = 1,
		min_h = 0,
		enter = { opacity = { 0, 1 }, duration = COME, delay = GO },
		exit = { opacity = 0, duration = GO },
	}
	local middle: Node = ui.presence(function(): string
		return if act_now() then "activity" else `{by_now()}/{sort:get()}`
	end, function(): Node
		-- (Activity's rows say where each runs, as one list's do.)
		local act = act_peek()
		return the_list(if act then "none" else by_peek(), act)
	end, REGROUP)

	-- A new section of your own, at the end of yours, its name being typed.
	local function new_section()
		local id = `section-{os.time()}-{math.random(1, 1e6)}`
		sections_edit(function(all: { Section }): { Section }
			-- (Its name is the user's data from now: a string, in the words of
			-- the moment.)
			local fresh: Section = { id = id, name = locale.s("ds.sidebar.new_section"), sessions = {} }
			table.insert(all, fresh)
			return all
		end)
		renaming:set(id)
	end

	-- The foot: you (your avatar and your name: your profile), and beside
	-- you settings' own button, a toggle on while they're open.
	local foot: Node? = nil
	local usage: Node? = nil
	-- (The usage strip's measured width.)
	local strip_w = ui.use_state(0)
	-- (Built in a function of its own: its locals on top of this one's pass
	-- Luau's 200 registers a function, and the file fails to load.)
	if props.user then (function()
		-- Slate: each signed-in harness's plan, as Paseo shows them: its mark,
		-- a meter for the week (or the first available window) and its
		-- percentage in the selected usage mode. The account
		-- in use (or the first), as this Mac's accounts say it (the provider's
		-- own windows, by their names); one with no windows at all (an API
		-- key) isn't shown. Every window in the tooltip.
		type Window = { label: string, used: number }
		type Use = { id: string, name: string, mark: string?, windows: { Window }, used: number, wk: boolean, stale: string? }
		-- Slate: why its numbers won't move till you do something (signed
		-- out, its session expired, the format changed), the engine's own
		-- words; nil for a passing failure (rate limited, no answer, the
		-- provider's trouble), which the engine retries itself, the numbers
		-- it shows still fresh.
		local function stale_why(err: any): string?
			if type(err) ~= "string" or err == "" then
				return nil
			end
			local e = string.lower(err)
			for _, passing in {
				"rate limited", "too many requests", "didn't respond", "didn't answer",
				"couldn't reach", "having trouble", "zeron's servers", "in a moment",
			} do
				if string.find(e, passing, 1, true) then
					return nil
				end
			end
			return err
		end
		-- (The week's window: its name says so, else the first.)
		local function week_of(windows: { Window }): (Window, boolean)
			for _, w in windows do
				local l = string.lower(w.label or "")
				if string.find(l, "week", 1, true) or string.find(l, "7d", 1, true) then
					return w, true
				end
			end
			return windows[1], false
		end
		-- Slate: three at most, those you've used most lately (by your chats'
		-- last moves, each chat's agent its mark); never used, after, in the
		-- engine's order.
		local MOST_USES = 3
		local top_uses = ui.computed(function(): { Use }
			local out: { Use } = {}
			local here = (agents.on_device:get() :: any)[""] or {}
			for _, a in (agents.now:get() :: any).list or {} do
				-- (This Mac's accounts for it, else, till they come, the
				-- agent's own, its two windows as they are, an API key's left
				-- out. Once they've come, an agent they don't have reports no
				-- usage.)
				local list = here[a.id]
				if list == nil and next(here) == nil and a.accounts then
					list = {}
					for _, x in a.accounts do
						if x.key ~= true then
							table.insert(list, x)
						end
					end
				end
				if a.enabled ~= false and list and #list > 0 then
					-- (The account in use that has windows, else the first that
					-- has: an agent signed in per provider has one in use for
					-- each, an API key's among them.)
					local function windows_of(x: any): { Window }
						return x.windows
							or { { label = "Session", used = x.session or 0 }, { label = "Week", used = x.week or 0 } }
					end
					local acc = nil
					for _, x in list do
						if #windows_of(x) > 0 and (acc == nil or (x.active and not acc.active)) then
							acc = x
						end
					end
					local windows: { Window } = if acc then windows_of(acc) else {}
					if acc and #windows > 0 then
						local w, wk = week_of(windows)
						table.insert(out, {
							id = a.id,
							name = a.name,
							mark = a.mark,
							windows = windows,
							used = w.used or 0,
							wk = wk,
							stale = stale_why(acc.error),
						})
					end
				end
			end
			-- When each agent last moved in any of your chats.
			local last: { [string]: number } = {}
			for _, s in index:get().everything do
				local k, t = s.agent, s.time
				if k and type(t) == "number" and t > (last[k] or -1) then
					last[k] = t
				end
			end
			local order: { [string]: number } = {}
			for i, u in out do
				order[u.id] = i
			end
			local function used(u: Use): number
				return math.max(last[u.mark or ""] or -1, last[u.id] or -1)
			end
			table.sort(out, function(a: Use, b: Use): boolean
				local ta, tb = used(a), used(b)
				if ta ~= tb then
					return ta > tb
				end
				return order[a.id] < order[b.id]
			end)
			while #out > MOST_USES do
				table.remove(out)
			end
			return out
		end)
		local function uses(): { Use }
			return top_uses:get()
		end
		-- Slate: kept live, all through one `refresh` (this Mac's usage again,
		-- and the agents again if they couldn't be had), only while the strip
		-- shows, and never more than every two minutes: an ask sooner waits
		-- for the two minutes' end, a burst of them one ask. (Each ask probes
		-- every provider, and Anthropic's says too many eagerly.)
		-- (In a function of its own, for the registers.)
		local refresh = (function(): () -> ()
			local loaded_at = -math.huge
			local GAP = 120000
			-- (When it last asked, and when the ask that waits is due: a time,
			-- not a flag, so a wait an effect let go of never blocks the next.)
			local asked_at, waiting_until = -math.huge, -math.huge
			local function ask()
				asked_at = ui.now()
				agents.refresh_device("")
				-- (The agents again at most every 10 s: the host doesn't hold
				-- that back itself.)
				if (agents.now:peek() :: any).state == "unavailable" and ui.now() - loaded_at >= 10000 then
					loaded_at = ui.now()
					agents.load()
				end
			end
			local function refresh()
				if not usage_on:peek() then
					return
				end
				local now = ui.now()
				local wait = math.min(asked_at + GAP - now, GAP)
				if wait <= 0 then
					ask()
				elseif waiting_until <= now then
					-- (The ask that waits asks when it's due, whatever the
					-- clock says then.)
					waiting_until = now + wait
					ui.after(wait, function()
						if usage_on:peek() then
							ask()
						end
					end)
				end
			end
			-- First sight: this Mac's accounts (the host probes them), and the
			-- agents once, while they're still being looked for.
			ui.effect(function()
				if usage_on:get() then
					-- (The host probes them on first sight: that's this ask.)
					if asked_at == -math.huge then
						asked_at = ui.now()
					end
					agents.watch_device("")
					if (agents.now:peek() :: any).state == "looking" then
						agents.load()
					end
				end
			end)
			-- The window coming to the front, at once; and every ten minutes
			-- while it's there. (Not on first sight: that asked already.)
			local front = true
			ui.effect(function()
				local active = ui.window == nil or ui.window.active:get() ~= false
				local on = usage_on:get()
				if active and on and not front then
					-- (From a timer of its own: a wait it leaves isn't this
					-- effect's, to go when the window does.)
					ui.after(0, refresh)
				end
				front = active and on
				if active and on then
					ui.every(600000, function()
						refresh()
						return true
					end)
				end
			end)
			-- A chat that stops working, or hits its limit: five seconds after
			-- (a burst of them, one ask). Each chat's status as last seen.
			local was: { [string]: string } = {}
			local soon = ui.use_state(false)
			ui.effect(function()
				if not usage_on:get() then
					table.clear(was)
					return
				end
				local now: { [string]: string } = {}
				local moved = false
				for _, s in index:get().everything do
					local k, before = s.status or "", was[s.id]
					now[s.id] = k
					if (before == "working" and k ~= "working") or (k == "limited" and before ~= nil and before ~= "limited") then
						moved = true
					end
				end
				was = now
				if moved and not soon:peek() then
					soon:set(true)
				end
			end)
			ui.effect(function()
				if soon:get() then
					ui.after(5000, function()
						soon:set(false)
						refresh()
					end)
				end
			end)
			-- The agents unavailable: asked again after 10 s, 30 s, a minute,
			-- then every five, till they're there.
			local state = ui.computed(function(): string
				return (agents.now:get() :: any).state
			end)
			local tries = ui.use_state(0)
			ui.effect(function()
				-- (Not while the window's away: from when it's back.)
				if not usage_on:get() or (ui.window ~= nil and ui.window.active:get() == false) then
					return
				end
				local st = state:get()
				if st == "ready" then
					if tries:peek() ~= 0 then
						tries:set(0)
					end
					return
				end
				-- (Only while they couldn't be had: a first look that's slow
				-- spends none of the tries.)
				if st ~= "unavailable" then
					return
				end
				local n = tries:get()
				ui.after(({ 10000, 30000, 60000 })[n + 1] or 300000, function()
					tries:set(n + 1)
					if (agents.now:peek() :: any).state == "unavailable" then
						agents.load()
					end
				end)
			end)
			return refresh
		end)()
		local usage_display = require("@self/context_usage")
		local function tone(f: number): string
			return if f >= 0.95 then "danger" elseif f >= 0.8 then "warning" else "neutral"
		end
		-- Every reading on one line, from your avatar's edge to the gear's: a
		-- set gap between providers, and what's left shared by their bars,
		-- alike, so none of it gathers between two of them. As room runs out
		-- they say "used" once, then lose the bars, then the decimals. Three
		-- say it once at any width.
		local MIN_BAR = 14
		type Fit = { full: boolean, bars: boolean, whole: boolean, gap: number, between: number }
		local layout = ui.computed(function(): Fit
			local list = uses()
			local w = strip_w:get()
			local n = math.max(#list, 1)
			local suffix = if usage_display.mode:get() == "used" then 29 else 25
			-- (The room left over, by the text's own widths.)
			local function left(labels: number, gaps: number, gap: number, between: number): number
				local room = (if w > 0 then w else shown_w:get()) - 2 * TOP - labels * suffix - (n - 1) * between
				for _, u in list do
					room -= FEED_GLYPH + 6 * #usage_display.percent(u.used) + 6 + gaps * gap
				end
				return room
			end
			if n < 3 and left(n, 2, 5, 12) >= n * MIN_BAR then
				return { full = true, bars = true, whole = false, gap = 5, between = 12 }
			end
			for _, step in { { 5, 12 }, { 4, 10 } } do
				if left(1, 2, step[1], step[2]) >= n * MIN_BAR then
					return { full = false, bars = true, whole = false, gap = step[1], between = step[2] }
				end
			end
			return { full = false, bars = false, whole = left(1, 1, 4, 10) < 0, gap = 4, between = 10 }
		end)
		usage = ui.show(function(): boolean
			return usage_on:get() and #uses() > 0
		end, ui.each(ui.computed(uses), function(_: any, _i: number, now: State<any>): Node
			-- (The window its pill shows: the week's, else its one.)
			local function week(): number
				return now:get().used
			end
			local function reading(): string
				local fit = layout:get()
				local list = uses()
				if fit.full or (#list > 0 and list[#list].id == now:get().id) then
					return usage_display.summary(week(), fit.whole)
				end
				return usage_display.percent(week(), fit.whole)
			end
			local function inner_gap(): number
				return layout:get().gap
			end
			local said_row = ui.row {
				w_full = true,
				-- With no bar to take its share, the first keeps to the left,
				-- the last to the right and one between them to the middle:
				-- even gaps, both edges kept.
				justify = function(): string
					local list = uses()
					local id = now:get().id
					return if list[1] and list[1].id == id then "start" elseif list[#list] and list[#list].id == id then "end" else "center"
				end,
				-- Center each reading in a full row, including after Usage is toggled.
				h = TITLE,
				shrink = 0,
				items = "center",
				-- (Its numbers won't move till you act: the last it had, faded.)
				opacity = function(): number
					return if now:get().stale ~= nil then 0.75 else 1
				end,
				tooltip = Tooltip {
					function(): string
						local u = now:get()
						local said: { string } = {}
						for _, w in u.windows do
							local label = if w.label and w.label ~= "" then w.label else "Usage"
							table.insert(said, `{label} {usage_display.summary(w.used or 0)}`)
						end
						local tail = if u.stale then ` · {u.stale}` else ""
						return `{u.name}: {table.concat(said, " · ")}{tail}`
					end,
				},
				ui.div {
					w = FEED_GLYPH, h = FEED_GLYPH, shrink = 0,
					items = "center", justify = "center",
					ui.presence(function(): string
						return now:get().mark or ""
					end, function(m: string): Node
						return if m ~= ""
							then Mark { name = m :: any, size = 14, bare = true }
							else Icon { name = "bot", size = 14, color = "$text.secondary" }
					end),
				},
				-- (Its gaps are its own, and go with it.)
				ui.show(function(): boolean
					return layout:get().bars
				end, ui.div {
					ml = inner_gap,
					grow = 1,
					basis = 0,
					min_w = 0,
					progress.ProgressBar {
						value = function(): number
							return usage_display.display_fraction(week())
						end,
						tone = function(): any
							return tone(week())
						end,
						size = "thin",
						w_full = true,
						label = function(): string
							local span = if now:get().wk then "Week" else now:get().windows[1].label
							return `{span} {usage_display.mode:get()}`
						end,
					},
				}),
				ui.text {
					reading,
					ml = inner_gap,
					tabular = true, shrink = 0,
					text_size = "$font.size.xs",
					color = "$text.secondary",
				},
			}
			-- An equal share of the spare room on top of its own words: bars of
			-- one length, and so one scale. (A box around the row: a tooltip
			-- wraps what it's on, and the wrap doesn't grow.)
			return ui.div { grow = 1, shrink = 0, said_row }
		end, {
			key = function(u: Use): string
				return u.id
			end,
			w_full = true,
			-- Match Asleep and Archived down to the gap before the divider.
			h = TITLE,
			mb = "$zeron.list.gap",
			items = "center",
			gap = function(): number
				return layout:get().between
			end,
			direction = "row",
			pl = ui.raw(TOP, "your avatar's edge"),
			pr = ui.raw(TOP, "match the leading inset"),
			-- Slate: the pointer coming to it, its usage asked for again.
			on_hover = function(inside: boolean)
				if inside then
					refresh()
				end
			end,
		}))
		local function who(): User
			return follow(props.user, { name = "" } :: User)
		end
		local function name(): string
			return who().name
		end
		-- Keep requests ahead of running chats, including those in folded groups.
		local active = ui.computed(function()
			local needs, running = {}, {}
			for _, chat in index:get().everything do
				if chat.status == "approval" or chat.status == "input" then
					table.insert(needs, chat)
				elseif chat.status == "working" then
					table.insert(running, chat)
				end
			end
			return { needs = needs, running = running }
		end)
		local function standing(): string
			local a = active:get()
			local n = #a.needs
			local zh = ui.locale.current == "zh-Hans"
			if n > 0 then
				return if zh then `{n} 待处理` else `{n} need{if n == 1 then "s" else ""} you`
			end
			if #a.running > 0 then
				return if zh then `{#a.running} 进行中` else `{#a.running} working`
			end
			return ""
		end
		local function jump(id: string)
			if index:peek().by_id[id] then
				unmark_all()
				selected:set(id)
			end
		end
		local active_open = ui.use_state(false)
		local function activity_menu(): Node
			local rows = ui.computed(function()
				local a = active:get()
				local chats = table.clone(a.needs)
				for _, chat in a.running do table.insert(chats, chat) end
				return chats
			end)
			local function entry(chat: Session, _i: number, now: State<Session>): Node
				local id = chat.id
				local function title(): string
					return now:get().title
				end
				local function project(): string
					if room() < 280 then return "" end
					local p = project_of(id)
					return if p then p.name else ""
				end
				return ui.menu_item(Menu.look {
					label = title,
					on_click = function()
						active_open:set(false)
						jump(id)
					end,
					ui.presence(function(): string
						return now:get().status or ""
					end, function(kind: string): Node
						return ui.div {
							w = 16, items = "center", color = "$text.secondary",
							if kind == "working" then shelf_icon("ds.sidebar.working", 14)
								else status.StatusIcon { kind = kind :: status.Kind, size = 14 },
						}
					end, { shrink = 0 }),
					FadeText { title, grow = 1, min_w = 0, text_size = "$font.size.md", color = "$text.primary" },
					FadeText { project, max_w = "32%", shrink = 1, text_size = "$font.size.xs", color = "$text.secondary" },
				})
			end
			return Menu.List {
				id = "active-chat-list",
				h = function(): number
					local row = (ui.theme.get("zeron.menu.row") :: number?) or 28
					local gap = (ui.theme.get("zeron.list.gap") :: number?) or 2
					return math.max(0, math.min(#rows:get(), 7) * (row + gap) - gap)
				end,
				lines = ui.each(rows, entry, {
					w_full = true, gap = "$zeron.list.gap",
					key = function(chat: Session): string return chat.id end,
				}),
			}
		end
		local function awake_shown(): boolean
			return props.awake ~= nil and props.awake.shown()
		end
		local function activity_kind(): string
			local a = active:get()
			return if #a.needs > 0 then "needs" elseif #a.running > 0 then "working" else "quiet"
		end
		ui.effect(function()
			if active_open:get() and (collapsed:get() or activity_kind() == "quiet") then active_open:set(false) end
		end)
		local activity = ui.presence(function(): boolean
			return activity_kind() ~= "quiet"
		end, function(busy: boolean): Node
			if not busy then
				return ui.div { hidden = true }
			end
			local title = if ui.locale.current == "zh-Hans" then "活跃对话" else "Active chats"
			local function single(): Session?
				local a = active:get()
				return if #a.needs + #a.running == 1 then a.needs[1] or a.running[1] else nil
			end
			local button = ui.button {
				class = "account-activity", label = standing, shrink = 0, items = "center",
				h = 28, px = "$space.1", gap = "$space.1", rounded = "$radius.md",
				color = function(): string
					return if activity_kind() == "needs" then "$zeron.status.input" else "$text.secondary"
				end,
				bg = function(): string return if active_open:get() then "$hover" else "#00000000" end,
				cursor = "pointer", focus = require("@self/control").ring,
				hover = { bg = "$hover", color = "$text.primary" }, active = { bg = "$pressed" },
				tooltip = Tooltip { function(): string
					local chat = single()
					return if chat then chat.title else title
				end },
				on_click = function()
					local chat = single()
					if chat then jump(chat.id) else active_open:set(true) end
				end,
				ui.presence(activity_kind, function(mode: string): Node
					return if mode == "needs" then Icon { name = "status-input", size = 13 }
						else shelf_icon("ds.sidebar.working", 12) :: Node
				end, { shrink = 0, hidden = function(): boolean return not awake_shown() and room() < 264 end }),
				-- (With the cup beside it, a narrow sidebar has room for the mark and
				-- its number, and the name whole.)
				ui.text { function(): string
					local words = standing()
					return if awake_shown() and room() < 294 then words:match("%d+") or words else words
				end, y = -1, text_size = "$font.size.sm", tabular = true },
			}
			return ui.menu(Menu.panel {
				open = active_open, anchor = button, label = title,
				-- Leave the footer's controls to the right and an inset on the left.
				w = function(): number return math.clamp(room() - (if awake_shown() then 104 else 74), 156, 268) end,
				placement = { side = "top", align = "end", offset = 8 },
				build = activity_menu,
			})
		end, { shrink = 0 })
		foot = AccountRow {
			name = name,
			id = function(): string? return who().id end,
			avatar = function(): string? return who().avatar end,
			user_open = props.user_open, on_user = props.on_user,
			settings_open = props.settings_open, on_settings = props.on_settings,
			usage = if props.on_settings then usage_on else nil,
			activity = activity,
			awake = props.awake,
		}
	end)() end

	-- The rail: an island of the menus' glass at the window's bottom left
	-- (as the title bar's island at its top), its icons in a column: new
	-- chat and search, pinned, your sections, each group's tile, each
	-- opening its flyout. It comes as the sidebar goes, and goes as it comes
	-- back.
	if is_island then
		local function stack(n: number): number
			return n * RAIL_SLOT + math.max(n - 1, 0) * im.gap
		end
		-- The scroll's room round its icons: enough for the badge on a tile's
		-- corner, which its edge would otherwise cut.
		local ROOM = 8
		-- What scrolls under the actions: pinned (a group of its own), your
		-- sections, then each group's tile, as the view groups them; at most
		-- four showing, its ends fading while more runs past them.
		local function tiles(): Node
			local by = by_peek()
			-- What the rail holds, as plain data: pinned (while it holds any),
			-- your sections, then the groups as the view makes them. Each tile
			-- is its key's for as long as it is there: a session pinned or
			-- moved, a section renamed, its tile follows in place (its flyout
			-- open, the rail where it was scrolled).
			type Held = { key: string, name: string, sessions: { Session } }
			local held = ui.computed(function(): { Held }
				local p = places:get()
				local out: { Held } = {}
				if #p.pinned > 0 then
					table.insert(out, { key = "pinned", name = "Pinned", sessions = sessions_of(p.pinned) })
				end
				local narrow = props.narrowed ~= nil and props.narrowed()
				for _, sec in p.sections do
					local own = sessions_of(sec.sessions)
					if narrow and #own == 0 then
						continue
					end
					table.insert(out, { key = `section:{sec.id}`, name = sec.name, sessions = own })
				end
				for _, g in (groups_of(by, placed_in(p))) do
					-- (The empty projects aren't on the rail: their fold is
					-- the list's.)
					if not g.empty and not (g.unused and not empties_shown()) then
						table.insert(out, { key = g.key, name = g.name :: string, sessions = listed(g.sessions) })
					end
				end
				return out
			end)
			local keys = ui.computed(function(): { string }
				local out: { string } = {}
				for _, h in held:get() do
					table.insert(out, h.key)
				end
				return out
			end)
			local held_by_key = ui.computed(function(): { [string]: Held }
				local map: { [string]: Held } = {}
				for _, h in held:get() do
					map[h.key] = h
				end
				return map
			end)
			local function now(key: string): Held?
				return held_by_key:get()[key]
			end
			local function sessions(key: string): () -> { Session }
				return function(): { Session }
					local h = now(key)
					return if h then h.sessions else {}
				end
			end
			-- Each group's tile and what it says of itself, as the view makes it
			-- (a group the data brings later, found as its tile is made).
			local made: { [string]: Group } = {}
			local function made_of(key: string): Group?
				if not made[key] then
					-- (Built untracked: this reads what stands.)
					for _, g in (groups_of(by, {})) do
						made[g.key] = made[g.key] or g
					end
				end
				return made[key]
			end
			local function tile(key: string): Node
				if key == "pinned" then
					-- (Pinned, a group of its own: the room after it a group's.)
					return ui.column {
						gap = "$zeron.island.gap",
						items = "center",
						pin_icon(sessions(key)),
						ui.div { h = RAIL_GROUP - im.gap * 2, shrink = 0 },
					}
				end
				local section_id = string.match(key, "^section:(.*)$")
				if section_id then
					local function name(): string
						local h = now(key)
						return if h then h.name else ""
					end
					return (group({
						key = key,
						name = name,
						sessions = sessions(key),
						tile = function(hidden: () -> boolean, live: Sessions?): Node
							return group_tile(
								QUIET,
								ui.text {
									function(): string
										return string.upper(string.sub(name(), 1, 1))
									end,
									text_size = "$font.size.xs",
									weight = "$font.weight.semibold",
								},
								live or {},
								hidden
							)
						end,
					}, "none"))
				end
				local g = made_of(key)
				if not g then
					return ui.div {}
				end
				return (group({
					key = key,
					name = g.name,
					sessions = sessions(key),
					tile = g.tile,
					new_in = g.new_in,
					-- (Its project and device: where its new chat starts.)
					project = g.project,
					device = g.device,
					project_name = g.project_name,
					shows_tile = g.shows_tile,
				}, by))
			end
			-- How tall its tiles stand: four at most showing.
			local function pinned_room(): number
				local list = held:get()
				return if list[1] and list[1].key == "pinned" then RAIL_GROUP - im.gap else 0
			end
			local function tall(): number
				return stack(#held:get()) + pinned_room()
			end
			local function most(): number
				return stack(4) + pinned_room()
			end
			local rail_offset = ui.use_state(0)
			return ui.scroll {
				-- Wider than the rail (it has no surface to overhang), so a
				-- tile's badge isn't cut at its sides either. Its room is its
				-- content's (a scroll clips inside its own padding, where its
				-- edge fades would fall on nothing), so its clip and its fades
				-- are at its edge, reaching through the room into the icons.
				w = RAIL_SLOT + ROOM * 2,
				h = function(): number
					return math.min(tall(), most()) + ROOM * 2
				end,
				offset = rail_offset,
				fade = edge_fades(rail_offset, function(): number
					return tall() - math.min(tall(), most())
				end, ROOM + RAIL_SLOT / 2),
				ui.column {
					w_full = true,
					shrink = 0,
					p = ui.raw(ROOM, "the rail's room, counted in its height and fades"),
					items = "center",
					ui.each(keys, tile, {
						key = function(key: string): string
							return key
						end,
						-- (Tiles taking new places glide there, as the list's rows
						-- do: a group going first.)
						animate = motion.layout({ duration = motion.BASE, ease = motion.EASE }),
						w_full = true,
						gap = "$zeron.island.gap",
						items = "center",
					}),
				},
			}
		end
		return ui.column {
			w = island.thickness(),
			p = "$zeron.island.pad",
			-- (The scroll's room round its icons is part of the gap above it.)
			gap = RAIL_GROUP - ROOM,
			items = "center",
			-- (It appears where it stands: a fade, no growing into place.)
			opacity = ui.tween(ui.computed(function(): number
				return if collapsed:get() then 1 else 0
			end), { duration = 220, ease = "out(3)" }),
			pointer_events = function()
				return if collapsed:get() then "auto" else "none"
			end,
			-- New chat and search: always there.
			top,
			-- (Made again, the old fading over the new, as the view's grouping
			-- changes: another set of groups.)
			ui.presence(function(): string
				return by_now()
			end, tiles, {
				enter = { opacity = { 0, 1 }, duration = COME, delay = GO },
				exit = { opacity = 0, duration = GO },
			}),
		}
	end

	-- The sidebar's … menu stays open while several options are changed.
	local view_open = ui.use_state(false)
	local function menu_row(icon: Icon.Name, name: string, on: () -> boolean, pick: () -> (), off: boolean?): Node
		return Menu.Row { icon = icon, label = name, checked = on, on_click = pick, disabled = off }
	end
	local SHOW: { { key: string, label: string, icon: Icon.Name } } = {
		{ key = "branch", label = "ds.sidebar.view.branch", icon = "git-branch" },
		{ key = "pr", label = "ds.sidebar.view.pr", icon = "pull-request" },
		{ key = "harness", label = "ds.sidebar.view.harness", icon = "bot" },
		{ key = "project_icon", label = "ds.sidebar.view.project_icon", icon = "widget" },
		{ key = "location", label = "ds.sidebar.view.location", icon = "global" },
	}
	if (details :: any).project_filter then
		table.insert(SHOW, { key = "project_filter", label = "ds.sidebar.view.project_filter", icon = "tuning" })
	end
	-- Opens it. (A press anywhere outside it closes it, this one too, as
	-- zgx closes any popover: toggling here would open it again.)
	local view_trigger = IconButton {
		icon = "more-horizontal",
		label = locale.t("ds.sidebar.view.options"),
		tooltip = ui.show(function(): boolean
			return not view_open:get()
		end, Tooltip { locale.t("ds.sidebar.view.options") }),
		lit = view_open,
		on_click = function()
			view_open:set(true)
		end,
	}
	local view_menu = ui.popover(Glass.style({
		open = view_open,
		anchor = view_trigger,
		label = locale.t("ds.sidebar.view.options"),
		-- Beside the sidebar, not over it, so what it changes shows as it's
		-- changed: past its edge as far as the rail's flyouts are (the
		-- trigger sits its inset in from it).
		placement = { side = "right", align = "start", offset = EDGE + 4 },
		w = "$zeron.menu.width",
		p = 0,
		gap = 0,
		rounded = "$radius.lg",
		build = function()
			local function toggle_row(key: string, st: State<boolean>, icon: Icon.Name?): Node
				return Menu.Row {
					icon = icon,
					lead = if not icon then ui.div {
						w = "$zeron.menu.glyph.box", h = "$zeron.menu.glyph.box",
						items = "center", justify = "center", shrink = 0,
						color = "$text.secondary", shelf_icon(key, (ui.theme.get("zeron.menu.glyph.size") :: number?) or 16),
					} else nil,
					label = locale.s(key),
					checked = st,
					on_click = function()
						st:set(not st:peek())
					end,
				}
			end
			local show_rows: { Node } = { heading = locale.s("ds.sidebar.view.show") } :: any
			for _, d in SHOW do
				table.insert(show_rows, toggle_row(d.label, (details :: any)[d.key], d.icon))
			end
			-- Keep both switches available even when a section is empty.
			local sections = Menu.Group {
				heading = "Sections",
				toggle_row("ds.sidebar.working", working_pref()),
				toggle_row("settings.archived.group.earlier", Earlier.enabled, "clock-circle"),
				if details.archived then toggle_row("ds.sidebar.archived", details.archived) else nil,
			}
			-- Slate: how full a card is: all of it, compact (two lines) in your
			-- folders, or compact everywhere.
			local card_rows: { Node } = { heading = "Cards" } :: any
			for _, o in { { key = "full", label = "Full", icon = "expand-arrows" }, { key = "folders", label = "Compact in folders", icon = "folder" }, { key = "all", label = "Compact", icon = "collapse-arrows" } } do
				table.insert(
					card_rows,
					menu_row(o.icon :: Icon.Name, o.label, function(): boolean
						return CARD_DENSITY:get() == o.key
					end, function()
						CARD_DENSITY:set(o.key)
					end)
				)
			end
			-- Slate: how the list is ordered: by activity, or where you put
			-- things.
			local order_rows: { Node } = { heading = "Order" } :: any
			for _, o in { { key = "recent", label = "Recent activity", icon = "clock-circle" }, { key = "custom", label = "Custom order", icon = "list" } } do
				table.insert(
					order_rows,
					menu_row(o.icon :: Icon.Name, o.label, function(): boolean
						return GROUP_ORDER:get() == o.key
					end, function()
						GROUP_ORDER:set(o.key)
					end)
				)
			end
			return ui.column {
				w_full = true,
				gap = 0,
				Menu.Group(show_rows :: any),
				Menu.Rule(),
				sections,
				Menu.Rule(),
				Menu.Group(card_rows :: any),
				Menu.Rule(),
				Menu.Group(order_rows :: any),
			}
		end,
	}, "menu"))

	-- Dragging near the list's top or bottom scrolls it, as Zeron's does:
	-- within 48 of an edge, faster the nearer, up to 12 every 16 ms. Where
	-- a held session would land is worked out again as its list moves under
	-- it.
	local SCROLL_BAND, SCROLL_MAX = 48, 12
	local function step_scroll(): boolean
		if drag:peek() == nil and not held:peek() and hold.gdrag:peek() == nil then
			return false
		end
		local view = list_view:peek()
		local y = drag_y
		local view_y = if view then view.y else nil
		local view_h = if view then view.height else nil
		if not view_y or not view_h or not y then
			return true
		end
		local top, bottom = view_y, view_y + view_h
		local step = 0
		if y < top + SCROLL_BAND then
			step = -SCROLL_MAX * math.clamp((top + SCROLL_BAND - y) / SCROLL_BAND, 0, 1)
		elseif y > bottom - SCROLL_BAND then
			step = SCROLL_MAX * math.clamp((y - (bottom - SCROLL_BAND)) / SCROLL_BAND, 0, 1)
		end
		if step == 0 then
			return true
		end
		local most = math.max(0, list_total - (list_view.height or 0))
		local from = list_offset:peek()
		local to = math.clamp(from + step, 0, most)
		if to ~= from then
			list_offset:set(to)
			if drag:peek() and live.shape then
				hover_at(live.shape :: Shape, live.heights, view_y, y)
			elseif hold.gdrag:peek() and live.shape then
				hold.gover(live.shape :: Shape, live.heights, view_y, y)
			end
		end
		return true
	end
	-- (A timer while something is dragged; it stops itself as the drag ends.)
	ui.effect(function()
		if drag:get() ~= nil or held:get() or hold.gdrag:get() ~= nil then
			ui.every(16, step_scroll)
		end
	end)
	-- Its column: the top, a notice if it has one, the list, you at the foot
	-- (collapsed, folded away: the rail keeps to what you work in, and what
	-- you start).
	-- (Its content stands at its width, at its left, as its edge folds over
	-- it and uncovers it again: nothing in it moves, it only fades a little
	-- (ds/motion `content`), as the panel's does.)
	local body_el: any = nil
	if not is_island then
		local folded_was = collapsed:peek()
		ui.effect(function()
			local folded = collapsed:get()
			if folded == folded_was then
				return
			end
			folded_was = folded
			if body_el then
				anime.animate(body_el, motion.content(not folded))
			end
		end)
	end
	local body: { [any]: any } = {
		id = if is_island then nil else "sidebar-content",
		w = function(): number
			return room()
		end,
		on_mount = function(el: any)
			body_el = el
			if not is_island then
				anime.animate(el, motion.content(not collapsed:peek(), true))
			end
		end,
		h_full = true,
		shrink = 0,
		px = ui.raw(PAD, "its inset, counted in its rows' widths"),
		pt = ui.raw((props.top or 0) + 4, "the title bar's strip over it, then its own inset"),
		-- The list supplies its own trailing row gap at the footer.
		gap = 0,
		-- (Slate: the scope a row under New chat and Search, a list's gap
		-- after the last of them, the list its own room on. The pages' list,
		-- empty, already ends the top a gap down.)
		if props.scope
			then ui.column {
				w_full = true,
				shrink = 0,
				gap = function(): number
					local pages = props.pages
					local gap = ui.theme.get("zeron.list.gap")
					return if pages and #pages:get() > 0 and type(gap) == "number" then gap else 0
				end,
				top,
				props.scope,
			}
			else top,
	}
	if props.notice then
		-- Slate: cards keep the old inset (the rows run edge to edge).
		table.insert(body, ui.div { w_full = true, shrink = 0, mt = "$space.2", px = ui.raw(EDGE, "the cards' inset"), props.notice })
	end
	-- (The list's region: what plugins place in the sidebar by, and its
	-- sessions, in order, under them.)
	table.insert(body, ui.column {
		id = if is_island then nil else "sidebar",
		provide = { sessions = order },
		mt = "$space.2",
		w_full = true,
		grow = 1,
		min_h = 0,
		-- None at all yet: said so, faintly, at the list's head (Zeron's);
		-- under projects, their groups (each with its new chat) say it.
		ui.show(function(): boolean
			local ix = index:get()
			local act = act_now()
			local grouped = not act and SessionRow.levels(organize:get())[1] == "project" and #ix.projects > 0
			local loading = props.loading ~= nil and props.loading()
			-- (Slate: Activity has no project's heading to say it, and shows a
			-- group of yours with nothing listed only while it's empty.)
			local groups = 0
			for _, sec in places:get().sections do
				if not act or #sec.sessions == 0 then
					groups += 1
				end
			end
			return not is_island and not loading and not grouped and #ix.everything == 0 and #ix.pinned_ids == 0 and groups == 0
		end, ui.text {
			locale.t("ds.sidebar.empty"),
			id = "sidebar-empty",
			px = ui.raw(TOP, "the top level's line"),
			pb = "$space.2",
			shrink = 0,
			text_size = "$font.size.xs",
			color = "$text.tertiary",
		}),
		middle,
	})
	-- Hidden notices and usage meters must not reserve a gap above the profile.
	local feet: { any } = {}
	if props.tip then
		local has_tip = ui.use_state(false)
		table.insert(feet, ui.div {
			w_full = true, shrink = 0, px = ui.raw(EDGE, "the cards' inset"),
			mb = function(): any return if has_tip:get() then "$zeron.list.gap" else 0 end,
			on_resize = function(size: { w: number, h: number })
				local visible = size.h > 0
				if has_tip:peek() ~= visible then has_tip:set(visible) end
			end,
			props.tip,
		})
	end
	if foot and usage then
		table.insert(feet, ui.div {
			w_full = true,
			shrink = 0,
			opacity = shown_wide,
			on_resize = function(size: { w: number, h: number })
				if math.abs(size.w - strip_w:peek()) >= 1 then
					strip_w:set(size.w)
				end
			end,
			usage,
		})
	end
	if foot then
		table.insert(feet, ui.div {
			w_full = true, shrink = 0, overflow = "hidden", opacity = shown_wide,
			foot,
		})
	end
	if #feet > 0 then
		table.insert(body, ui.column { w_full = true, shrink = 0, gap = 0, table.unpack(feet) })
	end
	-- Its edge lit: under the pointer and as it's dragged, not held past an end.
	local edge_lit = seam.lit(function(): boolean
		return (edge_over:get() or dragging:get()) and not collapsed:get()
	end, edge_drag)
	return ui.column {
		id = if is_island then "rail" else nil,
		w = function(): number
			return shown_w:get()
		end,
		-- Folded away, out of layout and out of reach (no row to tab to),
		-- its scroll and folds kept for when it opens.
		hidden = function(): boolean
			return collapsed:get() and shown_w:get() <= 0
		end,
		h_full = true,
		shrink = 0,
		overflow = "hidden",
		relative = true,
		ui.column(body),
		-- Under a title bar laid over it, its head is the window's to move it
		-- by (a double click zooms it), as a title bar is: under its "…" and
		-- its edge, which keep their presses.
		if props.top
			then ui.div {
				id = "sidebar-drag",
				absolute = true,
				left = 0,
				right = 0,
				top = 0,
				h = props.top,
				window_drag = true,
			}
			else ui.div {},
		-- Its view options, at its top right: on the title bar's line when one
		-- lies over it (`TitleBar.middle`: halfway down it under its top inset,
		-- Zeron's 38 and 4, or the window's own buttons' line), else at its
		-- own inset. Where it stands
		-- open, whatever its width as it folds or comes back: its edge clips
		-- it there, as it clips the rest, so it never slides under the title
		-- bar's controls and the window's buttons on the way.
		ui.div {
			absolute = true,
			left = function(): number
				local button = (ui.theme.get("zeron.icon_button.md") :: number?) or 24
				return room() - EDGE - button
			end,
			top = if props.top
				then function(): number
					return TitleBar.middle() - 12
				end
				else EDGE,
			opacity = shown_wide,
			pointer_events = function()
				return if collapsed:get() then "none" else "auto"
			end,
			view_menu,
		},
		-- A hairline down its right, between it and what it opens, full
		-- height (stronger under the pointer at its edge, and as it's
		-- dragged); collapsed, gone (the rail sits on the window as its
		-- icons).
		ui.div {
			absolute = true,
			right = 0,
			top = 0,
			bottom = 0,
			w = 1,
			pointer_events = "none",
			bg = "$border.subtle",
			opacity = shown_wide,
		},
		ui.div {
			absolute = true,
			right = 0,
			top = 0,
			bottom = 0,
			w = 1,
			pointer_events = "none",
			bg = "$border.strong",
			opacity = edge_lit,
		},
		-- Its edge: dragged, it resizes (242 to 400), following the pointer at
		-- once. (Pressed itself, so it keeps the pointer as it's dragged.)
		ui.div {
			absolute = true,
			right = 0,
			top = 0,
			bottom = 0,
			w = 6,
			cursor = "col_resize",
			label = locale.t("ds.sidebar.resize"),
			pointer_events = function()
				return if collapsed:get() then "none" else "auto"
			end,
			on_hover = function(inside: boolean)
				edge_over:set(inside)
			end,
			on_press = function(e)
				-- (Double-clicked: its default width back, as Zeron's seam.)
				if e.clicks == 2 then
					wide:set(props.default_width or WIDE)
					if props.on_reset then
						props.on_reset()
					end
					return
				end
				from_x, from_w = e.x, wide:peek()
				resizing = true
				dragging:set(true)
			end,
			on_pointer_move = function(e)
				if resizing then
					local want = from_w + e.x - from_x
					edge_drag.at(want, MIN_W, if limit then math.min(MAX_W, limit()) else MAX_W)
					wide:set(math.clamp(want, MIN_W, MAX_W))
				end
			end,
			on_release = function()
				resizing = false
				dragging:set(false)
				edge_drag.release()
			end,
		},
	}
end)
