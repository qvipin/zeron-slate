-- Slate: keeping this Mac awake for Grok Bot, from the sidebar's foot. It is
-- the Grok Bot plugin's own setting (Settings has it too), and shows while
-- that plugin is on and Grok Bot may connect.
local M = {}

local PLUGIN, SETTING = "grok-bot-integration", "awake"
local plugins = ui.shared("plugins", { state = "loading", list = {} } :: any)
local settings = ui.shared("plugins.settings", {} :: { any })

local function values(): any
	local on = false
	for _, p in plugins:get().list or {} do
		if p.id == PLUGIN then
			on = p.status == "on" and not p.failed
		end
	end
	if on then
		for _, e in settings:get() do
			if e.plugin == PLUGIN then
				return e.values
			end
		end
	end
	return nil
end

function M.shown(): boolean
	local v = values()
	return v ~= nil and v[SETTING] ~= nil and v.on ~= false
end

function M.on(): boolean
	local v = values()
	return v ~= nil and v[SETTING] == true
end

function M.set(on: boolean)
	ui.invoke("plugins.setting_set", { plugin = PLUGIN, id = SETTING, value = on })
end

function M.label(): string
	local zh = ui.locale.current == "zh-Hans"
	if M.on() then
		return if zh then "正在为 Grok Bot 保持唤醒（合盖仍会睡眠）" else "Staying awake for Grok Bot while the lid is open"
	end
	return if zh then "为 Grok Bot 保持此 Mac 唤醒" else "Keep this Mac awake for Grok Bot"
end

return M
