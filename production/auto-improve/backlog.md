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

- [x] Mission HUD, spawn end (1): keep the hero on the grid. Clamp its walk target to grid cells so it never walks out onto the off-grid lane entrance under the top-left build panel. (User approved 2026-12-06.) Done 2026-12-06: the hero moves with WASD/stick (there is no click-to-walk target), so its position is clamped after each move to the grid rect inset by its collision radius (`Hero.clamp_to_grid`, `Grid.get_world_rect`).
- [x] Mission HUD, spawn end (2): anchor the Wave N report panel on the right, under the Next Wave card, so it no longer covers the spawn end and the towers built there. (User approved 2026-12-06.) Done 2026-12-06: Sell/Ready fill the space below the Next Wave card, so the panel stacks directly above it in the right-hand column, right-aligned with the side cards and never above the status column (`WaveReport.layout_panel`, `PlanningCluster.NEXT_WAVE_CARD_GROUP`).

Batch added 2026-12-06 (user approved, in this order). Several may already exist in some form: check first; if one does, improve what's there or tick it with a note.

- [x] Impact pass: hit stop on heavy hits and kills, screen shake scaled by damage, small knockback, damage numbers that pop with a bounce. Unify the existing shake and hit-stop code; respect Reduce Motion. Slices: (1) one ImpactFeedback owner for shake + hit stop, wired to heavy hits, elite/boss kills and the Hero's big hits; (2) damage numbers pop with a bounce (bigger for crits); (3) small visual knockback on heavy hits. Done: (1) 2026-12-06; (2) 2026-12-06; (3) 2026-12-06 (`MonsterInstance.play_knockback`: a heavy hit, by ImpactFeedback's definition, shoves the sprite or 3D model 8-14 world units back against the way the monster last walked in 0.06 s and eases it back over 0.2 s; elites 60 %, bosses 30 %; the path position never moves; Reduce Motion skips it) (`DamageNumberPop`: springs in from 0.3x, overshoots to 1.35x and settles at 1x; crits 2.1x -> 1.5x and rise 38 px instead of 26; 18 px text with a dark outline; Reduce Motion skips the overshoot). Design note: trauma-based shake (offset = 16 x trauma^2 x simplex noise, decays 1.6/s); a monster hit counts as heavy at >= 25% of its max HP or on a crit (trauma 0.25-0.45, +0.1 crit, 0.03 s stop, at most one stop per 0.25 s); standard kills don't shake (too frequent), elite kills 0.45 / 0.06 s, boss kills 0.9 / 0.18 s; Hero big hits 0.4 / 0.04 s. Hit stop drops Engine.time_scale to 5% of the GameSpeed setting and restores it on real time. Reduce Motion skips the shake, keeps the hit stop.
- [x] Elite affixes: any regular monster can roll Shielded, Hasted, Splitting (two smaller ones on death) or Vampiric (heals when it hits the hero), with a visible aura and name tag. Later waves roll more. Already built before this batch: every wave-spawned ELITE rolls Swift (= Hasted), Fortified, Regenerating or Vengeful, each with its own ground ring, and pays 1.5x XP/drops (design/quick-specs/elite-affixes-2026-11-04.md). Slices: (1) Shielded affix + name tag for affixed elites; (2) Splitting affix (two smaller copies on death, reusing the split-child path); (3) Vampiric affix (heals a share of the damage it deals to the Hero); (4) regular monsters roll too, with a chance that grows with the wave number (check XP/drops with tools/balance/progression_sim.py, since affixed kills pay 1.5x). Done: (1) 2026-12-06, (2) 2026-12-06, (3) 2026-12-06, (4) 2026-12-06. Regular-roll design note: standard monsters roll from wave 3 at +4% per wave, capped at 25% (wave 9+); pool minus Vampiric (they never hit the Hero); natural splitters never roll Splitting; the sim now models affix rewards (standards add ~1.2% XP). Vampiric design note: each landed hit on the Hero heals 15% of its max HP (not a share of the hit, so it keeps pace with difficulty HP scaling; about one hit's worth on a Forest Troll); crimson fanged ring, crimson drops spiral into the body on each drain. Splitting design note: 2 copies at 30% max HP each, 0.7 scale with a spring-in pop, brood never re-splits and each pays x0.25 (internal `splitling` affix); pink ring cracked in two. Shielded design note: Shielded = a one-time ward of 35% max HP that soaks direct hits first; DoTs bypass it (the counter); blue bubble whose bright arc shrinks with the ward, bursting outward on break. Name tag "<Affix> <name>" in the affix colour.
- [x] Wave start: a spawn portal opens, a "Wave N" banner and horn play, and the first monsters step out of the portal. Already built: the "Wave N / of M" banner (`WaveCallout`) and a wave_started sound (a jingle, `wave_started.wav`). Slices: (1) spawn portal on each spawn cell that opens with the wave, flares as each monster steps out (springs in from 30% size) and closes when the wave ends; (2) a war-horn sound for wave start, synthesized procedurally, replacing the jingle cue. Done: (1) 2026-12-07, (2) 2026-12-07 (`tools/audio/synth_war_horn.py`: two blasts G2 0.42 s then C3 1.55 s, additive brass that brightens with loudness, detuned 2nd horn + sub-octave, lip scoop, breath, synthetic hall; 2.87 s, loudness-matched to the old jingle). Design note: `SpawnPortal` is a flattened violet ground rift (r 40, squash 0.45) with three swirl arms (0.35 turns/s, still under Reduce Motion) and rising motes; opens 0.45 s with overshoot, closes 0.35 s, snaps shut on launch/Retry; owned by MonsterManager, one per `Grid.get_spawn_cells()` cell.
- [x] Boons between waves: after each wave pick 1 of 3 mission-long boons (e.g. +20% fire tower range, kills drop extra gold). Separate from Tarot. Spec: design/quick-specs/wave-boons-2026-12-07.md. Slices: (1) MissionBoons + six global boons (tower damage/attack speed/range/crit, Bounty gold per kill, War Chest gold now) + 3-card pick panel; (2) family/element boons (e.g. fire towers +1 range) and hero boons; (3) rarity tiers, one reroll per mission, active-boons strip on the HUD. Done: (1) 2026-12-07; (2) 2026-12-07 (Honed Edges, Elemental Surge, Heroic Might, Fleet Foot); (3) 2026-12-07 (Common/Rare/Epic 70/24/6 at x1/x1.5/x2, Eagle Eye and Bounty always Common, one free reroll, ActiveBoonsStrip chips). Design note: offers after every wave but the last, unpicked offers queue (nothing lost), reset on launch/Retry, not saved; gold boons checked with the sim (+8% Sanctuary gold banked over 40 missions at most, gold still paces the Forge).
- [x] Boss phases: Goblin Warlord and Rift Sentinel get a second phase at 50% HP (new attack or summon) with a roar, screen flash and phase banner. Done 2026-12-07: an earlier run built it but never committed or logged it; this run found it in the worktree, verified it (tests + live) and committed it. Design note: phase 2 once at 50% HP; Warlord summons 4 Goblin Runners, x1.3 speed, x0.6 attack interval ("War Cry"); Sentinel summons 3 Rift Hounds, x1.25 speed, x0.65 interval ("Rift Surge"); summons pay x0.5 rewards; body swells 15% with a jagged red ring, red screen wash, "<Boss> Enrages!" banner, synthesized roar (tools/audio/synth_boss_roar.py), shake 0.6-ish + hit stop.
- [x] New monster roles, one per run: Burrower (tunnels under part of the lane, untargetable there), Saboteur (disables the nearest tower for a few seconds), Shield-bearer (protects the monsters behind it). Done: (1) Burrower 2026-12-07 (Goblin Sapper). Design note: burrow cycle 3 s surface / 2.2 s underground at x1.5 speed (average speed = runner 1.6), runner HP 80 and drops; underground it is untargetable (towers, Hero auto-attack, chain jumps) and direct hits miss, DoTs keep ticking (the counter: burn or poison it before it digs); a surface stun holds the dig timer. Replaces the 3 runners in Foothills wave 6. (2) Saboteur 2026-12-07 (Goblin Saboteur). Design note: every 7 s (also the delay before the first throw) it throws a jinx bomb at the nearest tower within 2 cells that isn't already jammed; that tower skips its attacks for 3.5 s (attack timer held, cleared at wave end). No tower in reach: it looks again every 0.5 s. A stun holds the timer; runner HP 80 and drops, speed 1.3 (slower than the runner, so it spends longer under fire). Counter: kill it before it reaches your towers, or spread them out. Replaces the 3 runners in Hollow wave 5 (escorting bog lurkers). (3) Shield-bearer 2026-12-07 (Goblin Shieldbearer). Design note: ground monsters within 1.5 cells (WorldRange circle, ~2.3 cells of lane) that still have further to walk than a live, unstunned, surfaced bearer take 50% less tower damage; Hero hits and DoTs ignore it, flyers aren't covered, guards never stack, the bearer never guards itself. Guarded monsters show a blue kite-shield status pip. Bearer: 150 HP, armor 20, speed 0.9 (brute pace, so its escort stays behind it), goblin drops. Counter: kill or stun the bearer first, or use the Hero and burn/poison. Leads Twinpass wave 2 with the two brutes 0.8 s behind it (wave was 2 brutes + 4 runners, now bearer + 2 brutes + 3 runners). Later: sappers, saboteurs and shieldbearers on more maps.
- [x] Tower targeting modes: First, Last, Strongest, Closest, set from the tower card. Done 2026-12-07: there was no in-mission tower selection at all (Sell never appeared). Clicking a placed tower with no blueprint armed now selects it (`MissionScene.inspect_tower_at`, height-aware, `tower_inspected` event); Sell and a new "Target: <mode>" button show between waves. The button cycles First, Last, Strongest, Weakest, Closest, plus the blueprint's own Scatter/Oldest where it has one (`TowerSystem.cycle_targeting_mode`, new FURTHEST_FROM_GOAL and CLOSEST_TO_TOWER finders). Design call: Weakest is in the cycle because 7 blueprints ship with it; the change stays on the mission copy of the Focus.
- [x] Two new hero skills (e.g. a dash-strike and a placeable ward) with their combo entries. Done 2026-12-08: Dash Strike (physical opener, cd 5 s, x1.0, stun 0.5 s) lunges up to 4 cells at the priority target (stops half a cell short; follows the walk input when nothing is in range) and strikes every monster within 1 cell of the line. Warding Stone (support opener, cd 12 s, arcane x0.5) plants a rune stone that strikes everything within 2 cells at once and every 1.5 s for 6 s (5 pulses), slowing 25% for 1 s. New `dash`/`ward` deliveries on HeroSkillEffectResource, HeroDashTrail/HeroWardEffect VFX, tooltip lines. Design call on "combo entries": Ultimates are derived from the 4 slots' category profile (ADR-0030), not the legacy combo table, so both skills join the Physical/Support profiles automatically and each category now offers 3 openers in the skill tree.
- [x] Mission events: an occasional supply cache for the hero to grab; an ambush group from a second entry point, announced first. Slices: (1) supply caches, done 2026-12-08; (2) ambush group, done 2026-12-08 (design note below): announced a few seconds ahead (toast + a marker at a second entry on the map edge), then a small pack spawns there and paths to the gate. Design note for (1): from wave 2 each wave start rolls 40% (guaranteed after 2 misses, one cache out at a time). The crate lands on an open, flat, dry build cell 3-7 cells from the hero (fallbacks: any open cell 3+ away, then any open cell). It lasts 20 s and opens when the hero comes within 0.7 cell. It pays 10 + 2 x wave gold (`resources_changed`, source `supply_cache`) and heals 20% max HP, capped at the HP missing. `SupplyCaches` (src/core/mission_events/) and `SupplyCacheVisual`. Balance: upper bound (every cache grabbed, ~3.6 per mission, ~70 gold) modelled as `--tower-gold 55` in progression_sim: Sanctuary gold banked ~+20% per mission, gold spent by mission 30 5,040 -> 6,080; XP unchanged. Design note for (2): from wave 3 each wave start rolls 30% (guaranteed after 3 misses, one at a time). 4 s in, it is announced (toast, war-drum cue, a red "!" marker with a countdown ring at a treeline entry and chevrons to the lane); 5 s later a pack of 3 (+1 per 4 waves after wave 3, max 5) of the wave's own regular ground monster steps out 0.45 s apart. The entry is found by a BFS over open ground (build cell, flat, dry, no tower) from the lane cells 30-60 % of the way along to the nearest cell beside the map's BLOCKED frame (or the grid boundary), at least 2 steps out and 4 cells from spawn and gate; a boxed-in lane means no ambush. Pack kills pay half XP/drops (like boss summons): ~2.4 ambushes x 3 per 8-wave mission at half pay is ~+10 % standard-kill rewards (progression_sim --drop-mult 1.1: purchases/gear +0-1 at most checkpoints). `AmbushGroups`, `AmbushWarningVisual`, `MonsterManager.spawn_on_route`.
Readability batch added 2026-12-08 (user approved, from the follow-ups of the 2026-12-07 runs). Check each at the default mission zoom in a real window.

- [x] Burrow mound reads too small at the default zoom: make the Goblin Sapper's travelling dirt mound bigger and clearer, so a burrowed monster is obvious. Done 2026-12-09: the mound is now 1.05x the sprite half-width with a 20 px floor (was 0.62x), a taller dome with a dark rim, two highlights, a 5-patch furrow of churned dirt trailing behind along its heading, a tremor ring pulsing out every 0.7 s (off under Reduce Motion), bigger crumbs and a bigger dig/emerge clod spray (`MonsterInstance.burrow_mound_radius`, `_draw_burrow`).
- [x] Saboteur jam effect reads too small at the default zoom: make a jammed tower obvious at a glance (bigger smoke and jammed-cog icon, maybe a tint on the crown). Done 2026-12-09: the whole tower takes a smoky violet wash while jammed (`TowerModel3D.set_jammed` overlay, which a hit flash hands back to; 2D fallback modulate; counted holds in `TowerInstance.set_jammed`). The smoke cloud is about 1.5x bigger (9 puffs, ring 22 px) with 5 longer sparks. The jam icon is a 19 px badge (was 11.5) with a thick red slash and a red arc that runs down with the jam, and it bobs. A jinx-green ring pulses at the tower's foot. The crown height comes from the 3D tower's on-screen height (`SabotageEffect.crown_y_for`). Reduce Motion: no pulse or bob.
- [x] Shield-bearer guard reads only as small pips: show it on the map too, e.g. a shield-wall arc in front of the bearer or faint link lines to the monsters it guards, so "kill the bearer first" is clear. Done 2026-12-09: both. The bearer draws a curved pale-blue shield wall in front of it along its heading: bright and gently pulsing while it guards someone, faint with no one behind it, dim and split in the middle while stunned, gone while buried or dead. Each guarded monster draws a dashed link back to the bearer that shields it (`MonsterEntity.guard_source`/`guarding_count`, `MonsterManager._sync_guard_visuals`, `MonsterInstance.set_guard_wall`/`set_guard_link`).
- [x] The selected tower has no highlight: give the tower picked by a click (Sell / Target buttons) a visible selection ring or outline, cleared when the selection clears. Done 2026-12-09: a gold ground ring (squashed, soft gold fill, dark outline) at the tower's foot springs in from 60 % with four bright ticks turning slowly round it, and a gold chevron bobs over the crown (`TowerSelectionRing`, `TowerInstance.set_selected`, driven by MissionScene on `tower_inspected`). It clears on a click elsewhere (-1), when another tower is picked, and when the tower is sold or removed. Reduce Motion: no spring, spin or bob.
- [x] Mission events off in The Gap: no supply caches and no ambush packs in the first mission (the_gap), so a brand-new player gets a calm first run. All other maps keep them. (User approved 2026-12-08.) Done 2026-12-09: `MissionEntry.mission_events` (default true) is false in `the_gap_entry.tres`; `SupplyCaches` and `AmbushGroups` read it on `mission_launched` and never roll while it is off.

- [x] Attack effects per weapon type: muzzle flashes, projectile trails and impact bursts that differ for arrow, cannon, magic and siege towers. Done 2026-12-09: an earlier run (2026-12-08) left the work uncommitted; this run verified it, enlarged the bursts ~1.5x to read at the default zoom and committed it. Design note: `AttackStyle.resolve` sorts every shot into four looks. Any elemental weapon is magic, any other tier-4 weapon is siege, and the archer family or a ranged weapon is an arrow; every other physical weapon is cannon. Arrows are a shaft with a steel tip that barely arcs (lob 6), with a twang flash and splinters. Cannon is an iron ball on a lob-30 arc, with a smoke-ring blast cone and dust plus grit. Magic is an element-coloured orb, with a rune ring that opens at the crown and a flare with sparks. Siege is a big ball on a lob-55 arc, with a heavy blast, a shockwave ring and 9 debris chunks. Shots leave the crown (70 % of the tower's upper bounds). A homing shot whose target died fades with no burst. The effects are cosmetic only. Under Reduce Motion there is no debris and no drifting smoke.
- [x] Loot: drops burst out of dying monsters in arcs, bounce, then fly to the hero with a pickup sound. Done 2026-12-10: drops were granted silently at the kill with no world visual. Design note: ResourceEconomy now emits `loot_dropped(world_position, material_id, quantity)` right after each `materials_earned` from a kill (lure included; wave-end clears drop nothing). MissionScene spawns a `LootBurst`: one gem per unit of quantity (max 3; just 1 once 48 gems are alive), coloured by material rarity (Common pale steel, Uncommon green, Rare blue, Legendary amber, lure pink). Gems launch 190-260 px/s up and 40-90 px/s out under 900 px/s² gravity with a ground shadow, bounce twice (42 % kept), glint and bob until 0.75 s (+0.07 s per gem), then accelerate to the hero's chest (120 px/s, +1600 px/s², at most 1.4 s) with a short trail, flash a ring and emit `loot_picked_up`, which plays a new synthesized chime (`tools/audio/synth_loot_pickup.py`, pitch randomized, progress_blip voice cap 4). If the hero is down, gems fade where they lie. Cosmetic only: the material is already granted. Reduce Motion: gems slide out flat with no bounce.
- [x] Tower build animation: base, shaft and crown drop in one by one with dust puffs and a thud; selling plays it in reverse with a coin burst. Done 2026-12-10. Design note: each piece falls 2.4 kit units (~96 px) in 0.17 s (accelerating), 0.06 s apart (whole build ~0.63 s); each landing squashes the whole tower (base hardest, x1.1/0.84), kicks up a TowerBuildDust ring of 9 puffs at the foot (strength 1.0/0.72/0.55) and plays a synthesized stone thud (`tower_piece_landed` cue, random pitch). The plank sound still plays at the click. Selling lifts the crown off first, then shaft, then base (0.18 s each, 0.09 s apart); a CoinBurst of 7-14 spinning coins (7 + 1 per 12 refund gold) arcs out, bounces once and fades. Coins only on a real sale (refund read from `resources_changed(.., "tower_sold")`), not on mission resets. Reduce Motion: the tower appears at once with one landing; coins rise gently. The 2D fallback tower gets one dust puff and a thud.
- [x] Living scenery: birds scatter as monsters pass, grass bends around them, small critters wander the map edges. Slices: (1) birds scatter, done 2026-12-10; (2) grass tufts bend around monsters and the hero, done 2026-12-11 (design note: painted tuft and lane-tuft blades shear away from the hero and up to 23 monsters within 1.2 cells, tip leans 0.9x its height and dips 0.4x, pressed blades 18 % darker; `Hd2dScenery.set_grass_benders`, painted_prop.gdshader `benders`, fed each frame by MissionScene); (3) small critters (rabbits, frogs on wet maps) wander the map edges and dart away, done 2026-12-11 (design note: `SceneryCritters` (src/scenes/scenery_critters.gd) seats 2-5 critters, one per 24 candidate cells, on open dry grass within 2 cells of the map border or of water and at least 2 cells from the lane, 3 cells apart; frogs where water is within 2 cells, rabbits elsewhere. They idle 1.5-4 s (rabbit nose and ear twitch, frog throat puff) and hop about within 0.45 cell of home; a monster or the hero within 2 cells sends them darting away in quick hops (rabbit 270 px/s, frog 210 px/s, 1 s, fading out), they hide 9-15 s, then pop back up at a free home away from threats; a tower on the home also sends them off. No sound (birds already cover it). Cosmetic only). Design note, slice 1: `SceneryBirds` (src/scenes/scenery_birds.gd) seats 3-6 flocks of 3-5 painted birds (sparrow, crow-grey, finch tones) on open grass 1-3 cells from the lane, at least 4 cells apart. They peck and hop; a monster or the hero within 2 cells sends the flock up and away from it (burst, climb, fade over 1.8 s) with a wing-flutter and chirp sound (`birds_scattered`, tools/audio/synth_birds_scatter.py). 8-14 s later they glide back to a free perch away from threats; a tower built on the perch also scatters and rehomes them. Cosmetic only.
- [x] Weather and mood per map: embers and ash on the Ashfields, fog on the Mirefen, drifting leaves in the Duskwood, with ambient sound. Slices: (1) Ashfields embers and ash, done 2026-12-11; (2) Mirefen low fog banks, done 2026-12-11 (design note: weather "fog" = WeatherFog, 24 wide low banks 5x1.8 cells at 12 px up, creeping sideways 3-7 px/s over 28 s, plus WeatherFogWisps, 36 thinner 2.4x0.7-cell wisps at 26 px up, 8-14 px/s over 14 s; pale green-grey, peak alpha 0.24 / 0.2 with a soft-falloff puff texture so banks have no rim and the lane stays readable); (3) Duskwood drifting leaves, done 2026-12-11 (design note: weather "leaves" = WeatherLeaves, 55 leaf billboards 18x10 px with a procedural pointed-oval leaf texture and darker midrib, each a random amber/rust/olive/gold/red shade (color_initial_ramp), falling 10-18 px/s on a breeze from 160 px up, spinning ±110°/s with turbulence flutter, 14 s, fading in and at the ground); (4) an ambient sound loop per weather, done 2026-12-12 (design note: `Hd2dScenery.WEATHER_AMBIENCE` maps each weather kind to a seamless 24 s Ogg loop synthesized by tools/audio/synth_weather_ambience.py, played by a "WeatherAmbience" AudioStreamPlayer on the Ambient bus over the wind bed at -40 LUFS (bed -43). Embers: low fire roar, hiss and ~7 crackles/s with clusters and big pops. Fog: hollow marsh wind, water plips ~every 1.6 s, distant frog croaks every 3.5-7 s. Leaves: leaf rustle in slow gusts, low breeze, two-note bird whistles every 3-6.5 s, two owl double-hoots per loop). Design note, slice 1: `Hd2dSceneryProfile.weather` ("none", "embers", "fog", "leaves") and `weather_density` (count scale); `Hd2dScenery._build_weather` builds soft round GPU particle layers over the whole map plus a 2-cell margin in every art style (the hd2d motes are skipped in painted style, so painted maps had no air at all). Embers: 70 glowing additive sparks, 7.5 px, rise 18-42 px/s from the ground on a swirling updraft, 4.5 s, white-gold to orange to deep red, shrinking. Ash: 110 pale grey flakes, 8x5.5 px, fall 12-22 px/s with the wind from 170 px up, tumbling, 12 s. Both pre-warmed. Cosmetic only; Reduce Motion leaves them on (slow ambient drift, like the old motes).

Towers
- [x] Tower upgrade branches: at tier 3 pick one of two paths (e.g. cannon -> mortar splash or rapid shot). Design call 2026-12-12: there is no in-mission tier ladder (tiers 1-4 are blueprint tiers set in the Sanctuary, and only 5 T3 foundations ship), so the branch point is in-mission: once per tower, between waves, pay 60% of the tower's price to pick one of two paths for its attack style (arrow Longbow/Volley, cannon Mortar/Rapid Shot, magic Arcane Focus/Spellweaver, siege Earthshaker/Breacher, support Wide/Strong Aura). Paths edit the tower's mission copies (ADR-0008), so the existing combat rules apply them. Slices: (1) branch catalog, TowerSystem.specialize_tower, HUD branch buttons, done 2026-12-12 (`TowerSpecialization`, tower_specialization_test); (2) show the branch on the tower: a crown emblem/tint and a short flourish + sound when it is picked, and the branch name on the tower card, done 2026-12-12 (design note: a coloured shield emblem with a per-path glyph left of the crown, `TowerBranchEmblem`; the pick pops it in with a burst ring and a punch in the path colour plus the structure-upgrade chime as the spatial `tower_specialized` cue; no whole-crown tint, because a persistent material overlay adds a transparent pass per mesh and the_foothills is already over its draw-call budget; the card shows "Branch: <name>" + effect where the branch buttons were); (3) path-specific shot looks, done 2026-12-12 (design note: `ProjectileVisual.PATH_LOOKS`, visual only; Longbow 1.4x longer arrow, Volley fans 3 arrows, Mortar 1.5x shell with a 1.8x higher arc and 1.6x impact burst, Rapid Shot 0.75x ball on a flat arc, Arcane Focus 1.4x orb and 1.3x burst, Spellweaver orbiting motes, Earthshaker 1.25x shell and 1.5x burst, Breacher red jagged cracks on every hit via new `BreachCrackVfx`; support towers fire no shots, so Wide/Strong Aura keep only the emblem).
- [ ] Overcharge: click a tower to spend a resource for 5 s of double fire rate, with a cooldown and a glowing crown.
- [ ] Support tower family: boosts neighbours' range or fire rate, no attack of its own.
- [ ] Path traps: spikes, tar pit (slow) and bear trap (root), placed on lane cells.
- [ ] In-mission tower veterancy: stars from kills during a mission, small stat gains (separate from Mastery).
- [ ] Chain shots for magic towers with lightning arcs jumping between targets.
- [ ] Elemental reactions: two statuses combine for a bonus (burning + oiled explodes, frozen + heavy hit shatters).
- [ ] Projectiles lead moving targets so fast monsters aren't missed.
- [ ] Barricade piece: blocks part of the lane until monsters break it.
- [ ] Build-phase undo: undo the last placement for a full refund; show the sell refund before selling.
- [ ] Placement preview shows every tower's range and the overlap.
- [ ] Wave report: damage and kills per tower.
- [ ] Siege tower: long minimum range, big splash.
- [ ] Anti-air: towers with a bonus against flyers; some towers can't hit flyers at all.

Monsters
- [ ] Goblin Mender's heal shows as a visible aura and a priority-target marker.
- [ ] Status icons over monsters (slowed, burning, shielded, marked).
- [ ] Swarm wave: 30 tiny Spore Skitterlings at once.
- [ ] Damage-type resistances on armoured monsters, shown on the Next Wave card.
- [ ] Thief monster: grabs gold when it reaches the gate and runs back; kill it to get the gold back.
- [ ] Necromancer: raises fallen monsters once.
- [ ] Charger: winds up visibly, then sprints in bursts.
- [ ] Splitter slime family: splits into smaller slimes on death, twice.
- [ ] Flying carrier: drops monsters mid-lane.
- [ ] Stealth monster: invisible until near the hero or a detection tower.
- [ ] Siege monster: attacks towers next to the path.
- [ ] Walk, attack, hurt and death animation variety for every 3D monster.
- [ ] Spawn variety: through portals, burrowing up, dropping from the sky.
- [ ] Rare golden monster: fast, drops bonus loot.
- [ ] Monster sounds: grunts, footsteps and death sounds per family.
- [ ] Give each map that reuses the common roster one monster of its own.

Bosses
- [ ] Boss entrance: short camera pan and a name card.
- [ ] Boss health bar at the top of the screen with phase markers.
- [ ] A boss for every map that lacks one, one per run.
- [ ] Boss attack warnings: red ground markings before slams and charges.
- [ ] Mini-bosses in mid-campaign waves.
- [ ] Boss loot chest that bursts open after the kill.
- [ ] Boss arena moments: the boss smashes a tower or summons adds.

Hero
- [ ] Dodge roll with brief invulnerability.
- [ ] Three-hit basic attack combo with distinct animations.
- [ ] Level-up flourish during missions.
- [ ] Visible ultimate meter and a flash when the ultimate fires.
- [ ] Respawn sequence at the gate with a countdown.
- [ ] Sprint for crossing large maps.
- [ ] Equipped weapons visible on the 3D hero in missions.
- [ ] Throwable bombs picked up from caches.
- [ ] Menagerie companion: one owned creature follows the hero into missions with a small ability.
- [ ] Combat stances: switch between melee and ranged.
- [ ] Hold to repair a damaged tower.
- [ ] Taunt: pull nearby monsters' attention to the hero.
- [ ] Idle animations and emotes.

Modes and maps
- [ ] Endless mode per map, tracking your best wave.
- [ ] Daily challenge: fixed seed and modifiers.
- [ ] Map hazards: rolling boulders, lava vents, rising water on the Mirefen.
- [ ] Destructible scenery that opens new build spots.
- [ ] Branching paths on later maps with a lane switch the player can flip.
- [ ] Night missions: light only around towers and the hero.
- [ ] Escort mission: protect a caravan walking the lane.
- [ ] Two-gate defence mission.
- [ ] Star rating per mission (e.g. 3 stars for no leaks), shown on Mission Select.
- [ ] Optional mission objectives (e.g. win with 5 towers or fewer) for bonus rewards.
- [ ] Hard and Nightmare difficulty per map with modifiers.
- [ ] Campaign map screen showing the route between missions.

Sanctuary and progression
- [ ] Villagers walking around the Sanctuary town.
- [ ] Building reactions: clicking a building plays a small animation and sound.
- [ ] Bounty board: three rotating bounties with rewards.
- [ ] Achievements with an in-game list.
- [ ] Statistics screen: total kills, gold earned, favourite tower.
- [ ] Trophy display in town for defeated bosses.
- [ ] Tower blueprints as boss drops.
- [ ] Rune and socket glow effects on equipment.
- [ ] Cosmetic tower skins unlocked through Mastery.
- [ ] Menagerie interactions: feed and pet creatures, with reactions.
- [ ] Sanctuary time of day that changes as missions are completed.
- [ ] Lore snippets per map unlocked in the Encyclopedia.
- [ ] Travelling merchant with rotating stock.

Feel, effects and animation
- [ ] Damage numbers coloured by damage type, with a bigger pop for crits.
- [ ] Slow motion on the final kill of a mission.
- [ ] Victory and defeat screens: banner, effects, loot revealed one item at a time.
- [ ] Gold counter rolls up and its icon bounces on gain.
- [ ] Leak feedback: the gate shakes, a red edge flash, crack marks on the gate.
- [ ] Dust trails behind running monsters.
- [ ] Rain splashes and ripples on water.
- [ ] Ripples where monsters and the hero wade.
- [ ] Tower idle details: flags flutter, crystals spin.
- [ ] Projectile shadows and fading scorch marks where shots land.
- [ ] Hero skill effects upgrade: fireball trail, frost nova shatter ring, branching chain lightning.
- [ ] Button press feedback: scale bounce and click sound.
- [ ] Camera zoom punch on a boss kill.

Audio
- [ ] Music that layers up with wave pressure.
- [ ] A distinct firing sound per tower family.
- [ ] UI sound set: hover, confirm, cancel, error.
- [ ] Ambient sound loop per map.
- [ ] Sanctuary town ambience and building sounds.
- [ ] Tension cue when the gate is low.

Controls, comfort and accessibility
- [ ] Game speed 1x / 2x / 3x.
- [ ] Build while paused; auto-start next wave toggle.
- [ ] Hotkeys for towers and skills, shown on their buttons.
- [ ] First-mission tutorial with contextual tips.
- [ ] Colourblind-friendly option for status and range colours.
- [ ] Gamepad radial build menu.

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

- tests/unit/visual_presentation/damage_number_pop_test.gd `test_number_overshoots_then_settles_then_frees_itself` failed once when run with several folders together (2026-12-10) and passed twice alone: a timing flake under load. Loosen its timing margins.

- A jammed tower on the top row of the map pushes its jam badge off-screen (the badge floats ~100 px above the tower's ground point). Clamp the badge inside the viewport, or drop it beside the crown when there is no room above.

- Ambush entries can sit under the HUD side columns (seen once at the top-right, beside the status panel). Prefer entries outside the HUD rects, or nudge the marker badge inward.

- Hero skill icons (all of `assets/art/items/*` skills) are pixel art, unlike the painted-vector mission look (ADR-0045). A painted icon pass would suit the style.

- Selected tower has no highlight: after clicking a tower only the Sell/Target buttons show which one is selected. A ring or range circle under the selected tower would help, and the buttons only exist between waves (the planning cluster is torn down during WAVE_ACTIVE), so targeting cannot be changed mid-wave yet.
- Hero at the grid corners: with the walk clamped to the grid, the hero can still stand in the top-left corner cell (under the build panel) or the bottom-right one (beside the Ready button), where it is partly hidden. Fixing it means moving the build panel (the open "Needs user" layout item) or keeping the hero out of cells under HUD panels; decide together with that item.
- Draw calls, slice 2: the_foothills scenery is at 315 draw calls (budget 200). What's left: the shadow pass still costs ~167 (each prop is drawn again into the shadow map), the painted trees ~86 (each tree is 4-5 separate meshes; merge each tree into one mesh, or MultiMesh trunks and leaf blobs), rocks ~56 and debris ~42 (one node per kit rock; group them per kit mesh into MultiMeshes). Done 2026-12-05: kit rocks, debris and bank stones are batched into MultiMeshes (`_batch_kit_props`), 285 -> 241 on a 20x12 foothills grid. Done 2026-12-05 (run 2): each painted tree and pine is merged into one mesh with its gradients baked into vertex colours (`_merge_painted_parts`), 287 -> 187 on the 20x12 driver grid with 20 trees. Done 2026-12-05 (run 3): ruin rubble blocks are batched too (lane edges were already MultiMeshes). Spires and ruin columns can't be batched: they are stretched hard on one axis, and MultiMesh instances don't get the inverse-transpose normal fix, so their texture blend and shading visibly change (seen live). Still open: turning off shadow casting on small props (debris, bank stones) would cut the shadow pass (note 2026-12-05: now that they are batched, each batch is one shadow draw, so this saves only a few calls; low priority). Kit rocks (stretched up to 1.5x) also shade a few levels differently when batched (up to ~25/255 at rock edges, not visible to the eye); leave them unless it shows. Measured with a throwaway driver that hides each node group in turn and reads RENDER_TOTAL_DRAW_CALLS_IN_FRAME.
- Tarot Deck pool: the card order changed between two launches on the same save (first row began "Final Judgement, World's Weight" in one run, "World's Weight, Final Judgement" in the next). `_rebuild_card_pool()` sorts the StringName ids with `Array.sort()`; check whether that compares names or interned pointers, and sort by `String(id)` (or display name) so the grid keeps a stable order. Done 2026-12-05: confirmed, StringName `sort()` compares interned pointers; new `IdSort.by_name()` sorts by text, used by the Tarot pool, the Forge's recipe/rune/upgrade lists, the Inventory tower list and the set-bonus lines.

- Jammed-tower smoke and cog icon read small at the default zoom (like the burrow mound); the thrown jinx bomb was not caught in a screenshot (0.4 s flight).
- Burrower mound reads small at the default zoom (about one third of a cell); if players miss it, a faint dust trail behind the mound would help.

- Progression pace vs target: with elite affix rewards now modelled in the progression sim (x1.5 on every elite kill, shipped 2026-11-04 but never simulated), the hero reaches level 50 around mission 58 (avg yield) instead of 61; the target is ~65 (production/balance/progression-targets.md). Regular-monster affixes add only ~0.7 missions of that. A retune (e.g. KILL_XP elite 15 -> 13, or XP curve 1.067 -> 1.07) changes existing balance numbers, so it is the user's call.
- Affix name tags overlap when several affixed monsters bunch up (more common now that regular monsters roll affixes from wave 3). Could hide tags beyond N per cluster, or show the tag only on hover/near the hero.
- Flaky test: tests/unit/visual_presentation/damage_number_pop_test.gd `test_number_overshoots_then_settles_then_frees_itself` failed once when run with the whole visual_presentation folder (2026-12-06), then passed twice alone. It waits on real-time tweens; widen its timing margins or step the tween by hand.
- Shieldbearer guard reads only as a small pip on each guarded monster; a faint shield-wall arc behind the bearer (or a thin link line to each guarded ally) would make the "kill the bearer first" counter easier to spot. Tower damage numbers on guarded monsters already show the halved amount.
- Wave report on the right: the panel now sits over the map's right side (gate end), so on maps where a tower's number marker falls under it (seen: marker 5 on a foothills layout) that number is hidden behind the panel. Option: draw the markers above the panel, or skip markers whose spot is under it.

- Supply cache near the top map edge: the crate falls in from off-screen (only its shadow shows for the first ~0.3 s). Could start the fall lower when the cell is within ~2 cells of the top edge.

## Needs user

## Roadmap

## Decisions

- 2026-12-01: 2D tower/hero/monster fallbacks stay until the 3D path has shipped one release. Don't retire them.
