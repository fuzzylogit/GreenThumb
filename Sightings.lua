-- Herbs you see but haven't picked: the one the Interact Key would use, and
-- tracked herbs on the minimap that you point at. The game tells addons nothing
-- about other herbs, and gives no positions, so both spots are worked out here
-- and only good to about 15 yards.
local _, ns = ...

local LOOK_SECONDS = 0.15

-- Herbs by their game object ids (the same ids Polestar's GatherData.lua lists).
local HERBS = {
	["Peacebloom"] = { 1618, 3724, 657382, 657456 },
	["Silverleaf"] = { 1617, 3725, 657380, 657457 },
	["Stunted Silverleaf"] = { 656161, 657455 },
	["Wilted Peacebloom"] = { 656160 },
	["Earthroot"] = { 1619, 3726, 657383, 657458 },
	["Mageroyal"] = { 1620, 3727, 657459 },
	["Briarthorn"] = { 1621, 3729, 657385, 657460 },
	["Stranglekelp"] = { 2045, 657394 },
	["Bruiseweed"] = { 1622, 3730, 657386, 657461 },
	["Wild Steelbloom"] = { 1623, 657387 },
	["Grave Moss"] = { 1628, 657389 },
	["Kingsblood"] = { 1624, 657388 },
	["Liferoot"] = { 2041, 657390 },
	["Fadeleaf"] = { 2042, 657391 },
	["Goldthorn"] = { 2046, 657397 },
	["Khadgar's Whisker"] = { 2043, 657392 },
	["Wintersbite"] = { 2044, 657393 },
	["Firebloom"] = { 2866, 657395 },
	["Purple Lotus"] = { 142140, 180165 },
	["Arthas' Tears"] = { 142141, 176642 },
	["Sungrass"] = { 142142, 176636, 180164, 657399 },
	["Blindweed"] = { 142143, 657400 },
	["Ghost Mushroom"] = { 142144 },
	["Gromsblood"] = { 142145, 176637 },
	["Golden Sansam"] = { 176583, 176638, 180167 },
	["Dreamfoil"] = { 176584, 176639, 180168, 657404 },
	["Mountain Silversage"] = { 176586, 176640, 180166 },
	["Plaguebloom"] = { 176587, 176641 },
	["Icecap"] = { 176588 },
	["Black Lotus"] = { 176589 },
}
local nameByID = {}
for name, ids in pairs(HERBS) do
	for _, id in ipairs(ids) do nameByID[id] = name end
end

local function IsHerb(name)
	return HERBS[name] ~= nil or ns.SkillNeeded(name) ~= nil or ns.GatherMateHerbID(name) ~= nil
end

---------------------------------------------------------------------------
-- The Interact Key's herb, within a few steps of you
---------------------------------------------------------------------------

-- "GameObject-0-0-0-0-1619-0000123456" names object 1619.
local function HerbFromGUID(guid)
	guid = ns.Readable(guid)
	if type(guid) ~= "string" then return nil end
	local id = tonumber(guid:match("^GameObject%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)"))
	if not id then return nil end
	-- The game's name comes first: it is in the game's language, as when you pick
	-- the herb. The names above are English.
	local name = ns.Readable(UnitName("softinteract"))
	if name == "" or name == UNKNOWNOBJECT then name = nil end
	if nameByID[id] then return name or nameByID[id] end
	return name and IsHerb(name) and name or nil
end

local watcher = CreateFrame("Frame")
if not pcall(watcher.RegisterEvent, watcher, "PLAYER_SOFT_INTERACT_CHANGED") then
	table.insert(ns.missingEvents, "PLAYER_SOFT_INTERACT_CHANGED")
end
watcher:SetScript("OnEvent", function(_, _, _, guid)
	local name = HerbFromGUID(guid)
	if not name then return end
	local map, _, _, continent, n, w = ns.PlayerPosition()
	if not map then return end
	ns.Debug("Interact Key herb:", name, "-", ns.SightHerb(name, map, continent, n, w))
end)

---------------------------------------------------------------------------
-- Tracked herbs under the cursor on the minimap
---------------------------------------------------------------------------

-- Yards north and west of you that the cursor points at, or nil off the minimap.
local function MinimapCursor()
	if not Minimap:IsVisible() or not Minimap:IsMouseOver() then return nil end
	local mouseX, mouseY = GetCursorPosition()
	mouseX, mouseY = ns.Readable(mouseX), ns.Readable(mouseY)
	local centreX, centreY = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	local radius = ns.Readable(C_Minimap.GetViewRadius())
	if not (mouseX and mouseY and centreX and centreY and radius) then return nil end
	local perPixel = radius / (Minimap:GetWidth() / 2)
	local right, up = (mouseX / scale - centreX) * perPixel, (mouseY / scale - centreY) * perPixel
	local facing = ns.MinimapFacing()
	if not facing then return nil end
	local sin, cos = math.sin(facing), math.cos(facing)
	return up * cos + right * sin, up * sin - right * cos
end

-- The names in a tooltip line, without colours and icons.
local function EachName(text, found)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
		:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", "\n")
	for part in text:gmatch("[^\r\n]+") do
		local name = part:match("^%s*(.-)%s*$")
		if name ~= "" and IsHerb(name) then found(name) end
	end
end

local lastSeen
local function LookAtMinimap()
	local north, west = MinimapCursor()
	local data = north and ns.Readable(C_TooltipInfo.GetMinimapMouseover())
	local lines = data and ns.Readable(data.lines)
	if not lines then
		lastSeen = nil
		return
	end
	local map, _, _, continent, n, w = ns.PlayerPosition()
	if not map then return end
	for _, line in ipairs(lines) do
		local text = ns.Readable(line) and ns.Readable(line.leftText)
		if type(text) == "string" then
			EachName(text, function(name)
				local result = ns.SightHerb(name, map, continent, n + north, w + west)
				if lastSeen ~= name then
					lastSeen = name
					ns.Debug("minimap herb:", name, "-", result)
				end
			end)
		end
	end
end

local since = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
	since = since + elapsed
	if since < LOOK_SECONDS then return end
	since = 0
	if not ns.inCombat then LookAtMinimap() end
end)
