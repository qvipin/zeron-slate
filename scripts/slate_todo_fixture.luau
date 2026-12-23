-- The tray over the composer with a chat behind it: its session's list, its
-- transcript, whether the agent runs, and the room its composer has.
ui.theme.strict("warn")
local ds = require("@ds")
local Dock = require("@ds/composer_dock")
local Asks = require("@app/screens/chat/asks")
ds.setup()

local runs = ui.state("test_runs", {} :: { [string]: { any } })
Asks.run_blocks = function(_id: string, key: string): { any }?
	return runs:peek()[key]
end

local session = ui.state("test_session", { id = "c1", todos = {} } :: any)
local live = ui.state("test_live", false)
local room = ui.state("test_room", 660)
local asks = Asks.bind {
	id = function(): string?
		return "c1"
	end,
	session = function(): any
		return session:get()
	end,
	chosen = ui.state("test_chosen", {} :: { [string]: boolean }),
	asked = ui.state("test_asked", nil :: any),
	messages = ui.state("test_messages", {} :: { any }),
}

return ui.column {
	w = room,
	h_full = true,
	p = "$space.4",
	justify = "end",
	Dock.Dock {
		tasks = ui.state("test_tasks", {} :: { Dock.Task }),
		todos = asks.todos,
		live = function(): boolean
			return live:get()
		end,
		room = function(): number
			return room:get() - 32
		end,
		aside = function(): number?
			return ui.state("test_aside", nil :: number?):get()
		end,
		open = ui.state("test_tray", nil :: Dock.Tray?),
	},
}
