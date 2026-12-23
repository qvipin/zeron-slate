-- Slate: what a transcript's interrupted notice (ds/interrupted) does with
-- its chat: whether it's going, and asking it to go on.
local store = require("@app/screens/chat/store")
local sessions = require("@account/sessions")
local after_sleep = require("@app/screens/shell/after_sleep")
local Interrupted = require("@ds/interrupted")
local ds = require("@ds")

local M = {}

-- How long a stop is waited on, looking this often (ms).
local LOOK, MOST = 200, 10000

local function reachable(s: any): boolean
	if type(s) ~= "table" or not s.id or s.state ~= "ready" then
		return false
	end
	if not s.device or s.device == sessions.here:peek() then
		return true
	end
	for _, d in sessions.devices:peek() do
		if d.id == s.device then
			return d.online == true
		end
	end
	return false
end

function M.of(session: State<any>): any
	local function send(id: string)
		store.send({ session = id, text = Interrupted.ASK, message_id = store.new_id() } :: any):after(function() end, function()
			ds.toast.show { title = ui.t("chat.composer.didnt_start"), tone = "danger" }
		end)
	end
	return {
		running = function(): boolean
			local s = session:get()
			return s ~= nil and s.running == true
		end,
		can = function(): boolean
			return reachable(session:get())
		end,
		held = function(): boolean
			local s = session:get()
			return s ~= nil and after_sleep.holds(s.id)
		end,
		silent = function(): boolean
			local s = session:get()
			return s ~= nil and s.running == true and after_sleep.silent(s.id)
		end,
		moved = function()
			local s = session:peek()
			if s then
				after_sleep.drop(s.id)
			end
		end,
		slept = after_sleep.slept,
		go = function()
			local s = session:peek()
			if not reachable(s) then
				return
			end
			local id = s.id
			after_sleep.drop(id)
			if s.running ~= true then
				send(id)
				return
			end
			-- (A message sent now would wait behind the turn that's stuck.)
			store.interrupt(id)
			local waited = 0
			local function look()
				local now = session:peek()
				waited += LOOK
				if now == nil or now.id ~= id then
					return
				elseif now.running ~= true or waited >= MOST then
					send(id)
				else
					ui.after(LOOK, look)
				end
			end
			ui.after(LOOK, look)
		end,
	}
end

return M
