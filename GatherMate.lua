-- Optional, read-only GatherMate2 support.
--
-- From GatherMate2 1.52.8's source: herbs are in gmdbs["Herb Gathering"], as
-- [uiMapID] = { [coord] = nodeID }. coord is XXXXYYYY00, each half a map
-- fraction times 10000 (EncodeLoc). Only these functions of its own are called,
-- and none of them write: GetNodesForZone with ignoreFilter (a plain pairs()),
-- DecodeLoc, GetNameForNode, GetIDForNode.
local _, ns = ...

local HERBS = "Herb Gathering"

local function GetGatherMate()
	local gm = _G.GatherMate2
	-- gmdbs is filled in once its saved data has loaded; nodeIDs by Constants.lua.
	if type(gm) == "table" and gm.gmdbs and gm.gmdbs[HERBS] and gm.nodeIDs then return gm end
end

-- GatherMate2's id for an herb name, or nil if it doesn't know it.
function ns.GatherMateHerbID(name)
	local gm = GetGatherMate()
	if not gm then return nil end
	local ok, id = pcall(gm.GetIDForNode, gm, HERBS, name)
	return ok and id or nil
end

-- GatherMate2 comes with GatherMate2_Data, a list of known herb spots that it
-- only uses once you import it. The game loads that addon on demand, and loading
-- it just defines the list, GatherMateData2HerbDB, in the same format. Reading it
-- directly shows those herbs without an import.
local listProblem
function ns.LoadGatherMateList()
	if not GetGatherMate() then return end
	local ok, loaded, reason = pcall(C_AddOns.LoadAddOn, "GatherMate2_Data")
	if not (ok and loaded) then listProblem = tostring(ok and reason or loaded) end
end

local function BuiltInList(map)
	local list = _G.GatherMateData2HerbDB
	return type(list) == "table" and list[map] or nil
end

-- Adds the herbs known under one map that are within range of n, w.
local function ReadMap(gm, map, continent, n, w, range, list)
	map = gm.phasing and gm.phasing[map] or map
	local rangeSq = range * range
	local function Add(coord, nodeID)
		local hc, hn, hw = ns.MapToWorld(map, gm:DecodeLoc(coord))
		if hc == continent and (hn - n) ^ 2 + (hw - w) ^ 2 <= rangeSq then
			list[#list + 1] = { name = gm:GetNameForNode(HERBS, nodeID) or "Unknown herb",
				n = hn, w = hw, gatherMate = true }
		end
	end
	for coord, nodeID in gm:GetNodesForZone(map, HERBS, true) do Add(coord, nodeID) end
	local builtIn = BuiltInList(map)
	if builtIn then
		local stored = gm.gmdbs[HERBS][map]
		for coord, nodeID in pairs(builtIn) do
			if not (stored and stored[coord]) then Add(coord, nodeID) end
		end
	end
end

-- Caves and towns can have a map of their own inside a zone, while the herbs
-- around them are stored under the zone. Reads those maps up to the zone, and
-- returns the zone and the map it is on.
local ZONE = 3 -- Enum.UIMapType.Zone; higher numbers are smaller maps
local function ReadUpToZone(gm, map, ...)
	for _ = 1, 5 do
		ReadMap(gm, map, ...)
		local info = ns.Readable(C_Map.GetMapInfo(map))
		local mapType, parent = info and ns.Readable(info.mapType), info and ns.Readable(info.parentMapID)
		if not mapType or not parent or parent == 0 then return nil end
		if mapType <= ZONE then return map, parent end
		map = parent
	end
end

-- The zones of a continent's map, asked for once.
local zones = {}
local function Zones(parent)
	if not zones[parent] then
		local list = {}
		for _, info in ipairs(ns.Readable(C_Map.GetMapChildrenInfo(parent, ZONE)) or {}) do
			list[#list + 1] = ns.Readable(info.mapID)
		end
		zones[parent] = list
	end
	return zones[parent]
end

-- The same herb can be listed under both zones at a border.
local SAME_YARDS = 5
local function Listed(list, count, herb)
	for i = 1, count do
		local other = list[i]
		if other.name == herb.name and (other.n - herb.n) ^ 2 + (other.w - herb.w) ^ 2 <= SAME_YARDS ^ 2 then
			return true
		end
	end
	return false
end

local function ReadAround(gm, map, continent, n, w, range, list)
	local zone, parent = ReadUpToZone(gm, map, continent, n, w, range, list)
	if not zone then return end
	for _, other in ipairs(Zones(parent)) do
		if other ~= zone and ns.MapIsNear(other, continent, n, w, range) then
			local found, count = {}, #list
			ReadMap(gm, other, continent, n, w, range, found)
			for _, herb in ipairs(found) do
				if not Listed(list, count, herb) then list[#list + 1] = herb end
			end
		end
	end
end

local lastError

-- GatherMate2's herbs within range yards of a spot: { name, n, w }. Read fresh
-- every time, so imports and new nodes show at once. Empty without GatherMate2.
function ns.GatherMateHerbs(map, continent, n, w, range)
	local list = {}
	local gm = GetGatherMate()
	if not gm then return list end
	local ok, problem = pcall(ReadAround, gm, map, continent, n, w, range, list)
	if not ok and not lastError then
		ns.Print("could not read GatherMate2's herbs:", tostring(problem))
	end
	lastError = not ok and tostring(problem) or nil
	return list
end

function ns.GatherMateStatus()
	local gm = GetGatherMate()
	if not gm then return "GatherMate2 is not loaded" end
	local map, _, _, continent, n, w = ns.PlayerPosition()
	if not map then return "no position" end
	local close = #ns.GatherMateHerbs(map, continent, n, w, ns.Reach())
	if lastError then return "could not read: " .. lastError end
	local stored, builtIn = 0, 0
	for _ in gm:GetNodesForZone(map, HERBS, true) do stored = stored + 1 end
	for _ in pairs(BuiltInList(map) or {}) do builtIn = builtIn + 1 end
	return ("%d in GatherMate2, %d in its built-in list%s, %d close enough to show"):format(stored, builtIn,
		listProblem and " (not loaded: " .. listProblem .. ")" or "", close)
end
