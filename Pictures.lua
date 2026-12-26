-- A picture of the herb named below the radar: the plant itself, as the game's own
-- 3D model, turning slowly. It sits below the radar until you drag it elsewhere.
local ADDON, ns = ...

local SIZE = 110            -- on screen
local GAP = 12              -- between it and the text above
local TURN_SECONDS = 12     -- for one full turn of the plant
local LOAD_SECONDS = 5      -- how long to wait for the plant's model
local RETRY_SECONDS = 60    -- before a plant that failed is tried again
local VIEW = 0.6            -- the camera's field of view, in radians
local LOOK_DOWN = 0.25      -- how far it looks down on the plant, in radians

-- Model file ids. Each is the model the herb's game object uses in Classic. Those of
-- Demonsage and Marefoil, new in Forever, aren't known, so they get a note instead. The
-- two starter herbs are assumed to look like their full-grown kind.
local MODELS = {
	["Peacebloom"] = 219481,
	["Wilted Peacebloom"] = 219481,
	["Silverleaf"] = 219487,
	["Stunted Silverleaf"] = 219487,
	["Earthroot"] = 219489,
	["Mageroyal"] = 219470,
	["Briarthorn"] = 219502,
	["Stranglekelp"] = 219495,
	["Bruiseweed"] = 219440,
	["Wild Steelbloom"] = 219494,
	["Grave Moss"] = 219463,
	["Kingsblood"] = 219443,
	["Liferoot"] = 219469,
	["Fadeleaf"] = 219449,
	["Goldthorn"] = 219462,
	["Khadgar's Whisker"] = 219468,
	["Wintersbite"] = 219507,
	["Firebloom"] = 219452,
	["Purple Lotus"] = 219483,
	["Arthas' Tears"] = 219436,
	["Sungrass"] = 219496,
	["Blindweed"] = 219438,
	["Ghost Mushroom"] = 219474,
	["Gromsblood"] = 219464,
	["Golden Sansam"] = 219486,
	["Dreamfoil"] = 219444,
	["Mountain Silversage"] = 219473,
	["Plaguebloom"] = 219482,
	["Icecap"] = 219465,
	["Black Lotus"] = 219437,
}

local plant, scene, actor
local note              -- stands in for a plant that can't be shown
local radarText         -- what the plant sits below until it is moved
local moving = false
local shownName         -- the herb in the picture, or nil
local loading           -- seconds spent waiting for the plant's model, or nil
local fitted            -- the model file id on show, once loaded and in view
local failed = {}       -- [model file id] = when it may be tried again
local retryAt           -- when to try the named herb's failed model again, or nil
local problem           -- the last error from the plant's model, for /herb debug
local yaw = 0

function ns.PlantIsOn() return GreenThumbDB.plant ~= false end

-- Room the plant takes below the radar's text.
function ns.PlantHeight()
	return ns.PlantIsOn() and not GreenThumbDB.plantPosition and GAP + SIZE or 0
end

---------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------

local function CreateScene()
	local scene = CreateFrame("ModelScene", nil, plant)
	scene:SetAllPoints()
	scene:EnableMouse(false)
	scene:SetCameraFieldOfView(VIEW)
	scene:SetLightType(Enum.ModelLightType.Directional)
	scene:SetLightDirection(-1, 0.5, -1) -- from the camera's side, above
	scene:SetLightAmbientColor(0.7, 0.7, 0.7)
	scene:SetLightDiffuseColor(0.8, 0.8, 0.8)
	scene:SetLightVisible(true)
	local actor = scene:CreateActor(nil, "ModelSceneActorTemplate")
	actor:SetUseCenterForOrigin(true, true, true)
	return scene, actor
end

-- Moves the camera back until the whole plant fits, whichever way it is turned.
-- False if the model has no usable size.
local function FitCamera()
	local box = { actor:GetActiveBoundingBox() }
	for i = 1, 6 do
		box[i] = ns.Readable(box[i])
		if type(box[i]) ~= "number" then return false end
	end
	local x, y, z = box[4] - box[1], box[5] - box[2], box[6] - box[3]
	local radius = math.sqrt(x * x + y * y + z * z) / 2
	if not (radius > 0 and radius < math.huge) then return false end
	-- The field of view runs from corner to corner; this is its part from top to bottom.
	local half = math.atan(math.tan(VIEW / 2) / math.sqrt(2))
	local distance = radius / math.sin(half)
	scene:SetCameraNearClip(distance / 20)
	scene:SetCameraFarClip(distance * 4)
	-- In front of the plant and a little above it, looking back at it.
	scene:SetCameraPosition(distance * math.cos(LOOK_DOWN), 0, distance * math.sin(LOOK_DOWN))
	scene:SetCameraOrientationByYawPitchRoll(math.pi, LOOK_DOWN, 0)
	return true
end

-- Runs a step of showing the plant. This is the least tested part of the addon on
-- this client, so an error in it only costs the plant's picture.
local function Try(step, ...)
	local ok, result = pcall(step, ...)
	if not ok then problem = tostring(result) end
	return ok and result
end

local function LoadModel(model)
	if not scene then scene, actor = CreateScene() end
	actor:ClearModel() -- so the last herb's model isn't taken for this one
	actor:SetAlpha(0) -- until the camera fits it
	return ns.Readable(actor:SetModelByFileID(model)) ~= false
end

local function ModelIsLoaded()
	return ns.Readable(actor:IsLoaded()) == true
end

---------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------

local function Model(name)
	return MODELS[ns.EnglishName(name)]
end

local function HasFailed(model)
	return failed[model] ~= nil and failed[model] > GetTime()
end

local function Update()
	local model = shownName and Model(shownName)
	local show = ns.PlantIsOn() and model ~= nil and not HasFailed(model)
	loading = nil
	if show and model ~= fitted then
		fitted, problem = nil, nil
		if Try(LoadModel, model) then
			loading = 0
		else
			failed[model], show = GetTime() + RETRY_SECONDS, false
		end
	end
	retryAt = not show and ns.PlantIsOn() and model and failed[model] or nil
	if scene then scene:SetShown(show) end
	note:SetShown(not show)
	plant:SetShown(ns.PlantIsOn() and shownName ~= nil)
end

-- Shows the plant of an herb, or none for nil. Called on every drawing.
function ns.ShowPlant(name)
	if moving then return end -- catches up after the drag
	if name == shownName and not (retryAt and GetTime() >= retryAt) then return end
	shownName = name
	Update()
end

local function OnUpdate(_, elapsed)
	-- Like the radar, it only takes the mouse while Shift is held.
	if not moving then plant:EnableMouse(IsShiftKeyDown() and true or false) end
	if note:IsShown() then return end
	yaw = (yaw + elapsed * 2 * math.pi / TURN_SECONDS) % (2 * math.pi)
	actor:SetYaw(yaw)
	if not loading then return end
	loading = loading + math.min(elapsed, 0.1) -- a long hitch isn't time spent loading
	if Try(ModelIsLoaded) and Try(FitCamera) then
		loading = nil
		fitted = Model(shownName)
		actor:SetAlpha(1)
	elseif loading > LOAD_SECONDS then
		failed[Model(shownName)] = GetTime() + RETRY_SECONDS
		Update()
	end
end

function ns.TogglePlant()
	GreenThumbDB.plant = not ns.PlantIsOn()
	wipe(failed) -- switching it on again is a fresh try
	Update()
	ns.ClampRadar()
end

-- What the picture is doing, for /herb debug.
function ns.PlantStatus()
	if not shownName then return "no herb named" end
	local model = Model(shownName)
	local state = not ns.PlantIsOn() and "off" or not model and "not known" or HasFailed(model) and "failed"
		or loading and "loading" or "shown"
	return ("%s, model %s %s%s"):format(shownName, tostring(model), state, problem and " (" .. problem .. ")" or "")
end

---------------------------------------------------------------------------
-- Moving it
---------------------------------------------------------------------------

local function Place()
	plant:ClearAllPoints()
	local p = GreenThumbDB.plantPosition
	if p then
		plant:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p.x, p.y)
	else
		plant:SetPoint("TOP", radarText, "BOTTOM", 0, -GAP)
	end
	ns.ClampRadar()
end

local function StopMoving()
	if not moving then return end
	moving = false
	plant:StopMovingOrSizing()
	local x, y = plant:GetCenter()
	local left, bottom = UIParent:GetLeft(), UIParent:GetBottom()
	x, y, left, bottom = ns.Readable(x), ns.Readable(y), ns.Readable(left), ns.Readable(bottom)
	if x and y and left and bottom then
		GreenThumbDB.plantPosition = { x = x - left, y = y - bottom }
	end
	Place()
end

function ns.PlantIsMoved()
	return GreenThumbDB.plantPosition ~= nil
end

-- Back below the radar.
function ns.PutPlantBack()
	GreenThumbDB.plantPosition = nil
	Place()
end

function ns.CreatePlant(radar, below)
	radarText = below
	plant = CreateFrame("Frame", nil, radar)
	plant:SetSize(SIZE, SIZE)
	local back = plant:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\disc.tga")
	back:SetAllPoints()
	back:SetVertexColor(0, 0, 0, 0.55)
	note = plant:CreateFontString(nil, "OVERLAY")
	note:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
	note:SetPoint("CENTER")
	note:SetText("No image\navailable")
	plant:SetMovable(true)
	plant:SetClampedToScreen(true)
	plant:EnableMouse(false)
	plant:RegisterForDrag("LeftButton")
	plant:SetScript("OnDragStart", function()
		moving = true
		plant:StartMoving()
	end)
	plant:SetScript("OnDragStop", StopMoving)
	plant:SetScript("OnHide", StopMoving)
	plant:SetScript("OnUpdate", OnUpdate)
	plant:Hide()
	Place()
end
