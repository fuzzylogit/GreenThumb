-- GreenThumb core: positions, saved herbs, gather detection, slash command.
local ADDON, ns = ...

local MERGE_YARDS = 15
-- How far off a spot noted from a distance can be, and how far apart two such
-- sightings of one herb can be. Pointing at the edge of a mark on a zoomed out
-- minimap is the worst case, and taking it for a new herb would leave a false dot.
local ROUGH_YARDS, SIGHTING_YARDS = 20, 30
local HERB_GATHERING = 2366 -- "Herb Gathering"; other ranks share its name

ns.inCombat = false
ns.debug = false

function ns.Print(...)
	print("|cff40ff60GreenThumb:|r", ...)
end

function ns.Debug(...)
	if ns.debug then print("|cff40ff60GT debug:|r", ...) end
end

-- This client can hand addons "secret" values, and comparing or doing maths on
-- one is an error. Every value from the game goes through here first; a secret
-- one reads as nil.
local function Readable(v)
	if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
	return v
end
ns.Readable = Readable

local function Show(v)
	if v ~= nil and Readable(v) == nil then return "<secret>" end
	return tostring(v)
end

---------------------------------------------------------------------------
-- Positions. World positions are in yards: n grows north, w grows west.
---------------------------------------------------------------------------

local function VectorXY(vector)
	vector = Readable(vector)
	if not vector then return nil end
	local x, y = vector:GetXY()
	x, y = Readable(x), Readable(y)
	if type(x) ~= "number" or type(y) ~= "number" then return nil end
	return x, y
end

-- World bounds of a map, measured from its top left corner and its centre.
local boundsCache = {}
local function Bounds(map)
	local b = boundsCache[map]
	if b then return b end
	local continent, corner = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
	local _, centre = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0.5, 0.5))
	continent = Readable(continent)
	local top, left = VectorXY(corner)
	local midN, midW = VectorXY(centre)
	if not (continent and top and midN) or top == midN or left == midW then return nil end
	b = { continent = continent, top = top, left = left,
		height = (top - midN) * 2, width = (left - midW) * 2 }
	boundsCache[map] = b
	return b
end

-- Whether a map reaches within the given yards of a spot.
function ns.MapIsNear(map, continent, n, w, yards)
	local b = Bounds(map)
	return b ~= nil and b.continent == continent
		and n <= b.top + yards and n >= b.top - b.height - yards
		and w <= b.left + yards and w >= b.left - b.width - yards
end

-- Map position (0 to 1) to continent, n, w. nil if the game can't place it.
function ns.MapToWorld(map, x, y)
	local b = Bounds(map)
	if not b then return nil end
	return b.continent, b.top - b.height * y, b.left - b.width * x
end

-- map, x, y, continent, n, w for the player. nil when the game gives no position.
function ns.PlayerPosition()
	local map = Readable(C_Map.GetBestMapForUnit("player"))
	if not map then return nil end
	local x, y = VectorXY(C_Map.GetPlayerMapPosition(map, "player"))
	if not x or (x == 0 and y == 0) then return nil end
	local continent, n, w = ns.MapToWorld(map, x, y)
	if not continent then return nil end
	return map, x, y, continent, n, w
end

-- The other way round, on a given map. May fall just outside 0 to 1 at its edge.
function ns.WorldToMap(map, n, w)
	local b = Bounds(map)
	if not b then return nil end
	return (b.left - w) / b.width, (b.top - n) / b.height
end

---------------------------------------------------------------------------
-- Saved herbs: GreenThumbDB.herbs = { { name =, map =, x =, y =, rough = }, ... }
-- rough marks a spot seen from a distance; picking the herb there corrects it.
---------------------------------------------------------------------------

-- World positions are worked out once a session and never saved.
local worldCache = setmetatable({}, { __mode = "k" })
function ns.HerbWorld(herb)
	local c = worldCache[herb]
	if not c then
		local continent, n, w = ns.MapToWorld(herb.map, herb.x, herb.y)
		if not continent then return nil end
		c = { continent, n, w }
		worldCache[herb] = c
	end
	return c[1], c[2], c[3]
end

local function MoveHerb(herb, map, x, y, rough)
	herb.map, herb.x, herb.y, herb.rough = map, x, y, rough
	worldCache[herb] = nil
end

-- The nearest saved herb of that name within the given yards, or nil.
local function FindSaved(name, continent, n, w, yards)
	local found, foundSq = nil, yards ^ 2
	for _, herb in ipairs(GreenThumbDB.herbs) do
		if herb.name == name then
			local hc, hn, hw = ns.HerbWorld(herb)
			if hc == continent then
				local sq = (hn - n) ^ 2 + (hw - w) ^ 2
				if sq <= foundSq then found, foundSq = herb, sq end
			end
		end
	end
	return found, foundSq
end

-- Saves an herb you picked. "merged" when the same herb is already saved within
-- 15 yards, "corrected" when that replaces a rough spot, else "added".
function ns.SaveHerb(name, map, x, y)
	local continent, n, w = ns.MapToWorld(map, x, y)
	if not continent then return nil end
	local herb, sq = FindSaved(name, continent, n, w, ROUGH_YARDS)
	if herb and herb.rough then
		MoveHerb(herb, map, x, y, nil)
		return "corrected"
	elseif herb and sq <= MERGE_YARDS ^ 2 then
		return "merged"
	end
	table.insert(GreenThumbDB.herbs, { name = name, map = map, x = x, y = y })
	return "added"
end

-- Notes an herb seen but not picked, at about n, w. A spot already known nearby
-- is left alone, and a hidden one comes back, since the herb is clearly there.
function ns.SightHerb(name, map, continent, n, w)
	ns.UnhideSeen(name, continent, n, w)
	local herb = FindSaved(name, continent, n, w, SIGHTING_YARDS)
	local x, y = ns.WorldToMap(map, n, w)
	if herb then
		if herb.rough then MoveHerb(herb, map, x, y, true) end
		return "already saved"
	end
	for _, known in ipairs(ns.GatherMateHerbs(map, continent, n, w, SIGHTING_YARDS)) do
		if ns.SameHerb(known.name, name) then return "GatherMate2 has it" end
	end
	table.insert(GreenThumbDB.herbs, { name = name, map = map, x = x, y = y, rough = true })
	ns.RefreshRadar()
	return "added"
end

---------------------------------------------------------------------------
-- Hidden spots: GreenThumbDB.hidden = { { name =, continent =, n =, w =,
-- since =, expires =, only = }, ... }. A spot covers saved and GatherMate2 herbs alike.
---------------------------------------------------------------------------

-- There is no official respawn time for herbs in Forever, so both are guesses.
ns.DEFAULT_RESPAWN_MINUTES = 5 -- after you pick an herb; 0 turns that off
ns.DEFAULT_HIDE_MINUTES = 10   -- when you say an herb isn't there
-- Another kind of herb this close is taken to share the picked herb's spot.
local SAME_SPOT_YARDS = 8
-- A picked herb can still be reported for a moment, which must not unhide it.
local SETTLE_SECONDS = 15

function ns.SameHerb(a, b)
	if a == b then return true end
	local id = ns.GatherMateHerbID(a)
	return id ~= nil and id == ns.GatherMateHerbID(b)
end

-- only is set for herbs you hide yourself: the spot covers that herb alone, not
-- others sharing its place, and shows it gray. Picked herbs leave the radar.
function ns.HideSpot(name, continent, n, w, minutes, only)
	local now = GetServerTime()
	local kept = {}
	for _, spot in ipairs(GreenThumbDB.hidden) do
		if spot.expires > now then kept[#kept + 1] = spot end
	end
	kept[#kept + 1] = { name = name, continent = continent, n = n, w = w, since = now,
		expires = now + minutes * 60, only = only }
	GreenThumbDB.hidden = kept
	ns.RefreshRadar()
end

function ns.HiddenCount()
	local now, count = GetServerTime(), 0
	for _, spot in ipairs(GreenThumbDB.hidden) do
		if spot.expires > now then count = count + 1 end
	end
	return count
end

function ns.UnhideAll()
	wipe(GreenThumbDB.hidden)
	ns.RefreshRadar()
end

function ns.UnhideSeen(name, continent, n, w)
	local now = GetServerTime()
	for i = #GreenThumbDB.hidden, 1, -1 do
		local spot = GreenThumbDB.hidden[i]
		if spot.continent == continent and (spot.n - n) ^ 2 + (spot.w - w) ^ 2 <= ROUGH_YARDS ^ 2
			and now - (spot.since or 0) > SETTLE_SECONDS and ns.SameHerb(spot.name, name) then
			table.remove(GreenThumbDB.hidden, i)
			ns.RefreshRadar()
		end
	end
end

local function Covers(spot, name, continent, n, w)
	if spot.continent ~= continent then return false end
	local sq = (spot.n - n) ^ 2 + (spot.w - w) ^ 2
	if sq > MERGE_YARDS ^ 2 then return false end
	return not spot.only and sq <= SAME_SPOT_YARDS ^ 2 or ns.SameHerb(spot.name, name)
end

-- When a hidden herb is due back, in server time, or nil if it isn't hidden.
-- The second value is true if that is because an herb there was picked.
function ns.HiddenUntil(name, continent, n, w)
	local now, latest, picked = GetServerTime(), nil, false
	for _, spot in ipairs(GreenThumbDB.hidden) do
		if spot.expires > now and Covers(spot, name, continent, n, w) then
			latest = math.max(latest or 0, spot.expires)
			if not spot.only then picked = true end
		end
	end
	return latest, picked
end

function ns.UnhideHerb(name, continent, n, w)
	for i = #GreenThumbDB.hidden, 1, -1 do
		if Covers(GreenThumbDB.hidden[i], name, continent, n, w) then table.remove(GreenThumbDB.hidden, i) end
	end
	ns.RefreshRadar()
end

---------------------------------------------------------------------------
-- Gather detection: SENT names the herb, SUCCEEDED with the same cast id
-- confirms the gather.
---------------------------------------------------------------------------

local function SpellName(spellID)
	return spellID and Readable(C_Spell.GetSpellName(spellID)) or nil
end

local function IsHerbSpell(spellID)
	if not spellID then return false end
	if spellID == HERB_GATHERING then return true end
	local name = SpellName(spellID)
	return name ~= nil and name == SpellName(HERB_GATHERING)
end

local function TooltipName()
	if not GameTooltip:IsShown() then return nil end
	local line = _G.GameTooltipTextLeft1
	return line and Readable(line:GetText()) or nil
end

-- The herb's name is the cast's target. If the client leaves that empty, use
-- the tooltip of what is under the cursor, as GatherMate2 does. That can be
-- anything, such as another player, so it only counts if it names a known herb.
local function HerbName(target)
	local tooltip = TooltipName()
	if target == "" then target = nil end
	if tooltip and not (ns.GatherMateHerbID(tooltip) or ns.SkillNeeded(tooltip)) then tooltip = nil end
	if tooltip and ns.GatherMateHerbID(tooltip) and not (target and ns.GatherMateHerbID(target)) then
		return tooltip
	end
	return target or tooltip
end

local pending = {} -- [castGUID] = { name, map, x, y }
local UNKNOWN_CAST = "unknown"

local events = {}

function events.UNIT_SPELLCAST_SENT(unit, target, cast, spellID)
	if Readable(unit) ~= "player" then return end
	local id = Readable(spellID)
	local isHerb = IsHerbSpell(id)
	ns.Debug("UNIT_SPELLCAST_SENT target:", Show(target), "spell:", Show(spellID), SpellName(id) or "?",
		isHerb and "(herb gathering)" or "(not herb gathering)")
	if not isHerb then return end
	local name = HerbName(Readable(target))
	local map, x, y = ns.PlayerPosition()
	pending[Readable(cast) or UNKNOWN_CAST] = { name = name, map = map, x = x, y = y }
	ns.Debug("herb name:", name or "not found")
	-- GatherMate2 records the herb when the cast starts, so show its dot now.
	ns.RefreshRadar()
end

function events.UNIT_SPELLCAST_SUCCEEDED(unit, cast, spellID)
	if Readable(unit) ~= "player" then return end
	local id = Readable(spellID)
	if not IsHerbSpell(id) then return end
	ns.Debug("UNIT_SPELLCAST_SUCCEEDED spell:", id)
	ns.RefreshRadar()
	local gather = pending[Readable(cast) or UNKNOWN_CAST]
	wipe(pending)
	if not (gather and gather.name) then
		ns.Debug("not saved: no herb name for this cast")
		return
	end
	local map, x, y = ns.PlayerPosition()
	if not map then map, x, y = gather.map, gather.x, gather.y end
	if not map then
		ns.Debug("not saved: the game gave no position")
		return
	end
	local result = ns.SaveHerb(gather.name, map, x, y)
	ns.Debug(result or "not saved:", gather.name, ("map %d at %.2f, %.2f"):format(map, x * 100, y * 100))
	local minutes = GreenThumbDB.respawnMinutes or ns.DEFAULT_RESPAWN_MINUTES
	local continent, n, w = ns.MapToWorld(map, x, y)
	if minutes > 0 and continent then
		ns.HideSpot(gather.name, continent, n, w, minutes)
		ns.Debug("hidden for", minutes, "minutes")
	end
	ns.RefreshRadar()
end

local function CastEnded(event)
	return function(unit, cast, spellID)
		if Readable(unit) ~= "player" then return end
		ns.Debug(event, "spell:", Show(spellID))
		pending[Readable(cast) or UNKNOWN_CAST] = nil
	end
end
events.UNIT_SPELLCAST_FAILED = CastEnded("UNIT_SPELLCAST_FAILED")
events.UNIT_SPELLCAST_INTERRUPTED = CastEnded("UNIT_SPELLCAST_INTERRUPTED")

function events.LOOT_OPENED() ns.Debug("LOOT_OPENED") end
function events.LOOT_CLOSED() ns.Debug("LOOT_CLOSED") end

---------------------------------------------------------------------------
-- Startup, combat, zones
---------------------------------------------------------------------------

local function IsNumber(v, low, high)
	return type(v) == "number" and v >= low and v <= high -- not true for NaN
end

-- The entries of a saved list that hold a plain name and usable numbers. One
-- broken entry, from an edited or damaged file, would stop the whole radar.
local function CleanList(list, numbers)
	local kept = {}
	for _, entry in ipairs(type(list) == "table" and list or {}) do
		local good = type(entry) == "table" and type(entry.name) == "string" and not entry.name:find("|", 1, true)
		for _, key in ipairs(numbers) do
			good = good and IsNumber(entry[key], -math.huge, math.huge)
		end
		if good then kept[#kept + 1] = entry end
	end
	return kept
end

local MAX_MINUTES = 1440
local ANCHORS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
	BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }

local function LoadSaved()
	local db = type(GreenThumbDB) == "table" and GreenThumbDB or {}
	GreenThumbDB = db
	db.herbs = CleanList(db.herbs, { "map", "x", "y" })
	db.hidden = CleanList(db.hidden, { "continent", "n", "w", "since", "expires" })
	-- A setting that isn't usable goes back to its default.
	if not IsNumber(db.range, ns.RangeLimits()) then db.range = nil end
	if not IsNumber(db.respawnMinutes, 0, MAX_MINUTES) then db.respawnMinutes = nil end
	if not IsNumber(db.hideMinutes, 1, MAX_MINUTES) then db.hideMinutes = nil end
	local p = db.position
	if not (type(p) == "table" and ANCHORS[p.point or 0] and ANCHORS[p.relativePoint or 0]
		and IsNumber(p.x, -1e5, 1e5) and IsNumber(p.y, -1e5, 1e5)) then
		db.position = nil
	end
	-- Up to 1.9.1 the plant had an icon beside it.
	db.plantPosition = db.plantPosition or db.picturePosition
	db.icon, db.picturePosition = nil, nil
	p = db.plantPosition
	if not (type(p) == "table" and IsNumber(p.x, 0, 1e5) and IsNumber(p.y, 0, 1e5)) then
		db.plantPosition = nil
	end
	if db.shown == nil then db.shown = true end
end

local function CheckCombat()
	ns.inCombat = (InCombatLockdown() or Readable(UnitAffectingCombat("player"))) and true or false
end

function events.ADDON_LOADED(name)
	if name ~= ADDON then return end
	LoadSaved()
	CheckCombat()
	ns.CreateRadar()
	ns.CreateMinimapDots()
end

function events.PLAYER_LOGIN()
	ns.LoadGatherMateList()
end

function events.PLAYER_REGEN_DISABLED()
	ns.inCombat = true
	ns.UpdateVisibility()
end

function events.PLAYER_REGEN_ENABLED()
	ns.inCombat = false
	ns.UpdateVisibility()
end

-- After a /reload during a fight, the game may only now say that you are in one.
function events.PLAYER_ENTERING_WORLD()
	CheckCombat()
	ns.UpdateVisibility()
end

function events.ZONE_CHANGED_NEW_AREA() ns.UpdateVisibility() end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...) events[event](...) end)
ns.missingEvents = {}
for event in pairs(events) do
	-- Registering an event the client doesn't have is an error; note it instead.
	if not pcall(frame.RegisterEvent, frame, event) then
		table.insert(ns.missingEvents, event)
	end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

-- Shows or sets one of the two hiding times.
local function MinutesCommand(command, key, default, least, value, what)
	local minutes = tonumber(value)
	if minutes and minutes >= least and minutes <= MAX_MINUTES then
		GreenThumbDB[key] = minutes
	elseif value ~= "" then
		ns.Print(("type /herb %s and a number of minutes from %d to %d."):format(command, least, MAX_MINUTES))
		return
	end
	minutes = GreenThumbDB[key] or default
	if minutes == 0 then
		ns.Print(what, "stay on the radar.")
	else
		ns.Print(what, "are hidden for", minutes, "minutes.")
	end
end

SLASH_GREENTHUMB1 = "/herb"
SlashCmdList.GREENTHUMB = function(text)
	local command, value = (text or ""):lower():match("^%s*(%S*)%s*(%S*)")
	if command == "" then
		local on = ns.ToggleRadar()
		ns.Print(on and "radar on." or "radar off.", ns.HiddenReason() or "")
	elseif command == "range" then
		if ns.SetRange(tonumber(value)) then
			ns.Print(("radar range is now %d yards."):format(ns.Range()))
		else
			ns.Print(("radar range is %d yards. To change it, type /herb range and a number from %d to %d.")
				:format(ns.Range(), ns.RangeLimits()))
		end
	elseif command == "settings" then
		ns.ToggleSettings()
	elseif command == "minimap" then
		ns.ToggleMinimap()
		ns.Print(ns.MinimapIsOn() and "herbs are on the minimap." or "herbs are off the minimap.")
	elseif command == "plant" then
		ns.TogglePlant()
		ns.Print(ns.PlantIsOn() and "the named herb's plant is on." or "the named herb's plant is off.")
	elseif command == "skill" then
		ns.ToggleOnlyMySkill()
		if ns.OnlyMySkill() then
			ns.Print("only herbs you have the skill for are shown.", ns.SkillStatus())
		else
			ns.Print("herbs of every skill are shown.")
		end
	elseif command == "hide" then
		ns.HideNearest()
	elseif command == "unhide" then
		ns.UnhideAll()
		ns.Print("no herbs are hidden now.")
	elseif command == "respawn" then
		MinutesCommand(command, "respawnMinutes", ns.DEFAULT_RESPAWN_MINUTES, 0, value, "herbs you pick")
	elseif command == "hidetime" then
		MinutesCommand(command, "hideMinutes", ns.DEFAULT_HIDE_MINUTES, 1, value, "herbs you hide yourself")
	elseif command == "test" then
		local on = ns.ToggleTest()
		ns.Print(on and "test dots on." or "test dots off.", ns.HiddenReason() or "")
	elseif command == "debug" then
		ns.debug = not ns.debug
		ns.Print(ns.debug and "debug on. Go pick an herb." or "debug off.")
		if ns.debug then
			ns.Debug("saved herbs:", #GreenThumbDB.herbs)
			ns.Debug("GatherMate2 herbs on this map:", ns.GatherMateStatus())
			ns.Debug("plant:", ns.PlantStatus())
			if #ns.missingEvents > 0 then
				ns.Debug("events this client lacks:", table.concat(ns.missingEvents, ", "))
			end
			local map, x, y = ns.PlayerPosition()
			if map then
				ns.Debug(("you: map %d at %.2f, %.2f"):format(map, x * 100, y * 100),
					"facing:", Show(GetPlayerFacing()))
			else
				ns.Debug("you: the game gives no position here")
			end
		end
	else
		ns.Print("/herb settings opens the settings window. /herb shows or hides the radar, /herb range 200 sets its distance in yards, /herb minimap also circles the herbs on the minimap, /herb skill shows only herbs you can pick, /herb plant switches the picture of the herb, /herb test shows fake dots, /herb debug prints gather events.",
			"Hold Shift and drag to move the radar or the plant. Right-click a dot to hide it.")
		ns.Print("/herb hide hides the nearest herb, /herb hidetime 10 sets for how many minutes,",
			"/herb respawn 5 sets how long picked herbs stay hidden, /herb unhide brings them all back.")
	end
end
