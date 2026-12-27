# Rune marks on equipment (2026-12-28)

Backlog: "Rune and socket glow effects on equipment". Follows
`design/gdd/equipment-forge.md`, "The rune-imbuing moment", steps 3 to 5: the
mark an imbued item keeps is always amber, whatever the rune came from, and a
second rune adds a second mark instead of a brighter one.

## Why

Imbuing a rune changed numbers only. The hero looked the same with none and
with ten, and an item's sockets were a line of text you had to hover for.

## Slice 1: the lasting marks (built 2026-12-28)

**Worn gear.** Every rune in a worn piece is one glowing zigzag line etched
into its 3D model, in the mission, the Inventory and the town.

- Armour carries its lines around the body, spread up its height; boots only on
  the shaft; a weapon carries them along its length, clear of the grip.
- A line has a dark cut edge, so it also reads on gold. From the mission camera
  it is one or two pixels wide and drawn broader in one deep amber.
- The lines breathe slightly (18%, all alike) and a glint runs along them.
  Reduce Motion holds them still.
- Runes in the main hand show on whatever the hero holds, so they move to the
  crossbow in the Longshot stance. Their bonuses apply there too.
- Neck and rings have no 3D model and show their runes on the tile only.

**Item tiles.** A row of small cut stones: a glowing amber one per rune, a dark
grey-rimmed setting per free socket. On the paperdoll, in the bag and on the
Forge's Imbue list. Items without sockets show nothing.

**How.** `RuneEngraving` copies the gear's triangles around each line into a
thin mesh on the same skeleton. The place is measured on the gear at rest and
kept in the UVs, so a line stays on the blade through a swing. Meshes are kept
per gear model and rune count: one extra draw call per imbued piece, seven at
most. No balance change and nothing new in the save.

## Slice 2: the imbuing moment (not built)

GDD steps 1 and 2: the rune lifts from the list, flies in an arc onto the item,
its frame breaks and its essence is drawn in, the item flashes and the new mark
appears. Also the three rune frames by source (tablet, card on a stand, round
medallion) on the rune list and in the confirm dialog. 1.5 to 2.5 s, does not
block input.
