-- A turn Zeron cut off. The engine leaves its reason in the reply as one
-- quoted line ("> Run interrupted by engine shutdown"), the same whether the
-- chat picked itself back up or not. Where nothing did, this is a card with
-- Continue; else one line, which what follows needs no more than. A reply whose
-- connection dropped is the same. And, beside the working words, one that has
-- written nothing since the computer slept.
local Icon = require("@self/icon")
local control = require("@self/control")
local Note = require("@self/interrupted_note")
local TREE = require("@self/tree_line").TREE

local M = {}

-- The chat the transcript shows, as its page knows it.
export type Chat = {
	running: () -> boolean,
	-- Whether a message can be sent to it from here.
	can: () -> boolean,
	-- Asks it to go on (stopping a turn still marked running first).
	go: () -> (),
	-- It was cut off by the computer's sleep, and is about to be asked to.
	held: () -> boolean,
	-- Its reply has written nothing since the computer woke; and, it has.
	silent: () -> boolean,
	moved: () -> (),
	-- Whether a reply ended as the computer slept (`on`: it went on after).
	slept: (m: any, on: boolean) -> boolean,
}

-- (A run of a paragraph takes a number: `font.weight.medium`.)
local MEDIUM = 500

-- The edited files' Review: a hairline, no fill.
local function pill(words: string, on_click: () -> ()): Node
	return ui.button {
		label = words,
		shrink = 0,
		px = "$zeron.space.snug", py = "$zeron.space.hair",
		rounded = "$radius.md", border = 1, border_color = "$border",
		bg = "#00000000", color = "$text.primary",
		hover = { bg = "$zeron.secondary.hover" },
		active = { bg = "$zeron.secondary.active" },
		focus = control.ring,
		cursor = "pointer",
		on_click = on_click,
		ui.text { words, text_size = "$font.size.sm", weight = "$font.weight.regular" },
	}
end

-- What a chat that was cut off is asked.
M.ASK = "Continue where you left off."

M.read = Note.read
M.fold = Note.fold

-- A run of a long settled reply's blocks, which are the host's (src/chat.rs
-- `set_aside`).
M.run = function(id: string, key: string): { any }
	local ok, list = pcall(ui.call_sync, "chat.reply_run", { id = id, key = key })
	return if ok and type(list) == "table" then list else {}
end

-- What a reply ends on, if it was cut off there.
function M.last(m: any): any
	local runs = m.runs
	if m.blocks == nil and runs and #runs > 0 then
		return Note.last(M.run(m.id, runs[#runs].key))
	elseif m.blocks and #m.blocks > 0 then
		return Note.last(m.blocks)
	end
	return Note.read(m.text)
end
-- Whether it went on past one of its blocks.
local function past(m: any, block: string): boolean
	if m.blocks then
		return Note.past(m.blocks, block) == true
	end
	local runs = m.runs or {}
	for i = #runs, 1, -1 do
		local list = M.run(m.id, runs[i].key)
		local went = Note.past(list, block)
		if went ~= nil then
			return went
		end
		for _, b in list do
			if not Note.trouble(b) then
				return true
			end
		end
	end
	return false
end

-- What came after a cut-off line: more of a reply or the asking above (it went
-- on), a prompt (a person did), or nothing.
local function next_to(messages: State<{ any }>, id: string, block: string?): "reply" | "asked" | "prompt" | nil
	local found: any = nil
	for i = messages:len(), 1, -1 do
		local m = messages:at(i)
		if m.id == id then
			return if block and past(m, block) then "reply" else found
		elseif m.role == "assistant" then
			found = "reply"
		elseif m.role == "user" then
			found = if m.text == M.ASK then "asked" else "prompt"
		end
	end
	return found
end

-- The engine picks its chats back up just after it starts: no Continue until
-- it has had the time to.
local OPENED = ui.now()
M.GRACE = 12000

function M.Notice(m: any, note: any, messages: State<{ any }>, chat: Chat?, block: string?): Node
	local id = m.id
	local zh = ui.locale.current == "zh-Hans"
	local late = ui.use_state(ui.now() - OPENED >= M.GRACE)
	if not late:peek() then
		ui.after(M.GRACE - (ui.now() - OPENED), function() late:set(true) end)
	end
	local asked = ui.use_state(false)
	-- (Once something follows it, that stands: the list isn't read again.)
	local settled: string? = nil
	local state = ui.computed(function(): string
		settled = settled or next_to(messages, id, block)
		if settled then
			return settled :: string
		elseif chat and (chat.running() or chat.held()) then
			return "running"
		elseif late:get() or (note.kind ~= "cut" and note.kind ~= "resuming") then
			return "stopped"
		end
		return if note.kind == "resuming" then "running" else "early"
	end)
	-- (`m` is the reply as its row was built: how long it took came after.)
	local function whole(): any
		for i = messages:len(), 1, -1 do
			local at = messages:at(i)
			if at.id == id then
				return at
			end
		end
		return m
	end
	-- Why, read on from "Interrupted".
	local function why(): string
		local s = state:get()
		if note.kind == "lost" then
			if chat and chat.slept(whole(), s == "reply" or s == "running") then
				return if zh then "电脑进入睡眠" else "while your computer slept"
			elseif note.detail == "Codex" then
				return if zh then "Codex 断开了连接" else "by a lost connection"
			end
			return if zh then "Claude 出错" else "by a Claude error"
		elseif note.kind == "answer" then
			return if zh then "正在等待你的回答" else "while waiting for your answer"
		elseif note.kind == "tries" then
			return if zh then `连续 {note.detail} 次` else `{note.detail} times in a row`
		elseif note.kind == "failed" then
			return if zh then `无法继续（{note.detail}）` else `and couldn’t be picked back up: {note.detail}`
		elseif note.kind == "cut" and s ~= "reply" and s ~= "running" then
			return if zh then "Zeron 已关闭" else "when Zeron closed"
		end
		return if zh then "Zeron 重新启动" else "when Zeron restarted"
	end
	local title = if zh then "已中断：" else "Interrupted "
	-- (Its working line says it's under way, once it has one.)
	local function line(): string
		local words = title .. why()
		if state:get() == "running" and not (chat and chat.running() and whole().streaming) then
			return words .. (if zh then "，正在继续…" else ". Continuing…")
		end
		return words
	end
	return ui.show(function(): boolean
		return state:get() == "stopped"
	end, function(): Node
		-- As the card of the files a reply edited (ds/edited_files).
		return ui.row {
			class = "interrupted interrupted-card",
			role = "status",
			w_full = true, min_w = 0, min_h = ui.raw(40, "that card, folded"), gap = "$space.2", items = "center",
			pl = "$space.3", pr = "$space.2", py = "$space.2",
			rounded = "$radius.lg", border = 1, border_color = "$border",
			ui.div { shrink = 0, color = "$zeron.tone.warning.ink", Icon { name = "danger-triangle", size = 16 } },
			ui.rich {
				class = "interrupted-why",
				grow = 1, shrink = 1, min_w = 0, wrap = true,
				text_size = "$font.size.md", line_height = "$font.line.md", color = "$text.secondary",
				ui.span { title, weight = MEDIUM, color = "$text.primary" },
				why,
			},
			if chat then ui.show(function(): boolean
				return not asked:get() and chat.can()
			end, pill(if zh then "继续" else "Continue", function()
				asked:set(true)
				chat.go()
			end)) else nil,
		}
	end, function(): Node
		-- As a folded group of its steps (ds/activity).
		return ui.row {
			class = "interrupted interrupted-line",
			role = "status",
			w_full = true, min_w = 0, min_h = TREE.header, gap = "$space.2", items = "center",
			ui.div {
				w = TREE.loader, h = TREE.loader, shrink = 0, items = "center", justify = "center",
				color = "$text.tertiary",
				Icon { name = "restart", size = 14 },
			},
			ui.text {
				line, literal = true, wrap = true,
				class = "interrupted-why",
				grow = 1, shrink = 1, min_w = 0,
				text_size = "$font.size.sm", line_height = "$font.line.sm", color = "$text.secondary",
			},
		}
	end)
end

-- What a reply being written holds, in a few numbers: the same again, and
-- nothing has been written.
function M.sign(m: any, draft: any): string
	local blocks = m.blocks or {}
	local last = blocks[#blocks]
	local tools = if last then last.tools or {} else {}
	local t = tools[#tools] or {}
	local d = if draft and draft.id == m.id then draft else {}
	return `{m.id}|{#blocks}|{#tools}|{t.live}|{#(t.call or "")}|{t.output_bytes}|{#((last and last.text) or "")}|{#(d.text or "")}|{#(d.thought_text or "")}|{d.part or ""}`
end

-- Beside the working words, for a reply that has written nothing since the
-- computer woke (screens/shell/after_sleep, which asks it to go on).
-- `sign`: what the reply holds.
M.Quiet = ui.component(function(props: { chat: Chat, sign: () -> string }): Node
	local zh = ui.locale.current == "zh-Hans"
	local chat = props.chat
	return ui.show(function(): boolean
		return chat.silent() and chat.can()
	end, function(): Node
		local held = props.sign()
		ui.every(1000, function()
			if props.sign() ~= held then
				chat.moved()
			end
		end)
		return ui.row {
			class = "interrupted-quiet",
			role = "status",
			min_w = 0, shrink = 1, gap = "$space.2", items = "center", selectable = false,
			ui.text {
				if zh then "睡眠后正在重新连接" else "Reconnecting after sleep",
				truncate = true, min_w = 0, shrink = 1,
				text_size = "$font.size.md", color = "$text.secondary",
			},
			pill(if zh then "立即继续" else "Continue now", function() chat.go() end),
		}
	end)
end)

return M
