# Campaign map (2026-12-26)

**What.** Mission Select's card grid becomes a painted map of the country. A
road leads from the Sanctuary through all 12 missions in campaign order.

**Why.** The campaign is a journey from the Sanctuary to the Rift Gate, but a
grid of cards showed neither the order nor how far the player has come.

**Rules**
- One stop per mission: medallion (with its Ascension rim), name, status line
  ("Not yet cleared", "Cleared: Hard", "Locked") and, once cleared, its stars.
  Stops are the same buttons as the cards; the details panel is unchanged.
- The road is solid up to the newest open map and dashed beyond it. Mist
  covers the country around locked maps. A red pennant marks the first open
  map that is not cleared.
- On opening the screen, the last open stretch of road draws itself and the
  mist draws back from its end (1.1 s; at once with Reduce Motion).
- A locked stop can't be picked. Its tooltip names the map that opens it, and
  so does the road: it is always the stop before.
- The Daily Challenge is a strip above the map.
- The title line counts maps cleared and stars (best of any difficulty per
  map, 36 at most).
- Arrow keys and gamepad step to the stop lying most directly that way.

**Where things are**
- `MissionEntry.map_position`: a stop's place, as a share of the map's size.
  Keep stops at least 124 x 102 px apart at 720p (a test checks it).
- `tools/asset-pipeline/campaign_map.py` paints
  `assets/art/campaign_map/campaign_map.png` from those positions and each
  map's own `painted_*` palette. Rerun it after moving a stop.
- `campaign_map.gd` (road, mist, pennant, focus), `campaign_stop.gd` (one
  stop), `campaign_mist.gdshader`.

**Not changed.** Unlock rules, rewards, saves.
