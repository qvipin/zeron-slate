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
ui.command {
	id = "scratch_edit",
	title = "Show a project-free edit",
	run = function()
		local s = table.clone(store.session:peek())
		s.project = nil
		s.cwd = "~/.zeron/scratch/2026-12-17-abc12345"
		store.session:set(s)
		local path = "/Users/demo/.zeron/scratch/2026-12-17-abc12345/notes.md"
		local tool = {id="write-scratch", kind="write", verb="Wrote", target=path, stats={
			{path=path,added=12,removed=0},
			{path="/Users/demo/.zeron/scratch/2026-12-17-abc12345/docs/notes.md",added=3,removed=0},
			{path="/Users/demo/.zeron/scratch/2026-12-17-abc12345-other/other.md",added=2,removed=0},
			{path="/Users/demo/.zeron/scratch/2026-12-17-abc12345/../outside.md"},
		}}
		store.messages:push {
			id="scratch-reply", role="assistant", text="Done.", blocks={
				{id="scratch-tools", kind="tools", summary="Activity", tools={tool}},
				{id="scratch-text", kind="text", text="Done."},
			},
		}
	end,
}
return root
