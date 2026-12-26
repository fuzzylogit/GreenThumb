-- The Herbalism skill each herb needs, for the "only herbs I can pick" setting.
local _, ns = ...

local HERBALISM = 182 -- skill line

-- { skill needed, GatherMate2's id }. The skills are from Polestar's Forever data
-- (GatherData.lua and NodeData.lua). The ids find an herb by its name in any
-- game language.
local HERBS = {
	["Peacebloom"] = { 1, 401 },
	["Wilted Peacebloom"] = { 1 },
	["Silverleaf"] = { 1, 402 },
	["Stunted Silverleaf"] = { 1 },
	["Earthroot"] = { 15, 403 },
	["Mageroyal"] = { 50, 404 },
	["Briarthorn"] = { 70, 405 },
	["Stranglekelp"] = { 85, 407 },
	["Bruiseweed"] = { 100, 408 },
	["Wild Steelbloom"] = { 115, 409 },
	["Grave Moss"] = { 120, 410 },
	["Kingsblood"] = { 125, 411 },
	["Liferoot"] = { 150, 412 },
	["Fadeleaf"] = { 160, 413 },
	["Goldthorn"] = { 170, 414 },
	["Khadgar's Whisker"] = { 185, 415 },
	["Wintersbite"] = { 195, 416 },
	["Firebloom"] = { 205, 417 },
	["Purple Lotus"] = { 210, 418 },
	["Arthas' Tears"] = { 220, 420 },
	["Sungrass"] = { 230, 421 },
	["Blindweed"] = { 235, 422 },
	["Ghost Mushroom"] = { 245, 423 },
	["Gromsblood"] = { 250, 424 },
	["Golden Sansam"] = { 260, 425 },
	["Dreamfoil"] = { 270, 426 },
	["Mountain Silversage"] = { 280, 427 },
	["Plaguebloom"] = { 285, 428 },
	["Icecap"] = { 290, 429 },
	["Black Lotus"] = { 300, 431 },
	["Demonsage"] = { 300, 4401 },
	["Marefoil"] = { 300, 4402 },
}
local skillByID, nameByID = {}, {}
for name, herb in pairs(HERBS) do
	if herb[2] then skillByID[herb[2]], nameByID[herb[2]] = herb[1], name end
end

-- The English name of an herb. Without GatherMate2 a name in another language
-- can't be looked up and comes back as it is.
function ns.EnglishName(name)
	if HERBS[name] then return name end
	return nameByID[ns.GatherMateHerbID(name) or 0] or name
end

-- The skill an herb needs, or nil if it isn't known.
function ns.SkillNeeded(name)
	if HERBS[name] then return HERBS[name][1] end
	local id = ns.GatherMateHerbID(name)
	return id and skillByID[id] or nil
end

local function ReadSkill()
	for _, index in pairs({ GetProfessions() }) do
		index = ns.Readable(index)
		if index then
			local _, _, rank, _, _, _, line, bonus = GetProfessionInfo(index)
			rank, bonus = ns.Readable(rank), ns.Readable(bonus)
			if ns.Readable(line) == HERBALISM and type(rank) == "number" then
				return rank + (type(bonus) == "number" and bonus or 0)
			end
		end
	end
end

-- Your Herbalism skill with any bonus, or nil without Herbalism or an answer.
function ns.HerbalismSkill()
	local ok, skill = pcall(ReadSkill)
	return ok and skill or nil
end

-- The skill to filter herbs by, or nil to show them all.
function ns.SkillFilter()
	return GreenThumbDB.onlyMySkill and ns.HerbalismSkill() or nil
end

function ns.OnlyMySkill()
	return GreenThumbDB.onlyMySkill == true
end

function ns.ToggleOnlyMySkill()
	GreenThumbDB.onlyMySkill = not GreenThumbDB.onlyMySkill
	ns.RefreshRadar()
end

function ns.SkillStatus()
	local skill = ns.HerbalismSkill()
	return skill and ("Your Herbalism is %d."):format(skill)
		or "Your Herbalism skill can't be read, so all herbs show."
end
