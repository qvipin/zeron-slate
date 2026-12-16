-- Settings → Activity: the Activity sidebar, and how it behaves.

local ds = require("@ds")
local search = require("@app/screens/settings/search")
local activity = require("@app/screens/shell/activity")

local Earlier = require("@ds/earlier")
local agents = require("@app/screens/panel/resolution")
local M = {}
local AGENTS = "Subagents"
local AUTO = "Auto-resolve subagents"
local HIDE_IN_TRAY = "Hide resolved agents in the task tray"
local CLOSE = "Close inactive resolved tabs"
local ARCHIVE = "Archive resolved agents"
local EARLIER = "Move idle chats to Earlier"

local WORKING = "Separate working chats"
local ARCHIVED = "Show archived chats"
local SECTIONS = "Sidebar sections"
local INACTIVE = if ui.locale.current == "zh-Hans" then "非活跃聊天" else "Inactive chats"

-- Rendered inside the combined Activity and Notifications page.
M.rows = {
	{ key = "earlier", title = EARLIER, section = SECTIONS, terms = "active settled idle chats seven days" },
	{ key = "agent_auto", title = AUTO, section = AGENTS, terms = "subagent cleanup automatic completion" },
	{ key = "agent_collapse", title = HIDE_IN_TRAY, section = AGENTS, terms = "subagent completed hide" },
	{ key = "agent_close", title = CLOSE, section = AGENTS, terms = "subagent cleanup tabs" },
	{ key = "agent_archive", title = ARCHIVE, section = AGENTS, terms = "subagent archive cleanup" },
	{ key = "working", title = WORKING, section = SECTIONS, terms = "working running agent sidebar section tab" },
	{ key = "archived", title = ARCHIVED, section = SECTIONS, terms = "archive archived sidebar section hide" },
	{ key = "sleep", title = ui.t("settings.activity.sleep.label"), section = INACTIVE, terms = ui.t("settings.activity.sleep.terms") },
	{ key = "archive_after", title = ui.t("settings.activity.archive_after.label"), section = INACTIVE, terms = ui.t("settings.activity.archive_after.terms") },
}

local function row(key: string, props: any): Node
	return search.anchor(key, ds.Settings.Row(props))
end

local function archive_options(): { { value: number, label: string } }
	local out = {}
	for _, days in activity.ARCHIVE_AFTER do
		table.insert(out, {
			value = days,
			label = if days == 0
				then ui.t("settings.activity.archive_after.never"):get()
				else ui.t("settings.activity.archive_after.days", { n = days }):get(),
		})
	end
	return out
end

function M.sections(): { Node }
	return {
		ds.Settings.Section {
			title = SECTIONS,
			ds.Settings.Group {
				row("working", {
					label = WORKING,
					help = "Running chats appear in Working until they finish or need you. Pinned chats stay in place.",
					control = ds.Switch { value = activity.working_shelf, label = WORKING },
				}),
				row("earlier", {
					label = EARLIER,
					help = "After 7 idle days, unpinned chats move to Earlier. Turn this off to bring them back.",
					control = ds.Switch { value = Earlier.enabled, label = EARLIER },
				}),
				row("archived", {
					label = ARCHIVED,
					help = "Archived chats are always available in Settings → Archived.",
					control = ds.Switch { value = require("@app/screens/shell/sidebar").options.details.archived, label = ARCHIVED },
				}),
			},
		},
		ds.Settings.Section {
			title = AGENTS,
			ds.Settings.Group {
				row("agent_auto", {
					label = AUTO,
					help = "Successful results turn gray after the delay. Choose After review to start the two-minute timer when you read them. Failures stay visible.",
					control = ds.Select {
						value = agents.auto, name = AUTO, w = 160,
						options = {
							{ value = "30s", label = "After 30 seconds" },
							{ value = "1m", label = "After 1 minute" },
							{ value = "success", label = "After 2 minutes" },
							{ value = "5m", label = "After 5 minutes" },
							{ value = "reviewed", label = "After review" },
							{ value = "never", label = "Never" },
						},
					},
				}),
				row("agent_collapse", {
					label = HIDE_IN_TRAY,
					help = "Resolved agents stay available in the panel and Related chats.",
					control = ds.Switch { value = agents.hide_in_tray, label = HIDE_IN_TRAY },
				}),
				row("agent_close", {
					label = CLOSE,
					help = "Only inactive subagent tabs can close. Drafts and requests for input keep a tab open.",
					control = ds.Select {
						value = agents.close_minutes, name = CLOSE, w = 160,
						options = {
							{ value = 0, label = "Never" }, { value = 1, label = "1 minute" },
							{ value = 5, label = "5 minutes" }, { value = 15, label = "15 minutes" },
							{ value = 30, label = "30 minutes" },
						},
					},
				}),
				row("agent_archive", {
					label = ARCHIVE,
					help = "On this device, move resolved results to Archived under their parent. History and linked PRs stay available.",
					control = ds.Select { value = agents.archive_days, name = ARCHIVE, w = 160, options = archive_options },
				}),
			},
		},
		ds.Settings.Section {
			title = INACTIVE,
			ds.Settings.Group {
				row("archive_after", {
					label = ui.t("settings.activity.archive_after.label"),
					help = ui.t("settings.activity.archive_after.description"),
					control = ds.Select {
						value = activity.archive_after,
						name = ui.t("settings.activity.archive_after.label"),
						w = 160,
						options = archive_options,
					},
				}),
				row("sleep", {
					label = ui.t("settings.activity.sleep.label"),
					description = function(): string
						return if ui.locale.current == "zh-Hans" then "右键点击聊天，选择睡眠，设置唤醒时间。" else "Right-click a chat and choose Sleep to set a wake time."
					end,
					help = if ui.locale.current == "zh-Hans"
						then "发送消息或收到回复时，聊天会提前唤醒。需要审批、回答问题或出现错误时也会唤醒。"
						else "A sleeping chat wakes when you send a message or a reply finishes. Questions, approvals and errors also wake it.",
				}),
			},
		},
	}
end

return M
