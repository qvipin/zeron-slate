-- Slate-only options live on this device. Repository copies share a key.
local defaults = require("@self/project_mark")
export type Style = { symbol: string?, letters: string?, background: string, hue: string? }
local saved = ui.persist("slate_project_styles", {} :: { [string]: Style })
local M = {}

function M.get(p: defaults.Copy): Style?
	return saved:get()[defaults.key(p)]
end

function M.save(p: defaults.Copy, style: Style, emoji: boolean)
	local next = table.clone(saved:peek())
	next[defaults.key(p)] = if emoji or style.symbol or style.letters or style.background ~= "none"
		then style else nil
	saved:set(next)
end

function M.initials(name: string): string
	local result = ""
	for word in name:gmatch("[^%s%p]+") do
		result ..= word:match("^" .. utf8.charpattern) or ""
		if utf8.len(result) == 2 then break end
	end
	return if result == "" then "A" else string.upper(result)
end

return M
