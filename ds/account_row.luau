-- The same profile and settings targets on the chat and settings sidebars.
local Avatar = require("@self/avatar")
local ToggleButton = require("@self/toggle_button")
local FadeText = require("@self/fade_text")
local control = require("@self/control")
local locale = require("@self/locale")

-- Keeping the computer awake: whether that's offered here, and is on.
export type Awake = {
	shown: () -> boolean,
	on: () -> boolean,
	set: (on: boolean) -> (),
	label: () -> string,
}

export type Props = {
	name: () -> string,
	id: (() -> string?)?,
	avatar: (() -> string?)?,
	on_user: (() -> ())?,
	user_open: (() -> boolean)?,
	on_settings: (() -> ())?,
	settings_open: (() -> boolean)?,
	usage: State<boolean>?,
	activity: Node?,
	awake: Awake?,
}

-- The open bottom leaves the dial top-heavy. Shift its ink down 1 pt
-- at 16 pt and raise the name and status 1 pt to match the gear.
local GAUGE = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -1.5 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
<path d="M4.5 18.5A9.5 9.5 0 1 1 19.5 18.5M12 14l4-5M5.5 12H7M17 12h1.5M12 5.5V7"/>
<circle cx="12" cy="14" r="1.2" fill="currentColor"/></svg>]]
-- A cup, in the dial's line.
local CUP = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0.9 -0.5 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
<path d="M5 9h12v5.5a5 5 0 0 1-5 5h-2a5 5 0 0 1-5-5zM17 10.5h1.2a2.6 2.6 0 0 1 0 5.2H16.8M9 3.5v2M13 3.5v2"/></svg>]]
local AVATAR = 24
local HEIGHT = 46

local function awake_button(awake: Awake): Node
	return ui.presence(function(): string?
		return if awake.shown() then "shown" else nil
	end, function(_: string): Node
		local on = ui.use_state(false)
		ui.effect(function()
			local value = awake.on()
			if value ~= on:peek() then on:set(value) end
		end)
		return ToggleButton {
			on = on, label = awake.label, tooltip = awake.label,
			size = "lg", tone = "normal", rounded = "$radius.md",
			on_change = awake.set,
			ui.svg { code = CUP, tint = "currentColor", w = 16, h = 16, aria_hidden = true },
		}
	end, { shrink = 0 })
end

return function(props: Props): Node
	local open = props.settings_open
	local on = ui.use_state(if open then open() else false)
	if open then
		ui.effect(function()
			local value = open()
			if value ~= on:peek() then on:set(value) end
		end)
	end
	local function selected(): boolean
		return props.user_open ~= nil and props.user_open()
	end
	local avatar = ui.presence(function(): string
		return (if props.id then props.id() else nil) or props.name()
	end, function(seed: string): Node
		return Avatar { seed = seed, size = AVATAR, label = props.name(), src = props.avatar }
	end, { w = AVATAR, h = AVATAR, shrink = 0 })
	local name = FadeText {
		props.name, y = -1, literal = true, fade = 10, grow = 1, shrink = 1, min_w = 0,
		text_size = "$font.size.md", line_height = "$font.line.md",
		weight = "$font.weight.medium", color = "$text.primary",
	}
	return ui.column {
		class = "slate-account", w_full = true, shrink = 0,
		ui.div { w_full = true, h = 1, shrink = 0, bg = "$border.subtle" },
		ui.row {
			w_full = true, h = HEIGHT, items = "center", gap = "$zeron.space.hair",
			pl = "$space.1", pr = "$zeron.space.tight",
			ui.button {
				class = "account-profile", relative = true, label = props.name, on_click = props.on_user,
				grow = 1, shrink = 1, min_w = 0, h = 36, items = "center", gap = "$space.2",
				pl = "$space.2", pr = "$space.1", rounded = "$radius.md", cursor = "pointer", focus = control.ring,
				bg = function(): string return if selected() then "$zeron.selected.flat.bg" else "#00000000" end,
				hover = { bg = "$hover" }, active = { bg = "$pressed" },
				avatar, name,
				ui.presence(props.name, function(label: string): Node
					return ui.div {
						absolute = true, left = 0, top = 0, w_full = true, h_full = true,
						tooltip = label, pointer_events = "none",
					}
				end),
			},
			props.activity,
			if props.awake then awake_button(props.awake) else nil,
			if props.usage then ToggleButton {
				on = props.usage, label = if ui.locale.current == "zh-Hans" then "用量" else "Usage",
				size = "lg", tone = "normal", rounded = "$radius.md",
				ui.svg { code = GAUGE, tint = "currentColor", w = 16, h = 16, aria_hidden = true },
			} else nil,
			if props.on_settings then ToggleButton {
				on = on, label = locale.s("ds.account_row.settings"), icon = "settings",
				size = "lg", tone = "normal", rounded = "$radius.md",
				on_change = function()
					if props.on_settings then props.on_settings() end
				end,
			} else nil,
		},
	}
end
