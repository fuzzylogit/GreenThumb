-- The radar: dots, nearest herb text, moving, visibility.
local ADDON, ns = ...

local DEFAULT_RANGE = 100 -- yards from the centre to the rim; /herb range changes it
local MIN_RANGE, MAX_RANGE = 25, 500
local RADIUS = 120        -- the same distance on screen
local DOT, NEAREST_DOT, RIM_DOT = 18, 28, 11
local POINTER, POINTER_GAP = 36, 20 -- the arrow outside the rim, and how far out its centre is
local POINTER_REACH = POINTER_GAP + POINTER / 2
local TEXT_HEIGHT = 66    -- the herb's name and distance
local POINTER_YARDS = 3   -- any closer, and the direction would jump about
local DRAW_SECONDS = 0.04
local SCAN_SECONDS = 0.5
local SCAN_MARGIN = 50    -- extra yards scanned, for how far you travel between scans
local MERGE_YARDS = 15
local HIDE_REACH = 50     -- yards; /herb hide ignores herbs farther off
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

local HOVER, RIM_HOVER = 14, 9 -- how close the cursor must be to a dot to name it
local HOVER_LINES = 8
local HIDDEN_ALPHA = 0.25
-- Holding the right button turns the camera, so only a press this short, with
-- the cursor and your facing this still, counts as a click on a dot.
local CLICK_SECONDS, CLICK_PIXELS, CLICK_TURN = 0.25, 4, 0.03

local radar, nameText, distanceText, hoverBox, pointer
local dots = {}
local nearby = {}         -- herbs in reach, plus SCAN_MARGIN: { name, n, w, gatherMate, hiddenUntil }
local nearestHerb         -- the herb named below the radar: { name, continent, n, w, yards }
local underCursor         -- dots under the cursor: { herb, sq, cursorSq, continent }
local test                -- fake herbs while /herb test is on
local sinceDraw = 0
local lastScan            -- when nearby was read; nil to read it again at once
local moving = false

function ns.Range()
	return GreenThumbDB.range or DEFAULT_RANGE
end

-- How far herbs show at all. Those past the range sit on the rim, pointing the
-- way. The minimap's circles reach as far again as the minimap shows, and the
-- radar never shows less than they do.
local MINIMAP_REACH = 2
function ns.MinimapReach()
	local radius = C_Minimap and C_Minimap.GetViewRadius and ns.Readable(C_Minimap.GetViewRadius())
	return (radius or 0) * MINIMAP_REACH
end

function ns.Reach()
	return math.max(ns.Range(), ns.MinimapReach())
end

---------------------------------------------------------------------------
-- Finding herbs
---------------------------------------------------------------------------

local function Close(n1, w1, n2, w2, yards)
	return (n1 - n2) ^ 2 + (w1 - w2) ^ 2 <= yards ^ 2
end

local function Scan(map, continent, n, w)
	local scanRange = ns.Reach() + SCAN_MARGIN
	local skill = ns.SkillFilter()
	wipe(nearby)
	-- Herbs you picked are left out until they are due back, and so are herbs
	-- above your skill if you asked for that. Herbs you hid stay, in gray.
	local function Add(herb)
		local hiddenUntil, picked = ns.HiddenUntil(herb.name, continent, herb.n, herb.w)
		if picked or (skill and (ns.SkillNeeded(herb.name) or 0) > skill) then return end
		herb.hiddenUntil = hiddenUntil
		nearby[#nearby + 1] = herb
	end
	-- Your own herbs stand in for GatherMate2's copy of them, also while hidden.
	local own = {}
	for _, herb in ipairs(GreenThumbDB.herbs) do
		local hc, hn, hw = ns.HerbWorld(herb)
		if hc == continent and Close(hn, hw, n, w, scanRange) then
			local mine = { name = herb.name, n = hn, w = hw }
			own[#own + 1] = mine
			Add(mine)
		end
	end
	for _, herb in ipairs(ns.GatherMateHerbs(map, continent, n, w, scanRange)) do
		local skip = false
		for _, o in ipairs(own) do
			if Close(o.n, o.w, herb.n, herb.w, MERGE_YARDS) and ns.SameHerb(o.name, herb.name) then
				skip = true
				break
			end
		end
		if not skip then Add(herb) end
	end
end

-- Fake herbs stay put in the world, so they turn and slide as you do. Their
-- distances follow the range, so all four always fit.
local function MakeTest(continent, n, w)
	n, w = n or 0, w or 0
	local range = ns.Range()
	local function Fake(name, direction, part, north, west)
		local yards = range * part
		return { name = ("Test %s (%s, %d yd)"):format(name, direction, math.floor(yards + 0.5)), picture = name,
			n = n + north * yards, w = w + west * yards }
	end
	test = { continent = continent, n = n, w = w, herbs = {
		Fake("Peacebloom", "north", 0.3, 1, 0),
		Fake("Silverleaf", "east", 0.5, 0, -1),
		Fake("Earthroot", "south", 0.7, -1, 0),
		Fake("Mageroyal", "west", 0.9, 0, 1),
	} }
	test.herbs[4].gatherMate = true
end

-- The herbs to draw, for the radar and the minimap alike: herbs, continent, n, w,
-- the last three being where you are. nil when the game gives no position.
function ns.HerbsHere()
	local map, _, _, continent, n, w = ns.PlayerPosition()
	if test then
		if not map then
			n, w = test.n, test.w
		elseif continent ~= test.continent or not Close(n, w, test.n, test.w, ns.Range()) then
			MakeTest(continent, n, w) -- you have left them behind
		end
		return test.herbs, continent, n, w
	elseif not map then
		lastScan = nil
		return nil
	elseif not lastScan or GetTime() - lastScan >= SCAN_SECONDS then
		lastScan = GetTime()
		Scan(map, continent, n, w)
	end
	return nearby, continent, n, w
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function NewDot()
	local dot = radar:CreateTexture(nil, "ARTWORK")
	dot:SetTexture(MEDIA .. "dot.tga")
	return dot
end

local function ColorDot(dot, herb, alpha)
	if herb.hiddenUntil then
		dot:SetVertexColor(0.6, 0.6, 0.6, HIDDEN_ALPHA)
	elseif herb.gatherMate then
		dot:SetVertexColor(1, 0.85, 0.1, alpha)
	else
		dot:SetVertexColor(0.2, 1, 0.3, alpha)
	end
end

-- The cursor's place on the radar, from its centre. Read by position, so the
-- radar never has to catch the mouse.
local function CursorOnRadar()
	local x, y = GetCursorPosition()
	x, y = ns.Readable(x), ns.Readable(y)
	local cx, cy = radar:GetCenter()
	local scale = radar:GetEffectiveScale()
	if not (x and y and cx and cy and scale) then return nil end
	x, y = x / scale - cx, y / scale - cy
	local edge = RADIUS + RIM_HOVER
	if x * x + y * y > edge * edge then return nil end
	return x, y
end

-- A label of its own rather than the game's tooltip, which the world behind
-- the radar uses at the same time.
function ns.CreateNameBox(parent, fontSize)
	local box = CreateFrame("Frame", nil, parent)
	box:SetFrameStrata("HIGH")
	box:EnableMouse(false)
	box:SetClampedToScreen(true)
	box:Hide()
	local back = box:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0, 0, 0, 0.8)
	box.text = box:CreateFontString(nil, "OVERLAY")
	box.text:SetFont(STANDARD_TEXT_FONT, fontSize, "OUTLINE")
	box.text:SetPoint("CENTER")
	box.parent = parent
	return box
end

-- Names every dot under the cursor in a box above x, y, nearest herb first.
function ns.NameHerbs(box, hovered, x, y)
	if #hovered == 0 then
		box:Hide()
		return
	end
	table.sort(hovered, function(a, b) return a.sq < b.sq end)
	local lines = {}
	for i = 1, math.min(#hovered, HOVER_LINES) do
		local h = hovered[i]
		lines[i] = ("%s  %d yd"):format(h.herb.name, math.floor(math.sqrt(h.sq) + 0.5))
		if h.herb.hiddenUntil then
			local minutes = math.max(1, math.ceil((h.herb.hiddenUntil - GetServerTime()) / 60))
			lines[i] = ("|cff999999%s  (hidden, %d min left)|r"):format(lines[i], minutes)
		end
	end
	if #hovered > HOVER_LINES then
		lines[#lines + 1] = ("and %d more"):format(#hovered - HOVER_LINES)
	end
	box.text:SetText(table.concat(lines, "\n"))
	box:SetSize(box.text:GetStringWidth() + 16, box.text:GetStringHeight() + 10)
	box:ClearAllPoints()
	box:SetPoint("BOTTOM", box.parent, "CENTER", x, y + 14)
	box:Show()
end

-- Puts the arrow outside the rim, pointing at the herb named below the radar.
-- right and up are its direction on screen, of any length.
local function Point(right, up, yards)
	if yards < POINTER_YARDS then
		pointer:Hide()
		return
	end
	local out = (RADIUS + POINTER_GAP) / math.sqrt(right * right + up * up)
	pointer:ClearAllPoints()
	pointer:SetPoint("CENTER", radar, "CENTER", right * out, up * out)
	pointer:SetRotation(math.atan2(-right, up)) -- the picture points up; turns go left
	pointer:Show()
end

local function Clear(message)
	underCursor = nil
	hoverBox:Hide()
	pointer:Hide()
	for _, dot in ipairs(dots) do dot:Hide() end
	nearestHerb = nil
	nameText:SetText(message)
	distanceText:SetText("")
	ns.ShowPlant(nil)
end

local function Draw()
	local herbs, continent, n, w = ns.HerbsHere()
	if not herbs then return Clear("No position here") end

	-- Facing is in radians: 0 is north and it grows as you turn left.
	-- Without one the radar is drawn north up.
	local facing = ns.Readable(GetPlayerFacing()) or 0
	local sin, cos = math.sin(facing), math.cos(facing)

	local range = ns.Range()
	local scale = RADIUS / range
	local reach = ns.Reach()
	local used, nearest, nearestSq, nearestDot = 0, nil, reach * reach, nil
	local cursorX, cursorY = CursorOnRadar()
	local hovered = {}
	for _, herb in ipairs(herbs) do
		local dn, dw = herb.n - n, herb.w - w
		local sq = dn * dn + dw * dw
		if sq <= reach * reach then
			used = used + 1
			local dot = dots[used] or NewDot()
			dots[used] = dot
			local size, alpha, dotScale, hover = DOT, 1, scale, HOVER
			if sq > range * range then
				size, alpha, dotScale, hover = RIM_DOT, 0.7, RADIUS / math.sqrt(sq), RIM_HOVER
			end
			dot:ClearAllPoints()
			local x, y = (dn * sin - dw * cos) * dotScale, (dn * cos + dw * sin) * dotScale
			dot:SetPoint("CENTER", radar, "CENTER", x, y)
			local cursorSq = cursorX and (x - cursorX) ^ 2 + (y - cursorY) ^ 2
			if cursorSq and cursorSq <= hover * hover then
				hovered[#hovered + 1] = { herb = herb, sq = sq, cursorSq = cursorSq, continent = continent }
			end
			dot:SetSize(size, size)
			ColorDot(dot, herb, alpha)
			dot:Show()
			if sq <= nearestSq and not herb.hiddenUntil then
				nearest, nearestSq, nearestDot = herb, sq, dot
			end
		end
	end
	for i = used + 1, #dots do dots[i]:Hide() end
	underCursor = hovered
	ns.NameHerbs(hoverBox, hovered, cursorX, cursorY)

	nearestHerb = nil
	if nearest then
		local yards = math.floor(math.sqrt(nearestSq) + 0.5)
		if not test then
			nearestHerb = { name = nearest.name, continent = continent, n = nearest.n, w = nearest.w, yards = yards }
		end
		if nearestSq <= range * range then nearestDot:SetSize(NEAREST_DOT, NEAREST_DOT) end
		nameText:SetText(nearest.name)
		distanceText:SetText(("%d yd"):format(yards))
		ns.ShowPlant(nearest.picture or nearest.name)
		local dn, dw = nearest.n - n, nearest.w - w
		Point(dn * sin - dw * cos, dn * cos + dw * sin, yards)
	else
		pointer:Hide()
		nameText:SetText((ns.SkillFilter() and "No herbs you can pick within %d yd" or "No herbs within %d yd"):format(reach))
		distanceText:SetText("")
		ns.ShowPlant(nil)
	end
end

local function OnUpdate(_, elapsed)
	-- The radar only takes the mouse while Shift is held, so it never blocks
	-- a click on the world behind it.
	if not moving then radar:EnableMouse(IsShiftKeyDown() and true or false) end
	sinceDraw = sinceDraw + elapsed
	if sinceDraw < DRAW_SECONDS then return end
	sinceDraw = 0
	Draw()
end

---------------------------------------------------------------------------
-- Visibility
---------------------------------------------------------------------------

local function InInstance()
	return ns.Readable((IsInInstance())) and true or false
end

-- Why the radar is hidden although it is switched on, or nil.
function ns.HiddenReason()
	if not ns.RadarIsOn() then return nil end
	if ns.inCombat then return "It stays hidden until combat ends." end
	if InInstance() then return "It stays hidden in instances." end
end

function ns.UpdateVisibility()
	if not radar then return end
	radar:SetShown(ns.RadarIsOn() and not ns.inCombat and not InInstance())
end

local function Hide(name, continent, n, w)
	local minutes = GreenThumbDB.hideMinutes or ns.DEFAULT_HIDE_MINUTES
	ns.HideSpot(name, continent, n, w, minutes, true)
	ns.Print(("hid %s for %s minutes. Right-click it again to bring it back."):format(name, tostring(minutes)))
end

-- Right-click on the radar. Hides the dot closest to the cursor; when all dots
-- there are hidden already, brings the closest one back.
local function RightClick(clicked)
	if not radar:IsVisible() then return end
	if test then
		ns.Print("test dots can't be hidden. Type /herb test to turn them off.")
		return
	end
	local best
	for _, h in ipairs(clicked) do
		local hidden, bestHidden = h.herb.hiddenUntil ~= nil, best and best.herb.hiddenUntil ~= nil
		if not best or (bestHidden and not hidden) or (hidden == bestHidden and h.cursorSq < best.cursorSq) then
			best = h
		end
	end
	local herb = best.herb
	if herb.hiddenUntil then
		ns.UnhideHerb(herb.name, best.continent, herb.n, herb.w)
		ns.Print(herb.name, "is back on the radar.")
	else
		Hide(herb.name, best.continent, herb.n, herb.w)
	end
end

-- Another window over the radar keeps its own clicks.
local function OtherWindowUnderCursor()
	local ok, frames = pcall(GetMouseFoci)
	local top = ok and ns.Readable(frames) and ns.Readable(frames[1])
	return top and top ~= WorldFrame and top ~= radar
end

local press -- the right button going down on a dot: { dots, time, x, y, facing }

local function RightDown()
	press = nil
	if not radar:IsVisible() or not underCursor or #underCursor == 0 or OtherWindowUnderCursor() then return end
	local x, y = GetCursorPosition()
	press = { dots = underCursor, time = GetTime(), x = ns.Readable(x), y = ns.Readable(y),
		facing = ns.Readable(GetPlayerFacing()) }
end

local function RightUp()
	local p = press
	press = nil
	if not p or GetTime() - p.time > CLICK_SECONDS then return end
	local x, y = GetCursorPosition()
	x, y = ns.Readable(x), ns.Readable(y)
	if not (x and y and p.x and p.y) then return end
	if math.abs(x - p.x) > CLICK_PIXELS or math.abs(y - p.y) > CLICK_PIXELS then return end
	-- The cursor stands still while the camera turns, but your facing changes.
	local facing = ns.Readable(GetPlayerFacing())
	if facing and p.facing and math.abs(math.sin((facing - p.facing) / 2)) > CLICK_TURN / 2 then return end
	RightClick(p.dots)
end

-- /herb hide: hides the herb named below the radar for a while.
function ns.HideNearest()
	if not radar or not radar:IsShown() then
		ns.Print("the radar is hidden, so there is no herb to hide.")
	elseif test then
		ns.Print("test dots can't be hidden. Type /herb test to turn them off.")
	elseif not nearestHerb or nearestHerb.yards > HIDE_REACH then
		ns.Print("no herb within", HIDE_REACH, "yards to hide.")
	else
		Hide(nearestHerb.name, nearestHerb.continent, nearestHerb.n, nearestHerb.w)
		nearestHerb = nil
	end
end

function ns.RefreshRadar()
	lastScan = nil
end

function ns.TestIsOn()
	return test ~= nil
end

-- Switched on, even if combat or an instance hides it right now.
function ns.RadarIsOn()
	return GreenThumbDB.shown or test ~= nil
end

function ns.ToggleRadar()
	local on = not ns.RadarIsOn()
	test = nil
	GreenThumbDB.shown = on
	ns.RefreshRadar()
	ns.UpdateVisibility()
	return on
end

local function StartTest()
	local _, _, _, continent, n, w = ns.PlayerPosition()
	MakeTest(continent, n, w)
end

-- Sets the radar's range in yards. Returns false if it isn't a usable number.
function ns.SetRange(yards)
	if not yards or not (yards >= MIN_RANGE and yards <= MAX_RANGE) then return false end
	GreenThumbDB.range = math.floor(yards + 0.5)
	if test then StartTest() end
	ns.RefreshRadar()
	return true
end

function ns.RangeLimits()
	return MIN_RANGE, MAX_RANGE
end

function ns.ToggleTest()
	if test then
		test = nil
	else
		StartTest()
	end
	ns.RefreshRadar()
	ns.UpdateVisibility()
	return test ~= nil
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------

local function StopMoving()
	if not moving then return end
	moving = false
	radar:StopMovingOrSizing()
	local point, _, relativePoint, x, y = radar:GetPoint(1)
	GreenThumbDB.position = { point = point, relativePoint = relativePoint, x = x, y = y }
end

-- Keeps the arrow, the text and the plant on screen too, not just the circle.
function ns.ClampRadar()
	radar:SetClampRectInsets(-POINTER_REACH, POINTER_REACH, POINTER_REACH,
		-(POINTER_REACH + TEXT_HEIGHT + ns.PlantHeight()))
end

function ns.CreateRadar()
	radar = CreateFrame("Frame", nil, UIParent)
	radar:SetSize(RADIUS * 2, RADIUS * 2)
	radar:SetFrameStrata("MEDIUM")
	ns.ClampRadar()
	local p = GreenThumbDB.position
	if p then
		radar:SetPoint(p.point, UIParent, p.relativePoint, p.x, p.y)
	else
		radar:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end

	local back = radar:CreateTexture(nil, "BACKGROUND")
	back:SetTexture(MEDIA .. "disc.tga")
	back:SetAllPoints()
	back:SetVertexColor(0, 0, 0, 0.35)

	local ring = radar:CreateTexture(nil, "BORDER")
	ring:SetTexture(MEDIA .. "ring.tga")
	ring:SetAllPoints()
	ring:SetVertexColor(0.4, 1, 0.5, 0.9)

	local you = radar:CreateTexture(nil, "OVERLAY")
	you:SetTexture(MEDIA .. "arrow.tga")
	you:SetSize(20, 20)
	you:SetPoint("CENTER")

	pointer = radar:CreateTexture(nil, "OVERLAY")
	pointer:SetTexture(MEDIA .. "pointer.tga")
	pointer:SetSize(POINTER, POINTER)
	pointer:SetVertexColor(1, 0.9, 0.3) -- as the distance below the radar
	pointer:Hide()

	nameText = radar:CreateFontString(nil, "OVERLAY")
	nameText:SetFont(STANDARD_TEXT_FONT, 26, "OUTLINE")
	nameText:SetPoint("TOP", radar, "BOTTOM", 0, -(POINTER_REACH + 2)) -- clear of the arrow

	distanceText = radar:CreateFontString(nil, "OVERLAY")
	distanceText:SetFont(STANDARD_TEXT_FONT, 32, "OUTLINE")
	distanceText:SetTextColor(1, 0.9, 0.3)
	distanceText:SetPoint("TOP", nameText, "BOTTOM", 0, -2)

	ns.CreatePlant(radar, distanceText)
	hoverBox = ns.CreateNameBox(radar, 18)

	radar:SetMovable(true)
	radar:SetClampedToScreen(true)
	radar:EnableMouse(false)
	radar:RegisterForDrag("LeftButton")
	radar:SetScript("OnDragStart", function()
		moving = true
		radar:StartMoving()
	end)
	radar:SetScript("OnDragStop", StopMoving)
	radar:SetScript("OnHide", function()
		StopMoving()
		underCursor, press = nil, nil
	end)
	radar:SetScript("OnUpdate", OnUpdate)

	-- Listens for the right button without catching the mouse, so every click
	-- still reaches the world.
	local clicks = CreateFrame("Frame")
	clicks:SetScript("OnEvent", function(_, event, button)
		if ns.Readable(button) ~= "RightButton" then return end
		if event == "GLOBAL_MOUSE_DOWN" then RightDown() else RightUp() end
	end)
	for _, event in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }) do
		if not pcall(clicks.RegisterEvent, clicks, event) then table.insert(ns.missingEvents, event) end
	end

	ns.RefreshRadar()
	ns.UpdateVisibility()
end
