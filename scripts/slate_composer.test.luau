-- What the composer keeps when nothing was sent, and what it doesn't do
-- with every key.
local BOX = 'role:textbox "Message"'
local function open(): any
	local app = mount("chat_fixture.luau")
	app:resize(900, 700)
	app:frames(20)
	app:command("go_s1")
	app:frames(40)
	return app
end

test("Slate's composer keeps the draft set aside when an edited queued message is sent", function()
	local app = open()
	app:set_state("chat.composer.text", "My own draft")
	app:frames(10)
	app:set_state("chat_editing", { item = "q1", aside = "My own draft" })
	app:set_state("chat.composer.text", "Queued words")
	app:frames(20)
	app:click(BOX)
	app:key("Enter")
	app:frames(30)
	expect(app:state("chat_editing")).to_be_nil()
	expect(app:text(BOX)).to_be("My own draft")
	expect(app:error()).to_be(nil)
end)
