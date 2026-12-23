local control = require("@self/control")
local Dropdown = require("@self/dropdown")
local Mark = require("@self/mark")
local AgentMark = require("@self/agent_mark")
local EffortSlider = require("@self/effort_slider")
local Switch = require("@self/switch")
local Icon = require("@self/icon")
local icon_button = require("@self/icon_button")
local IconButton = icon_button.IconButton
local Menu = require("@self/menu")
local FadeText = require("@self/fade_text")
local Tooltip = require("@self/tooltip")
local PrivateText = require("@self/private_text")
local context_usage = require("@self/context_usage")
local locale = require("@self/locale")
local motion = require("@self/motion")

export type Harness = { id: string, label: string, mark: Mark.Name, icon: string?, auto: boolean? }
export type Choice = { id: string, label: string }
export type Option = { id: string, label: string, default: string, choices: { Choice } }
export type Provider = { id: string, name: string }
export type Model = {
	value: string,
	label: string,
	harness: string,
	provider: Provider?,
	efforts: { EffortSlider.Level }?,
	effort: string?,
	fast: boolean?,
	options: { Option }?,
	default: boolean?,
}
export type Account = {
	id: string,
	email: string,
	plan: string?,
	used: number?,
	detail: string,
	active: boolean,
	can_switch: boolean,
}
export type AccountGroup = { name: string, add: string?, on_add: (() -> ())? }
export type Props = {
	accounts: ((harness: string, model: string, provider: string?) -> { Account }?)?,
	account_group: ((harness: string, provider: string?) -> AccountGroup?)?,
	on_account: ((harness: string, id: string) -> ())?,
	on_accounts_open: (() -> ())?,
	model: State<string?>,
	effort: State<string?>,
	fast: State<boolean>?,
	options: State<{ [string]: string }>?,
	loading: (() -> boolean)?,
	model_label: (() -> string?)?,
	default_model: (() -> string?)?,
	harnesses: { Harness } | State<{ Harness }> | () -> { Harness },
	models: { Model } | State<{ Model }> | () -> { Model },
	tone: Dropdown.Tone?,
	label: string?,
	placement: { side: string?, align: string?, offset: number? }?,
	bottom_up: boolean?,
	favorites: State<{ [string]: boolean }>?,
	open_with: State<number>?,
	showing: State<boolean>?,
	fold: (() -> number)?,
	-- Slate: look for models again, from the panel itself (`shown` where
	-- that can be asked for, `busy` until the agents have all answered).
	refresh: Refresh?,
}
export type Refresh = { run: () -> (), busy: () -> boolean, shown: () -> boolean }

local LEAD = "lead"
local CHOICES_W = 232

local function ordered(m: Model): { Option }
	local out: { Option } = {}
	for _, o in m.options or {} do
		if o.id == LEAD then
			table.insert(out, o)
		end
	end
	for _, o in m.options or {} do
		if o.id ~= LEAD then
			table.insert(out, o)
		end
	end
	return out
end
local STARRED = "*starred"
-- A tab's box. The refresh beside them is as wide as sets its glyph on the
-- column of the chevrons below it (a row's inset and half a chevron).
local TAB, REFRESH = 32, 30

local FAVORITES = ui.persist("model_favorites", {} :: { [string]: boolean })

local function read(given: any): any
	local out: any
	if type(given) == "function" then
		local call: () -> any = given
		out = call()
	elseif type(given) == "userdata" then
		local state: State<any> = given
		out = state:get()
	else
		out = given
	end
	return if type(out) == "table" then out else {}
end

return ui.component(function(props: Props): Node
	local function harness_list(): { Harness }
		local raw = read(props.harnesses) :: { Harness }
		local n = #raw
		if n == 0 then
			return raw
		end
		if n == 1 then
			local first = raw[1]
			if type(first) == "table" and first.id ~= nil then
				return raw
			end
		end
		local dirty = false
		if n <= 8 then
			for i = 1, n do
				local h = raw[i]
				if type(h) ~= "table" or h.id == nil then
					dirty = true
					break
				end
				for j = 1, i - 1 do
					if raw[j].id == h.id then
						dirty = true
						break
					end
				end
				if dirty then
					break
				end
			end
		else
			local check: { [string]: boolean } = {}
			for i = 1, n do
				local h = raw[i]
				if type(h) ~= "table" or h.id == nil or check[h.id] then
					dirty = true
					break
				end
				check[h.id] = true
			end
		end
		if not dirty then
			return raw
		end
		local out: { Harness } = {}
		local seen: { [string]: boolean } = {}
		for i = 1, n do
			local h = raw[i]
			if type(h) == "table" and h.id ~= nil and not seen[h.id] then
				seen[h.id] = true
				table.insert(out, h)
			end
		end
		return out
	end
	local model_list = ui.computed(function(): { Model }
		local raw = read(props.models) :: { Model }
		local n = #raw
		if n == 0 then
			return raw
		end
		if n == 1 then
			local first = raw[1]
			if type(first) == "table" and first.value ~= nil then
				return raw
			end
		end
		local seen: { [string]: boolean } = {}
		local dirty = false
		for i = 1, n do
			local m = raw[i]
			if type(m) ~= "table" or m.value == nil or seen[m.value] then
				dirty = true
				break
			end
			seen[m.value] = true
		end
		if not dirty then
			return raw
		end
		table.clear(seen)
		local out: { Model } = {}
		for i = 1, n do
			local m = raw[i]
			if type(m) == "table" and m.value ~= nil and not seen[m.value] then
				seen[m.value] = true
				table.insert(out, m)
			end
		end
		return out
	end)
	local by_id = ui.computed(function(): { [string]: Model }
		local out: { [string]: Model } = {}
		for _, m in model_list:get() do
			out[m.value] = m
		end
		return out
	end)
	local agents = ui.computed(function(): { [string]: Harness }
		local out: { [string]: Harness } = {}
		for _, h in harness_list() do
			out[h.id] = h
		end
		return out
	end)
	local function shown_id(): string?
		local v = props.model:get()
		if v == nil and props.default_model then
			return props.default_model()
		end
		return v
	end
	local function current(): Model?
		return by_id:get()[shown_id() or ""]
	end
	local function chosen_agent(): Harness?
		local m = current()
		local id = if m then m.harness else string.match(shown_id() or "", "^([^/]+)/")
		return if id then agents:get()[id] else nil
	end
	local function own_effort(m: Model): string?
		if not m.efforts or #m.efforts == 0 then
			return nil
		end
		return m.effort or m.efforts[math.ceil(#m.efforts / 2)].value
	end
	local function shown_effort(): string?
		local e = props.effort:get()
		if e == nil then
			local m = current()
			return if m then own_effort(m) else nil
		end
		return e
	end
	local shown_model = ui.use_state(shown_id())
	local shown_level = ui.use_state(shown_effort())
	ui.effect(function()
		local v = shown_id()
		if shown_model:peek() ~= v then
			shown_model:set(v)
		end
	end)
	ui.effect(function()
		local e = shown_effort()
		if shown_level:peek() ~= e then
			shown_level:set(e)
		end
	end)
	local function named(): string?
		if current() ~= nil or not props.model_label then
			return nil
		end
		local said = props.model_label()
		return if said and said ~= "" then said else nil
	end
	local bottom_up = props.bottom_up == true
	local favorites: State<{ [string]: boolean }> = props.favorites or FAVORITES
	local function starred(value: string): boolean
		return favorites:get()[value] == true
	end
	local function toggle_star(value: string)
		local now = table.clone(favorites:peek())
		now[value] = if now[value] then nil else true
		favorites:set(now)
	end
	local tab = ui.use_state(nil :: string?)
	local expanded = ui.use_state(false)
	local function viewed(): string
		local t = tab:get()
		if t then
			return t
		end
		local agent = chosen_agent()
		if agent then
			return agent.id
		end
		local first = harness_list()[1]
		return if first then first.id else STARRED
	end
	-- The chip and the chat still belong to the selected model. Preview
	-- the tab's default (or first model) while browsing another agent.
	-- Starred mixes agents, so it has no default of its own.
	local panel = ui.computed(function(): Model?
		local id = tab:get()
		local selected = current()
		if not id or id == STARRED or (selected and selected.harness == id) then
			return selected
		end
		local first: Model? = nil
		for _, m in model_list:get() do
			if m.harness == id then
				if m.default then
					return m
				end
				first = first or m
			end
		end
		return first
	end)
	-- Edits to a preview belong to that model only. Escape or switching
	-- tabs must never edit the selected model's options.
	type Preview = { model: string, options: { [string]: string } }
	local preview = ui.use_state(nil :: Preview?)
	local function picks(): { [string]: string }
		local m = panel:get()
		if m and m.value ~= shown_id() then
			local edits = preview:get()
			return if edits and edits.model == m.value then edits.options else {}
		end
		return if props.options then props.options:get() else {}
	end
	local function chosen(opt: Option): Choice
		local id = picks()[opt.id] or opt.default
		for _, c in opt.choices do
			if c.id == id then
				return c
			end
		end
		return opt.choices[1] or { id = opt.default, label = "" }
	end
	local function pick(opt: Option, choice: string)
		local m = panel:get()
		if not m or not props.options then
			return
		end
		local now = table.clone(picks())
		now[opt.id] = if choice == opt.default then nil else choice
		if m.value == shown_id() then
			props.options:set(now)
		else
			preview:set({ model = m.value, options = now })
		end
	end
	local function levels(): { EffortSlider.Level }
		local m = current()
		return if m and m.efforts then m.efforts else {}
	end

	ui.effect(function()
		local m = current()
		if not m or not m.efforts or #m.efforts == 0 or props.model:get() == nil then
			return
		end
		local e = props.effort:peek()
		for _, l in m.efforts do
			if l.value == e then
				return
			end
		end
		props.effort:set(own_effort(m))
	end)

	local items = ui.computed(function(): { Dropdown.Item }
		local out: { Dropdown.Item } = {}
		local by_agent = agents:get()
		for _, m in model_list:get() do
			local agent = by_agent[m.harness]
			table.insert(out, {
				value = m.value,
				label = m.label,
				mark = if agent then agent.mark else nil,
				svg = if agent then agent.icon else nil,
				svg_seed = m.harness,
				hint = if m.provider then m.provider.name else nil,
				hint_when_found = nil,
			})
		end
		return out
	end)

	local corner = control.nest("$radius.lg", 1, "$space.1")
	local function tab_of(id: string, label: Label, glyph: Node): Node
		local shown = function(): boolean
			return viewed() == id
		end
		return ui.button {
			label = label,
			role = "tab",
			shrink = 0,
			w = TAB,
			h = TAB,
			items = "center",
			justify = "center",
			rounded = "$zeron.icon_button.radius",
			bg = "#00000000",
			color = function()
				return if shown() then "$text.primary" else "$text.tertiary"
			end,
			hover = { bg = "$hover", color = "$text.primary" },
			active = { bg = "$pressed" },
			on_click = function()
				if viewed() ~= id then
					preview:set(nil)
				end
				tab:set(id)
			end,
			glyph,
		}
	end
	-- Slate: the page shown, by its tab's place (Starred first, then each
	-- agent as listed; -1 while its agent isn't among them).
	local page = ui.computed(function(): number
		local id = viewed()
		if id == STARRED then
			return 0
		end
		for i, h in harness_list() do
			if h.id == id then
				return i
			end
		end
		return -1
	end)
	-- One line under the tabs, gliding to the one shown (T3's, Zeron's own
	-- `Tabs`), not one under each that comes and goes.
	local function underline(): { Node }
		local across = TAB + ((ui.theme.get("zeron.space.hair") :: number?) or 2)
		local at = ui.computed(function(): number
			return math.max(0, page:get()) * across
		end)
		local function line(x: any): Node
			return ui.div {
				id = "model-picker-underline",
				absolute = true,
				left = 8,
				w = TAB - 16,
				top = if bottom_up then 0 else nil,
				bottom = if bottom_up then nil else 0,
				h = 2,
				rounded = "$radius.full",
				bg = "$accent",
				pointer_events = "none",
				x = x,
			}
		end
		-- (Two of them: the setting can change while the composer stands.)
		return {
			ui.show(function(): boolean
				return page:get() >= 0 and not motion.reduced()
			end, line(ui.spring(at, { stiffness = 380, damping = 34 }))),
			ui.show(function(): boolean
				return page:get() >= 0 and motion.reduced()
			end, line(at)),
		}
	end
	-- Its arrows turn while the agents are asked, and come round to rest.
	local function refresh_button(): Node?
		local refresh = props.refresh
		if not refresh then
			return nil
		end
		local el: Element? = nil
		local run: any = nil
		local function spin(on: boolean)
			if not el or motion.reduced_now() then
				return
			end
			if on and not run then
				run = anime.animate(el, { rotate = { 0, 360 }, duration = 900, ease = "linear", loop = true })
			elseif not on and run then
				run:cancel()
				run = nil
				anime.animate(el, { rotate = 360, duration = 240, ease = "outCubic" })
			end
		end
		ui.effect(function()
			spin(refresh.busy())
		end)
		ui.on_cleanup(function()
			if run then
				run:cancel()
			end
		end)
		local function says(): string
			return if refresh.busy() then "Refreshing models…" else "Refresh models"
		end
		return ui.show(refresh.shown, ui.div {
			h = TAB,
			shrink = 0,
			items = "center",
			justify = "center",
			IconButton {
				id = "model-picker-refresh",
				label = says,
				tooltip = says,
				tone = "quiet",
				color = function(): string
					return if refresh.busy() then "$text.primary" else "$text.tertiary"
				end,
				w = REFRESH,
				h = REFRESH,
				on_click = function()
					if not refresh.busy() then
						refresh.run()
					end
				end,
				ui.div {
					on_mount = function(node: Element)
						-- (Opened again mid-way: these arrows, not the last ones.)
						if run then
							run:cancel()
							run = nil
						end
						el = node
						spin(refresh.busy())
					end,
					Icon { name = "refresh", size = 14 },
				},
			},
		})
	end
	local starred_tab = tab_of(
		STARRED,
		locale.t("ds.model_picker.starred"),
		Icon {
			name = function(): Icon.Name
				return if viewed() == STARRED then "star-bold" else "star"
			end,
			size = 16,
		}
	)
	local agent_tabs = ui.each(ui.computed(harness_list), function(h: Harness): Node
		return tab_of(h.id, h.label, AgentMark { label = h.label, seed = h.id, mark = if h.icon then nil else h.mark, icon = h.icon, size = 16, bare = true })
	end, {
		key = function(h: Harness): string
			return h.id
		end,
	})

	local function star(item: Dropdown.Item, lit: () -> boolean): Node
		local button: icon_button.Props = {
			label = function(): string
				return locale.s(if starred(item.value) then "ds.model_picker.unstar" else "ds.model_picker.star")
			end,
			tooltip = false,
			size = "sm",
			tone = "quiet",
			self = "center",
			color = function()
				return if starred(item.value) then "$text.primary" else "$text.tertiary"
			end,
			on_click = function()
				toggle_star(item.value)
			end,
			icon = function(): Icon.Name
				return if starred(item.value) then "star-bold" else "star"
			end,
		}
		return ui.show(function(): boolean
			return lit() or starred(item.value)
		end, IconButton(button))
	end

	local fast = props.fast
	local function bolt(): Node?
		if not fast then
			return nil
		end
		local on = fast
		local g = icon_button.glyph_size("lg")
		return IconButton {
			label = locale.t("ds.model_picker.fast_mode"),
			tooltip = locale.s("ds.model_picker.fast_mode"),
			role = "switch",
			checked = on,
			size = "lg",
			tone = "quiet",
			color = function()
				return if on:get() then "$accent" else "$text.tertiary"
			end,
			on_click = function()
				on:toggle()
			end,
			ui.overlay {
				w = g,
				h = g,
				Icon { name = "fast-tier", size = g },
				ui.div {
					opacity = ui.tween(on, { duration = 160 }),
					Icon { name = "fast-tier-bold", size = g },
				},
			},
		}
	end

	local function option_row(opt: Option, before: (() -> ())?): Node
		local value = ui.use_state(chosen(opt).id :: string?)
		ui.effect(function()
			local c = chosen(opt).id
			if value:peek() ~= c then
				value:set(c)
			end
		end)
		local items: { Dropdown.Item } = {}
		for _, c in opt.choices do
			table.insert(items, { value = c.id, label = c.label, tag = if c.id == opt.default then locale.s("ds.model_picker.default") else nil })
		end
		return Dropdown {
			value = value,
			items = items,
			label = opt.label,
			search = false,
			width = CHOICES_W,
			placement = { side = "right", align = "start", offset = 7 },
			on_choose = function(c: string)
				if before then
					before()
				end
				pick(opt, c)
			end,
			trigger = function(menu: Dropdown.Menu): Node
				local row: ContainerProps = {
					label = opt.label,
					bg = function()
						return if menu.open:get() then "$hover" else "#00000000"
					end,
					on_click = menu.toggle,
					ui.text { opt.label, text_size = "$font.size.md", color = "$text.primary", grow = 1 },
					FadeText {
						function(): string
							return chosen(opt).label
						end,
						text_size = "$font.size.md",
						color = "$text.tertiary",
						max_w = 120,
					},
					Menu.chevron(),
				}
				Menu.look(row)
				return ui.row(row)
			end,
		}
	end

	local function provider_of(m: Model?): string?
		return if m and m.provider then m.provider.id else nil
	end
	local function accounts_for(m: Model?): { Account }
		return (if m and props.accounts then props.accounts(m.harness, m.value, provider_of(m)) else nil) or {}
	end
	local function accounts(): { Account }
		return accounts_for(panel:get())
	end
	local function group_for(m: Model?): AccountGroup?
		return if m and props.account_group then props.account_group(m.harness, provider_of(m)) else nil
	end
	local function group(): AccountGroup?
		return group_for(panel:get())
	end
	local function has_account(m: Model?): boolean
		if #accounts_for(m) > 0 then
			return true
		end
		local g = group_for(m)
		return g ~= nil and g.add ~= nil
	end
	local function has_account_row(): boolean
		return has_account(panel:get())
	end
	local function account_label(): string
		local g = group()
		return if g then locale.s("ds.model_picker.account_of", { name = g.name }) else locale.s("ds.model_picker.account")
	end
	local function account_by_id(id: string?): Account?
		for _, a in accounts() do
			if a.id == id then
				return a
			end
		end
		return nil
	end
	local function active(list: { Account }): Account?
		for _, a in list do
			if a.active then
				return a
			end
		end
		return nil
	end
	local function in_use(): Account?
		return active(accounts())
	end
	local function used(a: Account?): number
		return if a and a.used then a.used else 0
	end

	-- What a menu's row says of an account under its address.
	local function account_words(a: Account?): string
		local plan, detail = if a then a.plan or "" else "", if a then a.detail or "" else ""
		return if plan ~= "" and detail ~= "" then `{plan} · {detail}` else plan .. detail
	end

	local function account_email(reveal: boolean, most: number): Node
		return PrivateText {
			function(): string
				local a = in_use()
				return if a then a.email else ""
			end,
			reveal = reveal,
			truncate = true,
			text_size = "$font.size.md",
			color = "$text.tertiary",
			max_w = most,
			shrink = 1,
		}
	end

	local function account_left(tooltip: Node?): Node
		return ui.show(function(): boolean
			local a = in_use()
			return a ~= nil and a.used ~= nil
		end, ui.text {
			function(): string
				return context_usage.summary(used(in_use()))
			end,
			tooltip = tooltip,
			tabular = true,
			shrink = 0,
			text_size = "$font.size.md",
			color = function(): string
				local f = used(in_use())
				return if f >= 0.8 then context_usage.usage_ink(f) else "$text.tertiary"
			end,
		})
	end

	-- Slate: one account, in use, and none to add from here: nothing to pick,
	-- so its row is a line to read, with no menu (nor its chevron) to open.
	local function lone_account(): boolean
		local list, g = accounts(), group()
		if #list == 0 or (g and g.add and g.on_add) then
			return false
		end
		for _, a in list do
			if a.id ~= list[1].id then
				return false
			end
		end
		return list[1].active == true
	end

	local function account_line(): Node
		local function words(): string
			return account_words(in_use())
		end
		local row: ContainerProps = {
			id = "model-picker-account",
			pr = ui.raw(12.5, "with no chevron of its own, the line ends where the chevrons' ink does, not their box"),
			cursor = "default",
			hover = {},
			active = {},
			ui.text { account_label, text_size = "$font.size.md", color = "$text.primary", grow = 1, min_w = 0, truncate = true },
			account_email(true, 144),
			account_left(Tooltip { words }),
			ui.show(function(): boolean
				local a = in_use()
				return a ~= nil and a.used == nil and (a.detail or "") ~= ""
			end, ui.div { id = "model-picker-account-trouble", shrink = 0, color = "$text.tertiary", tooltip = Tooltip { words }, Icon { name = "danger-triangle", size = 14 } }),
		}
		Menu.look(row)
		return ui.row(row)
	end

	local function account_row(): Node
		local value = ui.use_state(nil :: string?)
		local function sync()
			local a = in_use()
			value:set(if a then a.id else nil)
		end
		ui.effect(sync)
		return Dropdown {
			value = value,
			items = function(): { Dropdown.Item }
				local out: { Dropdown.Item } = {}
				local seen: { [string]: boolean } = {}
				for _, a in accounts() do
					if type(a) == "table" and a.id ~= nil and not seen[a.id] then
						seen[a.id] = true
						table.insert(out, {
							value = a.id,
							label = a.email,
							private = true,
							disabled = not a.active and not a.can_switch,
							description = account_words(a),
						})
					end
				end
				return out
			end,
			label = account_label,
			search = false,
			width = 300,
			placement = { side = "right", align = "start", offset = 7 },
			on_open = sync,
			actions = {
				{
					label = function(): string
						local g = group()
						return if g and g.add then g.add else ""
					end,
					icon = "plus",
					shown = function(): boolean
						local g = group()
						return g ~= nil and g.add ~= nil and g.on_add ~= nil
					end,
					on_click = function()
						local g = group()
						if g and g.on_add then
							g.on_add()
						end
					end,
				},
			},
			trailing_item = function(item: Dropdown.Item): Node?
				return ui.show(function(): boolean
					local a = account_by_id(item.value)
					return a ~= nil and a.used ~= nil
				end, ui.div {
					self = "center",
					shrink = 0,
					context_usage.Ring {
						ink = context_usage.usage_ink,
						fraction = function(): number
							return used(account_by_id(item.value))
						end,
					},
				})
			end,
			on_choose = function(id: string)
				local m = panel:get()
				if m and props.on_account then
					props.on_account(m.harness, id)
				end
			end,
			trigger = function(menu: Dropdown.Menu): Node
				local row: ContainerProps = {
					id = "model-picker-account",
					label = account_label,
					bg = function()
						return if menu.open:get() then "$hover" else "#00000000"
					end,
					on_click = menu.toggle,
					ui.text { account_label, text_size = "$font.size.md", color = "$text.primary", grow = 1, min_w = 0, truncate = true },
					ui.show(function(): boolean
						return in_use() == nil
					end, ui.text { locale.t("ds.model_picker.no_account"), shrink = 0, text_size = "$font.size.md", color = "$text.tertiary" }),
					account_email(false, 128),
					account_left(),
					Menu.chevron(),
				}
				Menu.look(row)
				return ui.row(row)
			end,
		}
	end

	local function usage_ring(): Node
		local function selected_account(): Account?
			return active(accounts_for(current()))
		end
		return ui.show(function(): boolean
			local a = selected_account()
			return a ~= nil and a.used ~= nil and (props.fold == nil or props.fold() < 2)
		end, ui.div {
			id = "model-picker-usage",
			self = "center",
			shrink = 0,
			tooltip = Tooltip {
				function(): string
					local a = selected_account()
					return if a then a.detail else ""
				end,
			},
			context_usage.Ring {
				ink = context_usage.usage_ink,
				fraction = function(): number
					return used(selected_account())
				end,
			},
		})
	end

	local function fast_row(before: (() -> ())?): Node?
		if not fast then
			return nil
		end
		local on = fast
		local row: ContainerProps = {
			on_click = function()
				if before then
					before()
				end
				on:toggle()
			end,
			ui.text { locale.t("ds.model_picker.fast_mode"), text_size = "$font.size.md", color = "$text.primary", grow = 1 },
			Switch {
				value = on,
				label = locale.t("ds.model_picker.fast_mode") :: any,
				on_change = function()
					if before then
						before()
					end
				end,
			},
		}
		Menu.look(row)
		return ui.row(row)
	end

	local function has_fast(): boolean
		local m = current()
		return m ~= nil and m.fast == true
	end
	local accessory = bolt()
	type Owned = { model: Model, option: Option }
	local owned = ui.computed(function(): { Owned }
		local m = panel:get()
		local out: { Owned } = {}
		for _, o in if m then ordered(m) else {} do
			table.insert(out, { model = m :: Model, option = o })
		end
		return out
	end)
	-- Slate: a tab's own rows (its account, its models' options) come and go
	-- under the tabs, and the panel keeps its size: the list gives what they
	-- gain and takes back what they lose, on one spring. (Its window is the
	-- system's, resized whole: easing that a frame at a time stutters.)
	local function token(name: string, default: number): number
		return (ui.theme.get(name) :: number?) or default
	end
	local function has_steady(): boolean
		local m = current()
		return m ~= nil and ((m.efforts ~= nil and #m.efforts > 0) or (m.fast == true and fast ~= nil))
	end
	local function tall(m: Model?): number
		local n = (if has_account(m) then 1 else 0) + (if m and m.options then #m.options else 0)
		return if n == 0 then 0 else n * token("zeron.menu.row", 28) + (n - 1) * token("zeron.list.gap", 2)
	end
	-- What sets the rows off from what they stand by: a gap over the
	-- reasoning, or the foot's own rule and padding with nothing under them.
	local function set_off(): number
		return if has_steady() then token("zeron.list.gap", 2) else 1 + token("space.1", 4) * 2
	end
	local base = ui.computed(function(): number
		return tall(current())
	end)
	local spare_to = ui.computed(function(): number
		local now = tall(panel:get())
		return base:get() - now - (if base:get() == 0 and now > 0 then set_off() else 0)
	end)
	local spare = ui.use_state(spare_to:peek())
	local function spared(): number
		-- On whole pixels: what the list gives is just what the rows take.
		return math.round(spare:get() * 2) / 2
	end
	local function own_shown(): boolean
		return base:get() > 0 or spared() < -set_off()
	end
	local stop: (() -> number)? = nil
	local aimed, was_base = spare_to:peek(), base:peek()
	ui.effect(function()
		local to, under = spare_to:get(), base:get()
		local out = expanded:get() or current() == nil
		local stays, there = under == was_base, to == aimed
		aimed, was_base = to, under
		if out and stays and there then
			return
		end
		if stop then
			stop()
			stop = nil
		end
		if out and stays and not motion.reduced_now() then
			stop = ui.spring_to(spare, to, { response = 0.28, bounce = 0, most = 320 })
		else
			spare:set(to)
		end
	end)
	local foot: { Node } = {
		ui.show(
			own_shown,
			ui.div {
				id = "model-picker-own",
				w_full = true,
				shrink = 0,
				overflow = "hidden",
				h = function(): number
					return math.max(0, base:get() - spared() - (if base:get() == 0 then set_off() else 0))
				end,
				ui.column {
					w_full = true,
					shrink = 0,
					gap = "$zeron.list.gap",
					ui.show(function(): boolean
						return has_account_row() and lone_account()
					end, account_line()),
					ui.show(function(): boolean
						return has_account_row() and not lone_account()
					end, account_row()),
					ui.show(
						function(): boolean
							return #owned:get() > 0
						end,
						ui.column {
							w_full = true,
							ui.each(owned, function(it: Owned): Node
								return option_row(it.option)
							end, {
								key = function(it: Owned): string
									return `{it.model.value}/{it.option.id}`
								end,
								w_full = true,
								gap = "$zeron.list.gap",
							}),
						}
					),
				},
			}
		),
		ui.show(
			function(): boolean
				return #levels() > 0
			end,
			ui.div {
				w_full = true,
				py = "$space.1",
				EffortSlider {
					value = shown_level,
					on_change = function(v: string)
						props.effort:set(v)
					end,
					levels = levels,
					title = locale.t("ds.model_picker.reasoning"),
					accessory = if accessory then ui.show(has_fast, accessory) else nil,
				},
			}
		),
	}
	local switch_row = fast_row()
	if switch_row then
		table.insert(
			foot,
			ui.show(function(): boolean
				local m = current()
				return m ~= nil and m.fast == true and (m.efforts == nil or #m.efforts == 0)
			end, switch_row)
		)
	end

	return Dropdown {
		fold = props.fold,
		loading = if props.loading
			then function(): boolean
				return (props.loading :: () -> boolean)() and current() == nil and named() == nil
			end
			else nil,
		say = named,
		say_mark = function(): Mark.Name?
			local agent = chosen_agent()
			return if agent and not agent.icon then agent.mark else nil
		end,
		value = shown_model,
		items = items :: any,
		tone = props.tone or "chip",
		mark = true,
		detail = function(): string
			local e = shown_effort()
			for _, l in levels() do
				if l.value == e then
					return l.label
				end
			end
			return ""
		end,
		trail = usage_ring(),
		roll_in_panel = true,
		label = props.label or locale.t("ds.model_picker.model") :: any,
		search = function(): string
			if viewed() == STARRED then
				return locale.s("ds.model_picker.search_starred")
			end
			local agent = agents:get()[viewed()]
			return if agent then locale.s("ds.model_picker.search_agent", { agent = agent.label }) else locale.s("ds.model_picker.search_all")
		end,
		filter = function(item: Dropdown.Item): boolean
			if viewed() == STARRED then
				return starred(item.value)
			end
			local m = by_id:get()[item.value]
			return m ~= nil and m.harness == viewed()
		end,
		trailing_item = star,
		empty = function(q: string): Dropdown.Empty
			local agent = agents:get()[viewed()]
			if q == "" then
				if viewed() == STARRED then
					return { title = locale.s("ds.model_picker.no_starred"), hint = locale.s("ds.model_picker.no_starred_hint") }
				end
				return {
					title = locale.s("ds.model_picker.no_models"),
					hint = if agent then locale.s("ds.model_picker.none_to_offer", { agent = agent.label }) else nil,
				}
			end
			local where = if viewed() == STARRED
				then locale.s("ds.model_picker.where_starred")
				elseif agent then agent.label
				else locale.s("ds.model_picker.where_models")
			return { title = locale.s("ds.model_picker.not_found"), hint = locale.s("ds.model_picker.not_found_hint", { where = where, q = q }) }
		end,
		on_open = function()
			preview:set(nil)
			tab:set(nil)
			expanded:set(false)
			if props.on_accounts_open then
				props.on_accounts_open()
			end
		end,
		expanded = function(): boolean
			return expanded:get() or current() == nil
		end,
		on_expand = function()
			expanded:set(true)
		end,
		keep_open = true,
		on_choose = function(v: string)
			local edits = preview:peek()
			props.model:set(v)
			if edits and edits.model == v and props.options then
				props.options:set(edits.options)
			end
			preview:set(nil)
			expanded:set(false)
			tab:set(nil)
		end,
		on_escape = function(): boolean
			if expanded:peek() then
				ui.batch(function()
					preview:set(nil)
					expanded:set(false)
					tab:set(nil)
				end)
				return true
			end
			return false
		end,
		width = 300,
		open_with = props.open_with,
		showing = props.showing,
		page = function(): number
			return page:get()
		end,
		spare = { now = spared, to = spare_to },
		head = ui.row {
			theme = { zeron = { icon_button = { radius = corner } } },
			w_full = true,
			h = 36,
			mt = if bottom_up then ui.raw(-4, "the tab bar meets the rule") else nil,
			mb = if bottom_up then nil else ui.raw(-4, "the tab bar meets the rule"),
			gap = "$space.1",
			items = if bottom_up then "end" else "start",
			ui.scroll_x {
				grow = 1,
				min_w = 0,
				h = 36,
				fade_x = { 20, 20 },
				fade_overflow = true,
				wheel_across = true,
				ui.row {
					h = 36,
					relative = true,
					gap = "$zeron.space.hair",
					items = if bottom_up then "end" else "start",
					starred_tab,
					agent_tabs,
					table.unpack(underline()),
				},
			},
			refresh_button(),
		},
		extra = ui.column {
			w_full = true,
			gap = "$zeron.list.gap",
			theme = { radius = { md = corner, sm = control.nest(corner, "$zeron.space.hair") } },
			table.unpack(foot),
		},
		extra_when = function(): boolean
			return own_shown() or has_steady()
		end,
		placement = props.placement,
		bottom_up = bottom_up,
	}
end)
