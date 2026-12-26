# GreenThumb

GreenThumb is a World of Warcraft: Forever addon that remembers where you pick herbs and shows them on a radar. It works on its own and uses no libraries. If you also have GatherMate2, it shows that addon's herbs too.

This project was developed by agentic AI. Please let me know if there are any issues.

![The GreenThumb radar in the Barrens with yellow herb dots, an arrow pointing toward the nearest one and the text "Peacebloom, 74 yd" below, green circles on the minimap, and the settings window](docs/screenshot.png)

*The radar with its arrow toward the named herb, the minimap circles and the settings window.*

| Setup | What you get |
|---|---|
| **GreenThumb alone** | Every feature below, with the herbs you find yourself. The radar starts empty and fills up as you gather. |
| **With GatherMate2** | Also the herbs stored in GatherMate2. |
| **With GatherMate2 and GatherMate2_Data** | Also a large list of known herb spots, so the radar is useful from the start. |

It is written for Forever 1.60.1 (interface 16001). Much of it has only been tested outside the game, so expect some rough edges.

## Features

- **Radar:** a circle you can move, with a dot for each herb nearby. It turns with you, and names the nearest herb and its distance in large text. An arrow outside the rim points toward that herb.
- **Herb picture:** shows what the named herb looks like, as the plant itself, turning slowly. Demonsage and Marefoil have no image yet, so they show "No image available" instead.
- **Any range:** from 25 to 500 yards. Herbs past it show as small dots on the rim, pointing the way, up to twice as far as the minimap shows.
- **Minimap circles:** green circles where herbs can be, so you can see whether the game's own Find Herbs mark is inside.
- **Optional GatherMate2 support:** reads its herbs without changing its data.
- **Hides what's gone:** herbs you pick disappear for a while, and you can right-click a dot to gray it out.
- **Skill filter:** can leave out herbs above your Herbalism skill.

The radar hides in combat and in instances.

## Install

1. Download this repository.
2. Put the folder in `World of Warcraft\_forever_\Interface\AddOns`. It must be named exactly `GreenThumb`, so rename it if the download added something like `-main`.
3. Start the game. If it was already running, quit it fully first.

## Use

Pick an herb and it is saved. The same herb within 15 yards counts as one spot.

- **Move the radar:** hold Shift and drag it.
- **Move the herb picture:** hold Shift and drag it. It then stays there when you move the radar. A button in `/herb settings` puts it back below it.
- **Name a dot:** point at it.
- **Hide a dot:** right-click it. Right-click again to bring it back.
- **Change settings:** type `/herb settings`, or click GreenThumb in the addon menu by the minimap.

On the radar, green dots are herbs you found and yellow dots are from GatherMate2. Faint gray ones are hidden.

| Command | What it does |
|---|---|
| `/herb` | Shows or hides the radar |
| `/herb settings` | Opens the settings window |
| `/herb range 200` | Sets the radar's range in yards. It starts at 100 |
| `/herb minimap` | Turns the minimap circles on or off. They start off |
| `/herb plant` | Turns the named herb's plant on or off. It starts on |
| `/herb skill` | Shows only herbs you have the skill for, or all of them. It starts with all |
| `/herb hide` | Hides the herb named below the radar, if it is within 50 yards |
| `/herb unhide` | Brings every hidden herb back |
| `/herb hidetime 10` | Sets how many minutes herbs you hide stay hidden |
| `/herb respawn 5` | Sets how many minutes herbs you pick stay hidden. 0 turns that off |
| `/herb test` | Shows four fake dots |
| `/herb debug` | Prints what happens as you gather |

## Minimap circles

- **Find Herbs mark inside a circle:** the herb is up.
- **Empty circle:** the herb isn't there, as long as Find Herbs is on and you are close enough for the game to mark it.
- **Small circles on the edge:** herbs past what the minimap shows.

A circle covers about 8 yards around the saved spot, so the mark can sit off center. The circles stay on in combat and when the radar is off. Right-click hiding works only on the radar, but the circles show the result.

## With GatherMate2

GatherMate2 is optional, and none of its herb data is included here. If you have it, GreenThumb shows its herbs as soon as they are in its database. With the GatherMate2_Data addon installed, it also shows the herbs on that list, with no import needed. Herbs you deleted in GatherMate2 can still show if that list has them.

To use GreenThumb's circles instead of GatherMate2's icons, type `/gathermate` and choose one:

- **Herbs only:** on the first page, set **Show Herbalism Nodes** to **Never show**. This also takes herbs off the world map.
- **Every minimap icon:** on the **Minimap** page, untick **Show Minimap Icons**. This also removes ore and fishing.

Keep the addon itself enabled. GreenThumb reads its herbs whichever you choose.

## Herbs you haven't picked

GreenThumb also saves an herb's spot when:

- the game's Interact Key selects the herb, about 15 yards or less away. This needs Interact Key turned on in the game's options.
- you point at its Find Herbs mark on the minimap.

These spots are only good to about 15 yards. Picking the herb corrects them. Until then, two of the same herb within 30 yards of each other count as one.

## Good to know

- A dot is a place where an herb has been found before. The radar can't tell whether one is up right now.
- The saved spot is where you stood, so it can be a few yards from the herb.
- The hiding times are guesses. Blizzard hasn't published herb respawn times for Forever, and an herb can come back somewhere else.
- When you pick an herb, others within 8 yards are hidden with it, because different herbs can share a spot.
- A right-click on a dot also reaches the game, so it can loot, talk to or attack what is behind it. Hold Shift as you right-click to prevent that. Holding the button and dragging still turns the camera.
- Herbs whose needed skill isn't known always show. So do all herbs if the game doesn't give your Herbalism skill.
- The game gives addons no position for a Find Herbs mark unless you point at it, or for an herb you point at in the world from far away.

## Privacy and safety

- GreenThumb sends nothing to other players or to the internet. It keeps your herb spots and settings in its own saved data on your computer.
- It never casts, moves, targets or gathers for you.
- It changes nothing in other addons. If you have GatherMate2_Data, it asks the game to load it.

GreenThumb is a fan project and is not affiliated with or endorsed by Blizzard Entertainment.

## For developers

[docs/API.md](docs/API.md) lists every game API and event GreenThumb uses, with a way to check each one in game, and how GatherMate2 stores herbs.

## Credits

- [Polestar](https://github.com/Polestar-Guides/polestar) (GPL-3.0): the skill each herb needs and the herbs' object ids come from its data.
- GatherMate2 by kagaro, Xinhuan and Nevcairiel: GreenThumb can read its herbs when it is installed. None of its code or herb locations are included here, only its id number for each herb.

## License

Copyright (C) 2026 fuzzylogit

GreenThumb is free software under the GNU General Public License, version 3 only. You may use, change and share it, and versions you share must stay under the same license with their source available. It comes with no warranty. See [LICENSE](LICENSE).
