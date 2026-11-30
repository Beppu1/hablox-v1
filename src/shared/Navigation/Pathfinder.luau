--!strict
--[[
	Pathfinder.luau
	Classic Habbo 8-directional A* pathfinder with:
	- Binary min-heap priority queue (O(E log V))
	- Octile heuristic matching orthogonal (10) vs diagonal (14) step costs
	- Elevation step-up (MAX_STEP_UP) and step-down (MAX_STEP_DOWN) limits
	- Strict diagonal corner-cutting prevention (cannot squeeze diagonally between two blocked orthogonal tiles)
	- Seat/bed destination-only walkability
	- Bounded node expansion budget (DoS / large-room safety)
]]

local Constants = require("../Config/Constants")
local OccupancyGrid = require("./OccupancyGrid")

export type PathStep = {
	x: number,
	y: number,
	z: number,
}

export type PathOptions = {
	ignoreUserId: number?,
	maxStepUp: number?,
	maxStepDown: number?,
	maxNodes: number?,
	allowDiagonal: boolean?,
}

local Pathfinder = {}

-- 8 neighbor offsets with high-precision integer A* movement costs (1000 orthogonal, 1414 diagonal ~ sqrt(2)).
-- Diagonal moves are ordered cleanly alongside orthogonals; a tiny TURN_PENALTY breaks ties to eliminate zigzagging!
local ORTHO_COST = 1000
local DIAG_COST = 1414
local TURN_PENALTY = 8

local NEIGHBORS = table.freeze({
	{ dx = 1, dy = 1, cost = DIAG_COST, diag = true },
	{ dx = -1, dy = 1, cost = DIAG_COST, diag = true },
	{ dx = 1, dy = -1, cost = DIAG_COST, diag = true },
	{ dx = -1, dy = -1, cost = DIAG_COST, diag = true },
	{ dx = 0, dy = -1, cost = ORTHO_COST, diag = false },
	{ dx = 1, dy = 0, cost = ORTHO_COST, diag = false },
	{ dx = 0, dy = 1, cost = ORTHO_COST, diag = false },
	{ dx = -1, dy = 0, cost = ORTHO_COST, diag = false },
})

local function octileHeuristic(x1: number, y1: number, x2: number, y2: number): number
	local dx = math.abs(x2 - x1)
	local dy = math.abs(y2 - y1)
	if dx > dy then
		return DIAG_COST * dy + ORTHO_COST * (dx - dy)
	end
	return DIAG_COST * dx + ORTHO_COST * (dy - dx)
end

local function packKey(x: number, y: number, width: number): number
	return y * width + x
end

local function unpackKey(key: number, width: number): (number, number)
	local y = math.floor(key / width)
	local x = key - y * width
	return x, y
end

--[[
	Computes a path from (startX, startY) to (goalX, goalY).
	Returns an ordered array of PathStep excluding the start tile (empty array if already at goal),
	or nil if no valid path exists.
]]
function Pathfinder.findPath(
	grid: OccupancyGrid.OccupancyGridInstance,
	startX: number,
	startY: number,
	goalX: number,
	goalY: number,
	options: PathOptions?
): { PathStep }?
	if startX == goalX and startY == goalY then
		return {}
	end

	local opts = options or ({} :: PathOptions)
	local ignoreUserId = opts.ignoreUserId
	local maxStepUp = opts.maxStepUp or Constants.MAX_STEP_UP
	local maxStepDown = opts.maxStepDown or Constants.MAX_STEP_DOWN
	local maxNodes = opts.maxNodes or Constants.MAX_PATH_NODES
	local allowDiagonal = if opts.allowDiagonal == nil then true else opts.allowDiagonal

	-- Goal must be valid and walkable as a goal tile
	if not grid:isWalkable(goalX, goalY, true, ignoreUserId) then
		return nil
	end

	local startZ = grid:getEffectiveZ(startX, startY)
	if startZ == nil then
		return nil
	end

	local width = grid.width
	local startKey = packKey(startX, startY, width)
	local goalKey = packKey(goalX, goalY, width)

	-- Binary min-heap storing packed tile keys ordered by fScore
	local heapKeys: { number } = { startKey }
	local heapScores: { number } = { octileHeuristic(startX, startY, goalX, goalY) }
	local heapSize = 1

	local function heapPush(key: number, fScore: number)
		heapSize += 1
		heapKeys[heapSize] = key
		heapScores[heapSize] = fScore
		local idx = heapSize
		while idx > 1 do
			local parent = math.floor(idx / 2)
			if heapScores[idx] < heapScores[parent] then
				heapKeys[idx], heapKeys[parent] = heapKeys[parent], heapKeys[idx]
				heapScores[idx], heapScores[parent] = heapScores[parent], heapScores[idx]
				idx = parent
			else
				break
			end
		end
	end

	local function heapPop(): number
		local topKey = heapKeys[1]
		heapKeys[1] = heapKeys[heapSize]
		heapScores[1] = heapScores[heapSize]
		heapKeys[heapSize] = nil :: any
		heapScores[heapSize] = nil :: any
		heapSize -= 1

		local idx = 1
		while true do
			local left = idx * 2
			local right = left + 1
			local smallest = idx
			if left <= heapSize and heapScores[left] < heapScores[smallest] then
				smallest = left
			end
			if right <= heapSize and heapScores[right] < heapScores[smallest] then
				smallest = right
			end
			if smallest ~= idx then
				heapKeys[idx], heapKeys[smallest] = heapKeys[smallest], heapKeys[idx]
				heapScores[idx], heapScores[smallest] = heapScores[smallest], heapScores[idx]
				idx = smallest
			else
				break
			end
		end
		return topKey
	end

	local gScore: { [number]: number } = { [startKey] = 0 }
	local cameFrom: { [number]: number } = {}
	local closed: { [number]: boolean } = {}
	local expanded = 0

	while heapSize > 0 do
		local currentKey = heapPop()
		if closed[currentKey] then
			continue
		end

		if currentKey == goalKey then
			-- Reconstruct path excluding start tile
			local rev: { PathStep } = {}
			local k: number? = currentKey
			while k ~= nil and k ~= startKey do
				local cx, cy = unpackKey(k, width)
				local cz = grid:getEffectiveZ(cx, cy) or 0
				table.insert(rev, { x = cx, y = cy, z = cz })
				k = cameFrom[k]
			end
			local path: { PathStep } = table.create(#rev) :: any
			for i = #rev, 1, -1 do
				path[#rev - i + 1] = rev[i]
			end
			return path
		end

		closed[currentKey] = true
		expanded += 1
		if expanded > maxNodes then
			return nil
		end

		local cx, cy = unpackKey(currentKey, width)
		local cz = grid:getEffectiveZ(cx, cy) or 0
		local curG = gScore[currentKey]
		local prevKey = cameFrom[currentKey]
		local hasPrevDir = false
		local prevDx = 0
		local prevDy = 0
		if prevKey ~= nil then
			local px, py = unpackKey(prevKey, width)
			prevDx = cx - px
			prevDy = cy - py
			hasPrevDir = true
		end

		for _, n in NEIGHBORS do
			if n.diag and not allowDiagonal then
				continue
			end

			local nx = cx + n.dx
			local ny = cy + n.dy
			local isGoal = (nx == goalX and ny == goalY)

			if not grid:isWalkable(nx, ny, isGoal, ignoreUserId) then
				continue
			end

			local nz = grid:getEffectiveZ(nx, ny)
			if nz == nil then
				continue
			end

			-- Elevation step constraints
			local dz = nz - cz
			if dz > maxStepUp + 1e-4 or dz < -(maxStepDown + 1e-4) then
				continue
			end

			-- Prevent diagonal corner-cutting through solid walls/blocked tiles
			if n.diag then
				local side1Ok = grid:isWalkable(cx + n.dx, cy, false, ignoreUserId)
				local side2Ok = grid:isWalkable(cx, cy + n.dy, false, ignoreUserId)
				if not side1Ok or not side2Ok then
					continue
				end
				-- Also verify step height on BOTH orthogonal corner tiles (from start AND into target) so diagonals never clip across elevation cliffs!
				local s1z = grid:getEffectiveZ(cx + n.dx, cy)
				local s2z = grid:getEffectiveZ(cx, cy + n.dy)
				local s1Reachable = s1z ~= nil
					and (s1z - cz) <= maxStepUp + 1e-4
					and (s1z - cz) >= -(maxStepDown + 1e-4)
					and (nz - s1z) <= maxStepUp + 1e-4
					and (nz - s1z) >= -(maxStepDown + 1e-4)
				local s2Reachable = s2z ~= nil
					and (s2z - cz) <= maxStepUp + 1e-4
					and (s2z - cz) >= -(maxStepDown + 1e-4)
					and (nz - s2z) <= maxStepUp + 1e-4
					and (nz - s2z) >= -(maxStepDown + 1e-4)
				if not s1Reachable or not s2Reachable then
					continue
				end
			end

			local nKey = packKey(nx, ny, width)
			if closed[nKey] then
				continue
			end

			-- Direction-continuity micro-penalty: prevents zigzagging on equal-cost routes without ever adding extra steps
			local turnCost = if hasPrevDir and (n.dx ~= prevDx or n.dy ~= prevDy) then TURN_PENALTY else 0
			local tentativeG = curG + n.cost + turnCost
			local prevG = gScore[nKey]
			if prevG == nil or tentativeG < prevG then
				cameFrom[nKey] = currentKey
				gScore[nKey] = tentativeG
				-- Tiny sightline tie-breaker (<< TURN_PENALTY) keeps 1-bend paths tightly aligned to start->goal
				local cross = math.abs((nx - goalX) * (startY - goalY) - (startX - goalX) * (ny - goalY))
				local h = octileHeuristic(nx, ny, goalX, goalY) + math.min(cross * 0.02, 2.0)
				heapPush(nKey, tentativeG + h)
			end
		end
	end

	return nil
end

return table.freeze(Pathfinder)
