-- Watch the chat's own completed command rows, including those received
-- before the assistant finishes its turn. Never infer creation from prose.
type Candidate = { url: string, number: number }

local M = {}

-- Split a shell script into simple commands. A quoted argument, comment or
-- heredoc can contain an example command. Keep arguments for wrapper decoding
-- and for excluding PRs named by a different command in the same script.
local function commands(script: string): { { string } }
	local out, words, word = {}, {}, {}
	local quote, delimiter = nil, nil
	local i = 1
	local function finish_word()
		if #word > 0 then
			table.insert(words, table.concat(word))
			table.clear(word)
		end
	end
	local function finish()
		finish_word()
		if #words > 0 then
			table.insert(out, words)
			words = {}
		end
	end
	while i <= #script do
		local ch = script:sub(i, i)
		local next_ch = script:sub(i + 1, i + 1)
		if ch == "\\" and quote ~= "'" and (not quote or next_ch:find('[\\"$`\n]')) then
			if next_ch ~= "\n" then
				table.insert(word, next_ch)
			end
			i += 1
		elseif quote then
			if quote == ch then
				quote = nil
			else
				table.insert(word, ch)
			end
		elseif ch == '"' or ch == "'" then
			quote = ch
		elseif ch == "#" and #word == 0 then
			i = (script:find("\n", i, true) or (#script + 1)) - 1
		elseif ch == "<" and next_ch == "<" and script:sub(i + 2, i + 2) ~= "<" then
			delimiter = script:match([[^<<%-?%s*['"]?([%w_]+)]], i)
			if not delimiter then
				return {}
			end
			i += 1
		elseif ch == "\n" and delimiter then
			finish()
			local _, after = (script .. "\n"):find("\n[ \t]*" .. delimiter .. "[ \t\r]*\n", i)
			if not after then
				return {}
			end
			i, delimiter = after, nil
		elseif ch:find("[;&|\n()]") then
			finish()
		elseif ch:find("%s") then
			finish_word()
		else
			table.insert(word, ch)
		end
		i += 1
	end
	if quote or delimiter then
		return {}
	end
	finish()
	return out
end

local function program(words: { string }): (string, number)
	local i = 1
	while words[i] do
		local w = words[i]
		if w == "env" or w == "time" or w == "nohup" or w == "command" or w:match("^[%w_]+=") then
			i += 1
		elseif w == "timeout" then
			i += 2
		else
			break
		end
	end
	return (words[i] or ""):match("([^/]+)$") or "", i
end

local shells = { sh = true, bash = true, zsh = true, dash = true, ksh = true }
local changes = { merge = true, close = true, reopen = true, ready = true, edit = true }

-- (`gh` as a word: most commands with those letters are paths and names.)
local function runs_gh(command: string): boolean
	return command:find("%f[%w]gh%f[%W]") ~= nil
end

function M.events(input: string, output: string): ({ Candidate }, boolean)
	local created, refresh = {}, false
	if #input > 65536 or not runs_gh(input) then
		return created, refresh
	end
	local parts = commands(input)
	if #parts == 1 then
		local words = parts[1]
		local name, i = program(words)
		if shells[name] and (words[i + 1] or ""):match("^%-[a-z]*c$") and #words == i + 2 then
			parts = commands(words[i + 2])
		end
	end
	local count, ambiguous, named = 0, false, {}
	for _, words in parts do
		local name, i = program(words)
		local first, second = words[i + 1], words[i + 2]
		if name == "gh" and first == "pr" and second == "create" and not table.find(words, "--dry-run") then
			count += 1
		else
			if name == "gh" then
				if first == "api" or (first == "search" and second == "prs") or (first == "pr" and (second == "list" or second == "status")) then
					ambiguous = true
				end
				if first == "pr" and second and changes[second] then
					refresh = true
				end
			end
			for _, word in words do
				local n = word:match("^#?(%d+)$") or word:match("/pull/(%d+)")
				if n then
					named[n] = true
				end
			end
		end
	end
	if count == 0 or ambiguous then
		return created, refresh
	end
	local seen = {}
	for line in output:gmatch("[^\r\n]+") do
		local url, number = line:match("^%s*(https://github%.com/[%w%-]+/[%w%._%-]+/pull/([1-9]%d*))/?%s*$")
		if url and not named[number] and not seen[url:lower()] then
			local n = tonumber(number)
			if n and n <= 2147483647 then
				seen[url:lower()] = true
				table.insert(created, { url = url, number = n })
				if #created > count then
					return {}, refresh
				end
			end
		end
	end
	return created, refresh
end

-- What a command's output did: whether a pull request's state may have
-- changed, and whether it made one.
local function received(id: string, command: string, output: string): (boolean, boolean)
	local created, refresh = M.events(command, output)
	for _, pr in created do
		local Pulls = require("@app/screens/shell/plugin_links")
		local canonical = Pulls.reference(pr.url, nil)
		if canonical then
			Pulls.resolve(id, canonical, false)
		end
	end
	return refresh, #created > 0
end

local function inspect(id: string, tool: any): (boolean, boolean)
	local command = tool.copy_command or tool.call_raw or tool.call or tool.target or ""
	if not runs_gh(command) then
		return false, false
	end
	if tool.output_ref and not tool.output and command:find("pr%s+create") then
		local ok, request = pcall(ui.call, "chat.tool_blob", { ref = tool.output_ref })
		if ok and request then
			request:after(function(blob: any)
				if blob and type(blob.lines) == "table" then
					received(id, command, table.concat(blob.lines, "\n"))
				end
			end, function() end)
		end
		return (received(id, command, "")), true
	end
	return received(id, command, tool.output or "")
end

-- The settled replies already read, by their ids: coming back to a chat
-- doesn't read its commands again. (Not one that made a pull request, whose
-- lookup may have failed: it's asked for again.)
local KEEP = 512
local read_before: { [string]: boolean } = {}
local read_order: { string } = {}
local function remember(message: string)
	if read_before[message] then
		return
	end
	read_before[message] = true
	table.insert(read_order, message)
	if #read_order > KEEP then
		read_before[table.remove(read_order, 1) :: string] = nil
	end
end

-- How many of a chat's newest messages are looked at as it opens.
local RECENT = 12

-- Bind separately to the main transcript and each mounted lane. Keep the
-- observed id with the command: navigating while GitHub replies cannot move
-- a PR into the next chat. A new view also catches up on recent replies.
function M.observe(session: () -> any, messages: any)
	local Pulls = require("@app/screens/shell/plugin_links")
	local previous, running, loaded = nil, false, 0
	-- What's been read here: each message's tools by id, how far down its
	-- list they're all done with, and its runs.
	type Seen = { tools: { [string]: boolean }, upto: number, last: string?, runs: { [string]: boolean }, made: boolean, failed: boolean }
	local seen: { [string]: Seen } = {}
	local function scan(id: string, was: Seen, tools: { any }?, streaming: boolean, whole: boolean): boolean
		local changed = false
		if not tools then
			return false
		end
		-- (A reply at work gains a tool at a time: those done with before
		-- aren't looked at again.)
		local from = 1
		local at = if whole and was.upto > 0 then tools[was.upto] else nil
		if at and at.id == was.last then
			from = was.upto + 1
		end
		local settled = true
		for i = from, #tools do
			local tool = tools[i]
			local command = tool.kind == "exec" and tool.verb == "Ran" and tool.id ~= nil
			if command and not tool.failed and not was.tools[tool.id] and (tool.exit_code == nil or tool.exit_code == 0) then
				if tool.live or (streaming and tool.exit_code == nil and (not tool.output or tool.output == "") and not tool.output_ref) then
					settled = false
					continue
				end
				was.tools[tool.id] = true
				local again, made = inspect(id, tool)
				changed = again or changed
				was.made = made or was.made
			elseif tool.live then
				settled = false
			end
			if settled and whole and tool.id then
				was.upto, was.last = i, tool.id
			end
		end
		return changed
	end
	ui.effect(function()
		local s = session()
		if not s or not s.id or s.state ~= "ready" then
			previous = nil
			return
		end
		local id, n = s.id, messages:len()
		local opened = previous ~= id
		if opened then
			seen, loaded = {}, 0
		end
		local ended = not opened and running and not s.running
		previous, running = id, s.running == true
		local changed = false
		-- (Its history comes in after its newest messages, before them: the
		-- newest few are all that's looked at either way.)
		local caught_up = opened or n - loaded > 2
		local start = math.max(1, n - RECENT + 1, if caught_up then 1 else math.min(loaded, n) - 1)
		loaded = n
		for i = start, n do
			local msg = messages:at(i)
			if not msg or msg.role ~= "assistant" or (caught_up and read_before[msg.id]) then
				continue
			end
			local streaming = msg.streaming == true
			local was = seen[msg.id]
			if not was then
				was = { tools = {}, upto = 0, last = nil, runs = {}, made = false, failed = false }
				seen[msg.id] = was
			end
			if msg.tools and #msg.tools > 0 then
				changed = scan(id, was, msg.tools, streaming, true) or changed
			else
				-- Zeron pages long settled replies, leaving tool rows in runs.
				for _, run in msg.runs or {} do
					if not was.runs[run.key] then
						was.runs[run.key] = true
						local ok, blocks = pcall(ui.call_sync, "chat.reply_run", { id = msg.id, key = run.key })
						if ok and type(blocks) == "table" then
							for _, block in blocks do
								changed = scan(id, was, block.tools, false, false) or changed
							end
						else
							was.failed = true
						end
					end
				end
				for _, block in msg.blocks or {} do
					changed = scan(id, was, block.tools, streaming, false) or changed
				end
			end
			if not streaming and not was.made and not was.failed then
				remember(msg.id)
			end
		end
		if opened or ended or changed then
			Pulls.refresh(id, ended or (changed and not caught_up))
		end
	end)
	local stop = ui.every(60000, function()
		local s = session()
		if s and s.state == "ready" and ui.window.shown:peek() ~= false then
			Pulls.refresh(s.id)
		end
	end)
	ui.on_cleanup(stop)
end

return M
