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

## Slice 2: the imbuing moment (built 2026-12-28)

**The anvil.** The Imbue tab has three columns: items, an anvil, runes. The
chosen item lies on the anvil with its sockets, its etched marks and a line
saying what to do next. Both lists scroll (twenty runes did not fit).

**The moment**, 2.1 s, never blocks input:

| Seconds | What happens |
|---|---|
| on choosing a rune | it flies from its row in an arc and waits above the item while the player confirms; Cancel sends it back |
| 0.00 | confirmed: the rune is spent, it rises |
| 0.45 | it hits: ring, sparks, the item jolts, the frame breaks into its own pieces |
| 0.45 to 1.15 | its essence, in the colour of its source, circles and is drawn in |
| 1.15 | the item flashes, the amber mark runs out from its middle, the socket lights |

- The rules run at 0.00; only the picture waits. Another item, another rune or
  another tab ends the moment at once, and leaving the room loses nothing.
- Marks are always amber; the essence colour never reaches the item (GDD step 4).
- Reduce Motion: the rune fades out where it waits, the flashes and mark stay.
- Sound: `item_rune_imbued.wav`, synthesized to this timing.

**Rune frames.** Stone tablet (Constellation), card on a stand (Tarot), round
medallion (Menagerie), told apart by outline. Rune rows also name the source and
what the rune does; so does the confirm dialog. No Menagerie rune can be in the
list today: a sacrifice puts its rune straight into the new item.

**How.** `ForgeAnvil` (picture and timing), `RuneFrame` (frames as polygons, cut
into wedges to break), `item_etch.gdshader` (marks and flash on the item
picture). No balance or save change.
