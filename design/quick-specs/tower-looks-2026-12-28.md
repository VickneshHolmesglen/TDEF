# Tower looks (2026-12-28)

A favourite tower should look like one. Every tower earns mastery from use, and three marks along the way open a new look for it, to pick in the Castle's Hall of Deeds.

## Mastery

The GDD's Tower Mastery (standing near a tower) is not running: no scene has it, and switching it on would also hand out skill tree points. Looks use the lifetime numbers the Records tab already keeps instead:

- 1 point for each of the tower's kills.
- 5 points for each one built that still stands when a wave begins; 20 for a Support tower, which wins no kills.

It counts in every mission, won or lost, per blueprint. Nothing new is counted, so an older save has its mastery already.

## Looks

| Look | Mastery | What it is |
|---|---|---|
| Mossgrown | 100 | Weathered stone, verdigris metal, patches of moss |
| Snowbound | 400 | Blue-grey stone, pale steel, snow lying on every ledge |
| Gilded | 1,200 | Dark slate, crimson wood, gold metal with a slow glint |

These marks aim at about 2, 7 and 20 missions for a tower the player leans on. They are an estimate: a run was not measured.

Only colours change. Shape, glowing parts, status effects and the gold rank flourishes stay, so a tower reads the same in a fight. No stats.

## Where it shows

- Hall of Deeds, Towers tab: every tower the player can build, most mastery first, with a dot per look earned. The picked tower turns beside its looks. Pressing an earned look wears it at once; pressing a locked one previews it and says how much is missing.
- Missions: the placed towers, the build list, the placement ghost. Also the favourite tower on the Records tab.
- Earning one shows a toast with the discovery chime, and a line on the mission's end screen.

## Where it lives

`src/core/tower_skins/` (autoload `GTowerSkins`, save key `tower_skins`, only the picks), numbers and colours in `assets/data/tower_skins/tower_skin_catalog.tres`, colours applied in `painted_tower.gdshader` by the kit material's role (stone, wood, metal, cloth), the tab in `tower_looks_page.gd`. A new look is one more entry in the catalog and one name in `strings.csv`.

Projectiles, hatchlings, boulders and other things a tower throws keep their own colours.
