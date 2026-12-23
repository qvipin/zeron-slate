-- Slate: Zeron 0.3.27's tool rows (ds/activity), with Slate's command labels,
-- shell wrapper handling, and thought branch and fold below.
local tree_line = require("@self/tree_line")
local control = require("@self/control")
local Icon = require("@self/icon")
local FadeText = require("@self/fade_text")
local status = require("@self/status")
local ToolDetail = require("@self/tool_detail")
local EditedFiles = require("@self/edited_files")
local Markdown = require("@self/markdown")
local locale = require("@self/locale")
local ReplyPicture = require("@self/reply_picture")
local FoldButton = require("@self/fold_button")
local Tooltip = require("@self/tooltip")
local motion = require("@self/motion")
local Syntax = require("@self/syntax")

export type Kind = "exec" | "read" | "edit" | "write" | "search" | "glob" | "web" | "todo" | "agent" | "thought" | "cloud" | "git"
export type Tool = {
	id: string,
	kind: Kind,
	verb: string,
	subagent: { ref: string, title: string?, status: string? }?,
	target: string?,
	call: string?,
	call_raw: string?,
	copy_command: string?,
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
	edits: EditedFiles.Reply?,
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
-- a few hundred at most, and a megabyte's worth, as a row reads it many
-- times while it streams.
local PARSE_MOST = 32 * 1024
local LINE_MOST = 1024
local REMEMBERED_MOST = 512
local REMEMBERED_BYTES = 1024 * 1024
local function remembered(): (t: { [string]: string }, k: string, value: string) -> ()
	local n, bytes = 0, 0
	return function(t: { [string]: string }, k: string, value: string)
		if t[k] == nil then
			n += 1
			bytes += #k + #value
			if n > REMEMBERED_MOST or bytes > REMEMBERED_BYTES then
				table.clear(t)
				n, bytes = 1, #k + #value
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

-- Slate: older transcripts kept Zeron's own CLI calls private, their command
-- `zeron [redacted]` or `zeron tool call <name> … [redacted]`.
local OWN_CALL = "zeron [redacted]"
local OWN_TOOL = "^zeron tool call ([%w_.%-]+).* %[redacted%]$"
local OWN_TIP = "Zeron keeps its own tool calls out of the transcript"
-- Slate: a command's line while its call still streams.
local PLACEHOLDER: { [string]: boolean } = { ["running…"] = true, ["running..."] = true, ["Running…"] = true, ["Running..."] = true }

-- (Only a row with no output: a current call that merely ends `[redacted]`
-- shows as itself.)
local function withheld(t: Tool): boolean
	return t.output == nil and t.output_ref == nil
end

local function own_call(t: Tool): boolean
	return t.kind == "exec" and t.target == OWN_CALL and withheld(t)
end

local function own_tool(t: Tool): string?
	local target = t.target
	if t.kind ~= "exec" or not target or not withheld(t) or string.sub(target, 1, 16) ~= "zeron tool call " or #target > PARSE_MOST then
		return nil
	end
	return string.match(target, OWN_TOOL)
end

local function private_call(t: Tool): boolean
	return own_call(t) or own_tool(t) ~= nil
end

-- Slate: a shell command's row (its verb "Ran"), not a tool's ("Used …").
local function is_command(t: Tool): boolean
	return t.kind == "exec" and t.verb == "Ran"
end

-- The host also uses exec for MCP and named tools. These have a tool name
-- and optional arguments, so they need a different inspector from a shell.
local function is_tool_call(t: Tool): boolean
	return t.kind == "exec" and t.verb == "Used" and not t.prose
end

local function raw_command(t: Tool): string
	return if type(t.call_raw) == "string" and t.call_raw ~= ""
		then t.call_raw
		elseif type(t.call) == "string" and t.call ~= "" then t.call
		else (t.target or "")
end

-- Slate: the command an opened row shows, its wrapper off: its whole call
-- when it has one (a command of many lines), else its target.
local function command_of(t: Tool): string
	local raw = raw_command(t)
	if PLACEHOLDER[raw] then
		return ""
	end
	return if is_command(t) then without_wrapper(raw) else raw
end

-- Slate: name calls to a Zeron or MCP tool, with the actual shell command
-- still available in the expanded card.
local function named_call(command: string): string?
	if string.sub(command, 1, 5) ~= "zeron" or #command > PARSE_MOST then
		return nil
	end
	-- (A command substituted into it, `$(…)` or backticks, runs too.)
	if string.find(command, "$(", 1, true) or string.find(command, "`", 1, true) then
		return nil
	end
	-- (One plain invocation only, read as the shell reads it: anything past a
	-- separator, `&&`, `;`, `|`, keeps the whole command on the line.)
	local words = shell_words(command)
	if not words or words[1] ~= "zeron" or words[3] ~= "call" then
		return nil
	end
	local function ident(w: string?): boolean
		return w ~= nil and string.match(w, "^[%w_.%-]+$") ~= nil
	end
	if words[2] == "tool" and ident(words[4]) then
		return `zeron.{words[4]}`
	elseif words[2] == "mcp" and ident(words[4]) and ident(words[5]) then
		return `{words[4]}.{words[5]}`
	end
	return nil
end

local function line_of(t: Tool): string
	-- Slate: Zeron's own calls, a streaming placeholder and a command's wrapper.
	if own_call(t) then
		return "Zeron"
	end
	local legacy = own_tool(t)
	if legacy then
		return `zeron.{legacy}`
	end
	if is_command(t) then
		local command = command_of(t)
		return named_call(command) or one_line(command)
	end
	local target = t.target or ""
	return if t.kind == "exec" and PLACEHOLDER[target] then "" else one_line(target)
end

-- Slate: a row's verb. A command still running reads "Running" (T3 Code
-- words a command in flight in the present), "Running…" before its words
-- arrive; Zeron's own calls read "Used".
local function verb_of(t: Tool, running: boolean, as_command: boolean?): string
	if private_call(t) then
		return "Used"
	end
	if is_command(t) then
		local command = command_of(t)
		-- (An opened card's header shows the real command, so it reads "Ran".)
		if not as_command and named_call(command) then
			return "Used"
		end
		-- (Settled, a call that never got its words is plain "Ran", the
		-- placeholder off its line: `line_of`.)
		if t.exit_code == nil and (t.live == true or running) then
			return if command == "" then "Running…" else "Running"
		end
	end
	return t.verb or ""
end

-- Slate: the row's whole line, for its label.
local function label_of(t: Tool, running: boolean): string
	local verb, line = verb_of(t, running), line_of(t)
	return if verb == "" then line elseif line ~= "" then `{verb} {line}` else verb
end

local function tool_pictures(now: () -> Tool, shown: ReplyPicture.Pictures): Node
	local function entries(): { ReplyPicture.Entry }
		local out = {}
		for _, it in now().pictures or {} do
			table.insert(out, { src = it.path, alt = it.name or "" })
		end
		return out
	end
	local t = now()
	local group_id = (t :: any)._list_key or t.id or ""
	return ReplyPicture.Thumbs { pictures = shown, items = entries, group = `tool:{group_id}`, set = entries }
end

-- Slate draws the command or tool arguments. Keep the native detail view
-- for results, including deferred output, patches and retry controls.
local function detail_of(t: Tool): Tool
	if not (is_command(t) or is_tool_call(t)) or t.prose or (t.call == nil and t.call_raw == nil) then
		return t
	end
	local shown = table.clone(t)
	shown.call = nil
	shown.call_raw = nil
	return shown
end

-- Slate: ToolDetail's output line, so the command reads as its output does.
local COMMAND_LINE = 19
-- Slate: a command this long may be cut off on its line, so its row opens.
local LONG_COMMAND = 64

-- Slate: the whole command, wrapped, shell-highlighted (Zeron's own syntax
-- runs), under a faint `$`, as Slate's opened command showed before.
local function full_command_block(command: () -> string): Node
	return ui.column {
		w_full = true,
		min_w = 0,
		ui.div { w_full = true, h = 1, bg = "$border.subtle", shrink = 0 },
		ui.row {
			w_full = true,
			min_w = 0,
			px = "$space.3",
			py = "$zeron.space.snug",
			gap = "$space.2",
			items = "start",
			class = "tool-full-command",
			ui.text {
				"$",
				literal = true,
				shrink = 0,
				selectable = false,
				font = "$font.mono",
				text_size = "$font.size.sm",
				line_height = ui.raw(COMMAND_LINE, "ToolDetail's output line"),
				color = "$text.tertiary",
			},
			ui.presence(command, function(cmd: string): Node
				local props: { [any]: any } = {
					grow = 1,
					min_w = 0,
					wrap = true,
					font = "$font.mono",
					text_size = "$font.size.sm",
					line_height = ui.raw(COMMAND_LINE, "ToolDetail's output line"),
					color = "$text.primary",
				}
				if #cmd <= PARSE_MOST and Syntax.highlighter("shell") ~= nil then
					for i, line in Syntax.lines(cmd, "shell") do
						if i > 1 then
							table.insert(props, ui.span { "\n", literal = true })
						end
						for _, run in line do
							table.insert(props, ui.span { run.text, color = run.color, literal = true })
						end
					end
				else
					table.insert(props, ui.span { cmd, literal = true })
				end
				return ui.rich(props)
			end),
		},
	}
end

-- Zeron formats a saved MCP call as "server · tool" followed by optional
-- JSON. Only remove that first line if it names the tool in this row.
local function arguments_of(t: Tool): string?
	local call = t.call
	if not call or call == "" then return nil end
	local newline = call:find("\n", 1, true)
	local head = if newline then call:sub(1, newline - 1) else call
	if head == t.target or head:gsub(" · ", ".", 1) == t.target then
		call = if newline then call:sub(newline + 1) else ""
	end
	return if call:find("%S") then call else nil
end

-- These describe the operation, never the result of a particular call.
local TOOL_HELP: { [string]: { string } } = {
	["zeron.zeron_discover"] = { "Finds available tools and their parameters.", "查找可用工具及其参数。" },
	["zeron.list_harnesses"] = { "Lists agent providers and their connection status.", "列出智能体提供商及其连接状态。" },
	["zeron.list_models"] = { "Lists the models offered by an agent provider.", "列出智能体提供商支持的模型。" },
}

local function tool_inspector(now: () -> Tool, detail: State<Tool>): Node
	local zh = ui.locale.current == "zh-Hans"
	local args = ui.computed(function(): string? return arguments_of(now()) end)
	local function id(): string return now().id or "" end
	return ui.column {
		class = "tool-inspector", w_full = true, min_w = 0,
		ui.div { w_full = true, h = 1, bg = "$border.subtle" },
		ui.column {
			w_full = true, min_w = 0, px = "$space.3", py = "$space.2", gap = "$space.1",
			ui.presence(function(): string?
				local help = TOOL_HELP[now().target or ""]
				return if help and not args:get() and not ToolDetail.has(detail:get() :: any)
					then help[if zh then 2 else 1] else nil
			end, function(text: string): Node
				return ui.text { text, wrap = true, text_size = "$font.size.sm", color = "$text.primary" }
			end, { w_full = true }),
			ui.show(function(): boolean return id() ~= "" end, ui.row {
				w_full = true, items = "center", gap = "$space.2",
				ui.text { if zh then "调用 ID" else "Call ID", shrink = 0, text_size = "$font.size.sm", color = "$text.tertiary" },
				ui.text { id, literal = true, min_w = 0, shrink = 1, truncate = true,
					font = "$font.mono", text_size = "$font.size.sm", color = "$text.secondary" },
				ToolDetail.CopyButton { text = id, compact = true },
			}),
			ui.presence(function(): string? return args:get() end, function(text: string): Node
				local _, breaks = text:gsub("\n", "")
				local code = ui.scroll_x {
					w_full = true, fade_x = { 12, 24 }, fade_overflow = true,
					ToolDetail.highlighted_node(text, "json", {
						class = "tool-arguments", shrink = 0,
						line_height = ui.raw(COMMAND_LINE, "match tool output"),
					}),
				}
				return ui.column {
					w_full = true, min_w = 0,
					ui.row {
						w_full = true, gap = "$space.2", items = "center",
						ui.text { if zh then "参数" else "Arguments", text_size = "$font.size.sm", color = "$text.tertiary" },
						ToolDetail.CopyButton { text = function() return text end, compact = true },
					},
					if breaks >= 12 then ui.scroll {
						w_full = true, h = 12 * COMMAND_LINE, fade = { 12, 12 }, fade_overflow = true, code,
					} else code,
				}
			end, { w_full = true }),
			ui.show(function(): boolean
				local t = detail:get()
				return not args:get() and not ToolDetail.has(t :: any) and not (t.pictures and #t.pictures > 0)
			end, ui.text {
				function(): string
					-- (Its name is all the transcript has: Zeron leaves the rest
					-- out of it, though the agent's own log may have it.)
					if now().failed then return if zh then "调用失败。Zeron 不在聊天中保留其详细信息。" else "Call failed. Zeron keeps its details out of the chat." end
					if now().live then return if zh then "正在运行…" else "Running…" end
					return if zh then "Zeron 不在聊天中保留此调用的详细信息。" else "Zeron keeps this call’s details out of the chat."
				end,
				wrap = true, text_size = "$font.size.sm", color = "$text.secondary",
			}),
		},
	}
end

local Opened = ui.component(function(props: { now: () -> Tool, edits: EditedFiles.Reply?, pictures: ReplyPicture.Pictures?, command: (() -> string?)? }): Node
	local now = props.now
	local pictures = props.pictures
	local command = props.command
	local detail_tool = ui.computed(function(): Tool
		return detail_of(now())
	end)
	return ui.column {
		w_full = true,
		min_w = 0,
		if is_tool_call(now()) then tool_inspector(now, detail_tool) else nil,
		if command
			then ui.show(function(): boolean
				return command() ~= nil
			end, function(): Node
				return full_command_block(function(): string
					return command() or ""
				end)
			end)
			else nil,
		if pictures
			then ui.show(
				function(): boolean
					local list = now().pictures
					return list ~= nil and #list > 0
				end,
				function(): Node
					return ui.div {
						px = "$space.3",
						py = "$space.2",
						tool_pictures(now, pictures),
					}
				end
			)
			else nil,
		ui.show(
			function(): boolean
				return ToolDetail.has(detail_tool:get() :: any)
			end,
			function(): Node
				return ToolDetail.ToolDetail {
					tool = function()
						return detail_tool:get() :: any
					end,
					embedded = true,
				}
			end
		),
		-- Keep native inline and deferred patches on the regular ToolDetail path.
		ui.show(function(): boolean
			local t = now()
			return (t.kind == "edit" or t.kind == "write") and not t.diff and not t.diff_ref
		end, function(): Node
			return EditedFiles.Inspect(now, props.edits)
		end),
	}
end)

local function single_line_command(t: Tool): string
	local command = command_of(t)
	local nl = string.find(command, "\n", 1, true)
	local first = if nl then string.sub(command, 1, nl - 1) else command
	return (string.gsub(first, "%s+$", ""))
end

local function copy_command_text(t: Tool): string
	-- (Exactly as given: a wrapper's options, `-o pipefail`, change what it does.)
	if type(t.copy_command) == "string" and t.copy_command ~= "" then
		return t.copy_command
	end
	return ""
end

local function target_line(now: () -> Tool): Node
	-- (Zeron 0.3.30: the fade only where the line runs past its room, the
	-- engine's own `fade_overflow`, rather than two measured refs read on
	-- every frame. Slate: `relative`, for its own call's cover below.)
	return ui.row {
		shrink = 1,
		min_w = 0,
		overflow = "hidden",
		items = "center",
		relative = true,
		fade_x = { 0, 24 },
		fade_overflow = true,
		ui.text {
			function(): string
				return line_of(now())
			end,
			shrink = 0,
			literal = true,
			font = "$font.mono",
			text_size = "$font.size.sm",
			color = "$text.primary",
		},
		ui.show(function(): boolean
			return private_call(now())
		end, function(): Node
			return ui.div {
				class = "tool-own-call",
				absolute = true,
				left = 0,
				top = 0,
				right = 0,
				bottom = 0,
				tooltip = Tooltip { OWN_TIP },
			}
		end),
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
local anon_gen = 0

local THOUGHT_LINES = 4
local THOUGHT_FADE = 1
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

local function fallback_identity(t: any): string?
	if type(t.execution_key) == "string" and t.execution_key ~= "" then
		return `exec:{#t.execution_key}:{t.execution_key}`
	end
	if type(t.output_ref) == "string" and t.output_ref ~= "" then
		return `out:{#t.output_ref}:{t.output_ref}`
	end
	if type(t.diff_ref) == "string" and t.diff_ref ~= "" then
		return `diff:{#t.diff_ref}:{t.diff_ref}`
	end
	if type(t.subagent) == "table" and type(t.subagent.ref) == "string" and t.subagent.ref ~= "" then
		return `sub:{#t.subagent.ref}:{t.subagent.ref}`
	end
	return nil
end

type DirtyEntry = {
	ref: any,
	id: any,
	kind: any,
	verb: any,
	target: any,
	call: any,
	out: any,
	diff: any,
	stats: any,
	pictures: any,
	key: string,
}

local function same_row_snapshot(e: DirtyEntry, t: any): boolean
	return e.id == t.id
		and e.kind == t.kind
		and e.verb == t.verb
		and e.target == t.target
		and e.call == t.call
		and e.out == t.output
		and e.diff == t.diff
		and e.stats == t.stats
		and e.pictures == t.pictures
end

local function key_of(t: any): string
	if type(t) ~= "table" then
		return ""
	end
	return (t._list_key or t.id or "") :: string
end

-- Slate: where a tool row's glyph and words stand (Zeron 0.3.27's header:
-- past the branch by its inset, `$zeron.space.snug`, then `$space.2` to its
-- words), so a thought's glyph and words line up with them.
local function tool_glyph_left(): number
	-- (And the 1 of the header button's edge, its focus ring's room.)
	return BRANCH_END + ((ui.theme.get("zeron.space.snug") :: number?) or 10) + 1
end
local function tool_glyph_gap(): number
	return (ui.theme.get("space.2") :: number?) or 8
end

local function thought_row(
	now: () -> Tool,
	below: () -> boolean,
	writing: Writing?,
	group: string?,
	resized: ((size: { w: number, h: number }) -> ())?
): Node
	local id = key_of(now())
	local line = ui.theme.get("zeron.prose.small.line") :: number
	local folded_h = THOUGHT_LINES * line
	-- Match FoldButton's horizontal padding and leave the same gap above it.
	local inset = (ui.theme.get("zeron.space.tight") :: number?) or 6
	local body = ui.ref()
	local function is_open(): boolean
		return CALLS_OPEN:get()[id] == true
	end
	local function set_open(on: boolean)
		CALLS_OPEN:set_key(id, if on then true else nil)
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
		pb = function(): string | number
			return if long:get() then "$space.1" else 0
		end,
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
			left = ui.raw(tool_glyph_left(), "where a tool row's glyph stands: past the branch, by its header's inset"),
			top = (ROW - GLYPH_SIZE) / 2,
			w = GLYPH_SIZE,
			h = GLYPH_SIZE,
			color = "$text.secondary",
			Icon { name = GLYPH.thought, size = GLYPH_SIZE },
		},
		ui.div {
			w_full = true,
			min_w = 0,
			pl = ui.raw(tool_glyph_left() + GLYPH_SIZE + tool_glyph_gap(), "where a tool row's words start"),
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
						return if long:get() then FoldButton.HEIGHT + inset else 0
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
						-- The label shares the markdown edge. Keep the button's hit area.
						place = {
							absolute = true,
							left = -inset,
							bottom = 0,
							bg = "#00000000",
						},
					}
				),
			},
		},
	}
end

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
	pictures: ReplyPicture.Pictures?,
	edits: EditedFiles.Reply?
): Node
	local t = now()
	if t.kind == "thought" then
		return thought_row(now, below, writing, group, resized)
	end
	local function tint(): string
		return if now().failed then "$danger" else "$text.secondary"
	end
	local id = key_of(t)
	local function has_call(): boolean
		return now().call ~= nil
	end
	local function has_detail(): boolean
		return ToolDetail.has(detail_of(now()) :: any)
	end
	local function has_pictures(): boolean
		local list = now().pictures
		return pictures ~= nil and list ~= nil and #list > 0
	end
	-- Slate: the opened header's command, measured, so one it cuts off shows
	-- whole under it. (Only the opened card measures: whether a row opens
	-- never rests on a measure, or the header it swaps would move it.)
	local head_refs = { clip = ui.ref(), text = ui.ref() }
	local function head_cut(): boolean
		return (head_refs.text.width or 0) > (head_refs.clip.width or 0) + 0.5
	end
	-- Slate: a command still running doesn't open until some of its output has
	-- come (then it opens to it, live, as a settled one does).
	local function in_flight(): boolean
		local n = now()
		if not is_command(n) or n.exit_code ~= nil or not (n.live == true or running()) then
			return false
		end
		return type(n.output) ~= "string" or string.find(n.output, "%S") == nil
	end
	-- Slate: a command whose line may not show it all: one of many lines, a
	-- named call (`Used zeron.…`), or a long one.
	local function command_hidden(): string?
		local n = now()
		if not is_command(n) or n.prose or private_call(n) then
			return nil
		end
		local c = command_of(n)
		if c == "" then
			return nil
		end
		if string.find(c, "\n", 1, true) or named_call(c) or #c > LONG_COMMAND then
			return c
		end
		return nil
	end
	-- Slate: the whole command an opened row shows under its header, when the
	-- header doesn't: of many lines, or cut off there (or long, with nothing
	-- else to show). A named call's header already shows its real command.
	local function full_command(): string?
		local n = now()
		if not is_command(n) or n.prose or private_call(n) then
			return nil
		end
		local c = command_of(n)
		if c == "" then
			return nil
		end
		if string.find(c, "\n", 1, true) or head_cut() then
			return c
		end
		if #c > LONG_COMMAND and not has_detail() and not has_pictures() then
			return c
		end
		return nil
	end
	local function has_expandable(): boolean
		local n = now()
		-- (Slate: a command still running opens too, to its whole command
		-- while nothing has come out of it yet.)
		if private_call(n) then
			return false
		end
		if is_tool_call(n) then return true end
		if in_flight() and is_command(n) and not n.prose then
			return true
		end
		if is_command(n) and not n.prose then
			-- (Zeron's exact command or a copy of it: its line may not show it
			-- as it is, whitespace folded or cut off, so it opens to it.)
			local exact = (type(n.call) == "string" and n.call ~= "") or (type(n.copy_command) == "string" and n.copy_command ~= "")
			return exact or command_hidden() ~= nil or has_detail() or has_pictures()
		end
		return COUNTS[n.kind] == true or has_call() or has_detail() or has_pictures()
	end
	local function showing(): boolean
		if not has_expandable() then
			return false
		end
		return CALLS_OPEN:get()[id] == true
	end
	local function lane(): any
		return if open_subagent then (now() :: any).subagent else nil
	end
	-- Slate: a row reads as pressable only while pressing it does something.
	local function can_open(): boolean
		return lane() ~= nil or has_expandable()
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
			return now().verb or ""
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
			local v = n.verb or ""
			return if n.target then `{v} {line_of(n)}` else v
		end
	end
	local function toggle()
		local sub = lane()
		if sub and open_subagent then
			open_subagent(sub)
			return
		end
		if has_expandable() then
			CALLS_OPEN:set_key(id, if showing() then nil else true)
		end
	end
	local function glyph_node(): Node
		return ui.div {
			w = GLYPH_SIZE,
			h = GLYPH_SIZE,
			shrink = 0,
			items = "center",
			justify = "center",
			ui.show(
				reviewed(now),
				function(): Node
					return review_glyph(now, GLYPH_SIZE)
				end,
				function(): Node
					return ui.div {
						color = tint,
						if settled
							then Icon { name = glyph_of(t.kind), size = GLYPH_SIZE }
							else ui.show(
								running,
								function(): Node
									return status.StatusIcon { kind = "working", size = GLYPH_SIZE }
								end,
								function(): Node
									return Icon {
										name = glyph_of(t.kind),
										size = GLYPH_SIZE,
									}
								end
							),
					}
				end
			),
		}
	end
	local function standard_header(opens: boolean): Node
		return ui.button {
			w_full = true,
			min_w = 0,
			h = ROW - 2,
			pl = "$zeron.space.snug",
			pr = "$space.2",
			gap = "$space.2",
			items = "center",
			overflow = "hidden",
			bg = function(): string
				return if showing() then "$surface.base" else "#00000000"
			end,
			hover = if opens then { bg = "$hover" } else { bg = "#00000000" },
			active = if opens then { bg = "$pressed" } else { bg = "#00000000" },
			focusable = opens,
			focus = if opens then control.ring else { border = 0 },
			selectable = false,
			label = label,
			expanded = if opens then showing else nil,
			cursor = if opens then "pointer" else nil,
			on_click = if opens then toggle else nil,
			glyph_node(),
			ui.row {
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
				ui.show(function(): boolean
					return line_of(now()) ~= ""
				end, function(): Node
					return target_line(now)
				end),
				if COUNTS[t.kind] or t.added ~= nil
					then ui.show(
					function(): boolean
						return now().added ~= nil
					end,
					function(): Node
						return ui.text {
							function(): string
								return `+{now().added or 0}`
							end,
							shrink = 0,
							tabular = true,
							font = "$font.mono",
							text_size = "$font.size.xs",
							color = "$success",
						}
					end
				)
					else nil,
				if COUNTS[t.kind] or t.removed ~= nil
					then ui.show(
					function(): boolean
						local r = now().removed
						return r ~= nil and r > 0
					end,
					function(): Node
						return ui.text {
							function(): string
								return `−{now().removed or 0}`
							end,
							shrink = 0,
							tabular = true,
							font = "$font.mono",
							text_size = "$font.size.xs",
							color = "$danger",
						}
					end
				)
					else nil,
			},
			ui.show(
				function(): boolean
					return lane() == nil and has_expandable()
				end,
				function(): Node
					return ui.div {
						w = 14,
						h = 14,
						shrink = 0,
						items = "center",
						justify = "center",
						color = function(): string
							return if showing() then "$text.secondary" else "$text.tertiary"
						end,
						Icon {
							name = function()
								return if showing() then "alt-arrow-down" else "alt-arrow-right"
							end,
							size = 12,
						},
					}
				end
			),
			ui.show(
				function(): boolean
					return lane() ~= nil
				end,
				function(): Node
					return ui.div {
						w = 14,
						h = 14,
						shrink = 0,
						items = "center",
						justify = "center",
						color = "$text.tertiary",
						Icon { name = "arrow-up-right", size = 12 },
					}
				end
			),
		}
	end
	local function expanded_exec_header(): Node
		return ui.row {
			w_full = true,
			min_w = 0,
			h = ROW - 2,
			pl = "$zeron.space.snug",
			pr = "$space.1",
			gap = "$space.2",
			items = "center",
			bg = "$surface.base",
			-- Slate: the whole bar closes it, as its "Ran" and its chevron do
			-- (its copy button its own).
			cursor = "pointer",
			on_click = toggle,
			ui.row {
				grow = 1,
				min_w = 0,
				gap = "$space.1",
				items = "center",
				ui.button {
					h = 24,
					p = 0,
					gap = "$space.2",
					shrink = 0,
					items = "center",
					rounded = "$radius.sm",
					bg = "#00000000",
					color = "$text.secondary",
					hover = { bg = "#00000000", color = "$text.primary" },
					active = { bg = "#00000000", color = "$text.primary" },
					focus = control.ring,
					selectable = false,
					label = label,
					expanded = true,
					cursor = "pointer",
					on_click = toggle,
					glyph_node(),
					ui.text {
						function(): string
							return verb_of(now(), running(), true)
						end,
						literal = true,
						shrink = 0,
						text_size = "$font.size.sm",
					},
				},
				ui.scroll_x {
					ref = head_refs.clip,
					grow = 1,
					min_w = 0,
					fade_x = { 12, 24 },
					fade_overflow = true,
					class = "tool-command-scroll",
					ui.row {
						ref = head_refs.text,
						shrink = 0,
						ui.presence(function(): string
							return single_line_command(now())
						end, function(cmd: string): Node
							return ToolDetail.highlighted_node(cmd, "shell", {
								shrink = 0,
								pr = "$space.2",
								color = "$text.primary",
							})
						end),
					},
				},
			},
			ui.row {
				shrink = 0,
				gap = ui.raw(2, "tight icon pair"),
				items = "center",
				selectable = false,
				ui.show(
					function(): boolean
						return copy_command_text(now()) ~= ""
					end,
					function(): Node
						return ToolDetail.CopyButton {
							text = function(): string
								return copy_command_text(now())
							end,
							compact = true,
						}
					end
				),
				ui.button {
					label = locale.t("common.close"),
					w = 22,
					h = 22,
					p = 0,
					shrink = 0,
					items = "center",
					justify = "center",
					rounded = "$radius.sm",
					bg = "#00000000",
					color = "$text.tertiary",
					hover = { bg = "$hover", color = "$text.primary" },
					active = { bg = "$pressed" },
					focus = control.ring,
					cursor = "pointer",
					selectable = false,
					on_click = toggle,
					Icon { name = "alt-arrow-down", size = 12 },
				},
			},
		}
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
				c:fill(branch_of(h, below()), "$zeron.tree")
			end,
		},
		ui.column {
			w_full = true,
			pl = ui.raw(BRANCH_END, "past the tree's branch"),
			pb = function(): string | number
				return if showing() then "$zeron.space.tight" else 0
			end,
			ui.column {
				w_full = true,
				min_w = 0,
				rounded = ui.raw(10, "Synara's card corner (0.65rem), as the edited-files card"),
				overflow = "hidden",
				border = 1,
				border_color = function(): string
					return if showing() then "$zeron.prose.code.edge" else "#00000000"
				end,
				bg = function(): string
					return if showing() then "$zeron.prose.code.bg" else "#00000000"
				end,
				if t.kind == "exec" and not is_tool_call(t)
					then ui.show(showing, expanded_exec_header, function(): Node
						return ui.show(can_open, function(): Node
							return standard_header(true)
						end, function(): Node
							return standard_header(false)
						end)
					end)
					else ui.show(can_open, function(): Node
						return standard_header(true)
					end, function(): Node
						return standard_header(false)
					end),
				ui.show(showing, function(): Node
					return Opened { now = now, edits = edits, pictures = pictures, command = full_command }
				end),
			},
		},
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
			GROUPS_CHOSEN:set_key(key, on)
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
	local group_key = key or tostring(own)
	local prev_dirty: { DirtyEntry }? = nil
	local tools = ui.computed(function(): { Tool }
		local raw = props.tools()
		if type(raw) ~= "table" then
			prev_dirty = nil
			return {}
		end
		local n_raw = #raw
		if n_raw == 0 then
			prev_dirty = nil
			return raw
		end
		if n_raw == 1 then
			local first = raw[1]
			if type(first) == "table" and type(first.id) == "string" and first.id ~= "" then
				prev_dirty = nil
				return raw
			end
		end
		local id_counts: { [string]: number } = {}
		local dirty = false
		for i = 1, n_raw do
			local t = raw[i]
			if type(t) ~= "table" or type(t.id) ~= "string" or t.id == "" or id_counts[t.id] ~= nil then
				dirty = true
				break
			end
			id_counts[t.id] = 1
		end
		if not dirty then
			prev_dirty = nil
			return raw
		end
		table.clear(id_counts)
		local fb_counts: { [string]: number } = {}
		local rows: { any } = {}
		for i = 1, n_raw do
			local t = raw[i]
			if type(t) == "table" then
				table.insert(rows, t)
				if type(t.id) == "string" and t.id ~= "" then
					id_counts[t.id] = (id_counts[t.id] or 0) + 1
				end
				local fb = fallback_identity(t)
				if fb then
					fb_counts[fb] = (fb_counts[fb] or 0) + 1
				end
			end
		end
		local used_keys: { [string]: boolean } = {}
		local assigned: { [number]: string } = {}
		local pending: { number } = {}
		for i = 1, #rows do
			local t = rows[i]
			if type(t.id) == "string" and t.id ~= "" and id_counts[t.id] == 1 then
				used_keys[t.id] = true
			end
		end
		for i = 1, #rows do
			local t = rows[i]
			if type(t.id) == "string" and t.id ~= "" and id_counts[t.id] == 1 then
				continue
			end
			local fb = fallback_identity(t)
			if fb and fb_counts[fb] == 1 then
				local k = `{group_key}\0fb\0{fb}`
				if not used_keys[k] then
					used_keys[k] = true
					assigned[i] = k
					continue
				end
			end
			table.insert(pending, i)
		end
		local next_dirty: { DirtyEntry } = {}
		if #pending > 0 then
			local prev = prev_dirty
			local prev_used: { [number]: boolean } = {}
			if prev and #prev > 0 then
				local by_ref: { [any]: { number } } = {}
				for pi = 1, #prev do
					local r = prev[pi].ref
					local list = by_ref[r]
					if not list then
						list = {}
						by_ref[r] = list
					end
					table.insert(list, pi)
				end
				local cur_ref_count: { [any]: number } = {}
				for _, idx in pending do
					local r = rows[idx]
					cur_ref_count[r] = (cur_ref_count[r] or 0) + 1
				end
				for _, idx in pending do
					local r = rows[idx]
					local list = by_ref[r]
					if list and #list == 1 and cur_ref_count[r] == 1 then
						local pi = list[1]
						local cand = prev[pi].key
						if not prev_used[pi] and not used_keys[cand] and same_row_snapshot(prev[pi], r) then
							prev_used[pi] = true
							used_keys[cand] = true
							assigned[idx] = cand
						end
					end
				end
			end
			for _, idx in pending do
				local r = rows[idx]
				local k = assigned[idx]
				if not k then
					repeat
						anon_gen += 1
						k = `{group_key}\0__anon:{anon_gen}`
					until not used_keys[k]
					used_keys[k] = true
					assigned[idx] = k
				end
				table.insert(next_dirty, {
					ref = r,
					id = r.id,
					kind = r.kind,
					verb = r.verb,
					target = r.target,
					call = r.call,
					out = r.output,
					diff = r.diff,
					stats = r.stats,
					pictures = r.pictures,
					key = k,
				})
			end
		end
		prev_dirty = if #next_dirty > 0 then next_dirty else nil
		local out: { Tool } = {}
		for i = 1, #rows do
			local t = rows[i]
			local k = assigned[i]
			if k then
				local copy: any = table.clone(t)
				copy._list_key = k
				table.insert(out, copy)
			else
				table.insert(out, t)
			end
		end
		return out
	end)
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
	local chevron_open = ui.use_state(opened:peek())
	local tree_made = ui.use_state(opened:peek())
	local unfolded = ui.use_state(opened:peek())
	local folding: (() -> ())? = nil
	ui.effect(function()
		local on = opened:get()
		chevron_open:set(on)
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
		local own_key = group_key
		local heights = ui.use_state({} :: { number })
		local listed: { string } = {}
		local arriving: { [string]: boolean } = {}
		local was_mounted = false
		local line = ui.theme.get("zeron.prose.small.line") :: number
		local first_folded = THOUGHT_LINES * line + (ROW - line)
		local function height_of(t: Tool): number
			local h = MEASURED[`{own_key}:{key_of(t)}`]
			local open = CALLS_OPEN:peek()[key_of(t)] == true
			if t.kind ~= "thought" then
				if not open then
					return ROW
				end
				if h then
					return h
				end
				-- Reasonable initial height estimate for unmeasured expanded tool cards so
				-- first-scroll virtualization doesn't resize every row from 26 px to 340 px.
				if type(t.diff) == "table" and type((t.diff :: any).lines) == "table" then
					local n = #((t.diff :: any).lines)
					return ROW + math.min(340, math.max(60, n * 21 + 48))
				end
				if type(t.stats) == "table" and #(t.stats :: any) > 0 then
					return ROW + math.min(260, #(t.stats :: any) * 24 + 32)
				end
				if type(t.output) == "string" and t.output ~= "" then
					local _, nl = string.gsub(t.output, "\n", "")
					return ROW + math.min(286, math.max(52, (nl + 1) * 19 + 46))
				end
				return ROW + 84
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
				and (#listed == 0 or (key_of(list[1]) == listed[1] and key_of(list[#listed]) == listed[#listed]))
			ui.batch(function()
				if not same then
					heights:set({})
					table.clear(listed)
				end
				for i = #listed + 1, n do
					local t = list[i]
					local tk = key_of(t)
					listed[i] = tk
					if m and was_mounted then
						arriving[tk] = true
					end
					heights:push(height_of(t))
				end
			end)
			was_mounted = m
		end)
		local function row_view(t: Tool?, index: State<number>, item: State<Tool>): Node
			if type(t) ~= "table" then
				return ui.div {}
			end
			local id = key_of(t)
			local function place(): number
				return index:get()
			end
			local function resized(size: { w: number, h: number })
				local k = `{own_key}:{id}`
				local prev = MEASURED[k]
				if prev == nil or math.abs(prev - size.h) >= 0.5 then
					kept_set(MEASURED, k, size.h)
				end
				local i = index:peek()
				local held = heights:peek()[i]
				if held ~= nil and math.abs(held - size.h) >= 0.5 then
					heights:set_key(i, size.h)
				end
			end
			local last: Tool = t
			local function made(): Node
				return row(function(): Tool
					local cur = item:get()
					if type(cur) == "table" then
						last = cur
					end
					return last
				end, function(): boolean
					return place() < last_branch:get()
				end, function(): boolean
					return live() and place() == count:get()
				end, props.open_subagent, props.thought, props.key, resized, place() < count:peek(), props.pictures, props.edits)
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
					key = key_of,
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
				ui.div {
					w = LOADER,
					h = LOADER,
					shrink = 0,
					items = "center",
					justify = "center",
					if working
						then ui.show(
							live,
							status.StatusIcon { kind = "working", size = LOADER },
							ui.div {
								w = 12,
								h = 12,
								items = "center",
								justify = "center",
								color = "$text.tertiary",
								rotate = motion.spring(chevron_open, { from = 0, to = 90, stiffness = 380, damping = 30 }),
								Icon { name = "alt-arrow-right", size = 12 },
							}
						)
						else ui.div {
							w = 12,
							h = 12,
							items = "center",
							justify = "center",
							color = "$text.tertiary",
							rotate = motion.spring(chevron_open, { from = 0, to = 90, stiffness = 380, damping = 30 }),
							Icon { name = "alt-arrow-right", size = 12 },
						},
				},
				FadeText { title, roll = working, glide = false, grow = 1, text_size = "$font.size.sm" },
			}
		),
		ui.show(tree_made, Tree {}),
	}
end)
