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

function M.events(input: string, output: string): ({ Candidate }, boolean)
	local created, refresh = {}, false
	if #input > 65536 or (not input:find("gh", 1, true) and not input:find("push", 1, true)) then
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
		if name == "git" and table.find(words, "push") then
			refresh = true
		end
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

local function received(id: string, command: string, output: string): boolean
	local created, refresh = M.events(command, output)
	for _, pr in created do
		local Pulls = require("@app/screens/shell/plugin_links")
		local canonical = Pulls.reference(pr.url, nil)
		if canonical then
			Pulls.resolve(id, canonical, false)
		end
	end
	return refresh
end

local function inspect(id: string, tool: any): boolean
	local command = tool.copy_command or tool.call_raw or tool.call or tool.target or ""
	if not command:find("gh", 1, true) and not command:find("push", 1, true) then
		return false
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
	end
	return received(id, command, tool.output or "")
end

-- Bind separately to the main transcript and each mounted lane. Keep the
-- observed id with the command: navigating while GitHub replies cannot move
-- a PR into the next chat. A new view also catches up on recent replies.
function M.observe(session: () -> any, messages: any)
	local Pulls = require("@app/screens/shell/plugin_links")
	local previous, running, loaded = nil, false, 0
	local seen, read_runs = {}, {}
	local function scan(id: string, message: string, tools: { any }?, streaming: boolean): boolean
		local changed = false
		for _, tool in tools or {} do
			if tool.kind ~= "exec" or tool.verb ~= "Ran" or not tool.id or tool.live or tool.failed then
				continue
			end
			local key = `{message}:{tool.id}`
			if seen[key] or (tool.exit_code ~= nil and tool.exit_code ~= 0) then
				continue
			end
			if streaming and tool.exit_code == nil and (not tool.output or tool.output == "") and not tool.output_ref then
				continue
			end
			seen[key] = true
			changed = inspect(id, tool) or changed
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
			seen, read_runs, loaded = {}, {}, 0
		end
		local ended = not opened and running and not s.running
		previous, running = id, s.running == true
		local changed = false
		local start = if loaded == 0 then math.max(1, n - 11) else math.max(1, math.min(loaded, n) - 1)
		loaded = n
		for i = start, n do
			local msg = messages:at(i)
			if not msg or msg.role ~= "assistant" then
				continue
			end
			if msg.tools and #msg.tools > 0 then
				changed = scan(id, msg.id, msg.tools, msg.streaming == true) or changed
			else
				-- Zeron pages long settled replies, leaving tool rows in runs.
				for _, run in msg.runs or {} do
					local k = `{msg.id}:{run.key}`
					if not read_runs[k] then
						read_runs[k] = true
						local ok, blocks = pcall(ui.call_sync, "chat.reply_run", { id = msg.id, key = run.key })
						if ok and type(blocks) == "table" then
							for _, block in blocks do
								changed = scan(id, msg.id, block.tools, false) or changed
							end
						end
					end
				end
				for _, block in msg.blocks or {} do
					changed = scan(id, msg.id, block.tools, msg.streaming == true) or changed
				end
			end
		end
		if opened or ended or changed then
			Pulls.refresh(id, ended or (changed and not opened))
		end
	end)
	local stop = ui.every(60000, function()
		local s = session()
		if s and s.state == "ready" then
			Pulls.refresh(s.id)
		end
	end)
	ui.on_cleanup(stop)
end

return M
