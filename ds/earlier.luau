-- Earlier is a local view of idle chats. Moving one out restarts the
-- inactivity clock without editing its last message or pinning it.
local M = {}
M.enabled = ui.persist("slate_earlier_enabled", true)
M.restored = ui.persist("slate_earlier_restored", {} :: { [string]: number })
M.delay = 7 * 86400
function M.restore(id: string)
	M.restored:set_key(id, os.time())
end
return M
