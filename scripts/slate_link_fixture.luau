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
ui.command {
	id = "external_links", title = "External document links",
	run = function()
		local s = table.clone(store.session:peek())
		s.device = "mac"
		s.cwd = "/work/atlas"
		store.session:set(s)
		local text = "[Full implementation plan](file:///Users/demo/Downloads/Grok%20Bot%20Plan.md) · [Local guide](file:///work/atlas/guide.md) · [Script](/tmp/task.command)"
		store.messages:push {
			id = "external-links", role = "assistant", text = text, copy = text,
			blocks = { { id = "external-body", kind = "text", text = text } },
		}
	end,
}
local revealed = ui.state("test_revealed", "")
files.reveal = function(target: any, path: string)
	revealed:set(`{target.root}|{path}`)
	return { after = function(_, ok) ok() end }
end
ui.command {
	id = "scratch_link", title = "A link in a chat of no project",
	run = function()
		local s = table.clone(store.session:peek())
		s.project, s.device = nil, "mac"
		s.cwd = "~/.zeron/scratch/2026-12-17-abc12345"
		store.session:set(s)
		local text = "[The notes](/Users/demo/.zeron/scratch/2026-12-17-abc12345/docs/my%20notes.md)"
		store.messages:push {
			id = "scratch-link", role = "assistant", text = text, copy = text,
			blocks = { { id = "scratch-link-body", kind = "text", text = text } },
		}
	end,
}
-- Files outside the chat's folder: in another project, in another chat's
-- folder, in no project at all, one an app could run, and a remote-looking path.
ui.command {
	id = "outside_edit", title = "Show edits outside the project",
	run = function()
		local s = table.clone(store.session:peek())
		s.device, s.cwd = "mac", "/work/atlas"
		store.session:set(s)
		local sessions = require("@account/sessions")
		local now = table.clone(sessions.now:peek())
		now.here = "mac"
		now.projects = table.clone(now.projects)
		table.insert(now.projects, { id = "outer", name = "tools", device = "mac", path = "/work/tools", git = true })
		table.insert(now.projects, { id = "inner", name = "cli", device = "mac", path = "/work/tools/cli", git = true })
		table.insert(now.projects, { id = "far", name = "far", device = "box", path = "/work/loose", git = true })
		now.chats = table.clone(now.chats)
		table.insert(now.chats, { id = "other", title = "Other", device = "mac", cwd = "/work/trees/quiet", updated = 0, created = 0 })
		sessions.now:set(now)
		local tools = {}
		for i, path in {
			"/work/atlas/src/main.luau", "/work/tools/cli/run.mjs", "/work/trees/quiet/notes.md",
			"/work/loose/cmux mcp.mjs", "/work/loose/start.command",
		} do
			tools[i] = { id = `outside-{i}`, kind = "edit", verb = "Edited", target = path, stats = { { path = path, added = i, removed = 0 } } }
		end
		store.messages:push {
			id = "outside-reply", role = "assistant", text = "Done.", blocks = {
				{ id = "outside-tools", kind = "tools", summary = "Activity", tools = tools },
				{ id = "outside-text", kind = "text", text = "Done." },
			},
		}
	end,
}
return root
