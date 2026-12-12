-- Settings → Activity: the Activity sidebar, and how it behaves.

local ds = require("@ds")
local search = require("@app/screens/settings/search")
local activity = require("@app/screens/shell/activity")

local M = {}

local WORKING = "Separate working chats"
local ARCHIVED = "Show archived chats"
local SECTIONS = "Sidebar sections"
local INACTIVE = if ui.locale.current == "zh-Hans" then "非活跃聊天" else "Inactive chats"

M.ID = "activity"
M.TITLE = "Activity"

search.index(M.ID, ui.t("settings.activity.title"), ui.t("settings.activity.terms"), {
	{ key = "working", title = WORKING, section = SECTIONS, terms = "working running agent sidebar section tab" },
	{ key = "archived", title = ARCHIVED, section = SECTIONS, terms = "archive archived sidebar section hide" },
	{ key = "sleep", title = ui.t("settings.activity.sleep.label"), section = INACTIVE, terms = ui.t("settings.activity.sleep.terms") },
	{ key = "archive_after", title = ui.t("settings.activity.archive_after.label"), section = INACTIVE, terms = ui.t("settings.activity.archive_after.terms") },
})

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

function M.view(): Node
	return ds.Settings.Page {
		compact_sections = true,
		title = ui.t("settings.activity.title"),
		ds.Settings.Section {
			title = SECTIONS,
			ds.Settings.Group {
				row("working", {
					label = WORKING,
					help = "Running chats appear in Working until they finish or need you. Pinned chats stay in place.",
					control = ds.Switch { value = activity.working_shelf, label = WORKING },
				}),
				row("archived", {
					label = ARCHIVED,
					help = "Archived chats are always available in Settings → Archived.",
					control = ds.Switch { value = require("@app/screens/shell/sidebar").options.details.archived, label = ARCHIVED },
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
					help = ui.t("settings.activity.sleep.description"),
				}),
			},
		},
	}
end

return M
