-- Slate: a field asking for a name takes the keyboard as it appears, with no
-- click. What it came from (a menu still closing over it) can keep the
-- keyboard a moment, longer in a busy window: asked for each frame until the
-- field has it, for two seconds at most, and no more once it isn't `wanted`.
return function(field: () -> any, wanted: () -> boolean)
	local tries = 0
	local function take()
		if not wanted() then
			return
		end
		local el = field()
		if el and el:focus() then
			return
		end
		tries += 1
		if tries < 120 then
			ui.after(16, take)
		end
	end
	take()
end
