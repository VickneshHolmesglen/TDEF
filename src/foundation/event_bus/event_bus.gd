class_name EventBus
extends Node

## Central pub/sub dispatcher for all cross-system communication.
##
## ADR-0001 (Accepted 2026-05-15): Framework-First Event-Driven Communication.
## ADR-0002: Boot position 1 — must be the FIRST Autoload in Project Settings.
## GDD source: design/gdd/event-bus.md — 70-event catalogue.
##
## Rules (from ADR-0001):
##   Rule 1 — Synchronous dispatch is the default.
##   Rule 2 — Physics callers and Level-1 cascade emitters use deferred dispatch.
##             Use call_deferred for end-of-frame; await get_tree().process_frame
##             for guaranteed next-frame delivery.
##   Rule 3 — 1–4 field events: typed parameters. 5+ field events: Resource subclass.
##   Rule 4 — Cascade depth cap: maximum 2 levels.
##   Rule 5 — Batch at >= 20 firings/frame (Wave Manager owns monster_died accumulator).
##   Rule 6 — Every subscriber MUST disconnect in _exit_tree() — not optional.
##   Rule 7 — EventBus is first Autoload; connect in _ready(), never in _init().
##   Rule 8 — EventBus owns no game state. Pure dispatcher only.
##   Rule 9 — Only cross-system events belong here. Internal events must not be added.
##
## Dispatch patterns:
##   Synchronous (non-physics):
##     EventBus.wave_started.emit(wave_number, total_waves, difficulty)
##
##   Deferred end-of-frame (physics callers, Level-1 cascade emitters):
##     EventBus.monster_damage_taken.emit.call_deferred(payload)
##
##   Deferred next-frame (when pass-1 drain must complete first — see ADR-0007):
##     await get_tree().process_frame
##     EventBus.monster_damage_taken.emit(payload)
##
##   Subscribe (in _ready()):
##     EventBus.monster_died.connect(_on_monster_died)
##
##   Disconnect (in _exit_tree() — MANDATORY):
##     EventBus.monster_died.disconnect(_on_monster_died)
##
## Performance budget (Formula 1, event-bus.md):
##   Total EventBus processing per frame: <= 1.667 ms (10% of 16.67 ms @ 60 FPS)
##   Per-event type budget (8 concurrent): ~0.208 ms
##   Batch threshold: > 20 firings/frame
##   Max cascade depth: 2 levels

# =============================================================================
# Wave Manager
# =============================================================================

## Any SCOUT / WAVE_ACTIVE / INTERMISSION / MISSION_COMPLETE / DEFEAT transition.
## Key subscribers: all mission-active systems, Save & Persistence, Audio.
signal mission_phase_changed(previous_phase: String, new_phase: String, timestamp: float)

## Wave timer expires and first monster spawns.
## Key subscribers: Monster, Hero, Tower, Mission HUD.
signal wave_started(wave_number: int, total_waves: int, wave_difficulty: float)

## Player pressed Ready during INTERMISSION with time still on the clock
## (early-call spec 2026-11-04). Emitted before the INTERMISSION -> PRE_WAVE
## transition. wave_number = the wave being called; seconds_skipped = the
## intermission time given up; wave_reward_scalar = the last wave's scalar.
## Key subscribers: Resource Economy (early-call gold), Mission HUD.
signal wave_called_early(wave_number: int, seconds_skipped: float, wave_reward_scalar: float)

## All wave enemies are dead or boss is killed.
## was_boss_breached: true only when the wave-clear cause was a BOSS breach
## (Story 003 territory, epic-04-wave-manager) — every clear path this
## codebase currently implements (standard clear, watchdog force-clear)
## emits false (Story 002).
## Key subscribers: Monster, Resource Economy, Mission HUD.
signal wave_completed(wave_number: int, enemies_remaining: int, was_boss_breached: bool)

## Endless mode (design/quick-specs/endless-mode-2026-12-24.md): a wave past the
## map's own waves begins; waves_past = how many past (1-based). Fires just
## before wave_started, whose total_waves is 0 in Endless mode.
## Emitted by WaveManager. Key subscribers: MissionScene (hero XP share).
signal endless_wave_started(wave_number: int, waves_past: int)

## Leaked monsters wore the map's gate down; 0 is followed by gate_lost. In every
## mission but two-gate and escort ones (the name is from when only Endless had it).
## Emitted by WaveManager. Key subscribers: Mission HUD (EndlessGateLine).
signal endless_gate_changed(strength: int, max_strength: int)

## One heartbeat of a gate or caravan close to falling, only while a wave runs.
## Emitted by GateHeartbeat. Key subscribers: Mission HUD (StrengthLine), Audio.
signal gate_heartbeat()

## Endless mode: the run just beat an earlier best (once per run, never on a
## first run). Emitted by MissionSelect. Key subscribers: Mission HUD.
signal endless_record_broken(mission_id: String, waves: int)

## 10 seconds before wave launch.
## Key subscribers: Mission HUD, Audio.
signal wave_countdown_warning(seconds_remaining: int)

## How hard the monsters on the road press right now, 0..1 (crowd, tiers, nearness
## to the gate). A few times a second while it changes; 0 when the mission closes.
## Emitted by WavePressure. Key subscribers: Audio (battle music layers).
signal wave_pressure_changed(pressure: float)

## Every second during Scout Phase and Intermission.
## Key subscribers: Mission HUD.
signal phase_timer_tick(phase: String, seconds_remaining: float)

## Per spawn entry during WAVE_ACTIVE, after each pre_delay elapses. Resource payload (5 fields).
## wave_reward_scalar is consumed by Resource Economy only — Monster System must not apply to stats.
## Key subscribers: Monster System.
signal monster_spawn_requested(payload: MonsterSpawnRequest)

## Immediately on INTERMISSION entry (non-final wave), and once at SCOUT
## entry for wave 1. Delivers upcoming wave composition.
## boss_spawn_cell (Mission HUD ADR-0031, Story 006): Vector2i(-1,-1) if the
## previewed wave has no BOSS-tier entry, otherwise the cell that entry will
## resolve to when it actually spawns — closes tower.md's OQ-11 (boss-lane
## telegraph). Added when this signal's real shipped payload was found to be
## missing the field the GDD/tower.md had already assumed existed.
## Key subscribers: Mission HUD.
signal wave_preview_available(next_wave_number: int, composition: Array, boss_spawn_cell: Vector2i)

## 30s after _all_spawns_fired if _enemies_alive > 0. Precedes 60s force-clear watchdog.
## Key subscribers: Mission HUD.
signal wave_stalled(wave_number: int, enemies_remaining: int)

## Emitted by Mission HUD when player presses Ready button. Wave Manager gates SCOUT/INTERMISSION.
## Wave Manager ignores this event outside SCOUT and INTERMISSION (Rules 9 and 12).
signal player_ready()

## The player stops the planning countdown to build in peace, or lets it run on.
## Wave Manager ignores it outside SCOUT and INTERMISSION. Emitted by Mission HUD.
signal countdown_hold_toggled()

## The planning countdown now stands still (`held`) or runs. Also false when the
## phase ends. Emitted by WaveManager. Key subscribers: Mission HUD, WaveAutoStart.
signal countdown_hold_changed(held: bool)

# =============================================================================
# Pause System
# =============================================================================

## Player toggles pause on (ADR-0014). SceneTree.paused is the source of truth —
## this signal is informational only, for systems that react to a pause boundary
## without gating their own _process/_physics_process/Timer logic on it (that is
## handled natively by SceneTree.paused propagation). Fired by the Pause Menu.
## Key subscribers: none yet (future Audio ducking, analytics).
signal game_paused()

## Player toggles pause off (ADR-0014). See game_paused for the informational-only note.
## Key subscribers: none yet (future Audio ducking, analytics).
signal game_unpaused()

# =============================================================================
# Scene Manager
# =============================================================================

## Fires before SceneManager unloads the current scene during a SANCTUARY<->MISSION
## transition. target_context is "SANCTUARY" or "MISSION"; mission_id is "" for
## sanctuary transitions (ADR-0002).
## Key subscribers: Presentation-layer loading screens (future).
signal scene_transition_started(target_context: String, mission_id: String)

## Fires after the new scene's _ready() has run, following scene_transition_started.
## Key subscribers: Presentation-layer loading screens (future).
signal scene_transition_completed(target_context: String, mission_id: String)

# =============================================================================
# Hero System
# =============================================================================

## Hero's auto-attack animation resolves. Resource payload (6 fields).
## Hero System pre-computes crit and reads target tier before emitting.
## Key subscribers: Damage & Status (pipeline trigger).
signal hero_auto_attacked(payload: HeroAutoAttackEvent)

## Any HP change (damage or healing).
## Key subscribers: Mission HUD.
signal hero_health_changed(current_health: float, max_health: float)

## Hero HP reaches 0.
## Key subscribers: Wave Manager (trigger DEFEAT).
signal hero_died()

## Hero moves to a new grid cell.
## Key subscribers: Tower Mastery (proximity tracking).
signal hero_position_changed(grid_position: Vector2i)

## Equipment slot updated at Sanctuary.
## Key subscribers: Damage & Status, Mission HUD.
signal hero_equipment_changed(slot: String, item_id: String)

## Player activates an active skill (a cast happened — not necessarily a hit).
## Key subscribers: Audio, Mission HUD. **Corrected 2026-08-25/26 (TD-hero-001)**:
## Damage & Status removed from subscribers — it was never a real consumer of
## this event. See hero_skill_attacked below for the actual damage-resolution
## event; design/gdd/damage-status.md Rule I.2 documents the distinction.
signal hero_skill_activated(skill_id: String, target_position: Vector2)

## A skill cast actually struck a specific target — distinct from
## hero_skill_activated ("a skill was cast"). One emission per target hit
## (Resource payload, 7 fields). Hero System pre-computes crit, target tier,
## and skill_power (already including tower_affinity_bonus) before emitting.
## Added 2026-08-25/26, closes TD-hero-001's Skill Power consumer gap.
## Key subscribers: Damage & Status (Rule IX / Formula D7 pipeline trigger).
signal hero_skill_attacked(payload: HeroSkillAttackEvent)

## Hero skills in missions (2026-12-23, GDD hero.md Rule 12a): the player asked
## to cast the skill in slot `slot_index` (0-3) with a key, a gamepad button or
## a click on its HUD tile.
## Key subscribers: Hero (activate_skill).
signal hero_skill_cast_requested(slot_index: int)

## A skill dropped on the ground arrived at `world_position`. Emitted by: MissionScene.
## Key subscribers: audio.
signal hero_skill_landed(damage_type: String, world_position: Vector2)

## The cast was refused because nothing it could hit is in reach; its cooldown
## did not start. Key subscribers: Mission HUD (tile flashes red).
signal hero_skill_out_of_reach(slot_index: int)

## A cast (or one chain jump of it) went off from `origin` towards `aim`,
## world space. The look follows the skill's delivery and damage type.
## Emitted by: Hero System. Key subscribers: MissionScene (HeroSkillEffect).
signal hero_skill_cast(skill_id: StringName, origin: Vector2, aim: Vector2, effect: HeroSkillEffectResource)

## A hero skill buffs every tower within `radius` world units of `center` for
## `duration` s: `haste` fire rate and `damage` damage (0.2 = +20%).
## Emitted by: Hero System. Key subscribers: Tower System.
signal hero_towers_rallied(center: Vector2, radius: float, haste: float, damage: float, duration: float)

## Dash Strike (2026-12-08): the hero lunged from `from_position` to
## `to_position` (world space) with a dash-delivery skill.
## Key subscribers: MissionScene (dash trail effect).
signal hero_dashed(from_position: Vector2, to_position: Vector2)

## Three-hit combo (2026-12-23): basic attack blow `step` (0, 1, 2 = the slam)
## was struck at `target_position`; the slam's shockwave reaches
## `splash_radius` world units around it (0 for the first two).
## Emitted by: Hero System, synchronously with hero_auto_attacked.
## Key subscribers: MissionScene (hammer wave, ground slam), Audio.
signal hero_combo_struck(step: int, target_position: Vector2, splash_radius: float)

## Longshot stance (2026-12-24): basic attack `step` was a crossbow bolt from
## `from_position` that stops at `end_position`: its target, or for step 2 the
## end of the hero's reach (it pierces). Takes the place of hero_combo_struck.
## Emitted by: Hero System, synchronously with hero_auto_attacked.
## Key subscribers: MissionScene (bolt), Audio.
signal hero_bolt_shot(step: int, from_position: Vector2, end_position: Vector2)
## Skill modifiers (Ruthless): whether the next cast of `skill_id` is its strong one.
## Emitted by: Hero, synchronously with a cast. Key subscriber: Mission HUD.
signal hero_strong_cast_changed(skill_id: StringName, ready: bool)
## Skill modifiers (Arcane Surge): casts hit `bonus` (share) harder for `seconds`.
## Emitted by: Hero, synchronously with a cast. Key subscriber: Mission HUD.
signal hero_surge_changed(bonus: float, seconds: float)
## What got through the gate just cost a star: a win now earns `stars`.
## Emitted by: MissionSelect, synchronously with monster_breached. Key subscriber: Mission HUD.
signal stars_at_stake_changed(stars: int)

## The hero's combat stance; basic attacks reach `reach` world units.
## `switched` is false when a mission start only announces the stance.
## Emitted by: Hero System, synchronously.
## Key subscribers: MissionScene (reach ring), Mission HUD (stance line), Audio.
signal hero_stance_changed(longshot: bool, reach: float, switched: bool)

## Taunt (2026-12-24): the hero roared at `world_position`; the monsters within
## `radius` world units go for the hero for `seconds`. The next taunt is ready
## `cooldown` s from now.
## Emitted by: HeroTaunt, synchronously.
## Key subscribers: MissionScene (roar, ring), Mission HUD (taunt line), Audio.
signal hero_taunted(world_position: Vector2, radius: float, seconds: float, cooldown: float)
## The Taunt was ready but no monster is in reach; it stays ready.
## Emitted by: HeroTaunt, synchronously. Key subscribers: Mission HUD (taunt line), Audio.
signal hero_taunt_out_of_reach()

## The hero plays `emote` (Hero.EMOTES); a pastime with no effect on the fight.
## Emitted by: Hero System, synchronously.
## Key subscribers: MissionScene (speech bubble), CompanionView (hops along).
signal hero_emoted(emote: StringName)
## The hero's foot came down; `wading` in a river or a flood.
## Emitted by: HeroFeedback, synchronously. Key subscriber: Audio.
signal hero_stepped(wading: bool)
## A screen or effect wants a sound no game event stands for (a coin tick, a villager's
## word). `cue` is an entry of audio_cue_map.tres.
## Key subscriber: Audio.
signal cue_requested(cue: StringName)

## Dodge roll (2026-12-23): the hero started a roll along `direction` (unit
## vector) lasting `duration` seconds; the next one is ready in `cooldown`.
## Key subscribers: MissionScene (dust), Mission HUD (dodge bar), Audio.
signal hero_rolled(direction: Vector2, duration: float, cooldown: float)

## A blow from `entity_id` would have hit the hero but passed through a roll.
## Emitted DEFERRED by Monster System (ADR-0001 Rule 2, physics caller).
## Key subscribers: Hero (roll ready again), MissionScene, Mission HUD, Audio.
signal hero_dodged_blow(entity_id: int)

## Sprint (2026-12-24): the hero started or stopped sprinting.
## Emitted DEFERRED by Hero System (ADR-0001 Rule 2, physics caller).
## Key subscribers: MissionScene (dust trail), Mission HUD (sprint line).
signal hero_sprint_changed(active: bool)

## A blow landed on the sprinting hero, who can't sprint for `seconds`.
## Emitted by: Hero System, synchronously from hero_damage_taken.
## Key subscribers: Mission HUD (sprint line).
signal hero_winded(seconds: float)

## Throwable bombs (2026-12-24): the hero now carries `count` of at most
## `capacity`; `gained` is true when one was just picked up.
## Emitted by: HeroBombs. Key subscribers: Mission HUD (bomb belt, toast).
signal hero_bombs_changed(count: int, capacity: int, gained: bool)

## A bomb left the hero's hand at `from` and lands at `to` in `flight_seconds`;
## `radius` is its blast reach in world units.
## Key subscribers: MissionScene (bomb and throw pose), Audio.
signal hero_bomb_thrown(from: Vector2, to: Vector2, flight_seconds: float, radius: float)

## A bomb went off and hit `hits` monsters.
## Key subscribers: MissionScene (shake), Audio.
signal hero_bomb_exploded(at: Vector2, radius: float, hits: int)

## Menagerie companion (GDD menagerie.md Rule 15): `species_id` follows the hero
## through this mission; &"" when nobody came along.
## Emitted by: MissionCompanion. Key subscribers: CompanionView, Mission HUD badge.
signal companion_joined(species_id: StringName)

## The companion used its ability at `at`; `radius` is its reach in world units
## (0 = one target).
## Emitted by: MissionCompanion. Key subscribers: CompanionView, Audio.
signal companion_ability_used(species_id: StringName, at: Vector2, radius: float)

## Warding Stone (2026-12-08): the hero planted a ward at `ward_position` that
## strikes every monster within `radius` world units on placement and every
## `pulse_interval` s for `duration` s.
## Key subscribers: MissionScene (ward stone and pulse rings).
signal hero_ward_planted(ward_position: Vector2, radius: float, duration: float, pulse_interval: float, damage_type: String, totem: bool)

## Mission events (2026-12-08): a supply cache dropped at `world_position`;
## it waits `lifetime` s for the hero to walk over it.
## Key subscribers: MissionScene (crate visual), MissionHud (toast), audio.
signal supply_cache_dropped(cache_id: int, world_position: Vector2, lifetime: float)

## The hero opened supply cache `cache_id`: `gold` was paid through
## resources_changed and `heal` HP restored.
## Key subscribers: MissionScene (burst visual), MissionHud (toast), audio.
signal supply_cache_collected(cache_id: int, world_position: Vector2, gold: int, heal: int)

## Loot (2026-12-10): a kill dropped `quantity` of `material_id` at
## `world_position`. Fires right after the matching materials_earned (the
## material is already granted); presentation only.
## Key subscribers: MissionScene (loot burst that flies to the hero).
signal loot_dropped(world_position: Vector2, material_id: StringName, quantity: int)

## A loot gem from a loot_dropped burst reached the hero, or a loot tile landed on
## the mission outcome screen (cosmetic; &"gold" for its gold tile).
## Key subscribers: audio (pickup chime).
signal loot_picked_up(material_id: StringName)

## Boss loot chest (2026-12-23): everything a boss kill dropped, material_id ->
## quantity, in table order. Replaces that kill's loot_dropped events; the
## materials are already granted (materials_earned), so this is presentation only.
## Key subscribers: MissionScene (BossLootChest).
signal boss_chest_dropped(world_position: Vector2, contents: Dictionary[StringName, int])

## The boss chest hit the ground / burst open (cosmetic beats).
## Key subscribers: audio.
signal boss_chest_landed(world_position: Vector2)
signal boss_chest_opened(world_position: Vector2)

## Tower build animation (2026-12-10): a placed tower's piece landed
## (0 base, 1 shaft, 2 crown). Cosmetic.
## Key subscribers: audio (build thud).
signal tower_piece_landed(piece_index: int)

## Living scenery (2026-12-10): a perched flock of birds burst up at
## `world_position` (its perch) because a monster or the hero came close.
## Cosmetic. Key subscribers: audio (wing flutter and chirps).
signal birds_scattered(world_position: Vector2)

## Supply cache `cache_id` ran out of time (or the mission ended) unopened.
## Key subscribers: MissionScene (crate visual fades out).
signal supply_cache_expired(cache_id: int)

## Map hazards (2026-12-25): the lane from `from` to `to` (world units) is marked;
## a boulder starts rolling along it in `warning_seconds`.
## Emitted by: RollingBoulders. Key subscribers: MissionScene (lane marks and
## boulder), MissionHud (toast), audio.
signal boulder_announced(from: Vector2, to: Vector2, warning_seconds: float)

## The marked boulder started to roll. Key subscribers: MissionScene, audio.
signal boulder_released(from: Vector2, to: Vector2)

## The boulder ran into a monster or the hero at `at`. Key subscribers: MissionScene.
signal boulder_struck(at: Vector2)

## The boulder is gone: it broke up at `at` after rolling (`rolled`), or the
## warning was withdrawn. Key subscribers: MissionScene, audio.
signal boulder_ended(at: Vector2, rolled: bool)

## Lava vents (2026-12-25) lie at `centers` (world units) for this mission; empty
## = none. The other lava_vents_* signals index into it.
## Emitted by: LavaVents. Key subscribers: MissionScene (vent visuals).
signal lava_vents_opened(centers: PackedVector2Array)

## The vents `indices` glow and erupt in `warning_seconds`.
## Key subscribers: MissionScene, MissionHud (toast), audio.
signal lava_vents_warned(indices: PackedInt32Array, warning_seconds: float)

## The vents `indices` erupted; their lava burns for `pool_seconds`.
## Key subscribers: MissionScene, audio.
signal lava_vents_erupted(indices: PackedInt32Array, pool_seconds: float)

## The vents `indices` cooled, or their warning was called off.
## Key subscribers: MissionScene, audio.
signal lava_vents_cooled(indices: PackedInt32Array)

## Rising water (2026-12-25): a river swells and covers `cells` in
## `warning_seconds`. Emitted by: RisingWater. Key subscribers: MissionScene
## (flood visual), MissionHud (toast), audio.
signal flood_warned(cells: Array[Vector2i], warning_seconds: float)

## The marked cells are under water for `flood_seconds`.
## Key subscribers: MissionScene, audio.
signal flood_risen(flood_seconds: float)

## The water withdrew, or its warning was called off.
## Key subscribers: MissionScene, audio.
signal flood_receded()

## The flood put out a burning monster at `world_position` (its first time this
## flood). Key subscribers: MissionScene (steam puff).
signal flood_doused(world_position: Vector2)

## Rubble piles (2026-12-25): the mission starts with rubble on `cells`; an
## empty list on maps without any. Emitted by: RubblePiles.
## Key subscribers: MissionScene (models), MissionHud (toast).
signal rubble_placed(cells: Array[Vector2i])

## A hammer blow hit the pile on `cell`; `blows_left` of `blows_total` remain.
## Key subscribers: MissionScene (chips, bar), audio.
signal rubble_struck(cell: Vector2i, blows_left: int, blows_total: int)

## The pile on `cell` is gone and its old foundation lies open.
## Key subscribers: MissionScene (burst, foundation), audio.
signal rubble_cleared(cell: Vector2i)

## The pile the hero can hammer on now changed; RubblePiles.NO_CELL for none.
## Emitted by: HeroRepair. Key subscribers: MissionScene (key hint).
signal hero_rubble_target_changed(cell: Vector2i)

## War totems (war-totems spec 2027-01-03): one of `kind` (WarTotems.KINDS, LAND_KINDS) breaks out of
## the ground at `at`; after `rise_seconds` it strengthens the monsters within `reach` world
## units. Emitted by: WarTotems. Key subscribers: MissionScene (model), MissionHud (toast), audio.
signal war_totem_rose(kind: StringName, at: Vector2, reach: float, rise_seconds: float)

## A hammer blow hit it; `blows_left` of `blows_total` remain.
## Key subscribers: MissionScene (chips, bar), audio.
signal war_totem_struck(at: Vector2, blows_left: int, blows_total: int)

## The Ember or Frost Totem at `at` has hold of `towers` (world centres) until its next
## pulse; empty when none is in reach. Key subscribers: MissionScene (flames, frost).
signal war_totem_gripped(at: Vector2, towers: Array[Vector2])

## The totems at `first` and `second` rose as a bound pair: one that falls alone rises
## again after `window_seconds`. Follows their two war_totem_rose.
## Emitted by: WarTotems. Key subscribers: MissionScene (chain), MissionHud (toast).
signal war_totems_bound(first: Vector2, second: Vector2, window_seconds: float)

## The totem at `at` fell while its twin stands; it rises again in `window_seconds`.
## Key subscribers: MissionScene, audio.
signal war_totem_fell(at: Vector2, window_seconds: float)

## The fallen totem at `at` rises again, whole, over `rise_seconds`.
## Key subscribers: MissionScene, MissionHud (toast), audio.
signal war_totem_stood_up(at: Vector2, rise_seconds: float)

## It is gone: `broken` by the player, or crumbled with the wave. A broken pair pays its
## `gold` at the last one to fall; the other reports 0.
## Key subscribers: MissionScene, audio, Achievements, BountyBoard.
signal war_totem_ended(at: Vector2, broken: bool, gold: int)

## The hero can now hammer on the totem at `at`, or on none (Vector2.INF).
## Emitted by: HeroRepair. Key subscribers: MissionScene (key hint).
signal hero_war_totem_in_reach_changed(at: Vector2)

## Captives (captives spec 2027-01-03): the monster `captor_id` walks in dragging a roped
## villager of `trade` (Captives.TRADES). Emitted by: Captives.
## Key subscribers: MissionHud (toast, tip), audio.
signal captive_taken(captor_id: int, trade: StringName)

## The captor fell: the `villager` at `at` (one of TownVillagers.VILLAGERS) is free and runs for
## a tower. Key subscribers: CaptiveView (note), audio, Achievements, BountyBoard.
signal captive_freed(at: Vector2, villager: StringName)

## The captor got through the gate with its captive.
## Key subscribers: MissionHud (toast), audio.
signal captive_lost(at: Vector2)

## A freed villager reached `tower_id` and mans it from `at`, which gives it
## what their `trade` does while it stands. Key subscribers: CaptiveView (note), audio.
signal captive_manned_tower(tower_id: int, at: Vector2, trade: StringName)

## The villager on the selected tower's card who can be sent to another tower, by `trade`
## (&"" = nobody), and whether the player is picking that tower now (`sending`). Emitted by
## MissionScene whenever either changes. Subscriber: PlanningCluster (Send button).
signal tower_crew_shown(trade: StringName, sending: bool)

## The Send button was pressed for the villager manning `tower_id`: the next tower clicked
## gets them; pressed again, they stay. Emitted by PlanningCluster. Subscriber: MissionScene.
signal crew_send_requested(tower_id: int)

## Escort missions (escort-mission spec 2026-12-25): the caravan stands ready on
## the lane at `at`. Emitted by: EscortCaravan. Key subscribers: MissionScene.
signal caravan_set_out(at: Vector2)

## It lost (`change` < 0) or regained strength. Emitted by: EscortCaravan.
## Key subscribers: MissionScene (bar), MissionHud (EndlessGateLine), audio.
signal caravan_strength_changed(strength: int, max_strength: int, change: int)

## It reached the end of this wave's leg. Key subscribers: MissionScene, audio.
signal caravan_camped(at: Vector2)

## Its last strength is gone. Key subscribers: WaveManager (DEFEAT),
## MissionScene (wreck), Mission Outcome screen, audio.
signal caravan_lost(at: Vector2)

## The mission is won with the caravan safe. Key subscribers: MissionScene.
signal caravan_delivered(at: Vector2)

## The hero can hammer on the caravan now, or no longer can.
## Emitted by: HeroRepair. Key subscribers: MissionScene (key hint).
signal hero_caravan_in_reach_changed(in_reach: bool)

## Two-gate missions (two-gates spec 2026-12-26): the mission starts with these
## gates (the main lane's first), each `strength` strong; empty in any other
## mission. Emitted by: TwoGates. Key subscribers: MissionScene (gatehouses),
## MissionHud (GateLines).
signal gates_placed(gates: Array[Vector2i], strength: int)

## The main attack of `wave_number` will go for `gate`.
## Emitted by: TwoGates. Key subscribers: MissionScene (mark), MissionHud, audio.
signal gate_marked(gate: Vector2i, wave_number: int)

## `gate` lost (`change` < 0) or regained strength.
## Emitted by: TwoGates. Key subscribers: MissionScene, MissionHud, audio.
signal gate_strength_changed(gate: Vector2i, strength: int, max_strength: int, change: int)

## The last strength of `gate` is gone. Emitted by: WaveManager, TwoGates. Key subscribers:
## WaveManager (DEFEAT), MissionScene (collapse), Mission Outcome screen, audio.
signal gate_lost(gate: Vector2i)

## Bonus objective (mission-objectives spec 2026-12-26): how it stands. `kind` is
## empty when the mission has none; `status` is a MissionObjectives.Status.
## Emitted by: MissionObjectives. Key subscribers: MissionHud (line, toasts).
signal mission_objective_changed(kind: StringName, progress: int, target: int, status: int)

## The kill that wins the mission plays in slow motion. Emitted by: FinalKillMoment.
## Key subscribers: audio.
signal final_kill_slowed()

## Star `number` (1 to 3) lands on the victory screen. Emitted by: Mission Outcome
## screen. Key subscribers: audio.
signal mission_star_landed(number: int)

## The mission was won with its bonus objective met. Emitted by:
## MissionObjectives, after paying. Key subscribers: Mission Outcome screen.
signal mission_objective_paid(gold: int)

## Bounty board (bounty-board spec 2026-12-26): an open bounty was finished and
## waits at the board. Emitted by: BountyBoard. Key subscribers: MissionHud
## (toast), Mission Outcome screen, audio.
signal bounty_completed(bounty_id: StringName)

## A finished bounty was paid out at the board. Emitted by: BountyBoard. Key
## subscribers: audio.
signal bounty_collected(bounty_id: StringName)

## The travelling merchant (travelling-merchant spec 2026-12-28) rolled into the
## Sanctuary with a new stall. Emitted by: TravellingMerchant, as a mission ends. Key
## subscribers: Mission Outcome screen.
signal merchant_arrived()

## He sold `item_id`, or traded it for the player's materials. Emitted by:
## TravellingMerchant. Key subscribers: audio.
signal merchant_dealt(item_id: StringName)

## Achievements (achievements spec 2026-12-26): a medal was won and waits in the
## Castle. `medal`: 0 bronze, 1 silver, 2 gold. Emitted by: Achievements, not for
## medals an older save already deserves on load. Key subscribers: MissionHud
## (toast), Mission Outcome screen, audio, Diorama (badge).
signal achievement_medal_won(achievement_id: StringName, medal: int)

## Every waiting medal was paid out in the Hall of Deeds. Emitted by:
## Achievements. Key subscribers: audio.
signal achievements_collected(gold: int)

## Building reactions (2026-12-26): the player pressed a Sanctuary town
## building. Emitted by: Diorama. Key subscribers: audio (each has its own cue).
signal sanctuary_building_pressed(building_id: StringName)

## Trophy Court (2026-12-27): a boss's statue landed on its plinth, new or in a
## better metal (1 bronze to 3 gold). Emitted by: TrophyCourt. Key subscribers:
## audio, Diorama (the villagers cheer).
signal trophy_raised(boss_id: StringName, metal: int)

## The player pressed a boss's statue and it came to life for a moment.
## Emitted by: TrophyCourt. Key subscribers: audio.
signal trophy_woken(boss_id: StringName)

## Lane switch (2026-12-25): the mission starts with a forked lane; `fork` is
## where it splits, or GridConfig.NO_FORK on maps without one.
## Emitted by: LaneSwitch. Key subscribers: MissionScene (signpost), MissionHud (toast).
signal lane_fork_placed(fork: Vector2i)

## The player opened lane `open_lane` (Grid.get_fork_lane()) at `fork`. Grid and
## routes already follow it. Emitted by: LaneSwitch. Key subscribers:
## MonsterManager and AmbushGroups (reroute), MissionScene (signpost), audio.
signal lane_switched(fork: Vector2i, open_lane: int)

## The switch refused: it is ready again in `seconds_left`, or 0 when the
## caravan stands in the fork (escort missions).
## Key subscribers: MissionScene (note over the signpost).
signal lane_switch_denied(seconds_left: float)

## Brambles grow on `cells` now, and nowhere else.
## Key subscribers: MissionScene (bramble models).
signal lane_brambles_changed(cells: Array[Vector2i])

## Path traps (2026-12-13): the player armed trap `trap_kind` in the build
## list (&"" disarms). Key subscribers: MissionScene (placement cursor).
signal trap_selected(trap_kind: StringName)

## Trap `trap_id` of kind `trap_kind` was placed on the lane cell centred on
## `world_position`; its price went through resources_changed.
## Key subscribers: MissionScene (trap visual), MissionHud build list.
signal trap_placed(trap_id: int, trap_kind: StringName, world_position: Vector2)

## Trap `trap_id` fired on `hit_count` monsters; `charges_left` remain.
## Key subscribers: MissionScene (spring animation), audio.
signal trap_triggered(trap_id: int, hit_count: int, charges_left: int)

## Trap `trap_id` left the lane: `broken` = it used its last charge (crumble
## animation), false = cleared by a mission reset (vanishes).
## Key subscribers: MissionScene (trap visual).
signal trap_removed(trap_id: int, broken: bool)

## Mission events (2026-12-08): an ambush pack of `pack_size` breaks in from
## the map edge in `warning_seconds`. `approach` holds the world points of its
## run, map-edge entry first, the lane cell it joins last.
## Key subscribers: MissionScene (warning marker), MissionHud (toast), audio.
signal ambush_announced(approach: PackedVector2Array, warning_seconds: float, pack_size: int)

## The announced ambush pack is breaking in at `entry_position` now.
## Key subscribers: MissionScene (marker burst), audio.
signal ambush_sprung(entry_position: Vector2, pack_size: int)

## Ambush burrowers (2026-12-19): monster `entity_id` burst out of the ground
## at `position`, partway down the lane, after its tremor.
## Key subscribers: audio.
signal burrower_surfaced(entity_id: int, position: Vector2)

## Sky drops (2026-12-20): flyer `entity_id` dove down onto the lane at
## `position`, partway to the gate, after its shadow warning.
## Key subscribers: audio.
signal sky_drop_landed(entity_id: int, position: Vector2)

## The announced ambush was called off before it broke in (wave or mission ended).
## Key subscribers: MissionScene (marker fades out).
signal ambush_cancelled()

## Swarm waves (2026-12-15): a swarm of `count` tiny `monster_id` starts
## pouring out of a spawn in wave `wave_number`.
## Emitter: WaveManager. Key subscribers: MissionHud (toast), audio.
signal swarm_released(wave_number: int, monster_id: StringName, count: int)

## Thieves (2026-12-16): a thief reached the gate and grabbed `amount` mission
## gold (already taken via resources_changed) and is running back with it.
## Emitter: MonsterManager. Key subscribers: MissionHud (toast), MissionScene
## (coin burst), audio.
signal gold_stolen(entity_id: int, amount: int, world_position: Vector2)
## A thief carrying `amount` stolen gold was killed: the gold is back
## (resources_changed already sent). Same emitter and subscribers.
signal stolen_gold_recovered(entity_id: int, amount: int, world_position: Vector2)
## A thief got back to its spawn with `amount` gold: it is gone for good. A
## monster_breached for it follows in the same frame.
signal thief_escaped(entity_id: int, amount: int, world_position: Vector2)
## Golden monster (2026-12-20): a rare wave spawn turned golden (fast, pays
## MonsterManager.GOLDEN_REWARD_MULT and always drops loot). Emitter:
## MonsterManager. Key subscribers: MissionHud (toast), audio.
signal golden_monster_spawned(entity_id: int, monster_id: StringName, world_position: Vector2)
## Captains (2026-12-23): a named mini-boss stepped onto the lane carrying
## `affix`; its HP then follows on boss_hp_changed. Emitter: MonsterManager.
## Key subscribers: MissionHud (top bar), WaveCallout, audio.
signal captain_spawned(entity_id: int, name_key: StringName, affix: StringName, hp_max: float)
## A captain dropped to MonsterManager.CAPTAIN_SECOND_WIND_FRACTION and gained
## `affix` as its second power. Emitter: MonsterManager. Key subscribers:
## WaveCallout, ImpactFeedback, audio.
signal captain_second_wind(entity_id: int, name_key: StringName, affix: StringName)
## A captain was killed (not breached, not swept at wave end). Emitter:
## MonsterManager. Key subscribers: MissionHud (toast), audio.
signal captain_slain(entity_id: int, name_key: StringName)
## Blinker (2026-12-21): a Rift Warper tore through the rift from
## `from_position` to `to_position` (world). Emitter: MonsterManager.
## Key subscribers: audio (rift whoosh).
signal monster_blinked(entity_id: int, from_position: Vector2, to_position: Vector2)
## Warded (2026-12-21): a Runeling's rune ward swallowed a hit at `position`
## (world); `remaining` hits it still swallows. Emitter: MonsterManager.
## Key subscribers: audio (ward pop), future HUD hints.
signal monster_ward_broken(entity_id: int, position: Vector2, remaining: int)
## A monster starts or suffers something worth hearing at `world_position`. `feat` is
## dive, surface (Burrower), charge, charge_boss (wind-up of a charge), crystal (its
## crystals shatter), split (it bursts into a brood), tremor, swoop (warning before one
## breaks out of the ground or dives in) or blow_broken (a stun broke its blow at a
## tower). Emitter: MonsterManager. Key subscribers: audio (cue monster_feat_<feat>).
signal monster_feat(feat: StringName, world_position: Vector2)
## Necromancer (2026-12-16): a necromancer raised `count` fallen monsters as
## risen copies (they spawn this frame). Emitter: MonsterManager. Key
## subscribers: MissionHud (toast), audio.
signal monsters_raised(necromancer_id: int, count: int, world_position: Vector2)
## Flying carrier (2026-12-18): a carrier dropped `count` ground monsters onto
## the lane at `world_position` (they fall in this frame). Emitter:
## MonsterManager. Key subscribers: MissionHud (toast), audio.
signal carrier_dropped(carrier_id: int, count: int, world_position: Vector2)

## Emitted by Hero System each second while a skill slot is on cooldown.
## Key subscribers: Mission HUD (skill button fill-drain display).
signal hero_skill_cooldown_updated(skill_slot: int, cooldown_remaining: float, cooldown_max: float)

## Emitted by Mission HUD when player presses the Ultimate button.
## Key subscribers: Hero System (effect resolution + cooldown start).
signal hero_ultimate_activated()

## Ultimate (2026-12-23, GDD hero.md Rule 10a): it fired at `world_position`,
## reaching `radius` world units. Emitted by Hero System just before its hits.
## Key subscribers: MissionScene (blast effect), Mission HUD (screen flash), Audio.
signal hero_ultimate_unleashed(ultimate_id: StringName, world_position: Vector2, radius: float)

## The Ultimate was ready but nothing stood in its reach; no charge was spent.
## Emitted by: Hero System. Key subscribers: Mission HUD (note on the meter).
signal hero_ultimate_out_of_reach()

## Hero accumulates enough proximity time to unlock a new class identity.
## is_deep: false for the 30s primary-class unlock, true for the 90s deep-class unlock.
## Key subscribers: Tower Mastery, Mission HUD, Audio.
signal hero_class_unlocked(archetype: StringName, is_deep: bool)

## The hero's water slow (spec 2026-11-07-3d-terrain §4.3) turned on or off.
## Emitted on each edge only. Key subscribers: Mission HUD.
signal hero_water_debuff_changed(active: bool)

## Hero Leveling System (2026-09-19): fired every time Hero gains XP from
## any source (kill/wave/mission). new_level includes the resulting level (not
## a source label) directly on the signal itself, allowing a HUD to update its
## XP bar's "toward next level" fraction without a second event round-trip.
## Presentation-only (HUD/VFX), never consumed for gameplay logic.
## Key subscribers: Mission HUD.
signal hero_xp_gained(amount: int, new_level: int)

## Fired once per level gained, including once per level crossed when a
## single large XP grant crosses multiple thresholds in one resolution
## (Formula L3's while loop) — never batched into one emission for a
## multi-level grant.
## Key subscribers: Mission HUD, Audio.
signal hero_leveled_up(new_level: int)

## The hero's level and XP toward the next one: at mission launch and after
## every XP grant (once, after any level-ups). xp_needed is 0 at the level cap.
## Emitted by: Hero System. Key subscribers: Mission HUD (HeroXpBar).
signal hero_xp_progress_changed(level: int, xp: int, xp_needed: int)

# =============================================================================
# Tower System
# =============================================================================

## Tower placed during SCOUT or INTERMISSION only. WAVE_ACTIVE placement is blocked.
## Key subscribers: Constellation, Hero, Pathfinding (dirty-check + deferred rebuild),
##   Mission HUD, Audio, Planning Cluster (Build Panel placement-confirmation
##   pulse — added 2026-08-17, Art & Animation Pipeline Upgrade vertical slice).
## placed_in_scout: true only for SCOUT placements.
## constellation_eligibility_tag added 2026-07-18 (Sprint 6, S6-08): closes
## constellation.md OQ-4 — this field was already documented as "added
## 2026-07-17" in event-bus.md's own table and assumed live by ADR-0022, but
## the actual signal declaration here was never updated to match. Found while
## implementing Constellation Story 001 (Core Rule 2's eligibility check reads
## this field directly off the payload). Empty string means not
## constellation-eligible, mirrors TowerData's own field of the same name.
## Promoted to a TowerPlacedEvent Resource subclass 2026-07-19 (Sprint 7,
## Epic 06 Story 008): adds foundation/weapon/focus/power_component_id
## fields for Tower Mastery's build_signature derivation (Formula 4) — see
## event_payloads/tower_placed_event.gd.
signal tower_placed(payload: TowerPlacedEvent)

## Tower veterancy (design/quick-specs/tower-veterancy-2026-11-04.md): a
## placed tower's credited kills crossed a rank threshold (rank 1-3).
## Key subscribers: MissionScene (rank chevrons on the TowerInstance).
signal tower_ranked_up(tower_id: int, rank: int)

## Between-wave boons (design/quick-specs/wave-boons-2026-12-07.md): the
## mission's open boon offer changed. `offer` = the 3 boon ids to choose
## from (empty: nothing to pick); `pending` = offers waiting, this one included.
## Key subscribers: BoonPickPanel (Mission HUD).
signal boon_offer_changed(offer: Array[StringName], pending: int)

## A boon was picked; `stacks` = how many of it the mission now holds.
## Key subscribers: BoonPickPanel (toast/strip).
signal boon_picked(boon_id: StringName, stacks: int)

## Wave dares (design/quick-specs/wave-dares-2027-01-02.md): the player accepts the
## open dare, or takes that back (HUD button, key or gamepad). Ignored once the wave runs.
signal wave_dare_toggle_requested()

## The dare on offer or being fought changed; `dare_id` is empty when there is none,
## `state` is a WaveDares.State. Emitted by: WaveDares. Key subscribers: MonsterManager
## (the rule), DareCard, DareLine, Mission HUD (toasts), audio.
signal wave_dare_changed(dare_id: StringName, state: int)

## Tower voluntarily removed during SCOUT or INTERMISSION.
## Key subscribers: Constellation, Hero (Tower Affinity recalc),
##   Pathfinding (dirty-check + deferred rebuild), Mission HUD.
## constellation_eligibility_tag added 2026-07-18 (Sprint 6, S6-08) — see tower_placed's note.
signal tower_removed(tower_id: int, grid_position: Vector2i, archetype: String, constellation_eligibility_tag: String)

## Tower HP reaches 0 mid-wave.
## Key subscribers: Constellation, Grid, Inventory (component recovery), Mission HUD,
##   Pathfinding (sets _tower_destroyed_during_wave = true for auto-rebuild at INTERMISSION).
## constellation_eligibility_tag added 2026-07-18 (Sprint 6, S6-08) — see tower_placed's note.
signal tower_destroyed(
	tower_id: int,
	grid_position: Vector2i,
	archetype: String,
	footprint: Array,
	constellation_eligibility_tag: String
)

## Boss attack reduces tower HP and tower survives. Primary HP observable.
## Key subscribers: Mission HUD (tower HP bar update), Mission Scene
## (TowerInstance.play_hit_flash() — added 2026-08-17, Art & Animation
## Pipeline Upgrade vertical slice; previously unsubscribed here entirely,
## so a damaged tower had zero sprite-level reaction).
signal tower_damaged(tower_id: int, damage_dealt: float, current_hp: float, max_hp: float)
## Saboteurs (2026-12-07): a monster at source_position jammed tower_id for
## duration seconds. Emitted by TowerSystem.sabotage_nearest_tower; MissionScene
## plays the thrown jinx bomb and the smoke over the tower.
## A source_position of Vector2.INF means nothing was thrown (a boss's Wrath
## shook the tower): the jam shows at once.
signal tower_sabotaged(tower_id: int, duration: float, source_position: Vector2)
## A repair blow on a jammed tower cut its jam to `seconds_left` (0 = it works again).
## Emitted by: TowerSystem.repair_tower, synchronously. Key subscribers: MissionScene, Audio.
signal tower_jam_shortened(tower_id: int, seconds_left: float)
## Siege breakers (2026-12-18): a monster at source_position slams tower_id
## for damage HP. Emitted by TowerSystem.siege_tower just before the
## damage lands (tower_damaged / tower_destroyed follow); MissionScene plays
## the impact (dust ring, stone chips, cracks, a small shake).
signal tower_besieged(tower_id: int, damage: float, source_position: Vector2)
## Repairing by hand (2026-12-24): a hammer blow gave tower_id `amount` HP back.
## The job is done when current_hp reaches max_hp. The refill at wave end is
## silent (tower.md Rule 23) and does not emit this.
## Emitted by: Tower System, synchronously.
## Key subscribers: MissionScene (HP bar, sparks), Mission HUD, Audio.
signal tower_repaired(tower_id: int, amount: float, current_hp: float, max_hp: float)
## The damaged tower the repair key would work on changed; -1 for none in reach.
## Emitted by: HeroRepair. Key subscriber: MissionScene (key hint at the tower).
signal hero_repair_target_changed(tower_id: int)

## Emitted by Mission HUD when player presses Sell in SCOUT or INTERMISSION.
## Tower System must guard against this arriving outside valid phases.
signal tower_sell_requested(tower_id: int)

## Emitted by the Mission HUD's Undo button and the Ctrl+Z hotkey (build
## phase). TowerSystem takes back the newest tower placed since the last wave
## started, for its full price (TowerSystem.undo_last_placement).
signal tower_undo_requested()

## Emitted by TowerSystem whenever the tower Undo would take back changes
## (a placement, a sale, a wave start): its id and full refund, or -1 and 0
## when nothing can be undone. Subscriber: PlanningCluster (Undo button).
signal tower_undo_changed(tower_id: int, refund: int)

## Emitted by the mission scene right after tower_inspected: the gold a sale
## of the selected tower pays back now (-1 when nothing is selected).
## Subscriber: PlanningCluster (Sell button label).
signal tower_sell_value_shown(tower_id: int, refund: int)

## Emitted by the mission scene when the player clicks a placed tower (no
## blueprint armed), or with tower_id -1 when the click selects nothing.
## targeting_mode is the tower's current mode. Subscriber: PlanningCluster
## (shows Sell + the Target button for the selected tower).
signal tower_inspected(tower_id: int, targeting_mode: String)

## Emitted by the Mission HUD's Target button. TowerSystem advances the tower
## to its next targeting mode and answers with tower_targeting_mode_changed.
signal tower_targeting_cycle_requested(tower_id: int)

## Emitted by TowerSystem.set_targeting_mode() after a tower's mode changed.
signal tower_targeting_mode_changed(tower_id: int, targeting_mode: String)

## Emitted by the mission scene right after tower_inspected: the two upgrade
## branches the selected tower can still take (empty when it already has one,
## or nothing is selected), their gold price and the branch it already took
## (&"" when none; shown on the tower card). Subscriber: PlanningCluster.
signal tower_specialization_offered(tower_id: int, paths: Array[StringName], cost: int, taken: StringName)

## Emitted by the mission scene right after tower_inspected: the selected
## tower's veterancy rank (0-3) and the kills credited to it this mission
## (0, 0 when nothing is selected). Subscriber: PlanningCluster (tower card).
signal tower_veterancy_shown(tower_id: int, rank: int, kills: int)
## What the selected tower holds right now ("Eggs: 2 of 4"), "" = nothing to say. Emitted by
## MissionScene whenever the line changes. Subscriber: PlanningCluster (tower card).
signal tower_holds_shown(line: String)

## Emitted by the Mission HUD's branch buttons. TowerSystem specialises the
## tower if the rules allow and answers with tower_specialized.
signal tower_specialization_requested(tower_id: int, path: StringName)

## Emitted by TowerSystem.specialize_tower() once a tower took a branch.
signal tower_specialized(tower_id: int, path: StringName)

## Emitted by TowerSystem.overcharge_tower() when a tower starts firing at
## double rate for `duration` seconds. Subscribers: MissionScene (crown glow),
## AudioCueDispatcher.
signal tower_overcharged(tower_id: int, duration: float)

## Emitted by TowerSystem.overcharge_tower() when it refuses: `reason` is
## TowerSystem.OVERCHARGE_NOT_IN_WAVE / _COOLING / _NO_GOLD / _NO_EFFECT, with the seconds
## of cooldown left and the gold price. Subscribers: MissionScene (a short
## note over the tower), AudioCueDispatcher (denied sound).
signal tower_overcharge_denied(tower_id: int, reason: StringName, cooldown_left: float, cost: int)

## Emitted by Mission HUD's Tower Build Panel when the player selects a
## buyable tower entry — the mission scene (owner of the real TowerSystem
## reference) tracks this as the pending placement selection and uses it
## instead of a hardcoded blueprint_id on the next grid click.
## Key subscribers: mission_scene.gd / the_gap.gd.
signal tower_blueprint_selected(blueprint_id: StringName)

## Emitted by the mission scene on every grid-hover mouse motion while a
## blueprint is selected (SCOUT/INTERMISSION only) — carries TowerSystem's
## own get_placement_preview() result so Mission HUD's Planning Cluster can
## render a footprint ghost without holding a direct TowerSystem reference
## (mirrors tower_placement_blocked's identical decoupling).
## Key subscribers: Mission HUD (Planning Cluster placement cursor).
## Free placement (2026-11-04): world_center is the square's true centre and
## covered_cells every cell it overlaps (non-walkable once placed). Both are
## optional for subscribers: older emitters pass only the first three, and
## the sentinel (cell == (-1, -1)) never carries them.
## Terrain (ADR-0044): screen_lift is how far up the screen the hovered ground
## is drawn (the footprint is drawn that much higher), and cost the price at
## the hovered spot, hill premium included. Both optional, like the two above.
signal tower_placement_preview_updated(cell: Vector2i, footprint: Vector2i, valid: bool,
		world_center: Vector2, covered_cells: Array, screen_lift: float, cost: int)

## Component swapped in a tower slot.
## Key subscribers: Constellation, Mission HUD, Tower Mastery.
## Promoted to a TowerComponentEquippedEvent Resource subclass 2026-07-19
## (Sprint 7, Epic 06 Story 008) — carries the tower's complete resulting
## loadout (all 4 slots), not just the changed slot. No real emitter exists
## yet (Equipment Forge, Epic 08, not implemented) — see
## event_payloads/tower_component_equipped_event.gd.
signal tower_component_equipped(payload: TowerComponentEquippedEvent)

## Tower fires at a monster.
## is_siege: derived from originating tower's Foundation.siege flag (true for T4 only).
## is_armored: pre-resolved by Tower System from target's MonsterResource.archetype_tag
##   (true when archetype_tag == &"armored"); D&S applies 50% tower damage mitigation,
##   reduced further by armor_penetration below (Tower Stats System Phase 1).
## damage_amount: as of Phase 1, already includes crit/vs-tag/boss multipliers AND the
##   target's elemental-resistance reduction for the firing weapon's element -- element
##   itself never crosses this signal, since TowerSystem resolves resistance upstream via
##   its own monster cache (keeps Damage & Status a pure math node with no registry
##   dependency). armor_penetration is the only new damage-modifier field carried here,
##   because armored-mitigation is D&S's own job, not TowerSystem's.
## effect_type/effect_value/effect_duration: the firing tower's own PowerComponent
##   fields. effect_type can now be "" for TWO distinct reasons (Phase 1) -- no Power
##   equipped at all, OR a status_proc_chance roll failed this hit -- subscribers that
##   care about the distinction cannot infer it from this signal alone. Added
##   2026-08-13 so Monster System's status-tick pass (see damage-status.md Rule I.3's
##   exception note) can apply burn/poison without a direct query into TowerSystem's
##   placed_towers state.
## armor_penetration: (Tower Stats System Phase 1, 2026-08-16) the firing weapon's
##   WeaponComponent.armor_penetration, [0.0, 1.0] -- D&S uses this to reduce the
##   armored-mitigation multiplier above.
## is_crit: (Phase 1) whether this hit rolled a critical hit -- damage_amount already
##   has crit_multiplier applied; this is carried separately for VFX/audio/HUD hooks.
## ADR-0019 (Projectile Pooling Strategy) fix, 2026-08-24: fires at the
## moment a weapon actually discharges -- BEFORE any HOMING/BALLISTIC flight
## delay -- carrying only what fire-time-appropriate cosmetic reactions need
## (the tower's own recoil/punch animation, the flying projectile sprite).
## Decoupled from tower_attacked (below) specifically so a pooled projectile's
## real flight time no longer also delays the tower's firing animation, which
## must play the instant the shot leaves the tower, not when it lands.
## Fires for every non-AURA weapon type (BEAM included, even though BEAM's
## tower_attacked still fires at the same instant -- keeps one consistent
## "shot fired" signal regardless of projectile_type, rather than only
## emitting it for the two delayed types).
## Key subscribers: Mission Scene (tower punch/targeting animation, spawns
## the cosmetic ProjectileVisual), audio (the firing sound).
signal tower_projectile_fired(tower_id: int, target_monster_id: int, is_armored: bool)

## Chain lightning (backlog 2026-12-13): a hit from a weapon with chain_count
## > 0 arced on. `entity_ids` lists the struck monsters in order, the primary
## target first. Emitted synchronously, before the deferred tower_attacked
## hits land, so every listed monster is still alive and drawable.
## Key subscribers: Mission Scene (ChainLightningVfx arcs).
signal tower_chain_arced(tower_id: int, entity_ids: PackedInt32Array)

## Boss towers (boss-blueprints spec 2026-12-27): a QUAKE weapon struck the
## ground and hit everything within `radius` world px of its tower. Emitted by:
## TowerSystem. Key subscribers: Mission Scene (cracks, ring, maul drop), audio.
signal tower_quaked(tower_id: int, radius: float)

## Boss towers: a Rockslide Ramp sent off `boulder` (a TowerBoulder; read only).
## Emitted by: TowerSystem. Key subscribers: Mission Scene (the stone), audio.
signal tower_boulder_thrown(tower_id: int, boulder: RefCounted)

## Boss towers: a Wraithwood now holds `count` spirits. `from` is where the newest
## monster fell, Vector2.INF when they left at the end of the wave. Emitted by:
## TowerSystem. Key subscribers: Mission Scene (TowerSpirits), audio.
signal tower_spirits_changed(tower_id: int, count: int, from: Vector2)

## Boss towers: the spirits of a Wraithwood threw a wisp each, at these monsters.
## Emitted by: TowerSystem. Key subscribers: Mission Scene (the wisps).
signal tower_spirits_loosed(tower_id: int, target_ids: PackedInt32Array)

## Boss towers: an Emberwing Roost hatched `moth` (a TowerMoth; read only), once
## per moth. Emitted by: TowerSystem. Key subscribers: Mission Scene (the moth).
signal tower_moth_hatched(tower_id: int, moth: RefCounted)

## Boss towers: a moth of this tower bit a monster. Its tower_attacked follows.
## Emitted by: TowerSystem. Key subscribers: Mission Scene (a burst of embers).
signal tower_moth_bit(tower_id: int, entity_id: int)

## Boss towers: a Mire Maw's tongue shot out at a monster and pulled it in
## (`swallowed`), or only struck it. Emitted by: TowerSystem. Key subscribers:
## Mission Scene (the tongue), audio.
signal tower_tongue_lashed(tower_id: int, entity_id: int, swallowed: bool)

## Boss towers: a swallowed monster is flying out of the maw (`landed` false),
## then back on the road (true). Emitted by: MonsterManager. Key subscribers:
## TowerSystem (the hit on landing), Mission Scene (slime), audio.
signal monster_spat(entity_id: int, tower_id: int, landed: bool)

## Boss towers: a Brood Nest now holds `count` eggs. Emitted by: TowerSystem. Key
## subscribers: Mission Scene (the eggs on the tower).
signal tower_eggs_changed(tower_id: int, count: int)

## Boss towers: an egg hatched and `hatchling` (a TowerHatchling; read only) runs
## off. Emitted by: TowerSystem. Key subscribers: Mission Scene (its body), audio.
signal tower_hatchling_sent(tower_id: int, hatchling: RefCounted)

## Boss towers: a hatchling bit a monster and burst. Its tower_attacked follows.
## Emitted by: TowerSystem. Key subscribers: Mission Scene (the splash).
signal tower_hatchling_bit(tower_id: int, entity_id: int)

## Boss towers: a Duskbinder tied monsters together in `bond` (a ShadowBond; read
## only). Emitted by: MonsterManager. Key subscribers: Mission Scene (the
## strands), audio.
signal shadows_bound(bond: RefCounted)

## Boss towers: a hit on one tied monster cost this other one `amount` health.
## Emitted by: MonsterManager. Key subscribers: TowerSystem (damage tally).
signal shadow_echoed(tower_id: int, entity_id: int, amount: float)

## Boss towers: a Warden's Wall rose across the road; `wall` is a RoadWall (read
## only). Emitted by: MonsterManager. Key subscribers: Mission Scene (its body),
## audio.
signal road_wall_raised(wall: RefCounted)

## Boss towers: a toadstool grows where a monster with a Sporecap's spores fell;
## `toadstool` is a Toadstool (read only). Emitted by: TowerSystem. Key
## subscribers: Mission Scene (its body).
signal toadstool_sprouted(toadstool: RefCounted)

## Boss towers: a toadstool burst under a monster. Its tower_attacked hits follow.
## Emitted by: TowerSystem. Key subscribers: audio.
signal toadstool_burst(tower_id: int, at: Vector2, radius_px: float)

## Boss towers: a Prism Horn fired for the first time; `ray` is its PrismRay (read
## only), which it keeps. Emitted by: TowerSystem. Key subscribers: Mission Scene.
signal prism_ray_lit(ray: RefCounted)

## Boss towers: a rift opened over a monster; `strike` is a RiftStrike (read only).
## Its tower_attacked follows when the blade lands. Emitted by: TowerSystem. Key
## subscribers: Mission Scene (the rift and the blade), audio.
signal rift_opened(strike: RefCounted)

## An executioner tower's hit killed a weakened monster outright. The monster
## dies in the same frame. Emitted by: MonsterManager. Key subscribers: Mission
## Scene (slash and "Finished!").
signal monster_finished(entity_id: int, world_position: Vector2)

## A boss was beaten for the first time and gave up the blueprint of `tower_id`;
## it can be built from the next build phase on. Emitted by: Achievements. Key
## subscribers: MissionHud (BlueprintReveal), Mission Outcome screen.
signal boss_blueprint_won(tower_id: StringName)

## Tower looks (tower-looks spec 2026-12-28): a tower's mastery opened a look it
## can wear from now on. Emitted by: TowerSkins. Key subscribers: MissionHud
## (toast), Mission Outcome screen, audio.
signal tower_skin_earned(blueprint_id: StringName, skin_id: StringName)

## Elemental reactions (backlog 2026-12-13): two statuses combined on monster
## `entity_id` at `world_position`. `reaction` is MonsterManager.REACTION_*
## (&"combust": burn + poison explode; &"shatter": a heavy hit on a chilled
## monster). The damage is already dealt; presentation only.
## Key subscribers: Mission Scene (ElementalReactionVfx burst + name note).
signal elemental_reaction(reaction: StringName, world_position: Vector2, entity_id: int)

## Key subscribers: Damage & Status, Monster System (direct-hit AND status-tick
## subscriptions), Audio, Mission Scene
## (2026-08-13 — spawns a purely cosmetic projectile visual, does not gate damage).
## ADR-0019 fix, 2026-08-24: for HOMING/BALLISTIC weapons this now fires at
## real projectile ARRIVAL (after ProjectileManager's flight-time delay), not
## at fire time -- damage/status/audio/armored-spark timing all shift to
## match logical impact. BEAM/AURA-adjacent instant weapons are unchanged
## (still fire immediately). See tower_projectile_fired above for the
## fire-time-only cosmetic signal this split introduces.
signal tower_attacked(
	tower_id: int,
	target_monster_id: int,
	damage_amount: float,
	is_siege: bool,
	is_armored: bool,
	effect_type: String,
	effect_value: float,
	effect_duration: float,
	armor_penetration: float,
	is_crit: bool
)

## Support archetype tower's attack timer expires. Emitted unconditionally (no target needed).
## Resource payload (4 fields — promoted to Resource for future extensibility).
## D&S derives tower position from tower_id via Grid read; anchor_cell is not included.
## Key subscribers: Damage & Status (apply effect in radius), Mission HUD.
signal tower_aura_pulse(payload: TowerAuraPulseEvent)

## Immediately on Scout Phase tower placement confirmation (before any wave begins).
## Key subscribers: Mission HUD, Audio.
signal pre_placement_perk_activated(tower_id: int, perk_type: String)

## Once per active tower on wave_completed (after HP reset). Resource payload (7 fields).
## Key subscribers: Mission HUD ("Endless Theorist" feedback display).
signal tower_wave_summary(payload: TowerWaveSummary)

# =============================================================================
# Monster System
# =============================================================================

## Monster enters the field. Resource payload (5 fields).
## hp_max seeds Tower System's HP-tracking cache. Tower System must subscribe Synchronous.
## Key subscribers: Pathfinding, Wave Manager, Mission HUD, Tower System.
signal monster_spawned(payload: MonsterSpawnedEvent)

## Monster HP reaches 0 or wave_completed force-removal. Resource payload (8 fields).
## At > 20 firings/frame: Wave Manager batch accumulator emits monsters_died_batch instead.
## Key subscribers: Resource Economy, Wave Manager, Constellation, Mission HUD.
signal monster_died(payload: MonsterDiedEvent)

## Batch variant of monster_died — fires when >= 20 monsters die in one frame.
## Wave Manager owns the accumulator. EventBus remains a pure dispatcher.
## Key subscribers: Resource Economy, Wave Manager, Constellation, Mission HUD.
signal monsters_died_batch(payloads: Array[MonsterDiedEvent])

## Monster System dropped every live monster WITHOUT a monster_died for each
## (mission launch / Retry, wave start leftovers). Subscribers holding
## per-entity_id state (Tower System and Hero target caches) must forget all
## of it: entity ids restart at wave 1, so a stale entry is a ghost target.
signal monsters_cleared

## Monster exits the GOAL cell boundary without being killed.
## tier == 2 triggers wave-clear in Wave Manager.
## Key subscribers: Wave Manager, Mission HUD.
signal monster_breached(entity_id: int, monster_id: StringName, tier: int)

## Right before monster_breached: a monster of `tier` got through at `cell`, the
## end of its route. Emitted by: MonsterManager. Key subscribers: TwoGates (before
## WaveManager counts the breach), MissionHud (which screen edge flashes).
signal gate_reached(cell: Vector2i, tier: int, swarmling: bool)

## BOSS HP reaches 0, or BOSS breaches, or BOSS force-removed at wave_completed.
## cause values: "killed" / "breached" / "force_removed".
## Key subscribers: Wave Manager (wave-clear), Mission HUD, Audio.
signal boss_died(entity_id: int, monster_id: StringName, wave_index: int, cause: String)

## Each time a BOSS receives monster_damage_taken and survives.
## Key subscribers: Mission HUD (BOSS HP bar).
signal boss_hp_changed(entity_id: int, current_hp: float, max_hp: float)

## A BOSS entered a new phase (boss phases, 2026-12-07): fired once when its HP
## first drops to MonsterResource.phase2_hp_fraction. phase is the new phase (2).
## Key subscribers: WaveCallout (banner), Mission HUD (flash), ImpactFeedback, Audio.
signal boss_phase_changed(entity_id: int, monster_id: StringName, phase: int, world_position: Vector2)

## Boss Wrath (2026-12-23): a boss at MonsterManager.WRATH_HP_FRACTION plants
## itself for `seconds` before smashing the towers around it. Dealing
## `break_damage` HP to it (or a stun) in that time breaks the slam. Once per
## boss. Emitter: MonsterManager. Key subscribers: Mission HUD (break
## gauge), ImpactFeedback, Audio.
signal boss_wrath_started(entity_id: int, monster_id: StringName, seconds: float, break_damage: float)
## The Wrath is over: `broken` by the player (the boss staggers), or landed on
## the towers. Not emitted when the boss dies first. Emitter: MonsterManager.
## Key subscribers: Mission HUD, ImpactFeedback, Audio.
signal boss_wrath_ended(entity_id: int, broken: bool)

## BOSS attack cooldown reached 0 and a tower is within boss_attack_range_cells.
## wave_id used for staleness rejection by Tower System (Tower GDD Edge Cases).
## Key subscribers: Tower System (apply damage directly to tower HP, no mitigation, MVP).
signal boss_tower_attack_attempted(
	boss_entity_id: int,
	target_tower_id: int,
	base_damage: float,
	wave_id: int
)

## Monster moves from one grid cell to an adjacent cell along its path.
## Key subscribers: Tower System (update monster position cache for targeting).
signal monster_cell_entered(entity_id: int, grid_cell: Vector2i, path_step_index: int)

# =============================================================================
# Grid
# =============================================================================

## Grid.initialize() finished populating cell types for a new mission. Fires
## synchronously, before mission_launched (every mission_launched call site —
## MissionSelect.confirm_launch()/retry_current_mission(), the_gap.gd's debug
## auto-launch — calls GGrid.initialize() first). Added 2026-08-09: real bug
## fix. mission_scene.gd's own camera positioning previously ran inside its
## mission_launched handler, but mission_launched's subscriber order is fixed
## by connection order — WaveManager (an autoload, connected during boot)
## is always connected before any scene-instanced MissionScene, so its
## synchronous mission_launched -> mission_phase_changed -> templates_ready
## -> Mission HUD route-render cascade always completed BEFORE MissionScene's
## own camera-positioning handler ran. Every route-preview Line2D and
## blocked-cell/boss-telegraph marker (Planning Cluster's 3 screen-space
## overlays, all converting world position via the active Camera2D's
## get_viewport().get_canvas_transform()) was computed against a camera still
## sitting at its Node default (position (0,0), zoom (1,1)) — landing every
## marker hundreds of pixels off, confirmed live as a route line running
## diagonally off-screen instead of tracing the visible grid path. Subscribing
## camera setup to this signal instead (fired before the racy cascade even
## starts, not merely "early" within it) closes the ordering gap structurally
## rather than by connection-order luck.
## Key subscribers: MissionScene (camera position/zoom, GridVisual.configure()),
## MissionEconomy (gold-balance reset — added 2026-08-11, same "structural
## fix, not connection-order luck" rationale as the camera fix above; see
## mission_economy.gd's own class doc for the real ordering bug this closed).
signal grid_initialized(cols: int, rows: int, cell_size: float)


# =============================================================================
# Pathfinding System
# =============================================================================

## Tower placed/removed triggers deferred rebuild; also fires at INTERMISSION entry
## if BOSS destroyed a tower during preceding WAVE_ACTIVE.
## Key subscribers: Monster System (trigger path recalc), Wave Manager (secondary gate).
signal path_invalidated(affected_cells: Array)  ## Array[Vector2i], deduplicated union

## After all N route templates finish building at SCOUT start. Fires exactly once per SCOUT.
## Key subscribers: Wave Manager (gate — must not emit monster_spawn_requested until this fires).
signal templates_ready(spawn_count: int, build_duration_ms: float)

## Pathfinding emits when would_block_all_paths(footprint) returns true.
## primary_blocking_cell == Vector2i(-1, -1) means multi-cell interaction block.
## Key subscribers: Mission HUD (show blocked-placement indicator).
signal tower_placement_blocked(blocked_cells: Array, primary_blocking_cell: Vector2i)

# =============================================================================
# Damage & Status System
# =============================================================================

## Deferred one frame after tower_attacked or hero_auto_attacked. NEVER synchronous.
## Resource payload (5 fields). See ADR-0007 for canonical deferred dispatch pattern.
## Key subscribers: Monster System (apply HP reduction), Mission HUD.
signal monster_damage_taken(payload: MonsterDamageTaken)

## Emitted synchronously by Monster System's _pass1_damage(), the one place in
## the codebase that resolves monster_damage_taken's entity_id against a live
## MonsterEntity AND still has that entity (global_position included) in hand
## — DamageStatus (monster_damage_taken's own emitter) never has a position to
## give, only entity_id. Closes the KNOWN GAP flagged in Mission HUD's
## _on_monster_damage_taken() (2026-08-06): floating damage numbers previously
## had no real world position and were rendered as a stacked feed near the
## boss bar instead. Skipped entirely for a dead/already-removed entity_id
## (same guard _pass1_damage() already applies before this point).
## Also emitted for elemental reactions, bleed ruptures and shadow echoes. The
## damage type only colours the number (2026-12-29).
## Key subscribers: Mission HUD (floating damage number, positioned at the hit monster),
## ImpactFeedback, AudioCueDispatcher.
signal monster_damage_number_requested(payload: DamageNumberEvent)

## Lifesteal is emitted synchronously from the individual hit's hp_resolved
## signal in the monster damage pass, only for positive healing.
## Hero System must NOT re-emit from its hero_healed handler.
## Key subscribers: Hero System (apply HP gain and overheal clamp).
signal hero_healed(amount: int)

## Aggregate HP removed from a surviving monster during this physics tick.
## Excludes shield absorption. Per-hit lifesteal uses MonsterDamageTaken.hp_resolved.
signal monster_hp_absorbed(entity_id: int, absorbed: int)

## Deferred one frame from hero_incoming_damage after armor/resist mitigation applied.
## Sources: ELITE/BOSS attacks (hero-damage spec); see also the QA-only kill-hero key.
## Key subscribers: Hero System, Mission HUD, Audio.
signal hero_damage_taken(amount: int, source_type: int)

## An attacker's hit lands on the Hero, BEFORE mitigation (hero-damage spec §4.3).
## Resource payload (HeroIncomingDamageEvent). Emitted by Monster System when an
## ELITE/BOSS wind-up completes with the Hero still in range.
## Key subscribers: Damage & Status (armor/resist mitigation, then hero_damage_taken).
signal hero_incoming_damage(payload: HeroIncomingDamageEvent)

## An ELITE/BOSS locked the Hero and began its wind-up (hero-damage spec §4.3).
## Subscribers: Audio (wind-up warning cue). The wind-up presentation (telegraph) reads the
## monster's state directly instead of subscribing.
signal monster_hero_attack_winding_up(entity_id: int, windup_seconds: float)

## A monster began winding up a blow at `tower_id` (boss attack or siege slam,
## 2026-12-23). Emitted deferred like monster_hero_attack_winding_up.
## Subscribers: Audio (wind-up warning cue). The red marking under the tower
## reads the monster's state directly.
signal monster_tower_attack_winding_up(entity_id: int, tower_id: int, windup_seconds: float)

## An ELITE/BOSS Hero wind-up completed (wind-up presentation spec §4.2). `hit` is true when
## `hero_incoming_damage` was emitted, false when the Hero had left range (a whiff). Emitted
## DEFERRED (ADR-0001 Rule 2, physics caller). Announcement only: no simulation code branches on it.
## Subscribers: Audio (whiff cue).
signal monster_hero_attack_resolved(entity_id: int, hit: bool)

# =============================================================================
# Constellation System
# =============================================================================

## Valid geometric pattern fully placed.
## Key subscribers: Tower System, Mission HUD, Audio.
signal constellation_activated(
	pattern_id: String,
	grid_origin: Vector2i,
	bonus_type: String,
	bonus_value: float
)

## Pattern broken (tower destroyed or moved).
## Key subscribers: Tower System, Mission HUD.
signal constellation_deactivated(pattern_id: String, reason: String)

## First time a constellation pattern is completed in this playthrough.
## Key subscribers: Encyclopedia, Equipment Forge.
signal constellation_rune_discovered(rune_id: String, pattern_id: String)

# =============================================================================
# Tarot System
# =============================================================================

## At mission start (SCOUT phase). Modifiers resolve before Tarot rune effects.
## Key subscribers: Wave Manager, Monster System.
signal mission_modifier_applied(
	modifier_type: String,
	modifier_value: float,
	source_card_id: String
)

## First time a Tarot rune is unlocked in this playthrough.
## Key subscribers: Encyclopedia, Equipment Forge.
signal tarot_rune_discovered(rune_id: String, card_id: String)

## Player modifies deck at Sanctuary.
## Key subscribers: Save & Persistence, Tarot Deck UI.
signal tarot_deck_changed(active_card_count: int)

# =============================================================================
# Crafting System
# =============================================================================

## Crafting operation completes successfully.
## Key subscribers: Inventory, Mission HUD, Audio.
signal component_crafted(component_id: String, component_type: String, quality_tier: int)

## Crafting's repair action confirms a Common-material-only cost payment and
## mutates an existing damaged component in place (Rule 6). Documented in
## event-bus.md's catalogue (78 events, 2026-07-17) but missing from this
## file until Story 005 (Component Repair) added it — the mutation itself is
## a direct Inventory.clear_damaged_flag() call (ADR-0021 Criterion A), not
## an EventBus-subscribed side effect; this signal is purely the confirming
## notification, mirroring component_crafted's own emit-after-mutation order.
## Key subscribers: Mission HUD, Audio.
signal component_repaired(item_id: String, component_type: String)

## New recipe becomes available (tech unlock or first time materials available).
## Key subscribers: Encyclopedia, Crafting UI.
signal recipe_discovered(recipe_id: String, recipe_category: String)

# =============================================================================
# Menagerie System
# =============================================================================

## New creature created via Lure (Story 007, ADR-0026). Documented in
## ADR-0021's "Enables" note as already merged into event-bus.md's catalogue,
## but missing from this file until Story 007 added it.
## Key subscribers: Mission HUD, Encyclopedia.
signal creature_acquired(creature_id: int, species: String)

## Creature happiness value updates.
## Key subscribers: Resource Economy, Mission HUD.
## creature_id corrected from String to int (ADR-0026 Risks: matches
## ADR-0016/ADR-0021's int-typed instance-identity convention; the GDD's own
## prose said String, but the ADR is authoritative per the established
## "ADR corrects GDD" precedent from ADR-0024).
signal creature_happiness_changed(creature_id: int, new_happiness: float, quality_bonus: float)

## Breeding pen produces offspring.
## Key subscribers: Encyclopedia, Mission HUD.
signal creature_bred(offspring_id: int, species: String)

## Creature consumed in Equipment Forge operation. target_item_id corrected
## to int (ADR-0026 Risks) — minted via Inventory.reserve_instance_id() -> int.
## Key subscribers: Equipment Forge, Mission HUD.
signal creature_sacrificed(creature_id: int, target_item_id: int)

## Player moves creature out of habitat.
## Key subscribers: Resource Economy (reduce quality bonus).
signal creature_moved_to_breeding_pen(creature_id: int)

## Player returns creature to habitat.
## Key subscribers: Resource Economy (restore quality bonus).
signal creature_returned_from_breeding_pen(creature_id: int)

# =============================================================================
# Defense Building System
# =============================================================================

## Player unlocks a tech tree node.
## Key subscribers: Crafting (new recipes), Encyclopedia, Mission HUD.
signal tech_unlocked(tech_id: String, tech_category: String)

## New Sanctuary structure placed.
## Key subscribers: Mission HUD, Audio.
signal sanctuary_structure_built(structure_id: String, structure_type: String)

## A Sanctuary room asks the shell to switch rooms (e.g. an empty state's
## "Go to Defense Building" call to action). target_state is a
## TabStrip.TAB_TARGETS value; unknown targets are ignored.
## Key subscribers: SanctuaryUI (routes it like a tab click).
signal sanctuary_room_requested(target_state: StringName)

## An already-built Sanctuary structure gains a permanent upgrade (player-
## requested Building Upgrade System, design/gdd/building-upgrade.md Rule 6 —
## added 2026-08-11). Building Upgrade only emits this; it owns no
## mechanical effect itself. Which system reacts (Menagerie for Habitat
## Expansion, a future consumer for Watchtower) and what the effect is are
## deliberately undefined scaffolding, mirroring sanctuary_structure_built's
## own decoupled precedent.
## Key subscribers: none yet — proposed, not yet adopted by a consumer.
signal structure_upgraded(structure_id: String, upgrade_id: String)

## An upgrade's last unmet requirements/cost entry becomes satisfied —
## VISIBLE_LOCKED -> PURCHASABLE (player-requested Building Upgrade System,
## design/gdd/building-upgrade.md Rule 6a — added 2026-08-12 design review,
## Story 004/TR-buildupgrade-004). Fires only on that edge, never on every
## re-evaluation while already PURCHASABLE, and never again for the same
## upgrade_id once it reaches PURCHASED; re-armable if the upgrade later
## reverts to VISIBLE_LOCKED (Rule 4) and becomes PURCHASABLE again.
## Key subscribers: Sanctuary UI — drives its Connection Badge on the
## Equipment Forge tab (sanctuary-ui.md Core Rule 2 Tuning Knobs).
signal building_upgrade_became_purchasable(upgrade_id: String)

## Player combines 4 owned crafted tower components into a new, placeable
## TowerBlueprintData (player-requested Tower Assembly, design/quick-specs/
## tower-assembly-2026-08-11.md). Not part of Building Upgrade (Story 004) —
## restored here because src/core/tower_assembly/tower_assembly.gd and its
## own 12-test suite already depend on this exact signal existing (pre-
## existing, uncommitted 2026-08-11 work found while implementing this
## story; removing it would break that unrelated system, not just revert
## scope creep). Fires only after the new blueprint is already registered
## via GameDataRegistry — a subscriber can immediately query it.
## Key subscribers: Mission HUD (Tower Build Panel refresh), Encyclopedia, Audio.
signal tower_assembled(tower_id: String, display_name: String)

# =============================================================================
# Inventory System
# =============================================================================

## Item added to inventory.
## Key subscribers: Mission HUD, Crafting (recipe availability).
signal item_added(item_id: String, item_type: String, quantity: int)

## Item consumed or discarded.
## Key subscribers: Mission HUD, Crafting.
signal item_removed(item_id: String, item_type: String, quantity: int)

## Mid-mission pickup could not be stored (inventory full, no room in any
## stack). Fires instead of item_added; not queued or retried — the pickup
## is lost (Epic 03 Story 005, AC-15).
## Key subscribers: Mission HUD (toast/notification).
signal item_pickup_rejected(item_id: String, item_type: String, quantity: int, reason: String)

## Equipment change at Sanctuary.
## Key subscribers: Hero System (stat recalc), Damage & Status, Mission HUD.
signal equipment_slot_changed(slot: String, new_item_id: String, previous_item_id: String)

## Slot expansion tier completed (Story 003, TD-inv-003 item 2). Fires after
## Inventory.attempt_expand_slots() succeeds — materials already consumed,
## _slots already grown. new_tier is the tier just reached (1-5);
## new_slot_count matches SlotExpansionCostTable's slots_after for that tier.
## Key subscribers: Mission HUD / Inventory Screen (GDD's "Herald Gold flash"
## milestone moment — not yet wired to a visual, this signal existing is the
## prerequisite for that future work).
signal slot_expansion_completed(new_tier: int, new_slot_count: int)

# =============================================================================
# Resource Economy System
# =============================================================================

## Drop resolved after monster_died or wave_completed.
## Key subscribers: Inventory, Mission HUD.
signal materials_earned(material_type: String, quantity: int, source: String)

## Crafting or Equipment Forge consumes materials.
## Key subscribers: Inventory, Mission HUD.
signal materials_spent(material_type: String, quantity: int, destination: String)

## Player's gold balance changes (earned from drops, spent on placements/sells).
## source examples: "monster_drop", "tower_placed", "tower_sold".
## Key subscribers: Tower System (Gate 2 gold cache), Mission HUD.
signal resources_changed(gold: int, source: StringName)

## Persistent Sanctuary gold changed (SanctuaryGold, resource-economy.md Rule 11).
## delta > 0: banked from a finished mission (source "mission_bank");
## delta < 0: spent in the Equipment Forge ("forge_craft", "forge_imbue",
## "forge_rune_slot"). Key subscribers: Sanctuary resource header, Mission Outcome.
signal sanctuary_gold_changed(balance: int, delta: int, source: StringName)

## Menagerie Rehoming (design/quick-specs/menagerie-rehoming-2026-11-05.md):
## old_creature_id was replaced in place by new_creature_id with a fresh
## temperament. Key subscribers: Menagerie screen.
signal creature_rehomed(old_creature_id: int, new_creature_id: int, species_id: String, trait_id: String, grade: int)

## The player picked who follows the hero into missions (-1: nobody).
## Emitted by: Menagerie. Key subscribers: Menagerie screen.
signal creature_companion_changed(creature_id: int)

## A creature ate `treat`; `loved`: it was its favourite
## (design/quick-specs/creature-care-2026-12-28.md).
## Emitted by: Menagerie. Key subscribers: Audio.
signal creature_fed(creature_id: int, treat: StringName, loved: bool)

## A creature was petted. Emitted by: Menagerie. Key subscribers: Audio.
signal creature_petted(creature_id: int, species_id: StringName)

## A creature's bond with the player reached `rank`.
## Emitted by: Menagerie. Key subscribers: Menagerie screen, Audio.
signal creature_bond_rank_up(creature_id: int, rank: int)

# =============================================================================
# Tower Mastery System
# =============================================================================

## Hero proximity timer increments for a tower.
## Key subscribers: Mission HUD.
signal mastery_progress_updated(tower_id: int, skill_id: String, progress_percent: float)

## Proximity threshold reached — skill added to learned library. Emitted by
## Hero Skill Tree's node-purchase path only (hero-skill-tree.md Rule 9) —
## Tower Mastery itself no longer emits this directly as of the 2026-08-31
## Rule 13 revision; see skill_tree_point_earned below for its own trigger.
## Key subscribers: Hero Skill Build, Encyclopedia, Mission HUD.
signal skill_unlocked(skill_id: String, source_tower_id: int)

# =============================================================================
# Hero Skill Tree System (design/gdd/hero-skill-tree.md)
# =============================================================================

## Tower Mastery crossing a mastery_threshold_seconds multiple grants one
## spendable point in `archetype`'s pool — unconditional, emitted forever,
## never itself checking or mutating Hero Skill Tree's node state (Formula 3).
## Key subscribers: Hero Skill Tree, Mission HUD.
signal skill_tree_point_earned(archetype: String, source_tower_id: int)

## Fires instead of skill_tree_point_earned when the crediting archetype's
## own 4-node chain is already fully unlocked but at least one other
## archetype still has a locked node (Rule 3b) — the point converts to the
## shared, archetype-agnostic overflow pool instead of being lost.
## Key subscribers: Hero Skill Tree, Mission HUD.
signal skill_tree_overflow_point_earned(source_tower_id: int)

## A Minor node was purchased at Sanctuary (Formula 2's Minor branch) — never
## fired for a Choice node purchase, which fires skill_unlocked instead.
## Key subscribers: Mission HUD, Encyclopedia.
signal skill_tree_node_unlocked(archetype: String, node_index: int)

## A branch node, keystone or bridge was bought or retrained at Sanctuary
## (hero-skill-tree-expansion spec §7.2). `slot` is fork_1/fork_2/keystone,
## or "bridge" with an empty `archetype`. Key subscribers: Hero (tree stat
## bucket), SetEffectController (tree effects), Hero Skill Tree screen.
signal skill_tree_branch_changed(archetype: String, slot: String)

## Fires the instant a build_signature's hero-proximity state flips (entered
## or exited range) — added 2026-08-13 (Epic 06 Story 013's Audio
## Requirement d) to give the enter-range-tick/pause-descending-tone stinger
## pair a real discrete trigger. `mastery_progress_updated` deliberately
## cannot serve this role: it only fires while actively accruing, so
## "stopped firing" is an absence, not an event — exactly the "timeout
## heuristic, not an explicit signal" gap tower-mastery_feedback.gd's own
## visual pause-detection already documented as a known limitation. Emitted
## from TowerMastery._recompute_signatures_in_range() by diffing the
## previous and new in-range sets, not from tick() (which only runs for
## already-in-range signatures) — this is a state-transition signal, not a
## per-frame status broadcast.
## Key subscribers: Audio.
signal tower_mastery_proximity_changed(build_signature: String, in_range: bool)

# =============================================================================
# Equipment Forge System
# =============================================================================

## Forge operation produces hero gear.
## Key subscribers: Inventory, Mission HUD, Audio.
signal hero_equipment_crafted(item_id: String, item_type: String, quality_tier: int)

## Rune imbued into hero equipment.
## Key subscribers: Hero System (stat update), Mission HUD.
signal item_rune_imbued(item_id: String, rune_id: String, rune_source: String)

## An item bought an extra rune slot with Ascendant Shards (Ascension reward,
## 2026-11-03). Key subscribers: Equipment Forge screen (refresh).
signal item_rune_slot_added(item_id: String, rune_slot_count: int)

# =============================================================================
# Hero Skill Build System
# =============================================================================

## Player assigns a skill to an active slot at Sanctuary.
## Key subscribers: Hero System, Mission HUD.
signal active_skill_equipped(slot_index: int, skill_id: String)

## Active skill combination resolves to a new Ultimate.
## Key subscribers: Hero System, Mission HUD.
signal ultimate_skill_changed(ultimate_id: String)

# =============================================================================
# Save & Persistence System
# =============================================================================

## Sanctuary state serialised to disk.
## Key subscribers: Mission HUD (show save indicator).
signal game_saved(save_slot: int, timestamp: float)

## Save file loaded (game start or post-defeat return).
## IMPORTANT: Save & Persistence must NOT emit this from its own _ready().
##   Must call_deferred so all subscribers have connected first (EC-10).
##   Sanctuary systems must also pull initial state directly on _ready() —
##   this event handles subsequent changes, not initial load.
## Key subscribers: All Sanctuary systems.
signal sanctuary_state_restored(save_slot: int)

# =============================================================================
# Mission Select System
# =============================================================================

## Player confirms a mission from the select screen.
## Key subscribers: Wave Manager (prepare parameters), Mission HUD.
signal mission_selected(mission_id: String)

## Player toggles a run modifier on/off.
## Key subscribers: Wave Manager, Tarot System.
signal run_modifier_selected(modifier_id: String, modifier_value: float)

## Player confirms launch with current modifiers.
## `difficulty_tier` added by Story 006 (epic-04-wave-manager, 2026-07-05) —
## Wave Manager reads it directly off this signal (GDD wave-manager.md Rule 8
## says Wave Manager "Reads difficulty_tier: int from the mission launch
## data"); the field did not exist on this signal until this story added it.
## Key subscribers: Wave Manager, Save & Persistence (pre-mission checkpoint).
signal mission_launched(mission_id: String, modifiers: PackedStringArray, difficulty_tier: int)

## A won mission was recorded in Mission Select's completion ledger (fires on
## MISSION_COMPLETE, after the record is written). Added 2026-11-03 with
## campaign unlocks: a clear can open the next map or the next tier.
## Key subscribers: Mission Outcome screen (unlock callout).
signal mission_completion_recorded(mission_id: String, difficulty_tier: int)

## An Ascension victory paid Ascendant Shards (AscensionRewards). Fires just
## before mission_completion_recorded. `first_clear` = the bounty for the
## first clear of that rank on that map is included in `amount`.
## Key subscribers: Mission Outcome screen (shard line).
signal ascension_shards_awarded(amount: int, first_clear: bool)

# =============================================================================
# Encyclopedia System
# =============================================================================

## Any discovery event triggers an entry addition.
## Key subscribers: Mission HUD (discovery notification).
signal encyclopedia_entry_added(category: String, entry_id: String)
