-- Each checkout of a repository shares a mark. An unlinked local folder
-- keeps its own project ID, even when two folders have the same name.
local M = {}

-- @ds is shared with plugins that cannot import the app's shell.
-- Keep the identity compatible with screens/shell/project_default.key.
export type Copy = { id: string, repository: string? }
function M.key(p: Copy): string
	local repo = p.repository
	return if repo and repo ~= "" and repo:sub(1, 6) ~= "local:" then `repo:{repo}` else p.id
end

-- Mix the full identity (including any differing suffix) before drawing.
local function seed(key: string): number
	local h = 5381
	for i = 1, #key do
		h = bit32.bxor(h * 33, string.byte(key, i))
	end
	for _ = 1, 2 do
		h = bit32.bxor(h, bit32.rshift(h, 16))
		h = (h * 65599) % 4294967296
	end
	return bit32.bxor(h, bit32.rshift(h, 16))
end

-- Four pairs of opposing petals plus a centre. Each cell has its own
-- curvature and orientation. Coordinates are local to a 16-point box.
function M.draw(key: string): string
	local n = seed(key)
	local paths = {}
	local skip_first = bit32.extract(n, 0, 7) % 5 == 0
	for i = 0, 3 do
		local v = bit32.extract(n, i * 7, 7)
		if i == 0 and skip_first then continue end
		if i == 2 and v % 5 == 0 and not skip_first then continue end
		local x, y = i % 3 * 5 + 1, math.floor(i / 3) * 5 + 1
		for _, sign in { 1, -1 } do
			local sx = if v % 2 == 0 then sign else -sign
			local sy = if bit32.btest(v, 2) then sign else -sign
			local cx, cy = 8 + sign * (x - 6), 8 + sign * (y - 6)
			local a, b = sx * 4, sy * 4
			local p = `M{cx - a/2} {cy - b/2}`
			local k = bit32.extract(v, 2, 3)
			if k == 0 then
				p ..= `h{a}v{b}h{-a}Z`
			elseif k == 1 then
				p ..= `h{a}v{b}Z`
			elseif k == 2 then
				p ..= `m{a/2} 0a2 2 0 1 0 0 {b}a2 2 0 1 0 0 {-b}`
			elseif k == 3 then
				p ..= `h{a}q0 {b} {-a} {b}Z`
			elseif k == 4 then
				p ..= `l{a} {b}h{-a}Z`
			elseif k < 7 then
				p ..= `q{a} 0 {a} {b}q{-a} 0 {-a} {-b}Z`
			else
				p ..= `h{a}v{b}q{-a} 0 {-a} {-b}Z`
			end
			table.insert(paths, p)
		end
	end
	local center = bit32.rshift(n, 28)
	if center < 4 then
		table.insert(paths, "M8 6a2 2 0 1 0 0 4a2 2 0 1 0 0-4")
	elseif center < 8 then
		table.insert(paths, "M8 5.75 10.25 8 8 10.25 5.75 8Z")
	elseif center < 12 then
		table.insert(paths, "M6 6h4v4h-4Z")
	end
	return table.concat(paths, " ")
end

function M.assign(projects: { Copy }): { [string]: string }
	local by_repo, result = {}, {}
	for _, p in projects do
		local key = M.key(p)
		if not by_repo[key] then by_repo[key] = M.draw(key) end
		result[p.id] = by_repo[key]
	end
	return result
end

return M
