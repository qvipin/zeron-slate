-- A transcript's `turn_state` for a session (screens/chat/turn_state, the rules): what its host is (its Cloud session, the device it's on) read here, the rules ov

local cloud = require("@account/cloud")
local sessions = require("@account/sessions")
local TurnState = require("@app/screens/chat/turn_state")

local M = {}

local TICK = ui.state("chat_turn_tick", 0)
local due: { [number]: boolean } = {}
local stepped: { [string]: TurnState.State } = {}

-- The host can replay a recent prompt as "sending" for up to a minute
-- after its turn stopped (chat.rs SEND_GRACE_SECONDS). Keep only IDs,
-- outside the transcript instance, so chat switches and remounts are safe.
local SEND_GRACE = 60
local recent: { string } = {}
local ran: { [string]: string } = {}
local function remember(chat: string, prompt: string)
	if ran[chat] == prompt then return end
	local i = table.find(recent, chat)
	if i then
		table.remove(recent, i)
	elseif #recent >= 128 then
		ran[table.remove(recent, 1) :: string] = nil
	end
	table.insert(recent, chat)
	ran[chat] = prompt
end

local function judge_again_at(at: number)
	local key = math.ceil(at)
	if due[key] then
		return
	end
	due[key] = true
	ui.after(math.max(0, (key - os.time()) * 1000) + 100, function()
		due[key] = nil
		TICK:set(TICK:peek() + 1)
	end)
end

local function answered(messages: any): boolean
	for i = messages:len(), 1, -1 do
		if messages:at(i).role == "assistant" then
			return true
		end
	end
	return false
end

-- The session can go idle before the transcript replaces the last prompt.
-- A prompt seen during that run is no longer being sent once the host has
-- stopped and its outbox has drained. A new prompt has its own id.
local function pending(s: any, m: any): boolean
	if m.held then return true end
	for _, item in s.waiting or {} do
		if item.message == m.id and not item.failure then return true end
	end
	for _, item in s.queue or {} do
		if item.id == m.id then return true end
	end
	return false
end

function M.of(session: () -> any, messages: any?): (m: any, sending: boolean) -> TurnState.State?
	return function(m: any, sending: boolean): TurnState.State?
		local s = session()
		if not s or s.state ~= "ready" then
			return nil
		end
		TICK:get()
		local now = os.time()
		local started = m.started or m.since
		if started and now - started < TurnState.GRACE then
			judge_again_at(started + TurnState.GRACE)
		end
		local on_cloud = cloud.on_device(s.device) or s.cloud == true
		local machine: any = if on_cloud then cloud.session_for(s.id, s.device) else nil
		if sending and on_cloud and m.id then
			cloud.sending(m.id)
		end
		if sending and on_cloud and not machine and messages and not answered(messages) then
			machine = { state = "provisioning", unknown = true }
		end
		local wake_failed = false
		if sending and machine and machine.chat then
			wake_failed = cloud.wake_state(machine.chat).failure ~= nil
		end
		local unreachable, host = false, nil
		local here = sessions.now:get().here
		if not machine and s.device and s.device ~= here then
			for _, d in sessions.now:get().devices or {} do
				if d.id == s.device then
					unreachable, host = d.online == false, d.name
				end
			end
		end
		local turn: TurnState.Turn = {
			streaming = true,
			sending = sending,
			live = s.running == true,
			started = started,
			now = now,
			cloud = machine,
			wake_failed = wake_failed,
			held = m.held == true,
			setup = type(m.id) == "string" and string.sub(m.id, -12) == ".cloud-setup",
			host_unreachable = unreachable,
			host = host,
		}
		local said = TurnState.of(turn)
		if m.role == "user" and m.waiting and m.id and s.id then
			if s.running then
				remember(s.id, m.id)
			elseif s.running == false and not said and not unreachable and not pending(s, m) then
				-- A fresh view may never have seen the run. Only host transcript
				-- rows carry a send time. Keep local optimistic sends untouched.
				local expires = if sending and m.since and not m.here then m.since + SEND_GRACE else nil
				if ran[s.id] == m.id or (expires and now >= expires) then
					said = { text = ui.t("chat.turn_state.interrupted"):get() }
				elseif expires then
					judge_again_at(expires)
				end
			end
		end
		if type(m.id) == "string" then
			if sending then
				said = TurnState.keep_step(stepped[m.id], said, turn)
				stepped[m.id] = if said and said.step then said else nil
			else
				stepped[m.id] = nil
			end
		end
		return said
	end
end

return M
