-- The radar's herbs as green circles on the minimap, for the "Show herbs on the
-- minimap" setting. They are hollow, so the game's own Find Herbs mark shows inside
-- when the herb is up. They follow the minimap's zoom, rotation and shape, and work
-- without the radar.
local ADDON, ns = ...

-- A circle covers this many yards around the saved spot, which can be a few yards
-- from the herb, but stays within these sizes.
local COVER_YARDS = 8
local MIN_SIZE, MAX_SIZE = 20, 32
local EDGE_SIZE = 10
local EDGE_ALPHA, HIDDEN_ALPHA = 0.7, 0.45
local EDGE_INSET = EDGE_SIZE / 2 + 2 -- from the minimap's outline to an edge circle's centre
local NAME_SIZE = 14

local layer, box
local circles = {}

-- The direction at the minimap's top: 0 (north) unless it rotates with you. nil
-- if it does and the game gives no facing.
function ns.MinimapFacing()
	if GetCVar("rotateMinimap") ~= "1" then return 0 end
	return ns.Readable(GetPlayerFacing())
end

-- Whether the minimap's corner on that side is round. Without an addon that changes
-- its shape, all four are. GetMinimapShape names a shape by its round corners:
-- CORNER-TOPLEFT has that one alone, SIDE-LEFT every corner with "LEFT" in it, and
-- TRICORNER-TOPLEFT all but the opposite one, so every corner sharing a word with it.
local function IsRound(right, up)
	local shape = GetMinimapShape and GetMinimapShape()
	if shape == "SQUARE" then return false end
	local kind, place = tostring(shape):match("^(%u+)%-(%u+)$")
	if not kind then return true end
	local vertical = place:find(up < 0 and "BOTTOM" or "TOP", 1, true)
	local horizontal = place:find(right < 0 and "LEFT" or "RIGHT", 1, true)
	if kind == "CORNER" then return vertical ~= nil and horizontal ~= nil end
	return vertical ~= nil or horizontal ~= nil
end

-- How far to pull a spot at x, y towards the centre so a small circle there stays
-- wholly on the minimap. 1 or more means it already is. out is how far the spot is
-- from the centre, where 1 is the line that the edge circles sit on.
local function Pull(x, y, halfWidth, halfHeight)
	local across = math.abs(x) / (halfWidth - EDGE_INSET)
	local along = math.abs(y) / (halfHeight - EDGE_INSET)
	local out = IsRound(x, y) and math.sqrt(across ^ 2 + along ^ 2) or math.max(across, along)
	return out > 0 and 1 / out or 1
end

local function NewCircle()
	local circle = layer:CreateTexture(nil, "ARTWORK")
	circle:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\circle.tga")
	return circle
end

local function HideAll()
	for _, circle in ipairs(circles) do circle:Hide() end
	box:Hide()
end

-- The cursor's place on the minimap, from its centre, or nil when it isn't there.
local function Cursor()
	if not Minimap:IsMouseOver() then return nil end
	local x, y = GetCursorPosition()
	x, y = ns.Readable(x), ns.Readable(y)
	local cx, cy = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	if not (x and y and cx and cy) then return nil end
	return x / scale - cx, y / scale - cy
end

local function Draw()
	local herbs, _, n, w = ns.HerbsHere()
	local facing = ns.MinimapFacing()
	local radius = ns.Readable(C_Minimap.GetViewRadius())
	if not herbs or not facing or not radius or radius <= 0 then return HideAll() end
	local sin, cos = math.sin(facing), math.cos(facing)
	local halfWidth, halfHeight = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
	local fullSize = math.max(MIN_SIZE, math.min(MAX_SIZE, 2 * COVER_YARDS * halfWidth / radius))
	local reach = ns.MinimapReach()
	local cursorX, cursorY = Cursor()
	local used, hovered = 0, {}
	for _, herb in ipairs(herbs) do
		local dn, dw = herb.n - n, herb.w - w
		local sq = dn * dn + dw * dw
		if sq <= reach * reach then
			used = used + 1
			local circle = circles[used] or NewCircle()
			circles[used] = circle
			local size, alpha = fullSize, 1
			-- Right and up from the minimap's centre.
			local x = (dn * sin - dw * cos) / radius * halfWidth
			local y = (dn * cos + dw * sin) / radius * halfHeight
			local pull = Pull(x, y, halfWidth, halfHeight)
			if pull < 1 then size, alpha, x, y = EDGE_SIZE, EDGE_ALPHA, x * pull, y * pull end
			circle:SetSize(size, size)
			circle:ClearAllPoints()
			circle:SetPoint("CENTER", layer, "CENTER", x, y)
			if herb.hiddenUntil then
				circle:SetVertexColor(0.6, 0.6, 0.6, HIDDEN_ALPHA)
			else
				circle:SetVertexColor(0.2, 1, 0.3, alpha)
			end
			circle:Show()
			if cursorX and (x - cursorX) ^ 2 + (y - cursorY) ^ 2 <= (size / 2) ^ 2 then
				hovered[#hovered + 1] = { herb = herb, sq = sq }
			end
		end
	end
	for i = used + 1, #circles do circles[i]:Hide() end
	ns.NameHerbs(box, hovered, cursorX, cursorY)
end

function ns.MinimapIsOn()
	return GreenThumbDB.minimap == true
end

function ns.ToggleMinimap()
	GreenThumbDB.minimap = not GreenThumbDB.minimap
	layer:SetShown(GreenThumbDB.minimap)
end

function ns.CreateMinimapDots()
	layer = CreateFrame("Frame", nil, Minimap)
	layer:SetAllPoints()
	layer:SetFrameLevel(Minimap:GetFrameLevel() + 5) -- above the map itself
	layer:EnableMouse(false)
	box = ns.CreateNameBox(layer, NAME_SIZE)
	-- Runs only while the minimap and the setting are both on.
	layer:SetScript("OnUpdate", Draw)
	layer:SetShown(ns.MinimapIsOn())
end
