--!strict
--[[
	DepthSortEngine.luau
	Unified global ZIndex band allocator + 3D AABB topological painter's-order sorter.

	Why topological sorting:
	  Simple (x + y + z) sorting clips multi-tile furniture (2x1 sofas, 3x1 bars, 2x2 beds)
	  against adjacent avatars. Representing each entity/layer as a 3D AABB
	  [minX, maxX) x [minY, maxY) x [minZ, maxZ) with an optional V7 `.props` zShift
	  produces exact occlusion for multi-tile items, stacked furniture, AND splits
	  chair backrests behind seated avatars while keeping armrests in front.
]]

local Constants = require("../Config/Constants")

export type SortableEntity = {
	id: string,
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
	minZ: number,
	maxZ: number,
	zShift: number?, -- Negative = behind overlapping peers (chair backrest); Positive = in front (armrest)
	layerOrder: number?, -- Sub-layer index within the same entity
}

export type SortResult = {
	orderedIds: { string },
	zIndexById: { [string]: number },
	hadCycle: boolean,
}

local EPS = 1e-4

local DepthSortEngine = {}
DepthSortEngine.__index = DepthSortEngine

export type DepthSortEngineInstance = {
	upsert: (self: DepthSortEngineInstance, entity: SortableEntity) -> (),
	remove: (self: DepthSortEngineInstance, id: string) -> (),
	clear: (self: DepthSortEngineInstance) -> (),
	isDirty: (self: DepthSortEngineInstance) -> boolean,
	getCount: (self: DepthSortEngineInstance) -> number,
	solve: (self: DepthSortEngineInstance) -> SortResult,
	getZIndex: (self: DepthSortEngineInstance, id: string) -> number?,
}

-- Static band helpers for floors, walls, wall items, floor-flat rugs, overlays
function DepthSortEngine.floorZIndex(x: number, y: number, subLayer: number?): number
	return Constants.Z_BANDS.FLOOR_MIN + (x + y) * 16 + (subLayer or 0)
end

function DepthSortEngine.wallZIndex(x: number, y: number, subLayer: number?): number
	return Constants.Z_BANDS.WALL_MIN + (x + y) * 16 + (subLayer or 0)
end

function DepthSortEngine.wallItemZIndex(x: number, y: number, subLayer: number?): number
	return Constants.Z_BANDS.WALL_ITEM_MIN + (x + y) * 16 + (subLayer or 0)
end

function DepthSortEngine.floorFlatZIndex(x: number, y: number, z: number, subLayer: number?): number
	return Constants.Z_BANDS.FLOOR_FLAT_MIN + (x + y) * 100 + math.floor(z * 10) + (subLayer or 0)
end

function DepthSortEngine.overlayZIndex(offset: number): number
	return Constants.Z_BANDS.OVERLAY_MIN + offset
end

local function scalarSortKey(e: SortableEntity): number
	return (e.minX + e.maxX) * 0.5 + (e.minY + e.maxY) * 0.5 + (e.minZ + e.maxZ) * 0.5
end

local function tieBreakLess(a: SortableEntity, b: SortableEntity): boolean
	local sa = scalarSortKey(a)
	local sb = scalarSortKey(b)
	if math.abs(sa - sb) > EPS then
		return sa < sb
	end
	local za = a.zShift or 0
	local zb = b.zShift or 0
	if za ~= zb then
		return za < zb
	end
	local la = a.layerOrder or 0
	local lb = b.layerOrder or 0
	if la ~= lb then
		return la < lb
	end
	return a.id < b.id
end

--[[
	Determines strict painter's-order precedence between two 3D AABB entities:
	Returns:
	  -1 if A must draw strictly BEFORE B (A is behind B)
	   1 if B must draw strictly BEFORE A (B is behind A)
	   0 if neither visually occludes the other (side-by-side / non-overlapping)
]]
function DepthSortEngine.compareRelation(a: SortableEntity, b: SortableEntity): number
	-- Check separating axes in (+X, +Y, +Z) camera-toward direction
	local aBehindB = (a.maxX <= b.minX + EPS) or (a.maxY <= b.minY + EPS) or (a.maxZ <= b.minZ + EPS)
	local bBehindA = (b.maxX <= a.minX + EPS) or (b.maxY <= a.minY + EPS) or (b.maxZ <= a.minZ + EPS)

	if aBehindB and not bBehindA then
		return -1
	elseif bBehindA and not aBehindB then
		return 1
	elseif aBehindB and bBehindA then
		-- Separated along opposing horizontal axes (side-by-side): no occlusion dependency
		return 0
	end

	-- Volumes intersect (e.g., seated avatar inside a chair footprint):
	-- Use explicit V7 zShift, then layerOrder, so backrest (-1) < avatar (0) < armrest (+1).
	local za = a.zShift or 0
	local zb = b.zShift or 0
	if za ~= zb then
		return if za < zb then -1 else 1
	end
	local la = a.layerOrder or 0
	local lb = b.layerOrder or 0
	if la ~= lb then
		return if la < lb then -1 else 1
	end
	return 0
end

type DepthSortState = {
	_entities: { [string]: SortableEntity },
	_count: number,
	_dirty: boolean,
	_lastResult: SortResult,
}

function DepthSortEngine.new(): DepthSortEngineInstance
	local self: DepthSortState = {
		_entities = {},
		_count = 0,
		_dirty = true,
		_lastResult = {
			orderedIds = {},
			zIndexById = {},
			hadCycle = false,
		},
	}
	setmetatable(self :: any, DepthSortEngine)
	return (self :: any) :: DepthSortEngineInstance
end

function DepthSortEngine.upsert(self: DepthSortState, entity: SortableEntity)
	if self._entities[entity.id] == nil then
		self._count += 1
	end
	self._entities[entity.id] = entity
	self._dirty = true
end

function DepthSortEngine.remove(self: DepthSortState, id: string)
	if self._entities[id] ~= nil then
		self._entities[id] = nil
		self._count -= 1
		self._dirty = true
	end
end

function DepthSortEngine.clear(self: DepthSortState)
	table.clear(self._entities)
	self._count = 0
	self._dirty = true
	self._lastResult = {
		orderedIds = {},
		zIndexById = {},
		hadCycle = false,
	}
end

function DepthSortEngine.isDirty(self: DepthSortState): boolean
	return self._dirty
end

function DepthSortEngine.getCount(self: DepthSortState): number
	return self._count
end

function DepthSortEngine.getZIndex(self: DepthSortState, id: string): number?
	if self._dirty then
		DepthSortEngine.solve(self)
	end
	return self._lastResult.zIndexById[id]
end

--[[
	Runs Kahn's topological sort with deterministic tie-breaking and safe cycle resolution.
	Skips recomputation when not dirty.
]]
function DepthSortEngine.solve(self: DepthSortState): SortResult
	if not self._dirty then
		return self._lastResult
	end

	local list: { SortableEntity } = table.create(self._count) :: any
	for _, entity in self._entities do
		table.insert(list, entity)
	end
	local n = #list

	if n == 0 then
		self._dirty = false
		self._lastResult = {
			orderedIds = {},
			zIndexById = {},
			hadCycle = false,
		}
		return self._lastResult
	end

	-- Pre-sort by deterministic tie-break key so array index encodes canonical fallback order
	table.sort(list, tieBreakLess)

	-- Build directed dependency graph: edge u -> v means u draws BEFORE v
	local adj: { { number } } = table.create(n) :: any
	local inDegree: { number } = table.create(n, 0)
	for i = 1, n do
		adj[i] = {}
	end

	for i = 1, n - 1 do
		local a = list[i]
		for j = i + 1, n do
			local b = list[j]
			local rel = DepthSortEngine.compareRelation(a, b)
			if rel == -1 then
				table.insert(adj[i], j)
				inDegree[j] += 1
			elseif rel == 1 then
				table.insert(adj[j], i)
				inDegree[i] += 1
			end
		end
	end

	-- Ready list kept sorted by canonical pre-sorted index (smallest index first)
	local ready: { number } = {}
	for i = 1, n do
		if inDegree[i] == 0 then
			table.insert(ready, i)
		end
	end

	local emitted: { boolean } = table.create(n, false)
	local orderedIds: { string } = table.create(n) :: any
	local zIndexById: { [string]: number } = {}
	local hadCycle = false
	local emittedCount = 0

	while emittedCount < n do
		local pickIdx: number
		if #ready > 0 then
			-- Pick smallest index in ready queue (deterministic canonical order)
			local bestPos = 1
			local bestVal = ready[1]
			for r = 2, #ready do
				if ready[r] < bestVal then
					bestVal = ready[r]
					bestPos = r
				end
			end
			pickIdx = bestVal
			table.remove(ready, bestPos)
		else
			-- Cycle detected (rare pathological overlapping configuration):
			-- Deterministically break cycle by picking the unemitted node with lowest canonical index.
			hadCycle = true
			pickIdx = 1
			for i = 1, n do
				if not emitted[i] then
					pickIdx = i
					break
				end
			end
		end

		emitted[pickIdx] = true
		emittedCount += 1
		local ent = list[pickIdx]
		orderedIds[emittedCount] = ent.id
		zIndexById[ent.id] = Constants.Z_BANDS.ENTITY_MIN + (emittedCount - 1) * Constants.Z_BANDS.ENTITY_STRIDE

		for _, neighbor in adj[pickIdx] do
			if not emitted[neighbor] then
				inDegree[neighbor] -= 1
				if inDegree[neighbor] == 0 then
					table.insert(ready, neighbor)
				end
			end
		end
	end

	self._dirty = false
	self._lastResult = {
		orderedIds = orderedIds,
		zIndexById = zIndexById,
		hadCycle = hadCycle,
	}
	return self._lastResult
end

return DepthSortEngine
