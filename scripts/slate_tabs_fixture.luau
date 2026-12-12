local root = require("./panel_fixture")
local panel = require("@app/screens/panel")
local function add(cmd: string, plugin: string, repo: string, title: string)
	ui.command {
		id = cmd,
		title = cmd,
		run = function()
			panel.open_plugin_tab("chat-1", {
				plugin = plugin, kind = "github-pr", title = title, icon = "pull-request",
				data = { url = `https://github.com/{repo}/pull/1844`, number = 1844, session = "chat-1" },
			})
		end,
	}
end
add("pr_link", "github-slate", "zeronsh/zeron", "#1844")
add("pr_board", "github-slate", "zeronsh/zeron", "Hide secrets in command output by where they come from and what they are")
add("pr_other", "github-slate", "other/project", "#1844")
add("pr_builtin", "github", "zeronsh/zeron", "A long pull request title")
return root
