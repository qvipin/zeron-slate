local root = require("./chat_fixture")
local store = require("@app/screens/chat/store")
ui.command {
	id = "demo_links",
	title = "Show project links",
	run = function()
		local s = table.clone(store.session:peek() or {})
		s.cwd = "/work/atlas"
		store.session:set(s)
		local text = "**[Open the new demo](./build/Site.html)** · [Updated identity](./build/Identity.html#geometry) · [Complete kit](./build/Identity.zip)"
			.. "\n\n[Reference](https://example.com/reference)"
		store.messages:push {
			id = "demo-files", role = "assistant", text = text, copy = text,
			model = "Model", blocks = { { id = "demo-body", kind = "text", text = text } },
		}
	end,
}
local files = require("@app/screens/files/api") :: any
local external = ui.state("test_html_external", "")
files.open_external = function(target: any, path: string)
	external:set(`{target.chat}:{target.root}:{path}`)
	return { after = function(_, ok) ok() end }
end
return root
