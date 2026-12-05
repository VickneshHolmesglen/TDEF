# Auto-improve backlog

The `game-improver` agent (`.claude/agents/game-improver.md`) works through
this file, one item per run. Its commits land on the `auto-improve` branch;
review them and merge into `main` when you're happy.

- **Queue:** your requests, top first. Add a line any time. Mark one
  `needs-user` to make the agent skip it.
- **Found:** issues the agent noticed and left for a later run.
- **Needs user:** questions the agent can't decide alone, each with its
  recommendation. Answer by moving the item into Queue with your decision.
- **Roadmap:** features the agent chose itself after research, each with a
  design note and slices. Cross one out or move it to Queue to steer.

Everything that changed the game is numbered in `changes.md`.

## Direction

User, 2026-12-06: keep improving and building the game. It still feels
empty and the gameplay too simple; it needs more "chunkiness". Once the
Queue is done, research online and build what's missing: gameplay depth,
content, animations, VFX, anything.

## Queue

- [ ] Mission HUD, spawn end (1): keep the hero on the grid. Clamp its walk target to grid cells so it never walks out onto the off-grid lane entrance under the top-left build panel. (User approved 2026-12-06.)
- [ ] Mission HUD, spawn end (2): anchor the Wave N report panel on the right, under the Next Wave card, so it no longer covers the spawn end and the towers built there. (User approved 2026-12-06.)

- [x] Menagerie creatures in 3D (user approved 2026-12-01), one slice per run: (a) model and rig aurora_stag procedurally in a new tools/asset-pipeline/blender/menagerie_model.py, following bestiary.py, and export it to assets/art/units3d/; (b) the other four species (duskfang_fox, emberwing_moth, glimmer_hare, mossback_toad), one per run; (c) show each creature's 3D figure in the Menagerie screen with UnitViewport3D; (d) let owned creatures roam near the Menagerie building in town (reuse TownHeroWalker's pathing). Done: (a) aurora_stag (2026-12-02); (b) duskfang_fox (2026-12-04); (b) glimmer_hare (2026-12-04); (b) mossback_toad (2026-12-04); (b) emberwing_moth (2026-12-04), slice (b) complete. (c) Menagerie screen figure (2026-12-04). (d) creatures roam near the Menagerie in town (2026-12-04). All slices done. Blender: use the MCP if it's up, otherwise run headless with "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" --background --python <script>.
- [x] Ashwing Moth reads as a thin line in Mission Select's Enemy Forces roster (seen side-on by the low camera): give flying monsters a higher camera angle in UnitViewport3D's march mode. Done 2026-12-04.
- [x] Town hero walks under the bottom info bar at the foot of the gate road: pass the bar's rect (and any other overlay over the town) to TownHeroWalker as a blocker, so the figure stays fully visible. Done 2026-12-04.
- [x] Inventory 3D hero: let the player turn the figure by dragging with the mouse (and the right stick on gamepad); resume the slow turntable a few seconds after letting go. Done 2026-12-04.
- [x] Gamepad focus in the Inventory tower builder: pressing Right from Top_round jumps to Top_stonemound instead of the next piece in the row. Fix the focus neighbours. Done 2026-12-04.
- [x] Inventory tower preview always shows tier 1. Show the tier the selected blueprint actually has. Done 2026-12-04 (the preview follows the Foundation picked on the Assemble tab).
- [x] Ascension shards stack to 99 per bag slot but the Blade upgrade needs 300: crafting should count shards across all stacks (check the forge's cost check and the bag UI's count). Done 2026-12-04: already worked (shards stack to 999 since c5ea29dc; the cost check, the craft and the header all sum every stack). Added a regression test for old saves with 99-size stacks.
- [x] Rune slots: an item rolled with fewer slots than its slot base can be topped up past the +2 cap (extra = count - base). Cap the total at base + 2 and add a regression test. Done 2026-12-04: not a real bug. The cap already holds (an item below its base reads 0 extra until it passes the base, so it still stops at base + 2). Added a regression test.
- [x] Launching a second mission from inside MissionScene was seen to keep the previous mission's tower visual (only in a test harness so far). Reproduce through the real flow (win, back to Mission Select, launch another map); fix if real, otherwise note it as not reproducible. Done 2026-12-04: real, through Retry after a DEFEAT (same MissionScene). The old towers stayed in TowerSystem and on screen; a fresh grid now clears them.
- [x] TD-test-009: hero_damage_chain tests error only when run after certain other suites (order-dependent). Find the leaked state and make the suite independent. Done 2026-12-04: already fixed on 2026-10-11 (after_test now clears `_ds` and `_mm`; see docs/tech-debt-register.md). Re-checked: the suite passes with no errors after tests/unit/visual_presentation and after mission-scene + monster suites.
- [x] Main-menu modal dialogs are still unthemed (TD-ui-003). Done 2026-12-04: already fixed (2026-10-11); live check shows all 5 dialogs on a framed chrome card with skinned buttons. Note 2026-12-04: the tech-debt register says this was fixed 2026-10-11 (`main_menu.gd` `_style_overlay_controls()`); the next run should check it live and tick it if it holds. Skin them with ShellChromeStyle like the Sanctuary screens.
- [x] Draw calls on the_foothills are ~850-950 against a budget of 200. Profile one mission, find the biggest source of draw calls (likely scenery dressing) and cut it (MultiMesh or merged meshes) without changing the look. First slice only; log the rest under Found. Done 2026-12-04: the biggest source was the sun's 4-split shadow maps; one shadow map cut the scenery from 519 to 315 draw calls. Next slices are under Found.
- [x] The Gap's leftover info panel (top left) duplicates the Mission HUD: hide it unless debug controls are on. (User approved 2026-12-01.) Done 2026-12-05.
- [x] Build the equipment-set defensive effects as specified in docs/superpowers/specs/2026-10-06-equipment-set-defensive-effects-design.md (user approved as written 2026-12-01): Troll@2 on_kill_heal, Brute@4 on_hurt_shield, Reinforced@2 low_hp_state, plus the Hero get_current_hp/apply_heal/absorb layer. Split into runs: hero layer first, then one set effect per run. Done 2026-12-05: already built (2026-10-06, reviewed 2026-11-03): Hero get_current_hp/apply_heal/shield layer, Troll@2 Troll Blood, Brute@4 Iron Hide, Reinforced@2 Last Stand all ship with the spec's values; equipment and HUD set-effect tests green.

## Found

- Draw calls, slice 2: the_foothills scenery is at 315 draw calls (budget 200). What's left: the shadow pass still costs ~167 (each prop is drawn again into the shadow map), the painted trees ~86 (each tree is 4-5 separate meshes; merge each tree into one mesh, or MultiMesh trunks and leaf blobs), rocks ~56 and debris ~42 (one node per kit rock; group them per kit mesh into MultiMeshes). Done 2026-12-05: kit rocks, debris and bank stones are batched into MultiMeshes (`_batch_kit_props`), 285 -> 241 on a 20x12 foothills grid. Done 2026-12-05 (run 2): each painted tree and pine is merged into one mesh with its gradients baked into vertex colours (`_merge_painted_parts`), 287 -> 187 on the 20x12 driver grid with 20 trees. Done 2026-12-05 (run 3): ruin rubble blocks are batched too (lane edges were already MultiMeshes). Spires and ruin columns can't be batched: they are stretched hard on one axis, and MultiMesh instances don't get the inverse-transpose normal fix, so their texture blend and shading visibly change (seen live). Still open: turning off shadow casting on small props (debris, bank stones) would cut the shadow pass (note 2026-12-05: now that they are batched, each batch is one shadow draw, so this saves only a few calls; low priority). Kit rocks (stretched up to 1.5x) also shade a few levels differently when batched (up to ~25/255 at rock edges, not visible to the eye); leave them unless it shows. Measured with a throwaway driver that hides each node group in turn and reads RENDER_TOTAL_DRAW_CALLS_IN_FRAME.
- Tarot Deck pool: the card order changed between two launches on the same save (first row began "Final Judgement, World's Weight" in one run, "World's Weight, Final Judgement" in the next). `_rebuild_card_pool()` sorts the StringName ids with `Array.sort()`; check whether that compares names or interned pointers, and sort by `String(id)` (or display name) so the grid keeps a stable order. Done 2026-12-05: confirmed, StringName `sort()` compares interned pointers; new `IdSort.by_name()` sorts by text, used by the Tarot pool, the Forge's recipe/rune/upgrade lists, the Inventory tower list and the set-bonus lines.

## Needs user

## Roadmap

## Decisions

- 2026-12-01: 2D tower/hero/monster fallbacks stay until the 3D path has shipped one release. Don't retire them.
