-- The shell with ⌘ held by command (a test's commands carry no keys), a web
-- page that counts its reloads, and whose a combination is.
local browser = require("@app/screens/panel/browser_api") :: any
local reloads = ui.state("test_reloads", 0)
local pages: { [string]: any } = {}
browser.web = function(id: string): any
	local page = pages[id]
	if not page then
		local function nothing() end
		page = {
			url = "https://example.test/docs", title = "Docs", focused = false,
			run = nothing, eval = nothing, zoom = nothing, focus = nothing, close = nothing, load = nothing,
			reload = function()
				reloads:add(1)
			end,
		}
		pages[id] = page
	end
	return page
end
browser.view = function(props: any): Node
	return ui.div { grow = 1 }
end
ui.command { id = "page_keyboard", title = "The page takes the keyboard", run = function()
	for _, page in pages do
		page.focused = true
	end
end }
ui.command { id = "page_lets_go", title = "The page lets the keyboard go", run = function()
	for _, page in pages do
		page.focused = false
	end
end }
local function hold(on: boolean)
	local held = ui.modifiers :: any
	held.meta:set(on)
	held.control:set(on)
end
ui.command { id = "hold_key", title = "Hold the key", run = function() hold(true) end }
ui.command { id = "let_go", title = "Let go of the key", run = function() hold(false) end }
ui.command { id = "open_page", title = "A page beside the chat", run = function()
	require("@app/screens/panel").open_url("a1", "https://example.test/docs")
end }
local combo, owner = ui.state("test_combo", ""), ui.state("test_owner", "")
ui.command { id = "whose", title = "Whose keys", run = function()
	owner:set(ui.shortcut_owner(combo:peek()) or "")
end }
-- Something over the window keeping the keyboard, as a menu does until it has
-- finished closing: for as long as a test likes.
local over = ui.state("test_over", false)
ui.command { id = "rename_row", title = "Rename in its row", run = function()
	require("@app/screens/shell/sidebar").rename("a1")
end }
return ui.column {
	w_full = true,
	h_full = true,
	require("./shell_fixture") :: any,
	ui.modal {
		open = function(): boolean
			return over:get()
		end,
		label = "Over it",
		build = function(): Node
			return ui.button { label = "Held", w = 20, h = 20 }
		end,
	},
}
