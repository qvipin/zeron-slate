local root = require("./slate_related_fixture")
local sessions = require("@account/sessions")
local cleanup = require("@app/screens/panel/resolution")
local panel = require("@app/screens/panel/state")
local store = require("@app/screens/chat/store")
local shared = require("@app/screens/chat/shared")
local function command(id: string, run: () -> ())
	ui.command { id = id, title = id, run = run }
end
local function change(status: string?, fresh: boolean?)
	local now = table.clone(sessions.now:peek())
	local kids = table.clone(now.children.a2)
	local c = table.clone(kids[3])
	c.status = status
	if fresh then c.updated += 1 end
	kids[3] = c
	now.children = { a2 = kids }
	sessions.now:set(now)
end
command("idle", function() change(nil) end)
command("failed", function() change("failed") end)
command("again", function() change("working") end)
command("new_result", function() change("done",true) end)
command("resolve", function() cleanup.action("a2","resolve") end)
command("mark_reviewed", function() cleanup.action("a2","review") end)
command("home_panel", function() panel.activate("chat:a2",nil) end)
command("attach", function() shared.set_cargo_of("review", {{id="p",name="note"}}) end)
command("native_done", function()
	store.session:set({ id="a2", state="ready", device="mac", title="Write the docs", project="atlas" } :: any)
	ui.shared("chat.subagents", {} :: { any }):set({{ ref="r1", title="Trace failures", status="done", at=1000 }})
end)
for _, seconds in { 10, 31, 61, 115, 121, 180, 301, 360, 730, 90000 } do
	command(`advance_{seconds}`, function() cleanup.sweep(os.time() + seconds) end)
end

local function batch(count: number, status: string)
	local now = table.clone(sessions.now:peek())
	local kids = {}
	for i = 1, count do
		local at = os.time() - i * 60
		table.insert(kids, {
			id = `agent-{i}`, parent = "a2", title = `Review change {i}`, device = "mac",
			child_kind = "subagent", status = status, updated = at, created = at, agent = "openai",
		})
	end
	now.children = { a2 = kids }
	sessions.now:set(now)
end
command("mixed_agents", function()
	local now = table.clone(sessions.now:peek())
	local kids = {}
	local titles = { "Run integration tests", "Review parser changes", "Check workspace sync", "Audit keyboard shortcuts", "Verify the build", "Compare snapshots", "Check the docs" }
	for i, title in titles do
		local at = os.time() - (if i == 1 then 480 elseif i == 2 then 560 else (i - 1) * 60)
		table.insert(kids, {
			id = `agent-{i}`, title = title, parent = "a2", device = "mac", agent = "openai",
			child_kind = "subagent", created = at, updated = at,
			status = if i == 1 then "working" elseif i == 2 then "input" else "done",
		})
	end
	now.children = { a2 = kids }
	sessions.now:set(now)
end)
command("recent_completions", function()
	batch(21, "done")
	local now = table.clone(sessions.now:peek())
	local kids = table.clone(now.children.a2)
	-- The oldest worker finished last.
	kids[21] = table.clone(kids[21])
	kids[21].updated = os.time()
	now.children = { a2 = kids }
	sessions.now:set(now)
end)
command("large_batch", function() batch(109, "done") end)
command("running_batch", function() batch(109, "working") end)
command("eight_agents", function() batch(8, "done") end)
command("five_agents", function() batch(5, "done") end)
command("comparison", function()
	batch(109, "done")
	cleanup.action("a2", "resolve")
	local now = table.clone(sessions.now:peek())
	local kids = table.clone(now.children.a2)
	for i, title in { "Review pin ordering", "Check panel shortcuts" } do
		local at = os.time() - (if i == 1 then 86430 else 605000)
		table.insert(kids, { id = `prior-{i}`, parent = "a2", title = title, device = "mac", child_kind = "subagent", updated = at, created = at, agent = "openai" })
	end
	now.children = { a2 = kids }
	sessions.now:set(now)
end)
return root
