# Game APIs and events GreenThumb uses

WoW: Forever dropped or changed many older Classic APIs, so this lists each one GreenThumb relies on, what shows that the Forever client has it, and how to check it in game.

"Source" means:

- **Wiki**: warcraft.wiki.gg lists it for Forever 1.60.x.
- **GM2** or **Polestar**: the GatherMate2 or Polestar addon, whose Forever (16001) version uses it.

Paste the `/dump` lines into chat. For events, type `/etrace`, do the action and look for the name.

## Position and direction

| API | Source | Check in game |
|---|---|---|
| `C_Map.GetBestMapForUnit` | GM2, Polestar | `/dump C_Map.GetBestMapForUnit("player")` gives a number |
| `C_Map.GetPlayerMapPosition` | Wiki, Polestar | `/dump C_Map.GetPlayerMapPosition(C_Map.GetBestMapForUnit("player"),"player")` gives x and y; nil in a dungeon |
| `C_Map.GetWorldPosFromMapPos` | Wiki, GM2, Polestar | `/dump C_Map.GetWorldPosFromMapPos(C_Map.GetBestMapForUnit("player"),CreateVector2D(0.5,0.5))` gives a number and a position |
| `C_Map.GetMapInfo` | GM2 (HereBeDragons), Polestar | `/dump C_Map.GetMapInfo(C_Map.GetBestMapForUnit("player"))` gives the map's name, type and parent |
| `C_Map.GetMapChildrenInfo` | GM2 (HereBeDragons), Polestar | `/dump #C_Map.GetMapChildrenInfo(C_Map.GetMapInfo(C_Map.GetBestMapForUnit("player")).parentMapID, 3)` gives the number of zones on the continent |
| `CreateVector2D`, `:GetXY()` | GM2 | Covered by the line above |
| `C_Minimap.GetViewRadius` | GM2 | `/dump C_Minimap.GetViewRadius()` gives yards, and changes as you zoom the minimap |
| `GetPlayerFacing` | Wiki, GM2, Polestar | `/dump GetPlayerFacing()` is near 0 facing north and near 1.57 facing west |

## Gathering

| API or event | Source | Check in game |
|---|---|---|
| `UNIT_SPELLCAST_SENT` | Wiki, GM2 | `/etrace`, pick an herb: the second value should be the herb's name |
| `UNIT_SPELLCAST_SUCCEEDED` | Wiki, Polestar | Same pick: appears when the cast finishes |
| `UNIT_SPELLCAST_FAILED`, `UNIT_SPELLCAST_INTERRUPTED` | GM2, Polestar | Start a pick and step away |
| `LOOT_OPENED`, `LOOT_CLOSED` (debug text only) | Polestar | Same pick |
| `C_Spell.GetSpellName` | GM2, Polestar | `/dump C_Spell.GetSpellName(2366)` gives "Herb Gathering" |
| `GameTooltip:IsShown`, `GameTooltipTextLeft1:GetText` (backup for the name) | GM2 (the text line) | Hover over an herb: `/dump GameTooltipTextLeft1:GetText()` |
| `GetProfessions`, `GetProfessionInfo` | GM2, Polestar | Turn on `/herb skill`: chat shows your Herbalism skill, bonus included |
| `issecretvalue` | GM2, Polestar | `/dump issecretvalue(1)` gives false |
| `PLAYER_SOFT_INTERACT_CHANGED` | Wiki, Polestar | `/etrace`, walk up to an herb with Interact Key on |
| `UnitName("softinteract")` (backup for the name) | The unit: Polestar | Next to an herb: `/dump UnitName("softinteract")` |
| `Minimap:GetWidth`, `:GetHeight`, `:GetFrameLevel` | GM2 | `/herb minimap`: circles appear on the minimap |
| `GetMinimapShape` (only exists with some minimap addons) | Wiki, Polestar | With a square minimap, edge circles follow the square |
| `C_TooltipInfo.GetMinimapMouseover` | Wiki | `/herb debug`, then point at a tracked herb on the minimap: "minimap herb" is printed |
| `Minimap:IsMouseOver`, `GetCVar("rotateMinimap")` | GM2, Polestar | Covered by the line above |
| `C_AddOns.LoadAddOn` | GM2, Polestar | `/herb debug` shows how many herbs the built-in list has here |
| `PLAYER_LOGIN` | Polestar | Same check |

## Showing and hiding

| API or event | Source | Check in game |
|---|---|---|
| `ADDON_LOADED` | Polestar | The radar appears at login |
| `PLAYER_REGEN_DISABLED`, `PLAYER_REGEN_ENABLED` | Polestar | `/etrace`, then start and end a fight |
| `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA` | GM2, Polestar | `/etrace`, then `/reload` or change zone |
| `InCombatLockdown`, `UnitAffectingCombat` | Polestar | `/dump InCombatLockdown(), UnitAffectingCombat("player")` gives false twice out of combat |
| `IsInInstance` | Polestar | `/dump IsInInstance()` gives false outdoors, true in a dungeon |

## Drawing, moving and commands

| API | Source | Check in game |
|---|---|---|
| `CreateFrame`, `CreateTexture`, `CreateFontString`, `SetVertexColor`, `STANDARD_TEXT_FONT` | GM2, Polestar | `/herb test` shows the circle, dots and text |
| `EnableMouse`, `RegisterForDrag`, `StartMoving`, `StopMovingOrSizing`, `SetClampedToScreen`, `SetClampRectInsets`, `IsShiftKeyDown` | Polestar or GM2's bundled libraries | Shift-drag the radar, then the plant |
| `UICheckButtonTemplate`, `UIPanelButtonTemplate`, `UIPanelCloseButton`, `BackdropTemplate`, `UISpecialFrames` | Polestar | `/herb settings` opens a window with checkboxes and buttons; Escape closes it |
| `Slider` frames | Polestar | Drag a slider in that window |
| `AddonCompartmentFunc` in the .toc | Polestar | Click GreenThumb in the addon menu by the minimap |
| `GetCursorPosition`, `GetCenter`, `GetEffectiveScale` | Polestar | Point at a dot during `/herb test`: its name appears |
| `SetColorTexture`, `GetStringWidth`, `GetStringHeight` | GM2, Polestar | The same label has a dark background that fits the text |
| `Texture:SetRotation` | Polestar | `/herb test`, then turn: the arrow outside the rim keeps pointing at the named dot |
| `ModelScene` frames, `CreateActor` with `ModelSceneActorTemplate`, `SetModelByFileID`, `GetActiveBoundingBox`, `IsLoaded`, `SetUseCenterForOrigin`, and the scene's camera and light functions | Blizzard's Forever 1.60.1 interface code | `/herb test`: a turning Peacebloom. `/herb debug` says "model 219481 shown" |
| `SlashCmdList` | Polestar | `/herb` answers |
| `GLOBAL_MOUSE_DOWN`, `GLOBAL_MOUSE_UP`, `GetTime` | Polestar | Right-click a dot: chat says it was hidden |
| `GetMouseFoci`, `WorldFrame` | Polestar (`GetMouseFoci`) | Open your bags over a dot and right-click there: nothing is hidden |
| `GetServerTime` | Polestar | `/dump GetServerTime()` gives a large number |

## How GatherMate2 stores herbs

Read from the source of version 1.52.8.

- Herbs are in `GatherMate2.gmdbs["Herb Gathering"][mapID]`, as `[coordinate] = herb id`.
- A coordinate is `XXXXYYYY00`: x and y as map fractions times 10000. `1234567800` would be 12.34, 56.78.
- GreenThumb calls GatherMate2's own `GetNodesForZone`, `DecodeLoc`, `GetNameForNode` and `GetIDForNode`. None of them change its data. It re-reads them twice a second, so imported and new herbs show at once. In a cave or town with its own map, it also reads the zone around it. Near a border, it also reads the neighboring zones.
- All herbs are shown, including any you filtered out in GatherMate2's options. The rim reaches at least twice the minimap's radius, so zooming the minimap out shows more.

## Where the herb pictures come from

The plants are the game's own 3D models, asked for by file number. No images are included.

- They are the models of the herbs' game objects in Classic. That Forever still uses the same ones is an assumption to check in game.
- Demonsage and Marefoil are new in Forever and their models aren't known, so they show "No image available". The starter herbs, Wilted Peacebloom and Stunted Silverleaf, are shown as the normal herbs.
