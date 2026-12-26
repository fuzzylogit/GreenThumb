-- The settings window: the same settings the /herb commands change.
local ADDON, ns = ...

local WIDTH, PAD = 340, 18
local SYNC_SECONDS = 0.2 -- how often it picks up changes made by commands
local FRAME_NAME = "GreenThumbSettings"
local DOT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\dot.tga"

local window
local syncs = {} -- one function per control, showing the current setting

local function Text(parent, size)
	local text = parent:CreateFontString(nil, "OVERLAY")
	text:SetFont(STANDARD_TEXT_FONT, size, "")
	text:SetJustifyH("LEFT")
	return text
end

local function CheckBox(y, label, isOn, toggle)
	local box = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
	box:SetSize(26, 26)
	box:SetPoint("TOPLEFT", PAD - 4, y)
	local text = Text(window, 14)
	text:SetPoint("LEFT", box, "RIGHT", 4, 0)
	text:SetText(label)
	box:SetHitRectInsets(0, -text:GetStringWidth() - 8, 0, 0)
	box:SetScript("OnClick", function()
		toggle()
		window.Sync()
	end)
	syncs[#syncs + 1] = function() box:SetChecked(isOn()) end
end

-- get returns the setting, set stores it, describe words it. A command can set
-- a number past the slider's end; the text shows it and the slider leaves it be.
local function Slider(y, label, low, high, step, get, set, describe)
	local title = Text(window, 14)
	title:SetPoint("TOPLEFT", PAD, y)
	title:SetText(label)
	local shown = Text(window, 14)
	shown:SetPoint("TOPRIGHT", -PAD, y)
	shown:SetTextColor(1, 0.9, 0.3)

	local slider = CreateFrame("Slider", nil, window)
	slider:SetOrientation("HORIZONTAL")
	slider:SetSize(WIDTH - PAD * 2, 20)
	slider:SetPoint("TOPLEFT", PAD, y - 20)
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetColorTexture(0.45, 0.45, 0.45, 1)
	track:SetHeight(4)
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(DOT)
	thumb:SetVertexColor(0.2, 1, 0.3)
	thumb:SetSize(18, 18)
	slider:SetThumbTexture(thumb)
	slider:SetMinMaxValues(low, high)
	slider:SetValueStep(step)
	slider:SetObeyStepOnDrag(true)

	local syncing = false
	slider:SetScript("OnValueChanged", function(_, value)
		if syncing then return end
		set(math.floor(value / step + 0.5) * step)
		shown:SetText(describe(get()))
	end)
	syncs[#syncs + 1] = function()
		syncing = true
		slider:SetValue(math.max(low, math.min(high, get())))
		syncing = false
		shown:SetText(describe(get()))
	end
end

local function Minutes(value)
	if value == 0 then return "don't hide" end
	return value == 1 and "1 minute" or ("%s minutes"):format(tostring(value))
end

local function CreateWindow()
	window = CreateFrame("Frame", FRAME_NAME, UIParent, "BackdropTemplate")
	window:Hide()
	window:SetSize(WIDTH, 524)
	-- Beside the radar's usual place, so you can watch it change.
	window:SetPoint("LEFT", UIParent, "CENTER", 150, 0)
	window:SetFrameStrata("DIALOG")
	window:SetClampedToScreen(true)
	window:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	window:SetBackdropColor(0.04, 0.07, 0.04, 0.95)
	window:EnableMouse(true)
	window:SetMovable(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	table.insert(UISpecialFrames, FRAME_NAME) -- Escape closes it

	local title = Text(window, 18)
	title:SetPoint("TOPLEFT", PAD, -16)
	title:SetText("GreenThumb")
	title:SetTextColor(0.25, 1, 0.4)
	local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 0, 0)
	close:SetScript("OnClick", function() window:Hide() end)

	CheckBox(-44, "Show the radar", ns.RadarIsOn, ns.ToggleRadar)
	CheckBox(-70, "Show test dots", ns.TestIsOn, ns.ToggleTest)
	CheckBox(-96, "Show herbs on the minimap", ns.MinimapIsOn, ns.ToggleMinimap)
	CheckBox(-122, "Only show herbs I have the skill for", ns.OnlyMySkill, ns.ToggleOnlyMySkill)

	CheckBox(-148, "Show the named herb's plant", ns.PlantIsOn, ns.TogglePlant)

	local lowRange, highRange = ns.RangeLimits()
	Slider(-186, "Radar distance", lowRange, highRange, 5, ns.Range, ns.SetRange,
		function(value) return value .. " yards" end)
	Slider(-238, "Hide herbs I pick for", 0, 60, 1,
		function() return GreenThumbDB.respawnMinutes or ns.DEFAULT_RESPAWN_MINUTES end,
		function(value) GreenThumbDB.respawnMinutes = value end, Minutes)
	Slider(-290, "Hide herbs I right-click for", 1, 60, 1,
		function() return GreenThumbDB.hideMinutes or ns.DEFAULT_HIDE_MINUTES end,
		function(value) GreenThumbDB.hideMinutes = value end, Minutes)

	local unhide = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
	unhide:SetSize(WIDTH - PAD * 2, 26)
	unhide:SetPoint("TOPLEFT", PAD, -342)
	unhide:SetScript("OnClick", function()
		ns.UnhideAll()
		window.Sync()
	end)
	syncs[#syncs + 1] = function()
		local count = ns.HiddenCount()
		unhide:SetText(("Bring back hidden herbs (%d)"):format(count))
		unhide:SetEnabled(count > 0)
	end

	local putBack = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
	putBack:SetSize(WIDTH - PAD * 2, 26)
	putBack:SetPoint("TOPLEFT", PAD, -372)
	putBack:SetText("Put the plant back below the radar")
	putBack:SetScript("OnClick", function()
		ns.PutPlantBack()
		window.Sync()
	end)
	syncs[#syncs + 1] = function() putBack:SetEnabled(ns.PlantIsMoved()) end

	local note = Text(window, 12)
	note:SetPoint("TOPLEFT", PAD, -406)
	note:SetWidth(WIDTH - PAD * 2)
	note:SetTextColor(0.75, 0.75, 0.75)
	syncs[#syncs + 1] = function()
		local lines = "Right-click a dot to turn it faint gray, and again to bring it back. Herbs you pick disappear until their time is up.\nHold Shift and drag to move the radar or the plant."
		if ns.OnlyMySkill() then lines = lines .. "\n" .. ns.SkillStatus() end
		local reason = ns.HiddenReason()
		if reason then lines = lines .. "\n" .. "The radar is hidden now. " .. reason end
		note:SetText(lines)
	end

	function window.Sync()
		for _, sync in ipairs(syncs) do sync() end
	end
	local since = 0
	window:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since < SYNC_SECONDS then return end
		since = 0
		window.Sync()
	end)
	window:SetScript("OnShow", function() window.Sync() end)
end

function ns.ToggleSettings()
	if not window then CreateWindow() end
	window:SetShown(not window:IsShown())
end

-- GreenThumb's entry in the minimap's addon menu (AddonCompartmentFunc in the .toc).
function GreenThumb_OnAddonCompartmentClick()
	ns.ToggleSettings()
end
