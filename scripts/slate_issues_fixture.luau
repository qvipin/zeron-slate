local ds = require("@ds")
ds.setup()
local sessions = require("@account/sessions")
local now = table.clone(sessions.now:peek())
now.here = "mac"
now.projects = {{id="atlas",name="Atlas",github="acme/atlas",device="mac"}}
sessions.now:set(now)
local panel_width = ui.state("issue_width",380)
local variant = ui.state("issue_variant","default")
ui.command { id="issue_light",title="Light",run=function() ui.theme.follow_system(false) ui.theme.current:set("zeron-light") end }
local picked = ui.state("issue_picked",nil :: any)
local queries = ui.state("issue_query","")
local here = ui.state("issue_project","*")
local pages = ui.state("issue_pages",false)
local function task(run)
	local ok, value
	run(function(v) ok,value=true,v end,function(v) ok,value=false,v end)
	return {after=function(self,done,fail)
		if ok then done(value) elseif fail then fail(value) end
		return self
	end}
end
local api = {}
api.task = task
function api.repository() return task(function(done) done("acme/atlas") end) end
local function one(id,title)
	return {number=id,title=title,url="https://github.com/acme/atlas/issues/"..id,repository={nameWithOwner="acme/atlas"},
		author={login="riley_dev"},state="OPEN",labels={nodes={{name="bug",color="d73a4a"}}},assignees={nodes={{login="sam"}}},
		createdAt=os.date("!%Y-%m-%dT%H:%M:%SZ",os.time()-28800),updatedAt=os.date("!%Y-%m-%dT%H:%M:%SZ",os.time()-28800),body="The sidebar keeps showing **Sending** when I reopen a stopped chat.\n\n### Steps to reproduce\n1. Stop a response.\n2. Open a different chat.\n3. Come back.",
		comments={nodes={{id="a",author={login="sam"},createdAt=os.date("!%Y-%m-%dT%H:%M:%SZ",os.time()-7200),body="Reproduced on macOS. Switching projects also triggers it."}},pageInfo={}}}
end
function api.graphql(q,vars)
	return task(function(resolve)
		if vars.q then
			queries:set(vars.q)
			local items={one(42,"Sending indicator returns after switching chats"),one(16,"Keep folder expansion in sync with the keyboard"),one(8,"Preserve attachment order on retry")}
			items[2].labels.nodes[1].name="accessibility"
			items[3].labels.nodes[1].name="composer"
			if vars.q:find("is:closed",1,true) then items={one(9,"Restore the last project")} items[1].state="CLOSED" end
			if vars.q:find("missing",1,true) then items={} end
			table.insert(items, {number=18,url="https://github.com/acme/atlas/pull/18",title="A pull request"})
			resolve({search={issueCount=#items-1,nodes=items,pageInfo={}}})
		else
			local issue = one(42,"Sending indicator returns after switching chats")
			if variant:peek()=="error" then resolve({repository={}}) return end
			if variant:peek()=="long" then
				issue.title="Keep the issue and its discussion visible when changing the selected project in the sidebar"
				issue.author.login="developer_with_a_very_long_username"
				issue.labels.nodes={{name="performance",color="e3ac47"},{name="good first issue",color="8b72e3"},{name="macOS",color="4970ca"}}
				issue.assignees.nodes={{login="sam"},{login="developer_with_a_long_username"}}
				issue.comments.totalCount=2
				table.insert(issue.comments.nodes,{body="Confirmed the fix.",author=nil})
			elseif variant:peek()=="empty" then
				issue.labels=nil
				issue.author=nil
				issue.assignees=nil
				issue.body=""
				issue.state="CLOSED"
				issue.comments.nodes={}
			end
			if pages:peek() and not vars.after then
				issue.comments.pageInfo = {hasNextPage=true,endCursor="cursor"}
			elseif vars.after=="cursor" then
				issue.comments.nodes={{id="second",createdAt="2026-12-17",body="Next page of comments"}}
			end
			resolve({repository={issue=if vars.number==42 then issue else nil}})
		end
	end)
end
local z = {
	projects=function() return {atlas={name="Atlas",here=true}} end,
	context_of=function() return {path="/atlas"} end,
	store=function() return ui.use_state({project=here:get(), filter="assigned"}) end,
	open_url=function(url) ui.state("outside",""):set(url) end,
}
local strings = {["viewer.tabs.code"]="Code",["viewer.tabs.label"]="Pull request",["viewer.facts.branch"]="Branch",["viewer.reviewers"]="Reviewers",["viewer.checks"]="Checks",["viewer.state.open"]="Open",["viewer.facts.none"]="None",["viewer.tabs.summary"]="Summary",["viewer.tabs.activity"]="Timeline",["viewer.description"]="Description",["issues.repository"]="Repository",["board.try_again"]="Try again",["issues.labels"]="Labels",["git_history.copy_link"]="Copy GitHub link",["viewer.facts.comments"]="Comments",["viewer.no_description"]="No description provided.",["people.someone"]="Someone",["issues.title"]="Issues",["issues.assigned"]="Assigned",["issues.created"]="Created",["issues.open"]="Open",["issues.closed"]="Closed",["issues.search"]="Search issues",["issues.missing"]="Unavailable",["issues.failed"]="Couldn’t load issues",["issues.assigned_to"]="Assignees",["board.every"]="All repositories",["board.project"]="Project",["board.refresh"]="Refresh",["viewer.open_github"]="Open on GitHub",["viewer.refresh"]="Refresh",["board.load_more"]="Load more",["board.empty.nomatch_title"]="No matches",["board.count"]="3 of 3",["time.days"]="Yesterday",["time.hours"]="8 hours ago",["time.minutes"]="5 minutes ago",["time.just_now"]="Just now"}
function z.s(k,args)
	if k=="viewer.facts.comment_count" then
		return if args.n==0 then "No comments" elseif args.n==1 then "1 comment" else `{args.n} comments`
	end
	return strings[k] or k
end
function z.t(k) return function() return z.s(k) end end
-- (Whose panel a page is in.)
local chat = ui.state("issue_chat", "chat:a1")
-- Exercise the real PR viewer at the same width with a matching title.
local function pull_request()
	function api.pr()
		local pr = one(42, "Sending indicator returns after switching chats")
		pr.url = "https://github.com/acme/atlas/pull/42"
		pr.comments = pr.comments.nodes
		pr.comments[1].author.login = "sam_dev"
		pr.headRefName, pr.baseRefName = "fix/stale", "main"
		pr.files = {{path="demo.txt",status="modified",additions=1,deletions=0}}
		pr.reviewThreads, pr.reviews, pr.checks = {}, {}, {}
		pr.mergeable, pr.mergeStateStatus = "MERGEABLE", "CLEAN"
		pr.ci, pr.repo = {state="passed"}, {permission="READ"}
		return task(function(ok) ok(pr) end)
	end
	function api.diff() return task(function(ok) ok("") end) end
	local Viewer = require("./github_slate/viewer")(z,api)
	return Viewer {tab={data={url="https://github.com/acme/atlas/pull/42"},place=chat:peek()}}
end
local issues = require("./github_slate/issues")(z,api)
local Board = require("./github_slate/board")(z,issues,true)
local function select(tab) picked:set(tab) end
ui.command {id="issue_choose",title="Choose",run=function() select({data={url="https://github.com/acme/atlas/issues/42"},place=chat:peek()}) end}
ui.command {id="issue_leave",title="Leave",run=function() picked:set(nil) end}
return ui.row {
	w_full=true,h_full=true,bg="$zeron.window",
	ui.div { grow=1,min_w=0,h_full=true,Board { page={},panel={open_tab=select} } },
	ui.presence(function() return picked:get() and picked:get().data.url end,function()
		if variant:peek()=="pr" then
			return ui.column {w=panel_width, h_full=true, bg="$background", pull_request()}
		end
		return ui.column { w=panel_width,h_full=true,bg="$background",ui.div {absolute=true,left=0,top=0,bottom=0,w=1,bg="$border.subtle"},
			ui.div {shrink=1,min_h=0,w_full=true,ui.div {w_full=true,h_full=true,issues.viewer(picked:peek())}},
			require("@app/screens/shell/plugin_links").issue_action(picked:peek().data),
		}
	end)
}
