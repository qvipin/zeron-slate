-- Earlier is a local view of idle chats. Moving one out restarts the
-- inactivity clock without editing its last message or pinning it.
local M = {}
M.enabled = ui.persist("slate_earlier_enabled", true)
M.restored = ui.persist("slate_earlier_restored", {} :: { [string]: number })
M.delay = 7 * 86400
-- The chats folded there now, as the list was last built.
M.folded = {} :: { [string]: boolean }
-- (One past the delay, and past the longest wait before an idle chat is
-- archived (a month), says nothing any more: let go as this loads.)
do
	local now, out, changed = os.time(), {}, type(M.restored:peek()) ~= "table"
	for id, at in if changed then {} else M.restored:peek() do
		if type(at) == "number" and now - at < 31 * 86400 then
			out[id] = at
		else
			changed = true
		end
	end
	if changed then
		M.restored:set(out)
	end
end
function M.restore(id: string)
	M.restored:set_key(id, os.time())
end
return M
