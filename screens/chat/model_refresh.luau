-- The model picker's own refresh. On a catalog already found the host asks
-- every agent again; it says nothing as it starts, tells each agent's
-- models as they come (`complete` false) and is complete with the last. So:
-- busy from the press until it says so, a turn of the arrows at least, and
-- given up on where it never does (its agents out of reach, or nothing in
-- it changed). One catalog, so one refresh, whichever composer asked. Only
-- this device's can be asked: another's is kept by its host.

local store = require("@app/screens/chat/store")

local LEAST, MOST = 900, 20000
-- (Nothing of its catalog another by then, nothing in it changed: what
-- didn't change is never said.)
local UNCHANGED = 5000
local busy = ui.state("slate_models_refreshing", false)
-- (A reload of the interface lets go of its timers.)
busy:set(false)
local ask, turned, answered, moved = 0, false, false, false

local function settle()
	if turned and answered then
		busy:set(false)
	end
end

return function(): { run: () -> (), busy: () -> boolean, shown: () -> boolean }
	ui.effect(function()
		local catalog = store.catalog:get() :: any
		if busy:peek() then
			moved = true
			if catalog.complete == true then
				answered = true
				settle()
			end
		end
	end)
	return {
		run = function()
			ask += 1
			local mine = ask
			turned, answered, moved = false, false, false
			busy:set(true)
			store.load_catalog()
			ui.after(LEAST, function()
				if mine == ask then
					turned = true
					settle()
				end
			end)
			ui.after(UNCHANGED, function()
				if mine == ask and not moved then
					busy:set(false)
				end
			end)
			ui.after(MOST, function()
				if mine == ask then
					busy:set(false)
				end
			end)
		end,
		busy = function(): boolean
			return busy:get()
		end,
		shown = function(): boolean
			return (store.catalog:get() :: any).device == nil
		end,
	}
end
