-- The lines Zeron leaves in a reply that was cut off, read (ds/interrupted
-- shows them).
local M = {}

type Kind = "cut" | "resuming" | "answer" | "tries" | "failed" | "lost"
export type Note = { kind: Kind, detail: string? }

-- A reply that ended because its connection did, as Zeron words it. (Claude
-- says "Your computer went to sleep mid-response"; Zeron passes that on as a
-- server error: crates/harness claude/normalize.rs `assistant_error_text`.)
local LOST: { [string]: string } = {
	["Claude had a server error — try again."] = "Claude",
	-- (Out of tries, once it had been.)
	["Claude returned an unspecified error."] = "Claude",
	["Claude gave up after repeated API errors."] = "Claude",
}
local function lost(text: string): string?
	local line = string.match(text, "^> ([^\n]*%S)%s*$")
	if not line then
		return nil
	end
	return LOST[line] or (if string.find(line, "^stream disconnected before completion") then "Codex" else nil)
end

-- What the engine's line says (crates/engine sessions.rs `recover_stale`,
-- SHUTDOWN_NOTE). Nil: these are a reply's own words.
function M.read(text: string?): Note?
	if type(text) ~= "string" or string.sub(text, 1, 2) ~= "> " then
		return nil
	end
	local who = lost(text)
	if who then
		return { kind = "lost", detail = who }
	end
	local rest = string.match(text, "^> Run interrupted by engine (%l+[^\n]*)%s*$")
	if not rest then
		return nil
	end
	local after = string.match(rest, "^shutdown(.*)$") or string.match(rest, "^restart(.*)$")
	if after == nil then
		return nil
	elseif after == "" then
		return { kind = "cut" }
	elseif string.find(after, "resuming", 1, true) then
		return { kind = "resuming" }
	elseif string.find(after, "waited for your answer", 1, true) then
		return { kind = "answer" }
	end
	local tries = string.match(after, "after (%d+) tries")
	if tries then
		return { kind = "tries", detail = tries }
	end
	local why = string.match(after, "couldn't be resumed %((.*)%)%. Send")
	if why then
		return { kind = "failed", detail = why }
	end
	return nil
end

-- Claude trying again by itself (normalize.rs `api_retry`): said once, at the
-- third try, and never taken back.
local function retrying(text: string?): boolean
	return type(text) == "string" and string.sub(text, 1, 2) == "> "
		and string.find(text, "^> The Claude API [^\n]+ — still retrying %(attempt %d+[^\n)]*%)%.%s*$") ~= nil
end

local function said(b: any): string?
	return if b.kind == "text" then b.text else nil
end
local function trouble(b: any): boolean
	local text = said(b)
	return M.read(text) ~= nil or retrying(text)
end

-- One interruption is said once: of its lines on end, the last that says what
-- happened, without the tries between. `beside`: the blocks before these (-1)
-- or after (1), where a long reply is laid out in runs.
function M.fold(blocks: { any }, beside: ((by: number) -> { any })?): { any }
	local n = #blocks
	local out: { any }? = nil
	local i = 1
	while i <= n do
		local j, note, seen = i, nil :: number?, 0
		while j <= n and trouble(blocks[j]) do
			if M.read(said(blocks[j])) then
				note, seen = j, seen + 1
			end
			j += 1
		end
		if j == i then
			if out then
				table.insert(out, blocks[i])
			end
			i += 1
			continue
		end
		if beside and j > n then
			for _, b in beside(1) do
				if not trouble(b) then
					break
				elseif M.read(said(b)) then
					note, seen = nil, seen + 1
				end
			end
		end
		if beside and i == 1 and seen == 0 then
			local before = beside(-1)
			for k = #before, 1, -1 do
				if not trouble(before[k]) then
					break
				elseif M.read(said(before[k])) then
					seen += 1
				end
			end
		end
		if seen > 0 and (note == nil or j - i > 1) then
			out = out or table.move(blocks, 1, i - 1, 1, {})
			if note then
				table.insert(out :: { any }, blocks[note])
			end
		elseif out then
			table.move(blocks, i, j - 1, #out + 1, out)
		end
		i = j
	end
	return out or blocks
end

-- Whether a reply went on past one of its blocks (nil: it isn't in these).
function M.past(blocks: { any }, id: string): boolean?
	local more = false
	for i = #blocks, 1, -1 do
		local b = blocks[i]
		if b.id == id then
			return more
		end
		local inside = if b.blocks then M.past(b.blocks, id) else nil
		if inside ~= nil then
			return more or inside
		end
		more = more or not trouble(b)
	end
	return nil
end

-- What a reply ends on, if it was cut off there.
function M.last(blocks: { any }): Note?
	for i = #blocks, 1, -1 do
		local text = said(blocks[i])
		local note = M.read(text)
		if note or not retrying(text) then
			return note
		end
	end
	return nil
end
M.trouble = trouble

return M
