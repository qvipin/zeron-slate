local Button = require("@self/button")
local Icon = require("@self/icon")

export type Action = { label: string | Message | () -> string, on_click: (() -> ())?, icon: Icon.Name? }
export type Props = {
	icon: Icon.Name?,
	art: Node?,
	title: string | Message | () -> string,
	body: (string | Message | () -> string)?,
	action: Action?,
	secondary: Action?,
	size: ("sm" | "md")?,
	fill: boolean?,
}

return function(props: Props): Node
	local sm = props.size == "sm"
	-- Keep the icon prop compatible with Zeron and plugins. Only custom art
	-- and icons inside actions have a visual role in Slate's empty states.
	local quiet = not (props.body or props.action or props.secondary or props.art)
	local actions: { Node } = {}
	if props.action then
		local a = props.action
		table.insert(actions, Button {
			tone = "secondary",
			size = if sm then "sm" else "md",
			on_click = a.on_click,
			if a.icon then ui.div { y = -0.5, Icon { name = a.icon, size = if sm then 14 else 16 } } else nil,
			a.label,
		})
	end
	if props.secondary then
		local a = props.secondary
		table.insert(actions, Button { a.label, tone = "ghost", size = if sm then "sm" else "md", on_click = a.on_click })
	end
	return ui.column {
		items = "center",
		justify = "center",
		gap = "$space.3",
		w_full = true,
		grow = if props.fill then 1 else nil,
		py = if sm then "$space.4" else "$space.5",
		props.art,
		ui.column {
			items = "center",
			gap = "$space.1",
			w_full = true,
			min_w = 0,
			max_w = 340,
			px = "$space.2",
			ui.text {
				props.title,
				literal = true,
				align = "center",
				text_size = "$font.size.md",
				line_height = "$font.line.md",
				weight = if quiet then "$font.weight.regular" else "$font.weight.medium",
				color = if quiet then "$text.secondary" else "$text.primary",
				wrap = true,
			},
			if props.body
				then ui.text {
					props.body,
					literal = true,
					align = "center",
					text_size = "$font.size.sm",
					line_height = "$font.line.sm",
					color = "$text.secondary",
					wrap = true,
				}
				else nil,
		},
		if #actions > 0 then ui.row { gap = "$space.2", items = "center", table.unpack(actions) } else nil,
	}
end
