# Auto-improve log

One entry per `game-improver` run, newest last.

## 2026-12-02 18:35 done — Aurora stag as a rigged 3D model (Menagerie 3D, slice a)
- Item: Queue #1 "Menagerie creatures in 3D", slice (a) aurora_stag
- Change: new tools/asset-pipeline/blender/menagerie_model.py (stag spec on top of bestiary.py: slender cream body, brown saddle, glowing cyan/violet crystal antlers, high-stepping walk; writes to the checkout it lives in). Ran headless Blender 5.1 and exported assets/art/units3d/aurora_stag.glb (+ baked lit texture) and assets/source/3d/units/rigged/aurora_stag.glb. New test tests/unit/menagerie/creature_model_3d_test.gd.
- Proof: looked at the Blender still and the walk frames (outlined like the other monsters). creature_model_3d_test: 2/2 passed. Live: the stag in UnitViewport3D (marching and turning) shows its baked paint, glowing antlers and walk pose, with no errors. Saves untouched (no game screen loaded).
- Commit: see branch head
- Follow-ups: none new. Slices left: (b) the other four species, (c) Menagerie screen, (d) town roaming. Note: this worktree had no addons/gdUnit4/bin (bin/ is gitignored); I copied it from G:/TDef so the tests could run. The copy stays untracked.

## 2026-12-04 00:10 done — Duskfang fox as a rigged 3D model (Menagerie 3D, slice b, 1 of 4)
- Item: Queue #1 "Menagerie creatures in 3D", slice (b), duskfang_fox
- Change: added a fox spec to tools/asset-pipeline/blender/menagerie_model.py. It is a low, lean fox in slate-violet fur with a mauve back, cream chest, cheeks and tail tip, dark socks, tall ears, glowing amber eyes, small fangs, a big brush tail on two bones, and a light trotting walk. Built it with headless Blender 5.1, which exported assets/art/units3d/duskfang_fox.glb (plus its baked texture) and assets/source/3d/units/rigged/duskfang_fox.glb. Added a fox load test to tests/unit/menagerie/creature_model_3d_test.gd.
- Proof: I looked at the Blender still and a walk frame: the colours match the old 2D art. creature_model_3d_test passed 3 of 3. Live check: the fox in UnitViewport3D, both marching and in turntable mode, showed its paint, eyes and walk pose with no errors. The turntable view crops a long four-legged animal because it is framed by height only; that crop also applies to the stag, and slice (c) will need to handle it. The saves folder was backed up, compared (identical) and restored.
- Commit: see branch head
- Follow-ups: none new. Slices left: (b) emberwing_moth, glimmer_hare, mossback_toad; (c) the Menagerie screen (frame creatures to their width, as march mode does); (d) creatures roaming in town.

## 2026-12-04 00:20 done — Glimmer hare as a rigged 3D model (Menagerie 3D, slice b, 2 of 4)
- Item: Queue #1 "Menagerie creatures in 3D", slice (b), glimmer_hare
- Change: added a hare spec to tools/asset-pipeline/blender/menagerie_model.py: a small crouched fawn hare with a round haunch, long hind feet, tall ears (peach inside, dark tips), a grey-brown back, cream chest, muzzle and cotton tail, dark eyes with golden glints, glowing glints along the back, and a hop where both front legs move together and both hind legs push. Built it with headless Blender 5.1, which exported assets/art/units3d/glimmer_hare.glb (plus its baked texture) and assets/source/3d/units/rigged/glimmer_hare.glb. Added a hare load test to tests/unit/menagerie/creature_model_3d_test.gd.
- Proof: I looked at the Blender still and a hop frame; they match the old 2D art's colours and shape. creature_model_3d_test passed 4 of 4. Live check: the hare in UnitViewport3D, in both march and turntable mode, showed its paint, eye glints and pose with no errors. Because it is compact, the turntable view does not crop it. The saves folder was backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none new. Slices left: (b) emberwing_moth, mossback_toad; (c) the Menagerie screen; (d) creatures roaming in town.

## 2026-12-04 00:35 done — Mossback toad as a rigged 3D model (Menagerie 3D, slice b, 3 of 4)
- Item: Queue #1 "Menagerie creatures in 3D", slice (b), mossback_toad
- Change: added a toad spec to tools/asset-pipeline/blender/menagerie_model.py. It is a squat, wide toad: warm brown warty skin, a tan throat and belly, a dark mouth line, big golden eyes on top of the head, folded hind legs, and three splayed toes on each foot. Its back is crusted with olive moss clumps, pale lichen and short sprouts. It hops in short squats. Built it with headless Blender 5.1, which exported assets/art/units3d/mossback_toad.glb (plus its baked texture) and assets/source/3d/units/rigged/mossback_toad.glb. Added a toad load test to tests/unit/menagerie/creature_model_3d_test.gd.
- Proof: I looked at the Blender still three times while tuning. The first pass stood too tall and had a floating brow cap; the second pass had spiky sprouts. The final still and a hop frame match the old 2D art. creature_model_3d_test passed 5 of 5. Live check: in UnitViewport3D's march mode the toad shows its paint, eyes and pose with no errors. The turntable view crops it heavily: it is framed by height only, and the toad is wide and flat. That is the same issue already noted for slice (c). The saves folder was backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none new. Slices left: (b) emberwing_moth; (c) the Menagerie screen, which must frame creatures to their width (the toad needs this most); (d) creatures roaming in town.

## 2026-12-04 00:50 done — Emberwing moth as a rigged 3D model (Menagerie 3D, slice b, 4 of 4)
- Item: Queue #1 "Menagerie creatures in 3D", slice (b), emberwing_moth. This was the last species, so slice (b) is done.
- Change: added a moth spec to tools/asset-pipeline/blender/menagerie_model.py. It is built like the ashwing moth in bestiary.py: it hovers 0.5 m up and flaps its wings as it walks. Its long, pointed forewings and round hindwings are orange inside a dark brown border. Each wing has a dark eye-spot with a glowing ember centre, and each forewing has a glowing streak near its root. It has a golden collar, gold bands on its abdomen, feathered antennae, big dark eyes and dangling legs. Built it with headless Blender 5.1, which exported assets/art/units3d/emberwing_moth.glb (plus its baked texture) and assets/source/3d/units/rigged/emberwing_moth.glb. Added a moth load test to tests/unit/menagerie/creature_model_3d_test.gd.
- Proof: I looked at the Blender still and a flap frame; the colours match the old 2D art. creature_model_3d_test passed 6 of 6. Live check: UnitViewport3D in march mode showed the moth's paint, eye-spots and wings with no errors. The turntable view crops it, because it is framed by height only; this is the same issue already noted for slice (c). The saves folder was backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none new. Slices left: (c) the Menagerie screen, which must frame creatures to their width; (d) creatures roaming in town.

## 2026-12-04 01:10 done — Menagerie screen shows the selected creature in 3D (Menagerie 3D, slice c)
- Item: Queue #1 "Menagerie creatures in 3D", slice (c): show each creature's 3D figure in the Menagerie screen.
- Change: the Menagerie detail panel now opens with a 220 px tall 3D figure of the selected creature, turning slowly (src/gameplay/ui/menagerie_screen/menagerie_screen.gd). The figure hides when nothing is selected or the species has no model. Changing the selection to the same species keeps the turn going instead of restarting it. UnitViewport3D (src/presentation/unit3d/unit_viewport_3d.gd) got a `fit_turn_width` option: a turning figure is then framed to the full circle it sweeps and to the camera tilt, so long or wide creatures never leave the frame. The new `turn_radius()` helper measures that circle. The viewport also re-frames itself when a container resizes it, because layout sets the real size late. Hero and tower viewports are unchanged: the new option is off by default.
- Proof: tests/unit/menagerie 64/64 passed, tests/integration/menagerie-screen 16/16 passed (3 new: figure shown on focus, hidden with no focus or no model, a wide toad framed for its full turn), and the Mission Select intel-roster-3d test 2/2 passed. turn_radius has its own unit test. Live check: Menagerie screen with a toad, stag, moth and fox. In the first screenshots the toad's moss and the moth's upper wing were cut off at the top, because the framing ignored the camera tilt. After the fix, all four sit fully inside the frame with their paint and glow showing. No errors in the output. Saves were backed up, compared (identical) and restored.
- Commit: see branch head
- Follow-ups: none new. Slice left: (d) creatures roaming near the Menagerie building in town.

## 2026-12-04 01:40 done — Habitat creatures roam near the Menagerie in town (Menagerie 3D, slice d)
- Item: Queue #1 "Menagerie creatures in 3D", slice (d). This was the last slice, so the item is now ticked.
- Change: new src/presentation/hd2d/town_creature_roamer.gd (TownCreatureRoamer). Each creature living in the habitat (up to 4) now shows as its 3D model in the town and wanders between random cells within 3 cells of the Menagerie, pausing 2-6 s between walks. It reuses TownHeroWalker's cell rules and route finder, so creatures never stand behind a building's art, and it keeps to the part of the area that connects to the Menagerie. Creatures are drawn at 0.8× the hero's town scale and walk slower than the hero. Hd2dTownBackdrop creates the roamer next to the hero walker. diorama.gd passes it the habitat species and refreshes it when a creature is lured, bred, sacrificed or moves to or from a breeding pen.
- Proof: new tests/unit/visual_presentation/town_creature_roamer_test.gd passed 7 of 7. It checks which species show, the cap, the roam area's radius and connection, model scale and parent, wandering inside the area, set_species, and set_blockers. The hero walker and town backdrop tests still pass (20 of 20 across the three files). Live check: the Sanctuary screen with a toad, stag, hare and fox added to the habitat in memory. After 6 s and 10 s all four models were standing or walking on the grass around the Menagerie, clear of the building art, with no errors in the output. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 02:05 done — Flying monsters seen from higher up in Mission Select's enemy roster
- Item: Queue "Ashwing Moth reads as a thin line in Mission Select's Enemy Forces roster"
- Change: UnitViewport3D (src/presentation/unit3d/unit_viewport_3d.gd) has a new `pitch_deg` setting for the camera angle (default 12°, the old fixed value) and a new constant, FLYER_PITCH_DEG = 40°. The march-mode framing now allows for the depth the tilted camera sees from above, so spread wings fit inside the frame. Mission Select (mission_select_screen.gd) gives flying monsters (`MonsterResource.is_flying()`) the 40° camera. Walkers, the hero and the Menagerie views keep the 12° camera.
- Proof: added a test, test_intel_roster_flyer_is_seen_from_higher_up_and_framed_whole: on The Ashfields the moth gets the 40° camera, walkers keep 12°, and the frame holds the wings. intel-roster-3d_test passed 3/3; tests/integration/menagerie-screen passed 16/16. Live check on The Ashfields: before, the moth was a thin line. In the roster screenshot it now shows both wings, with their eye-spots, from above. The six other monsters look unchanged. No errors. Saves backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 02:30 done — Town hero no longer walks under the bottom info bar
- Item: Queue "Town hero walks under the bottom info bar at the foot of the gate road"
- Change: the Sanctuary town's list of no-go areas for the strolling hero and the roaming creatures now includes the bottom info bar and the Launch Mission button, not just the buildings. Before, they only avoided buildings. Files: src/presentation/sanctuary_ui/diorama.gd (new `town_overlay_rects()`). The bar's size and position now come from named constants, so the bar and its no-go area can't drift apart.
- Proof: new test test_town_hero_blockers_cover_the_info_strip_and_launch_button in tests/integration/sanctuary-ui/diorama_test.gd. It checks that the no-go areas match where the real bar and button are drawn, and that no walkable cell puts the hero's feet under either one. diorama_test passed 17 of 17, and tests/unit/visual_presentation all passed. Live check on the real Sanctuary screen: the hero strolled for 30 s. At the foot of the gate road it stopped on the row above the bar, with the whole figure visible (screenshot). No errors. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 02:50 done — Drag or use the right stick to turn the Inventory 3D hero
- Item: Queue "Inventory 3D hero: let the player turn the figure by dragging with the mouse (and the right stick on gamepad)"
- Change: UnitViewport3D (src/presentation/unit3d/unit_viewport_3d.gd) gained `turn_by(degrees)`. It turns the figure and pauses the slow turntable for 3 s (RESUME_SPIN_DELAY_SEC), after which the spin carries on from wherever the player left it. An opt-in `stick_turn` setting lets the first gamepad's right stick turn the figure (180°/s at full tilt, 0.2 deadzone). The Inventory paperdoll (equipment_paperdoll.gd) turns this on for the hero. Its 3D portrait now catches the mouse: dragging with the left button turns the hero 0.6° per pixel, and the cursor shows a drag hand. The Menagerie and Mission Select views are unchanged: they don't catch the mouse and leave `stick_turn` off.
- Proof: added 3 tests to tests/integration/inventory-screen/paperdoll-hero-3d_test.gd: a drag turns the hero and pauses the spin, hovering without a button does nothing, and the spin comes back after the delay. tests/integration/inventory-screen passed 85 of 85; menagerie-screen passed 16 of 16; intel-roster-3d passed 3 of 3. Live check on the real Inventory screen: a 150 px drag turned the hero from 45° to 135° and the screenshot shows its back. It held still for 1 s, and 4 s later it was spinning again (165°). No errors. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none. The right stick was tested only in code; no gamepad was connected for the live check.

## 2026-12-04 05:20 done — Gamepad Right/Left steps through the tower builder's pieces in order
- Item: Queue "Gamepad focus in the Inventory tower builder: pressing Right from Top_round jumps to Top_stonemound"
- Change: src/gameplay/ui/inventory_screen/inventory_screen.gd. A new function, `_wire_tower_part_row_focus()`, gives each piece in the Tops, Shafts and Bases galleries fixed Left/Right neighbours: the previous and next piece in gallery order. Before, Godot picked the nearest button by screen position, and with the Tops row wrapping onto two lines, Right from Top_round jumped to Top_stonemound. The first piece has no Left neighbour and the last has no Right one, so focus can still leave the gallery the normal way.
- Proof: new test test_tower_part_gallery_right_steps_to_next_piece_in_row in tests/integration/inventory-screen/tower-preview-3d_test.gd. It checks the Right and Left neighbours of every piece in all three galleries. tests/integration/inventory-screen passed 86 of 86. A second test that sent a real ui_right press hung, because input events don't arrive in headless mode, so I removed it and checked real input live instead. Live check in a real window: on the Tower Component tab, eight ui_right presses from Top_round went round → square → octagon → hexplank → triangle → tiered → scalloped → stump → stonemound. The screenshot shows the focus ring on the 4th top. No errors. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none. Up/Down between the three galleries still use Godot's automatic choice; it was not reported as a problem.

## 2026-12-04 05:45 done — Inventory tower preview shows the picked Foundation's tier
- Item: Queue "Inventory tower preview always shows tier 1. Show the tier the selected blueprint actually has."
- Change: src/gameplay/ui/inventory_screen/inventory_screen.gd. A tower gets its tier from its Foundation, so the 3D preview now uses the tier of the Foundation picked on the Assemble tab. A new `preview_tier()` function returns that tier, or 1 when no Foundation is picked. The preview rebuilds when a Foundation is picked or unpicked, and after a tower is assembled. Before, the preview was always built at tier 1.
- Proof: 2 new tests in tests/integration/inventory-screen/tower-preview-3d_test.gd. With no Foundation picked, the preview is tier 1 and the tier 2 details are hidden. After picking a Reinforced Foundation (tier 2), the tier 2 details show and the tier 3 ones stay hidden. Unpicking it goes back to tier 1. tests/integration/inventory-screen passed 88 of 88. Live check on the real Inventory screen with the octagon pieces: the tier 1 screenshot shows the plain tower. After a Reinforced Foundation was picked, the screenshot shows the tier 2 body, with a dark plinth, gold trim and bolts on the crown. No errors. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 06:05 done — Ascendant Blade crafts from shards split across several bag stacks (regression test)
- Item: Queue "Ascension shards stack to 99 per bag slot but the Blade upgrade needs 300: crafting should count shards across all stacks"
- Change: no game code changed, because this already works. Since commit c5ea29dc, shards stack to 999 per slot. The Forge's cost check (`Inventory.has_items_by_material_id`), its "have/need" readout (`EquipmentForge.spendable_amount`), the craft itself (`consume_by_material_id`) and the resource header all add up every shard stack. One risk was left: an old save can still hold shards in 99-size stacks, and nothing tested that case. I added test_ascension_blade_crafts_from_shards_split_across_stacks to tests/integration/ascension/ascension_rewards_integration_test.gd. It loads 303 shards from a save as stacks of 99 + 99 + 99 + 6, checks that the Blade can be crafted, crafts it, and checks that exactly 300 shards were taken (3 left) and the Ascendant Blade is in the bag.
- Proof: tests/integration/ascension passed 17 of 17 and tests/unit/ascension passed 10 of 10. No live check, because nothing on screen changed.
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 06:30 done — Rune slot cap already holds for items below their base (regression test)
- Item: Queue "Rune slots: an item rolled with fewer slots than its slot base can be topped up past the +2 cap"
- Change: no game code changed, because the bug isn't real. extra = count - base reads 0 while an item is below its base, so the Forge's first purchases only fill it up to the base. The extra count then climbs 1, 2 and the cap stops it at base + 2. A fix that checks the total would block exactly the same purchases. I added a test, test_ascension_add_rune_slot_caps_total_for_an_item_below_its_base, to tests/integration/ascension/ascension_rewards_integration_test.gd. It gives an iron sword (base 2) 0 slots and lots of shards, buys slots until the Forge refuses, then checks the sword ends at 4 slots with no next shard or gold price.
- Proof: tests/integration/ascension passed 18 of 18. Before that, with a trial total-cap fix in place, tests/unit/ascension passed 10 of 10 and tests/integration/equipment-forge-screen 31 of 31. The new test also passes on the unchanged code, which confirms the cap already worked, so I dropped the trial fix. No live check, because nothing on screen changed.
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 07:00 done — Retry no longer keeps the previous attempt's towers
- Item: Queue "Launching a second mission from inside MissionScene was seen to keep the previous mission's tower visual"
- Change: the bug is real. Retry after a defeat starts the mission again inside the same mission scene. The grid was reset, but the tower system kept its list of placed towers, so the old towers stayed on screen and kept firing from spots the new grid no longer had. (Win → Sanctuary loads a fresh scene, so only Retry was affected.) Fix in src/core/tower/tower_system.gd: when a fresh grid is set up (a launch or a Retry), the new `clear_all_towers()` removes every placed tower without a refund and sends the usual "tower removed" signal for each. The Hero, Constellation, Mastery and the scene's visuals then drop them the same way as a sold tower. tests/integration/mission-scene/mission_scene_test.gd: a new test places a tower, retries, and checks that no towers or visuals are left. Maps are generated per launch now, so an older placement test that always used cell (1,1) was failing. Both tests now place on the first cell that accepts a tower.
- Proof: mission_scene_test failed before the fix (1 tower and 1 visual left after Retry) and passes 10 of 10 after it. Also green: tests/unit/tower 176/176, integration/mission-select 22/22, integration/resource_economy 25/25, unit/pathfinding 34/34, integration/core 17/17, unit/constellation 18/18, integration/hero 65/65. Live check on The Gap (3D scenery): I placed 3 towers, forced a defeat, then pressed Retry. Before Retry, the screenshot shows the 3 towers along the top edge; after it, the board is empty. No errors in the output. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none.

## 2026-12-04 07:20 done — TD-test-009 confirmed fixed (hero damage tests no longer depend on test order)
- Item: Queue "TD-test-009: hero_damage_chain tests error only when run after certain other suites"
- Change: no code changed. This was already fixed on 2026-10-11: the suite's after_test() left a freed node in a member variable (`_ds`), and gdUnit4's orphan check tripped over it. after_test() now clears `_ds` and `_mm`. The tech-debt register marks it fixed; only the backlog line was out of date. Ticked it in production/auto-improve/backlog.md.
- Proof: ran the exact old repro, tests/unit/visual_presentation followed by tests/integration/hero/hero_damage_chain_test.gd: 143 cases, 0 errors, 0 failures, 0 orphans. Also ran tests/integration/mission-scene, tests/unit/monster, then tests/integration/hero: 311 cases, 0 errors, 0 failures, 0 orphans, all 3 hero damage chain tests passed. The only output inside the suite is an expected "no art authored for chain_elite" warning (a test-only monster). No live check: nothing on screen changed.
- Commit: see branch head
- Follow-ups: the next Queue item (TD-ui-003, unthemed main-menu dialogs) also looks fixed already, per the tech-debt register (2026-10-11). I added a note to it so the next run checks it live before ticking.

## 2026-12-04 07:35 done — Main-menu dialogs are already themed (TD-ui-003 confirmed fixed)
- Item: Queue "Main-menu modal dialogs are still unthemed (TD-ui-003)"
- Change: no game code changed. The fix from 2026-10-11 (`_style_overlay_controls()` in src/scenes/main_menu.gd) still works. I ticked the item in production/auto-improve/backlog.md.
- Proof: I opened each of the 5 dialogs in a real window on the real main menu and took a screenshot of each: Settings, Load Game, overwrite confirm, interrupted-mission recovery and the save warning. Every dialog sits on a framed dark card with a gold border, over the dimmed menu art. Text is parchment-coloured and buttons use the game's skin. The go-ahead buttons (Yes, Load Last Sanctuary Save, OK) are filled amber, and the slider fills are gold. No errors in the output. Saves were backed up and compared (identical). No tests were run, because no code changed.
- Commit: see branch head
- Follow-ups: none. One small thing I saw: the save-warning card is much wider than its one-line message. It still looks fine, so I didn't log it.

## 2026-12-04 08:00 done — Mission scenery uses one shadow map, not four (~200 fewer draw calls)
- Item: Queue "Draw calls on the_foothills are ~850-950 against a budget of 200" (first slice)
- Change: src/presentation/hd2d/hd2d_scenery.gd. The scenery's sun now uses a single shadow map (`SHADOW_ORTHOGONAL`) instead of Godot's default 4 depth splits. The camera is orthographic and the whole map sits at about the same depth, so the 4 splits added no detail. They only made the GPU draw every prop into 3 extra shadow maps. This applies to every mission and the Sanctuary town, since they all share this scenery code.
- Proof: I measured with a throwaway driver. It builds the_foothills scenery in a real window, reads the frame's draw-call count, then hides each group of nodes in turn to see what each one costs. Before: 519 draw calls, and the sun's shadows alone cost 371. After: 315 draw calls, with shadows at 167. The before and after screenshots look the same: same shadows under the trees, rocks and ruins, and no artifacts. No errors in the output. (The scenery count is lower than the old ~850-950 figure, which included towers, units and HUD.) New test: test_sun_uses_a_single_orthogonal_shadow_map in tests/unit/visual_presentation/hd2d_scenery_test.gd. tests/unit/visual_presentation passed 141 of 141. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: added "Draw calls, slice 2" to Found. What's left: the shadow pass (~167), painted trees (~86, 4-5 meshes each), rocks (~56) and debris (~42). These can be cut by merging meshes, using MultiMeshes, or turning off shadows on small props.

## 2026-12-05 05:15 done — The Gap's old info panel is hidden unless debug controls are on
- Item: Queue "The Gap's leftover info panel (top left) duplicates the Mission HUD: hide it unless debug controls are on."
- Change: src/gameplay/missions/the_gap/the_gap.gd. The old scaffolding panel (HUD/Panel: phase, wave, timer, controls help) now shows only when `debug_controls_enabled` is on. That setting is off by default, so players no longer see it. The Mission HUD already shows the same phase, wave and timer on the right. Nothing was deleted: developers who turn debug controls on still get the panel and the K-key help.
- Proof: 2 new tests in tests/integration/mission_scene/mission_scene_the_gap_test.gd: the panel is hidden by default, and it shows when debug controls are on. My first version made the hero auto-attack test fail. The cause was that my new tests ended before the scene's 1 s auto-launch, so a half-launched mission carried into the next test. Both new tests now wait for the launch to finish. tests/integration/mission_scene passed 18 of 18 twice in a row (The Gap suite); the other suite in the folder passed 3 of 3. Live check: I loaded The Gap in a real window. The output printed "panel visible: false" and had no errors. The screenshot shows only the tower build panel at the top left, with the Mission HUD (Scouting, wave, 59.0s timer) on the right. Saves were backed up and compared (identical).
- Commit: see branch head
- Follow-ups: none.

## 2026-12-05 05:40 done — Equipment-set defensive effects are already built (confirmed, ticked)
- Item: Queue "Build the equipment-set defensive effects as specified in docs/superpowers/specs/2026-10-06-equipment-set-defensive-effects-design.md"
- Change: no game code changed. The spec's own header says it was built on 2026-10-06 and reviewed on 2026-11-03, and the code confirms it. src/core/hero/hero.gd has `get_current_hp()`, `apply_heal()` and the shield layer (`set_shield`, `clear_all_shields`, `get_total_shield`). src/core/equipment/set_effect_controller.gd handles `on_kill_heal`, `on_hurt_shield` and `low_hp_state`. The set data matches the spec's §4 values: Troll@2 Troll Blood (heal_fraction 0.015), Brute@4 Iron Hide (shield 0.08, 4 s, 8 s cooldown) and Reinforced@2 Last Stand (below 30% HP: +50% armor, +20% physical attack). I ticked the item in production/auto-improve/backlog.md.
- Proof: tests/unit/equipment and tests/integration/mission-hud/set-effect-indicator_test.gd passed 123 of 123 (0 errors, 0 orphans). That includes set_defensive_effects_test.gd at 21 of 21, which covers the spec's acceptance criteria 1-9. No live check, because nothing on screen changed.
- Commit: see branch head
- Follow-ups: none. The Queue is now empty, so the next run will pick from Found (draw calls, slice 2) or its own finding.
