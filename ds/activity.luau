-- Slate: Zeron's tool rows (ds/activity), a command shown as T3 Code and
-- Synara show one: its shell wrapper off the line, the whole of it in a
-- tooltip and an opened block when the line is cut off, Zeron's own CLI
-- calls as "Used Zeron", a glyph on every row, the group's header and a
-- thought, and a thought's fold button right under its faded line.
local tree_line = require("@self/tree_line")
local control = require("@self/control")
local Icon = require("@self/icon")
local FadeText = require("@self/fade_text")
local status = require("@self/status")
local ToolDetail = require("@self/tool_detail")
local Markdown = require("@self/markdown")
local locale = require("@self/locale")
local ReplyPicture = require("@self/reply_picture")
local FoldButton = require("@self/fold_button")
local Tooltip = require("@self/tooltip")
local HoverCard = require("@self/hover_card") -- Slate: the cut-off command's tooltip

export type Kind = "exec" | "read" | "edit" | "write" | "search" | "glob" | "web" | "todo" | "agent" | "thought" | "cloud" | "git"
export type Tool = {
	id: string,
	kind: Kind,
	verb: string,
	subagent: { ref: string, title: string?, status: string? }?,
	target: string?,
	call: string?,
	prose: boolean?,
	live: boolean?,
	added: number?,
	removed: number?,
	failed: boolean?,
	review: { status: string, risk: string?, reason: string? }?,
	output: string?,
	exit_code: number?,
	output_ref: string?,
	output_bytes: number?,
	diff_ref: string?,
	stats: { ToolDetail.Stat }?,
	diff: ToolDetail.Diff?,
	pictures: { { path: string, name: string? } }?,
}

export type Writing = { words: (id: string) -> string?, seeded: () -> boolean }

export type Props = {
	tools: () -> { Tool },
	live: (() -> boolean)?,
	worked: (() -> number?)?,
	summary: (() -> string?)?,
	key: string?,
	body: (() -> Node)?,
	open_subagent: ((sub: any) -> ())?,
	pictures: ReplyPicture.Pictures?,
	thought: Writing?,
	window: Window?,
}

export type Window = { key: string, view: Ref, offset: State<number>, at_end: State<boolean>?, row: Ref? }

local GLYPH: { [Kind]: Icon.Name } = {
	exec = "terminal",
	read = "document",
	edit = "pen",
	write = "document-add",
	search = "search",
	glob = "folder-with-files",
	web = "global",
	todo = "checklist",
	agent = "side-chat",
	thought = "lightbulb-minimalistic", -- Slate: T3 Code's brain for a thought
	cloud = "cloud",
	git = "git-branch",
}

-- Slate: a kind Zeron draws no glyph for (a tool an MCP server gave, "Called
-- …") has Zeron's own for a tool, as T3 Code gives every row its wrench.
local function glyph_of(kind: string): Icon.Name
	return GLYPH[kind :: Kind] or "widget"
end

local TREE = tree_line.TREE
local LOADER = TREE.loader
local TRUNK, BEND, BRANCH_END = TREE.trunk, TREE.bend, TREE.tip
local GLYPH_LEFT, GLYPH_SIZE = TREE.glyph_left, TREE.glyph
local GUTTER = TREE.gutter
local ROW, HEADER = TREE.row, TREE.header
local FOLD = 200
local ENTER: any = { opacity = { 0, 1 }, y = { -6, 0 }, duration = 360, ease = "outExpo" }

local KEPT_MOST = 8192
local MEASURED: { [string]: number } = {}
local kept_count: { [any]: number } = {}
local function kept_set(t: { [string]: any }, k: string, value: any)
	if t[k] == nil then
		local n = (kept_count[t] or 0) + 1
		if n > KEPT_MOST then
			table.clear(t)
			n = 1
		end
		kept_count[t] = n
	end
	t[k] = value
end

local PHRASES: { { kind: Kind, key: string } } = {
	{ kind = "thought", key = "ds.activity.phrase.thought" },
	{ kind = "search", key = "ds.activity.phrase.search" },
	{ kind = "glob", key = "ds.activity.phrase.glob" },
	{ kind = "read", key = "ds.activity.phrase.read" },
	{ kind = "exec", key = "ds.activity.phrase.exec" },
	{ kind = "edit", key = "ds.activity.phrase.edit" },
	{ kind = "write", key = "ds.activity.phrase.write" },
	{ kind = "web", key = "ds.activity.phrase.web" },
	{ kind = "todo", key = "ds.activity.phrase.todo" },
	{ kind = "agent", key = "ds.activity.phrase.agent" },
}

local function summary(tools: { Tool }): string
	local counts: { [string]: number } = {}
	local failed = 0
	for _, t in tools do
		counts[t.kind] = (counts[t.kind] or 0) + 1
		if t.failed then
			failed += 1
		end
	end
	local parts: { string } = {}
	for _, p in PHRASES do
		local n = counts[p.kind]
		if n then
			table.insert(parts, locale.s(p.key, { n = n }))
		end
	end
	if failed > 0 then
		table.insert(parts, locale.s("ds.activity.failed", { n = tostring(failed) }))
	end
	local s = table.concat(parts, " · ")
	return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

-- Slate: a command's shell wrapper (`/bin/zsh -lc '…'`, `bash -c "…"`) comes
-- off its line, its script unquoted, as T3 Code's commandLabel.ts
-- (`withoutShellWrapper`) takes it off. A wrapper whose quoting doesn't
-- balance, or whose script isn't its last word, is kept whole.
local SHELLS: { [string]: boolean } = { sh = true, bash = true, zsh = true, dash = true, ash = true, ksh = true, fish = true }
local SHELL_VALUED: { [string]: boolean } = { ["-o"] = true, ["-O"] = true, ["--rcfile"] = true, ["--init-file"] = true }
local DOUBLE_ESCAPES: { [string]: boolean } = { ['"'] = true, ["\\"] = true, ["$"] = true, ["`"] = true, ["\n"] = true }
local SEPARATORS: { [string]: boolean } = { [";"] = true, ["&"] = true, ["|"] = true, ["\n"] = true, ["("] = true, [")"] = true, ["<"] = true, [">"] = true, ["`"] = true }

-- Slate: a command's words as a POSIX shell reads them, quotes taken off;
-- nil past a separator or a redirect outside quotes (more than one command),
-- or when its quoting doesn't balance.
local function shell_words(command: string): { string }?
	local words: { string } = {}
	local current: { string } = {}
	local started = false
	local quote: string? = nil
	local i, n = 1, #command
	while i <= n do
		local c = string.sub(command, i, i)
		if quote == "'" then
			if c == "'" then
				quote = nil
			else
				table.insert(current, c)
			end
		elseif quote == '"' then
			if c == '"' then
				quote = nil
			elseif c == "\\" and DOUBLE_ESCAPES[string.sub(command, i + 1, i + 1)] then
				i += 1
				local nx = string.sub(command, i, i)
				if nx ~= "\n" then
					table.insert(current, nx)
				end
			else
				table.insert(current, c)
			end
		elseif c == "\\" then
			if i == n then
				return nil
			end
			i += 1
			local nx = string.sub(command, i, i)
			if nx ~= "\n" then
				table.insert(current, nx)
				started = true
			end
		elseif c == "'" or c == '"' then
			if c == "'" and current[#current] == "$" then
				return nil -- (ANSI-C quoting, `$'…'`: kept whole)
			end
			quote = c
			started = true
		elseif c == " " or c == "\t" then
			if started then
				table.insert(words, table.concat(current))
				table.clear(current)
				started = false
			end
		elseif SEPARATORS[c] then
			return nil
		else
			table.insert(current, c)
			started = true
		end
		i += 1
	end
	if quote ~= nil then
		return nil
	end
	if started then
		table.insert(words, table.concat(current))
	end
	return words
end

-- Slate: where a POSIX shell's script is among its words (T3 Code's
-- `shellCommandArgumentIndex`): `-c` (in a bundle, `-lc`) marks command mode,
-- and the first word past the options is the script.
local function script_index(shell: string, words: { string }): number?
	local command_mode = false
	local i = 2
	while i <= #words do
		local option = words[i]
		if option == "--" or option == "-" then
			return if command_mode then i + 1 else nil
		end
		if not string.match(option, "^[-+]") then
			return if command_mode then i else nil
		end
		-- (zsh and ksh attach `-o` names, `-onoclobber`, which end the bundle.)
		local attaches = shell == "zsh" or shell == "ksh"
		local takes_value, flags
		if attaches then
			local o = string.find(option, "o", 1, true)
			takes_value = string.match(option, "^[-+]%a+$") ~= nil and o == #option
			flags = if o then string.sub(option, 1, o - 1) else option
		else
			takes_value = string.match(option, "^[-+]%a*[oO]$") ~= nil
			flags = option
		end
		local short_c = if shell == "zsh"
			then string.match(flags, "^[-+]%a*c%a*$") ~= nil
			else string.match(flags, "^%-%a*c%a*$") ~= nil
		if shell == "zsh" and string.match(flags, "^[-+]%a*b%a*$") then
			return if command_mode or short_c then i + 1 + (if takes_value then 1 else 0) else nil
		end
		if short_c and shell ~= "fish" then
			if attaches then
				i += if takes_value then 1 else 0
			else
				local _, values = string.gsub(flags, "[oO]", "")
				i += values
			end
			command_mode = true
		elseif SHELL_VALUED[option] or takes_value then
			i += 1
		elseif option == "--command" or short_c then
			-- (fish takes the next word as the script even when it's `--`.)
			return i + (if shell ~= "fish" and words[i + 1] == "--" then 2 else 1)
		end
		i += 1
	end
	return if command_mode then #words + 1 else nil
end

-- Slate: whitespace off both ends in one pass (a lazy `^%s*(.-)%s*$` is
-- quadratic on a long command).
local function trim(s: string): string
	local a = string.find(s, "%S")
	if not a then
		return ""
	end
	local b = #s
	while b > a do
		local c = string.byte(s, b)
		if c == 32 or (c >= 9 and c <= 13) then
			b -= 1
		else
			break
		end
	end
	return if a == 1 and b == #s then s else string.sub(s, a, b)
end

-- Slate: a command past 32 KB (a long heredoc) isn't parsed: it shows as it
-- is, and its line is cut early. What's parsed is remembered by its words,
-- a few hundred at most, as a row reads it many times while it streams.
local PARSE_MOST = 32 * 1024
local LINE_MOST = 1024
local REMEMBERED_MOST = 512
local function remembered(): (t: { [string]: string }, k: string, value: string) -> ()
	local n = 0
	return function(t: { [string]: string }, k: string, value: string)
		if t[k] == nil then
			n += 1
			if n > REMEMBERED_MOST then
				table.clear(t)
				n = 1
			end
		end
		t[k] = value
	end
end
local STRIPPED: { [string]: string } = {}
local strip_kept = remembered()
local LINES: { [string]: string } = {}
local line_kept = remembered()

local function strip(command: string): string
	local trimmed = trim(command)
	local words = shell_words(trimmed)
	if not words or #words < 2 then
		return trimmed
	end
	local program = string.lower(string.match(words[1], "([^/\\]+)$") or words[1])
	program = (string.gsub(program, "%.exe$", ""))
	if not SHELLS[program] then
		return trimmed
	end
	local at = script_index(program, words)
	-- (Positional arguments can affect the script: those invocations stay whole.)
	if at == nil or at ~= #words then
		return trimmed
	end
	local script = trim(words[at])
	return if script ~= "" then script else trimmed
end

local function without_wrapper(command: string): string
	if #command > PARSE_MOST then
		return trim(command)
	end
	local known = STRIPPED[command]
	if known == nil then
		known = strip(command)
		strip_kept(STRIPPED, command, known)
	end
	return known
end

-- Slate: a line on one line, its whitespace runs as single spaces, cut
-- early when it's long (the row fades it out long before).
local function one_line(text: string): string
	if #text > PARSE_MOST then
		return (string.gsub(string.sub(text, 1, LINE_MOST), "%s+", " "))
	end
	local known = LINES[text]
	if known == nil then
		local cut = if #text > LINE_MOST then string.sub(text, 1, LINE_MOST) else text
		known = (string.gsub(cut, "%s+", " "))
		line_kept(LINES, text, known)
	end
	return known
end

-- Slate: a tooltip's words, 12 lines or 1,200 characters at most.
local TIP_LINES = 12
local TIP_CHARS = 1200
local function tip_of(text: string): string
	local cut = string.sub(text, 1, TIP_CHARS)
	local at, lines = 0, 0
	while true do
		local nl = string.find(cut, "\n", at + 1, true)
		if not nl then
			break
		end
		lines += 1
		if lines >= TIP_LINES then
			return string.sub(cut, 1, nl - 1) .. "\n…"
		end
		at = nl
	end
	return if #text > TIP_CHARS then cut .. "…" else cut
end

-- Slate: Zeron keeps its own CLI calls out of the transcript, their command
-- `zeron [redacted]` or `zeron tool call <name> … [redacted]`.
local OWN_CALL = "zeron [redacted]"
local OWN_TOOL = "^zeron tool call (%S+).* %[redacted%]$"
local OWN_TIP = "Zeron keeps its own tool calls out of the transcript"
-- Slate: a command's line while its call still streams.
local PLACEHOLDER: { [string]: boolean } = { ["running…"] = true, ["running..."] = true, ["Running…"] = true, ["Running..."] = true }

local function own_call(t: Tool): boolean
	return t.kind == "exec" and t.target == OWN_CALL
end

local function own_tool(t: Tool): string?
	local target = t.target
	if t.kind ~= "exec" or not target or string.sub(target, 1, 16) ~= "zeron tool call " or #target > PARSE_MOST then
		return nil
	end
	return string.match(target, OWN_TOOL)
end

-- Slate: a shell command's row (its verb "Ran"), not a tool's ("Used …").
local function is_command(t: Tool): boolean
	return t.kind == "exec" and t.verb == "Ran" and own_tool(t) == nil and not own_call(t)
end

local function line_of(t: Tool): string
	-- Slate: Zeron's own calls, a streaming placeholder and a command's wrapper.
	if t.kind == "exec" then
		local target = t.target or ""
		if target == OWN_CALL then
			return "Zeron"
		end
		local tool = own_tool(t)
		if tool then
			return `zeron.{tool}`
		end
		if PLACEHOLDER[target] then
			return ""
		end
		if is_command(t) then
			return one_line(without_wrapper(target))
		end
	end
	return one_line(t.target or "")
end

-- Slate: the command an opened row shows, its wrapper off: its whole call
-- when it has one (a command of many lines), else its target.
local function command_of(t: Tool): string
	local raw = t.call or t.target or ""
	return if PLACEHOLDER[raw] then "" else without_wrapper(raw)
end

-- Slate: a row's verb. A command still running reads "Running" (T3 Code
-- words a command in flight in the present), "Running…" before its words
-- arrive; Zeron's own calls read "Used".
local function verb_of(t: Tool, running: boolean): string
	if own_call(t) or own_tool(t) ~= nil then
		return "Used"
	end
	-- (Settled, a call that never got its words is plain "Ran", the
	-- placeholder off its line: `line_of`.)
	if t.kind == "exec" and t.verb == "Ran" and t.exit_code == nil and (t.live == true or running) then
		local target = t.target or ""
		return if target == "" or PLACEHOLDER[target] then "Running…" else "Running"
	end
	return t.verb
end

-- Slate: the row's whole line, for its label.
local function label_of(t: Tool, running: boolean): string
	local verb, line = verb_of(t, running), line_of(t)
	return if line ~= "" then `{verb} {line}` else verb
end

local function call_block(now: () -> Tool): Node
	return ui.div {
		ml = ui.raw(GUTTER, "under the line's words, past the tree's gutter"),
		mb = "$space.1",
		px = "$space.3",
		py = "$space.2",
		rounded = "$radius.md",
		bg = "$zeron.code.wash",
		ui.text {
			function(): string
				return now().call or ""
			end,
			literal = true,
			wrap = true,
			font = if now().prose then nil else "$font.mono",
			text_size = if now().prose then "$font.size.sm" else "$font.size.xs",
			line_height = if now().prose then "$font.line.sm" else "$font.line.xs",
			color = "$text.secondary",
		},
	}
end

local function tool_pictures(now: () -> Tool, shown: ReplyPicture.Pictures): Node
	local function entries(): { ReplyPicture.Entry }
		local out = {}
		for _, it in now().pictures or {} do
			table.insert(out, { src = it.path, alt = it.name or "" })
		end
		return out
	end
	return ReplyPicture.Thumbs { pictures = shown, items = entries, group = `tool:{now().id}`, set = entries }
end

-- Slate: a whole line in the call's block (`call_block`'s look), as T3 Code
-- opens a command (ShellCommandBlock): selectable, wrapped, and past 16
-- lines (T3's `max-h-64`) scrolling inside.
local BLOCK_MOST = 256
local function whole_block(words: () -> string, class: string): Node
	return ui.div {
		ml = ui.raw(GUTTER, "under the line's words, past the tree's gutter"),
		mb = "$space.1",
		rounded = "$radius.md",
		bg = "$zeron.code.wash",
		overflow = "hidden",
		ui.scroll {
			w_full = true,
			max_h = BLOCK_MOST,
			ui.text {
				words,
				class = class,
				w_full = true,
				px = "$space.3",
				py = "$space.2",
				literal = true,
				wrap = true,
				font = "$font.mono",
				text_size = "$font.size.xs",
				line_height = "$font.line.xs",
				color = "$text.secondary",
			},
		},
	}
end

local Opened = ui.component(function(props: { now: () -> Tool, pictures: ReplyPicture.Pictures?, cut: (() -> boolean)? }): Node
	local now = props.now
	local pictures = props.pictures
	local cut = props.cut or function(): boolean
		return false
	end
	return ui.column {
		w_full = true,
		-- Slate: a command opens first to itself, `$ ` and its whole call (or
		-- its line), its wrapper off; a cut-off line of any other kind, to the
		-- whole of it.
		ui.show(function(): boolean
			local n = now()
			return is_command(n) and command_of(n) ~= ""
		end, whole_block(function(): string
			return `$ {command_of(now())}`
		end, "tool-command")),
		ui.show(function(): boolean
			local n = now()
			return n.call ~= nil and not is_command(n)
		end, call_block(now)),
		ui.show(function(): boolean
			local n = now()
			return n.call == nil and not is_command(n) and cut()
		end, whole_block(function(): string
			return now().target or ""
		end, "tool-line")),
		if pictures
			then ui.show(
				function(): boolean
					local list = now().pictures
					return list ~= nil and #list > 0
				end,
				ui.div {
					ml = ui.raw(GUTTER, "under the line's words, past the tree's gutter"),
					mt = "$space.1",
					mb = "$space.1",
					tool_pictures(now, pictures),
				}
			)
			else nil,
		ui.show(
			function(): boolean
				return ToolDetail.has(now() :: any)
			end,
			ui.div {
				ml = ui.raw(GUTTER, "under the line's words, past the tree's gutter"),
				mb = "$space.1",
				ToolDetail.ToolDetail { tool = now :: any },
			}
		),
	}
end)

-- Slate: `clip` and `text` are the row's, so it knows when its line is cut
-- off (`cut`): the line then fades out, opens, and shows whole in a tooltip
-- (Synara's command tooltip: monospace, xs, wrapped, 384 wide at most).
local function target_line(now: () -> Tool, clip: any, text: any, cut: () -> boolean): Node
	return ui.row {
		ref = clip,
		shrink = 1,
		min_w = 0,
		overflow = "hidden",
		items = "center",
		relative = true,
		fade_x = function()
			return { 0, if cut() then 24 else 0 }
		end,
		ui.text {
			function(): string
				return line_of(now())
			end,
			ref = text,
			shrink = 0,
			literal = true,
			font = "$font.mono",
			text_size = "$font.size.sm",
			color = "$text.primary",
		},
		ui.show(
			cut,
			ui.div {
				class = "tool-line-tip",
				absolute = true,
				left = 0,
				top = 0,
				right = 0,
				bottom = 0,
				tooltip = HoverCard.Tip {
					px = "$space.2",
					py = "$space.1",
					max_w = 384,
					ui.text {
						function(): string
							return tip_of(now().target or "")
						end,
						literal = true,
						wrap = true,
						font = "$font.mono",
						text_size = "$font.size.xs",
						line_height = "$font.line.xs",
						color = "$text.primary",
					},
				},
				tooltip_placement = { side = "top", align = "start", offset = 6 },
			}
		),
	}
end

local BRANCHES: { [string]: any } = {}
local function branch_of(h: number, on: boolean): any
	local k = `{h}:{on}`
	local path = BRANCHES[k]
	if path == nil then
		path = tree_line.branch { x = TRUNK, mid = ROW / 2, tip = BRANCH_END, h = h, bend = BEND, on = on }
		kept_set(BRANCHES, k, path)
	end
	return path
end

local CALLS_OPEN = ui.state("activity_calls_open", {} :: { [string]: boolean })
local GROUPS_CHOSEN = ui.state("activity_groups_chosen", {} :: { [string]: boolean })

local THOUGHT_LINES = 4
-- Slate: the fade takes the last line, not a line and a half, and the
-- button sits right under it (T3 Code's clamp and its "Show more"): a
-- longer fade left the last line blank, and the 6 points under it, a gap.
local THOUGHT_FADE = 1
local THOUGHT_BUTTON = FoldButton.HEIGHT
local THOUGHT_ROOM = THOUGHT_BUTTON
local THOUGHT_GAP = 12

local GAP = "\n%s*\n"
local EDGE = 64
local function gap_counter(): (text: string) -> number
	local seen, seen_len = "", 0
	local settled, from = 0, 1
	local head, tail = "", ""
	local counted = 0
	return function(text: string): number
		if text == seen then
			return counted
		end
		if not (seen_len > 0
			and #text > seen_len
			and string.sub(text, 1, #head) == head
			and string.sub(text, seen_len - #tail + 1, seen_len) == tail)
		then
			settled, from = 0, 1
		end
		local n = settled
		local at = from
		while true do
			local s, e = string.find(text, GAP, at)
			if not s or not e then
				break
			end
			n += 1
			if e < #text then
				settled, from = n, e + 1
			end
			at = e + 1
		end
		local q = #text
		while q >= from do
			local b = string.byte(text, q)
			if b ~= 32 and b ~= 9 and b ~= 10 and b ~= 13 and b ~= 11 and b ~= 12 then
				break
			end
			q -= 1
		end
		from = math.max(from, q + 1)
		seen, seen_len, counted = text, #text, n
		head = string.sub(text, 1, EDGE)
		tail = string.sub(text, math.max(1, #text - EDGE + 1))
		return n
	end
end

local function thought_row(
	now: () -> Tool,
	below: () -> boolean,
	writing: Writing?,
	group: string?,
	resized: ((size: { w: number, h: number }) -> ())?
): Node
	local id = now().id
	local line = ui.theme.get("zeron.prose.small.line") :: number
	local folded_h = THOUGHT_LINES * line
	local body = ui.ref()
	local function is_open(): boolean
		return CALLS_OPEN:get()[id] == true
	end
	local function set_open(on: boolean)
		local all = table.clone(CALLS_OPEN:peek())
		all[id] = on
		CALLS_OPEN:set(all)
	end
	local function live(): boolean
		return now().live == true
	end
	local function words(): string
		local arriving = if writing then writing.words(id) else nil
		return arriving or now().call or now().verb
	end
	local long = ui.computed(function(): boolean
		return (body.height or 0) > folded_h + 0.5
	end)
	local function folded(): boolean
		return long:get() and not is_open()
	end
	local gaps = gap_counter()
	local function lines(): number
		return math.max(1, math.floor(((body.height or 0) - gaps(words()) * THOUGHT_GAP) / line + 0.5))
	end
	local function window(): number
		if (body.height or 0) <= 0 and not is_open() then
			return folded_h
		end
		return if folded() then folded_h else 1e6
	end
	local function rise(): number
		return 0
	end
	local function fade(): { number }
		if not folded() then
			return { 0, 0 }
		end
		local px = line * THOUGHT_FADE
		return { 0, px }
	end
	local function label(): string
		return if is_open() then locale.s("ds.activity.show_fewer_lines") else locale.s("ds.activity.show_all_lines", { n = tostring(lines()) })
	end
	return ui.column {
		w_full = true,
		relative = true,
		class = "thought",
		on_resize = resized,
		-- Slate: a thought is a branch with its glyph (T3 Code's brain; Zeron's
		-- lightbulb), as a tool is.
		ui.canvas {
			absolute = true,
			left = 0,
			top = 0,
			bottom = 0,
			w = BRANCH_END + 1,
			pointer_events = "none",
			draw = function(c, _, h)
				c:fill(branch_of(h, below()), "$zeron.tree")
			end,
		},
		ui.div {
			class = "thought-glyph",
			absolute = true,
			left = GLYPH_LEFT,
			top = (ROW - GLYPH_SIZE) / 2,
			w = GLYPH_SIZE,
			h = GLYPH_SIZE,
			color = "$text.secondary",
			Icon { name = GLYPH.thought, size = GLYPH_SIZE },
		},
		ui.div {
			w_full = true,
			min_w = 0,
			pl = ui.raw(GUTTER, "where a tool's words start, past the tree's gutter"),
			py = ui.raw((ROW - line) / 2, "the first line's middle on the branch, as a tool's line is"),
			ui.column {
				relative = true,
				w_full = true,
				min_w = 0,
				ui.column {
					class = "thought-words",
					w_full = true,
					min_w = 0,
					overflow = "hidden",
					max_h = window,
					layout = "height",
					layout_clip = true,
					layout_duration = 260,
					layout_ease = "outQuart",
					fade = fade,
					ui.column {
						ref = body,
						class = "thought-body",
						w_full = true,
						min_w = 0,
						shrink = 0,
						y = rise,
						Markdown {
							text = words,
							key = if now().live then `thought:{group or ""}:{id}` else nil,
							veil = now().live == true,
							veil_seed = if writing then writing.seeded() else nil,
							small = true,
							ink = "$text.secondary",
						},
					},
				},
				ui.div {
					w_full = true,
					shrink = 0,
					h = function(): number
						return if long:get() then THOUGHT_ROOM else 0
					end,
				},
				ui.show(
					long,
					FoldButton.FoldButton {
						label = label,
						open = is_open,
						on_click = function()
							set_open(not is_open())
						end,
						place = { absolute = true, left = 0, bottom = 0 },
					}
				),
			},
		},
	}
end

-- Slate: no `OPENS` by kind: a row opens by what it has (`openable`).
local COUNTS: { [string]: boolean } = { edit = true, write = true }

local REVIEW_TONE: { [string]: string } = {
	reviewing = "$text.tertiary",
	approved = "$text.secondary",
	denied = "$danger",
	["timed-out"] = "$warning",
}
local function reviewed(now: () -> Tool): () -> boolean
	return function(): boolean
		return now().review ~= nil
	end
end
local function review_glyph(now: () -> Tool, size: number): Node
	local function review(): any
		return now().review
	end
	return ui.div {
		color = function(): string
			local r = review()
			return if r then REVIEW_TONE[r.status] or "$text.secondary" else "$text.secondary"
		end,
		tooltip = Tooltip {
			function(): string
				local r = review()
				if not r then
					return ""
				end
				local lines = { locale.s(`ds.activity.review.{r.status}`), locale.s(`ds.activity.review.{r.status}_hint`) }
				if r.risk then
					table.insert(lines, locale.s("ds.activity.review.risk", { risk = r.risk }))
				end
				if r.reason then
					table.insert(lines, r.reason)
				end
				return table.concat(lines, "\n")
			end,
		},
		Icon { name = "shield-check", size = size },
	}
end

local function row(
	now: () -> Tool,
	below: () -> boolean,
	running: () -> boolean,
	open_subagent: ((sub: any) -> ())?,
	writing: Writing?,
	group: string?,
	resized: ((size: { w: number, h: number }) -> ())?,
	settled: boolean?,
	pictures: ReplyPicture.Pictures?
): Node
	local t = now()
	if t.kind == "thought" then
		return thought_row(now, below, writing, group, resized)
	end
	local function tint(): string
		return if now().failed then "$danger" else "$text.secondary"
	end
	local id = t.id
	local function has_call(): boolean
		return now().call ~= nil
	end
	local function has_detail(): boolean
		return ToolDetail.has(now() :: any)
	end
	local function has_pictures(): boolean
		local list = now().pictures
		return pictures ~= nil and list ~= nil and #list > 0
	end
	-- Slate: whether its line is cut off (`target_line`'s measure).
	local clip, text = ui.ref(), ui.ref()
	local cut = ui.computed(function(): boolean
		return (text.width or 0) > (clip.width or 0) + 0.5
	end)
	local function is_cut(): boolean
		return cut:get()
	end
	-- Slate: a row opens when there's more to it than its line: its call, its
	-- detail, its pictures, or a line cut off (T3 Code's `labelCutOff`).
	-- Zeron's own calls don't.
	local function openable(): boolean
		local n = now()
		if own_call(n) then
			return false
		end
		return has_call() or has_detail() or has_pictures() or (n.target ~= nil and cut:get())
	end
	local function showing(): boolean
		if not openable() then
			return false
		end
		return CALLS_OPEN:get()[id] == true
	end
	local function lane(): any
		return if open_subagent then (now() :: any).subagent else nil
	end
	-- Slate: whether a press does something, live: a row whose line is
	-- cut off opens as one with a call does (not by its kind).
	local function opens(): boolean
		return lane() ~= nil or openable()
	end
	-- Slate: its verb and label as `verb_of` and `line_of` read them, live.
	local label: string | () -> string = function(): string
		return label_of(now(), running())
	end
	local verb: string | () -> string = function(): string
		return verb_of(now(), running())
	end
	if t.kind == "cloud" or t.kind == "git" then
		verb = function(): string
			return now().verb
		end
		label = verb
	end
	if open_subagent and t.kind == "agent" then
		label = function(): string
			local sub = lane()
			if sub then
				return locale.s("ds.activity.open_subagent", { title = sub.title or locale.s("ds.activity.subagent") })
			end
			local n = now()
			return if n.target then `{n.verb} {line_of(n)}` else n.verb
		end
	end
	return ui.column {
		w_full = true,
		relative = true,
		on_resize = resized,
		ui.canvas {
			absolute = true,
			left = 0,
			top = 0,
			bottom = 0,
			w = BRANCH_END + 1,
			pointer_events = "none",
			draw = function(c, _, h)
				local mid = ROW / 2
				c:fill(branch_of(h, below()), "$zeron.tree")
			end,
		},
		ui.button {
			w_full = true,
			h = ROW,
			p = 0,
			items = "center",
			relative = true,
			overflow = "hidden",
			bg = "#00000000",
			hover = { bg = "#00000000" },
			active = { bg = "#00000000" },
			focusable = opens,
			focus = control.ring,
			selectable = false,
			label = label,
			expanded = if own_call(t) then nil else showing,
			cursor = function(): string
				return if opens() then "pointer" else "default"
			end,
			on_click = function()
				local sub = lane()
				if sub and open_subagent then
					open_subagent(sub)
					return
				end
				if openable() then
					local all = table.clone(CALLS_OPEN:peek())
					all[id] = not showing()
					CALLS_OPEN:set(all)
				end
			end,
			ui.div {
				absolute = true,
				left = GLYPH_LEFT,
				top = (ROW - GLYPH_SIZE) / 2,
				w = GLYPH_SIZE,
				h = GLYPH_SIZE,
				ui.show(
					reviewed(now),
					review_glyph(now, GLYPH_SIZE),
					ui.div {
						color = tint,
						if settled
							then Icon { name = glyph_of(t.kind), size = GLYPH_SIZE }
							else ui.show(running, status.StatusIcon { kind = "working", size = GLYPH_SIZE }, Icon {
								name = glyph_of(t.kind),
								size = GLYPH_SIZE,
							}),
					}
				),
			},
			ui.row {
				pl = ui.raw(GUTTER, "past the tree's gutter"),
				grow = 1,
				min_w = 0,
				gap = "$space.1",
				items = "center",
				ui.text {
					verb,
					literal = true,
					shrink = 0,
					text_size = "$font.size.sm",
					color = "$text.secondary",
				},
				-- Slate: one line that measures itself whether its target came
				-- with the row or later; Zeron's own call reads "Zeron", not as
				-- code, and says why in a tooltip.
				ui.show(
					function(): boolean
						return own_call(now())
					end,
					ui.div {
						class = "tool-own-call",
						shrink = 0,
						tooltip = Tooltip { OWN_TIP },
						ui.text {
							"Zeron",
							literal = true,
							text_size = "$font.size.sm",
							color = "$text.primary",
						},
					},
					ui.show(function(): boolean
						return now().target ~= nil
					end, target_line(now, clip, text, is_cut))
				),
				if COUNTS[t.kind] or t.added ~= nil
					then ui.show(
					function(): boolean
						return now().added ~= nil
					end,
					ui.text {
						function(): string
							return `+{now().added or 0}`
						end,
						shrink = 0,
						tabular = true,
						font = "$font.mono",
						text_size = "$font.size.xs",
						color = "$success",
					}
				)
					else nil,
				if COUNTS[t.kind] or t.removed ~= nil
					then ui.show(
					function(): boolean
						local r = now().removed
						return r ~= nil and r > 0
					end,
					ui.text {
						function(): string
							return `−{now().removed or 0}`
						end,
						shrink = 0,
						tabular = true,
						font = "$font.mono",
						text_size = "$font.size.xs",
						color = "$danger",
					}
				)
					else nil,
			},
		},
		ui.show(showing, Opened { now = now, pictures = pictures, cut = is_cut }),
	}
end



return ui.component(function(props: Props): Node
	local live = props.live or function()
		return false
	end
	local own = ui.use_state(nil :: boolean?)
	local key = props.key
	local function choice(): boolean?
		return if key then GROUPS_CHOSEN:get()[key] else own:get()
	end
	local function choose(on: boolean)
		if key then
			local all = table.clone(GROUPS_CHOSEN:peek())
			all[key] = on
			GROUPS_CHOSEN:set(all)
		else
			own:set(on)
		end
	end
	local function open(): boolean
		local c = choice()
		if c ~= nil then
			return c
		end
		return live()
	end
	local opened = ui.computed(open)
	local tools = ui.computed(props.tools)
	local count = ui.computed(function(): number
		return #tools:get()
	end)
	-- Slate: a thought is a branch too (`thought_row`), so the trunk runs to
	-- the last row.
	local last_branch = ui.computed(function(): number
		return #tools:get()
	end)
	local title = ui.computed(function(): string
		local given = if props.summary then props.summary() else nil
		local s = given or summary(tools:get())
		local secs = if props.worked then props.worked() else nil
		if secs and not live() then
			return locale.s("ds.activity.worked_for", { secs = tostring(secs), summary = s })
		end
		return s
	end)
	local mounted = ui.use_state(opened:peek())
	local tree_made = ui.use_state(opened:peek())
	local unfolded = ui.use_state(opened:peek())
	local folding: (() -> ())? = nil
	ui.effect(function()
		local on = opened:get()
		if folding then
			folding()
			folding = nil
		end
		if on then
			ui.batch(function()
				tree_made:set(true)
				mounted:set(true)
			end)
		elseif mounted:peek() then
			folding = ui.after(FOLD, function()
				folding = nil
				mounted:set(false)
			end)
		end
	end)
	local Tree = ui.component(function(_: {}): Node
		local own_key = key or tostring(own)
		local heights = ui.use_state({} :: { number })
		local listed: { string } = {}
		local arriving: { [string]: boolean } = {}
		local was_mounted = false
		local line = ui.theme.get("zeron.prose.small.line") :: number
		local first_folded = THOUGHT_LINES * line + (ROW - line)
		local function height_of(t: Tool): number
			local h = MEASURED[`{own_key}:{t.id}`]
			local open = CALLS_OPEN:peek()[t.id] == true
			if t.kind ~= "thought" then
				return if open and h then h else ROW
			end
			if h and (open or h <= first_folded) then
				return h
			end
			return first_folded
		end
		ui.effect(function()
			local list = tools:get()
			local m = mounted:get()
			local n = #list
			local same = #listed <= n
				and (#listed == 0 or (list[1].id == listed[1] and list[#listed].id == listed[#listed]))
			ui.batch(function()
				if not same then
					heights:set({})
					table.clear(listed)
				end
				for i = #listed + 1, n do
					local t = list[i]
					listed[i] = t.id
					if m and was_mounted then
						arriving[t.id] = true
					end
					heights:push(height_of(t))
				end
			end)
			was_mounted = m
		end)
		local function row_view(t: Tool, index: State<number>, item: State<Tool>): Node
			local id = t.id
			local function place(): number
				return index:get()
			end
			local function resized(size: { w: number, h: number })
				local k = `{own_key}:{id}`
				if MEASURED[k] ~= size.h then
					kept_set(MEASURED, k, size.h)
				end
				local i = index:peek()
				local held = heights:peek()[i]
				if held ~= nil and held ~= size.h then
					heights:set_key(i, size.h)
				end
			end
			local function made(): Node
				return row(function(): Tool
					return item:get()
				end, function(): boolean
					return place() < last_branch:get()
				end, function(): boolean
					return live() and place() == count:get()
				end, props.open_subagent, props.thought, props.key, resized, place() < count:peek(), props.pictures)
			end
			if arriving[id] then
				arriving[id] = nil
				return ui.presence(function(): string
					return "row"
				end, made, { enter = ENTER, initial = true, w_full = true })
			end
			return made()
		end

		return ui.column {
			w_full = true,
			overflow = "hidden",
			layout = "height",
			layout_clip = true,
			layout_duration = FOLD,
			layout_ease = "outQuart",
			max_h = function(): number
				return if opened:get() and unfolded:get() then 1e6 else 0
			end,
			on_mount = function()
				if not unfolded:peek() then
					ui.after(0, function()
						unfolded:set(true)
					end)
				end
			end,
			if props.body
				then ui.presence(function(): string?
					return if mounted:get() then "body" else nil
				end, function(): Node
					return (props.body :: () -> Node)()
				end, { w_full = true })
				else ui.show(
				mounted,
				ui.list {
					w_full = true,
					virtualize = "ancestor",
					data = tools,
					key = "id",
					heights = heights,
					row = row_view,
				}
			),
		}
	end)

	local working = live()
	return ui.column {
		w_full = true,
		ui.show(
			function()
				return count:get() > 0
			end,
			ui.button {
				label = title,
				expanded = opened,
				selectable = false,
				h = HEADER,
				p = 0,
				bg = "#00000000",
				active = { bg = "#00000000" },
				w_full = true,
				items = "center",
				gap = "$space.2",
				cursor = "pointer",
				color = "$text.secondary",
				hover = { color = "$text.primary", bg = "#00000000" },
				focus = { border = 0 },
				on_click = function()
					choose(not open())
				end,
				on_press = function() end,
				on_release = function() end,
				if working then ui.show(live, status.StatusIcon { kind = "working", size = LOADER }) else nil,
				-- Slate: settled, the header has its group's glyph (T3 Code's: its
				-- last tool's), where the loader stood.
				ui.show(
					function(): boolean
						return not (working and live())
					end,
					ui.div {
						class = "activity-glyph",
						w = LOADER,
						h = LOADER,
						shrink = 0,
						Icon {
							name = function(): string
								local list = tools:get()
								local last = list[#list]
								return glyph_of(if last then last.kind else "exec")
							end :: any,
							size = LOADER,
						},
					}
				),
				FadeText { title, roll = working, glide = false, grow = 1, text_size = "$font.size.sm" },
			}
		),
		ui.show(tree_made, Tree {}),
	}
end)
