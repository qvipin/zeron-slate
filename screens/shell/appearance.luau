-- How the main window looks, as chosen: the colour scheme (setup's own choice, the same setting), and a new chat's wallpaper and its effect.

local state = require("@app/screens/onboarding/state")
local actions = require("@app/screens/onboarding/actions")
local plugins = require("@app/screens/plugins/state")

local M = {}

M.scheme = state.appearance
ui.effect(function()
	actions.apply_scheme(state.appearance:get())
end)

M.SLOT = "new-chat-background"
M.SELECTOR = `#{M.SLOT}`

export type Image = { path: string, name: string, w: number, h: number, x: number, y: number, zoom: number, cool_gray: boolean? }

local EFFECTS = { none = true, dither = true, ascii = true, halftone = true, scanlines = true }

M.wallpaper = ui.persist("shell_wallpaper", "none")
M.image = ui.persist("shell_wallpaper_image", nil :: Image?)
M.effect = ui.persist("shell_wallpaper_effect", "dither")
M.plugin = ui.persist("shell_wallpaper_plugin", "")
M.plugin_effect = ui.persist("shell_wallpaper_plugin_effect", "dither")
do
	local w = M.wallpaper:peek()
	local id = string.match(w, "^plugin:(.+)$")
	if id then
		M.plugin:set(id)
		M.wallpaper:set(if M.image:peek() then "image" else "none")
	elseif w ~= "none" and w ~= "image" then
		M.wallpaper:set("none")
	end
	for _, e in { M.effect, M.plugin_effect } do
		if not EFFECTS[e:peek()] then
			e:set("none")
		end
	end
end

M.providers = ui.computed(function(): { { id: string, name: string } }
	local out = {}
	for _, p in plugins.list:get() do
		if p.status == "on" and p.ui and p.ui.change then
			for _, at in p.ui.change do
				if at == M.SELECTOR then
					table.insert(out, { id = p.id, name = p.name })
					break
				end
			end
		end
	end
	return out
end)

M.provider = ui.computed(function(): { id: string, name: string }?
	local id = M.plugin:get()
	if id == "" then
		return nil
	end
	for _, p in M.providers:get() do
		if p.id == id then
			return p
		end
	end
	return nil
end)

-- Store built-ins separately so Zeron and other templates still understand
-- the system image preference. A personal image remains available on return.
M.pictures = {
	coast = { name = "Black Sand", path = "assets/slate/black-sand.jpg", w = 3000, h = 1688, x = 0.5, y = 0.28, zoom = 1, cool_gray = true },
	himalaya = { name = "Himalaya", path = "assets/slate/himalaya-night.jpg", w = 2971, h = 1615, x = 0.5, y = 0.5, zoom = 1 },
} :: { [string]: Image }
-- A saved image can be inactive. Only the active Image choice overrides the preset below.
local preset = ui.persist("slate_wallpaper", "coast")
M.choice = ui.computed(function(): string
	if M.wallpaper:get() == "image" then return "image" end
	local id = preset:get()
	return if M.pictures[id] then id else "none"
end)

M.showing = ui.computed(function(): string
	local p = M.provider:get()
	if p then
		return `plugin:{p.id}`
	end
	local choice = M.choice:get()
	return if choice == "image" and not M.image:get() then "none" else choice
end)

function M.effect_now(): string
	return if M.provider:get() then M.plugin_effect:get() else M.effect:get()
end

function M.use_plugin(id: string, on: boolean)
	if on then
		M.plugin:set(id)
	elseif M.plugin:peek() == id then
		M.plugin:set("")
	end
end

function M.choose(value: string)
	ui.batch(function()
		preset:set(if M.pictures[value] then value else "none")
		M.wallpaper:set(if value == "image" then "image" else "none")
		M.plugin:set("")
	end)
end

return M
