class_name AudioCueDispatcher
extends Node

## Data-driven one-shot cue dispatch — Story 003 (epic-12-audio-system).
##
## GDD source: design/gdd/audio-system.md — Core Rules 3-4, AC Group 3.
##
## Core Rule 4's own requirement: dispatch is generic — one lookup path keyed
## by event name, never a per-event `match` statement deciding what to play.
## The individual `.connect()` calls below are unavoidable signal *wiring*
## (GDScript signals aren't reflectively enumerable the way a real event-name
## string dispatch would be) — each one forwards into the single
## `dispatch_cue()` entry point, which is where all the actual per-event
## *behavior* difference is data (the `AudioCueMap` entry), not code.
##
## Real audio content is still nearly nonexistent (OQ-2, largely out of this
## epic's scope) — most cues have no `AudioCueEntry.stream` assigned, so most
## dispatches remain a routing/attenuation exercise only, matching this
## project's "mechanism real, content placeholder" convention (Diorama,
## Music/Ambient's own Story 002). **2026-08-28 (S9-03, audio content pilot)**:
## for the small number of entries that DO carry a real `stream` (currently
## Tower Mastery's 3 stingers — `assets/data/audio/audio_cue_map.tres`),
## playback is now genuinely real — see `_play_stream()` below. A cue with no
## `stream` still dispatches (routing/ducking/voice-limiting all still run
## against it, per this class's own tests) but produces no sound, which is
## the correct behavior for an unauthored cue, not a bug.
##
## World-space distance attenuation (Formula F2) needs a real distance value. The project has no
## scrolling/following camera (fixed top-down viewport showing the whole grid), so "camera focus
## point" is read as the Hero's position — the player's actual point of reference. `dispatch_cue()`
## accepts `distance` directly so Formula F2's own math is fully real and testable. The
## signal-driven wiring below computes a real cell-distance for the two cues whose source is away
## from the Hero (`tower_placed`, `tower_attacked`), tracked purely through existing EventBus
## signals — no new signal, no cross-scene node reference. `hero_damage_taken` and
## `hero_skill_activated` originate AT the Hero (the listener), so `distance = 0.0` for those two
## is not a placeholder — it's correct: a cue that happens at the listener's own position is
## always full volume under Formula F2's clamp.

const MAX_AUDIBLE_RADIUS: float = 15.0  ## Tuning Knobs default (Formula F2, R)

## Default content-authored cue map (S9-03) — loaded in `_ready()` if no
## `cue_map` was already injected (tests always inject their own fixtures via
## `set_cue_map()` immediately after `add_child()`, before emitting any real
## event, so this default is only ever observed in real gameplay).
const DEFAULT_CUE_MAP_PATH: String = "res://assets/data/audio/audio_cue_map.tres"

## Fixed-size pool of `AudioStreamPlayer`s, pre-allocated once — per this
## project's own zero-alloc-in-hot-paths convention (`.claude/rules/engine-code.md`),
## a one-shot cue must never spawn-then-free a node per dispatch. Sized to
## `combat_impact`'s own voice cap (`VoiceLimiter.DEFAULT_FAMILY_CAPS`, the
## largest family), the loosest realistic simultaneous-cue ceiling — beyond
## that, the oldest-still-playing player in the pool is stolen and restarted,
## mirroring `VoiceLimiter`'s own oldest-voice-steal policy (Core Rule 5) so
## a saturated pool degrades the same way a saturated family already does,
## rather than silently dropping the newest sound.
## Four more (2026-12-30) for the `tower_shot` family, so firing towers don't take the hits' players.
const PLAYER_POOL_SIZE: int = 16

## A pack of elites can wind up in the same frame; one warning per window keeps it from becoming a
## wall of sound (wind-up presentation spec §7).
const WINDUP_WARNING_MIN_GAP_MSEC: int = 250
## Hero skill status cue (2026-11-03, design/quick-specs/status-pips-2026-11-03.md):
## an area skill hits many monsters in one cast, so one cue per window.
const HERO_STATUS_MIN_GAP_MSEC: int = 150
## Skill secondary effects that leave a status on the monster (chain/fork/
## lifesteal_bonus/none don't).
const HERO_STATUS_EFFECTS: Array[String] = [
	"slow", "knockback", "armor_shred", "dot_burn", "dot_poison", "dot_bleed", "dot_haemorrhage", "stun",
]
var _last_windup_warning_msec: int = -WINDUP_WARNING_MIN_GAP_MSEC
var _last_hero_status_msec: int = -HERO_STATUS_MIN_GAP_MSEC

## `tower_placement_blocked` can fire every frame while the cursor hovers a blocked cell; event-driven
## `ui_denied` is limited to one per window (UI audio cues spec §3). Button-press denials are not limited.
const DENIED_EVENT_MIN_GAP_MSEC: int = 300
var _last_denied_event_msec: int = -DENIED_EVENT_MIN_GAP_MSEC

## A tower volley can kill a whole cluster in one frame; one death cue per window keeps deaths from
## stealing every combat_impact voice from tower hits (2026-10-05 placeholder cue pass).
const MONSTER_DIED_MIN_GAP_MSEC: int = 70
## Last death cue time per cue name (one window per family, see _dispatch_monster_deaths).
var _last_monster_died_msec: Dictionary[StringName, int] = {}

## Monster vocals (monster sounds slice 2, 2026-12-20): a family grunt when a monster's attack lands
## on the hero, a pained yelp when one hit deals a heavy share of its max HP (ImpactFeedback's
## HEAVY_HIT_FRACTION, the same hits that shake the camera and knock the body back) and leaves it
## alive. One cue per family per window each.
const MONSTER_GRUNT_MIN_GAP_MSEC: int = 120
const MONSTER_HURT_MIN_GAP_MSEC: int = 250
var _last_monster_vocal_msec: Dictionary[StringName, int] = {}
## Footsteps (monster sounds slice 3, 2026-12-20): the stomp family (brutes, elites, bosses) thuds
## once per lane cell entered, spatial, at most one footfall per MONSTER_FOOTSTEP_MIN_GAP_MSEC
## across all stompers, so a pack reads as a steady rumble instead of a machine gun.
const MONSTER_FOOTSTEP_MIN_GAP_MSEC: int = 160
const MONSTER_FOOTSTEP_CUE: StringName = &"monster_footstep_stomp"
const BOSS_FOOTSTEP_CUE: StringName = &"monster_footstep_boss"
## All support towers together hum at most this often.
const AURA_MIN_GAP_MSEC: int = 1400
var _last_aura_msec: int = -AURA_MIN_GAP_MSEC
var _last_monster_footstep_msec: int = -MONSTER_FOOTSTEP_MIN_GAP_MSEC
## Entity ids of live stomp-family monsters (true for a boss), filled on spawn (one family lookup per monster).
var _stomper_ids: Dictionary[int, bool] = {}
## Live monsters, cached from monster_spawned / monster_cell_entered (the attack events only carry
## an entity id): monster id, last cell and max HP. Erased on death and breach.
var _monster_ids: Dictionary[int, StringName] = {}
var _monster_cells: Dictionary[int, Vector2i] = {}
var _monster_hp_max: Dictionary[int, float] = {}
## Heavy hits waiting one frame (entity id -> hit position), so a hit that killed is dropped once
## its death arrives and only the death cue plays. `_pending_hurt_frame` is the frame they came in.
var _pending_hurt: Dictionary[int, Vector2] = {}
var _pending_hurt_frame: int = -1

## Sentinel for "no hero_position_changed observed yet this mission" — distinct from any real cell.
const UNKNOWN_CELL: Vector2i = Vector2i(-1, -1)
## Formula F2's "camera focus point": the Hero's last known grid cell, tracked via the existing
## hero_position_changed signal (no new signal, no cross-scene reference).
var _hero_cell: Vector2i = UNKNOWN_CELL
## tower_id -> grid_position, populated from tower_placed and erased on tower_removed — the same
## "cache from one event, read from another" pattern MonsterManager's own _entity_lookup uses.
var _tower_cells: Dictionary[int, Vector2i] = {}

## Firing sounds (2026-12-30): each placed tower's cue (see tower_shot_cue), played as its shot
## leaves; tower_attacked is the hit. One cue per family per window, so a battery of archers
## reads as a volley and a tripled game speed doesn't machine-gun.
const TOWER_SHOT_MIN_GAP_MSEC: int = 90
var _tower_shot_cues: Dictionary[int, StringName] = {}
var _last_tower_shot_msec: Dictionary[StringName, int] = {}

## Path traps (2026-12-13, slice 3): each laid trap's cell and its TrapResource.effect, so a
## trigger plays its own spatial cue (trap_triggered_spikes / _tar / _snare).
var _trap_cells: Dictionary[int, Vector2i] = {}
var _trap_effects: Dictionary[int, String] = {}
## Several traps (or a Tar Pit pulsing on a crowd) can fire in the same frame; one cue of each kind
## per window keeps a trap-lined lane from drowning out tower hits.
const TRAP_CUE_MIN_GAP_MSEC: int = 90
var _last_trap_cue_msec: Dictionary[StringName, int] = {}

## Elemental reactions (2026-12-13, slice 2): a Combust splash or a crit volley can set off several
## reactions in one frame; one cue per reaction kind per window keeps them a punch, not a roar.
const REACTION_CUE_MIN_GAP_MSEC: int = 80
var _last_reaction_cue_msec: Dictionary[StringName, int] = {}

## Events that were silent until 2027-01-02: one cue per kind per window, as a pack can
## dive, charge or split in the same frame.
const EVENT_CUE_MIN_GAP_MSEC: int = 120
var _last_event_cue_msec: Dictionary[StringName, int] = {}
## Gate strength as last heard, so only a loss sounds (-1 = nothing heard this mission).
var _gate_strength: int = -1
## MissionObjectives.Status as last heard; once the mission is over its own sting covers it.
var _objective_status: int = MissionObjectives.Status.OPEN
var _mission_over: bool = false

var cue_map: AudioCueMap
var _lookup: Dictionary[StringName, AudioCueEntry] = {}

## Pre-allocated playback pool (see `PLAYER_POOL_SIZE`) — built once in
## `_ready()`, never resized at runtime.
var _players: Array[AudioStreamPlayer] = []
var _next_player_index: int = 0
var _voices: Dictionary[AudioStreamPlayer, int] = {}
var _families: Dictionary[AudioStreamPlayer, StringName] = {}
var _priorities: Dictionary[AudioStreamPlayer, int] = {}
# Independent random stream keeps sound variation out of combat rolls.
var _variation: RandomNumberGenerator = RandomNumberGenerator.new()

## Story 004 (Ducking and Voice Limiting): registers a voice against its
## family's cap on every dispatch. Wiring this into the live dispatch path
## was deliberately deferred by Story 004's own Definition of Done (Story
## 003 owns triggering a cue; Story 004 only owns what happens once a
## family is at/beyond capacity) — this closes that documented follow-up.
var voice_limiter: VoiceLimiter = VoiceLimiter.new()

var _last_played_event: StringName = &""
var _last_played_bus: StringName = &""
var _last_effective_volume_linear: float = 0.0
var _dispatch_count: int = 0
var _last_dispatch_voice_id: int = -1

## Stored so `_exit_tree()` can actually disconnect the anonymous lambdas
## `_connect_all_events()` wires below — a bare `.connect(func...)` call has
## no reference to disconnect later, which would silently violate this
## project's own EventBus Rule 6 ("every subscriber MUST disconnect in
## `_exit_tree()`") the moment this node is ever created/freed outside the
## permanent Autoload tree (e.g. in a future test or refactor).
var _connected_signals: Array[Signal] = []
var _connected_callables: Array[Callable] = []


func _ready() -> void:
	if cue_map == null:
		cue_map = ResourceLoader.load(DEFAULT_CUE_MAP_PATH) as AudioCueMap
		if cue_map == null:
			push_error("AudioCueDispatcher: failed to load %s — falling back to an empty cue map." % DEFAULT_CUE_MAP_PATH)
			cue_map = AudioCueMap.new()
	_rebuild_lookup()
	_connect_all_events()
	_build_player_pool()
	_create_ui_binder()
	voice_limiter.sidechain_started.connect(set_process.bind(true))
	set_process(false)  # only runs for a live ducking envelope or a waiting hurt cue


## Auto-hooks every button in the tree for click/confirm/cancel/denial cues. `PROCESS_MODE_ALWAYS` so
## the binder keeps working for always-processing Pause Menu buttons while the tree is paused.
func _create_ui_binder() -> void:
	var existing: UiAudioBinder = get_node_or_null("UiAudioBinder") as UiAudioBinder
	if existing != null:
		# Re-entered dispatcher: make sure the surviving binder is live (setup is idempotent).
		existing.setup(dispatch_cue, get_tree())
		return
	var binder := UiAudioBinder.new()
	binder.name = "UiAudioBinder"
	binder.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(binder)
	binder.setup(dispatch_cue, get_tree())


func _build_player_pool() -> void:
	if not _players.is_empty():
		return
	for i in range(PLAYER_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "CuePlayer%d" % i
		add_child(player)
		player.finished.connect(_release_player.bind(player))
		_players.append(player)


## Ticks Formula F3's sidechain duck envelopes once per frame. Uses this
## project's default `PROCESS_MODE_INHERIT` — while `get_tree().paused` is
## true (`PauseMenu`'s own mechanism), this simply stops being called, which
## is exactly Core Rule 7's "freeze exactly where it is" requirement with no
## bespoke pause-handling needed here.
func _process(delta: float) -> void:
	voice_limiter.tick_sidechain(delta)
	flush_pending_hurt()
	if _pending_hurt.is_empty() \
			and voice_limiter.get_sidechain_state(VoiceLimiter.SFX_TO_AMBIENT) == VoiceLimiter.SidechainState.RESTING \
			and voice_limiter.get_sidechain_state(VoiceLimiter.UI_TO_MUSIC_AND_SFX) == VoiceLimiter.SidechainState.RESTING:
		set_process(false)


func _exit_tree() -> void:
	for player: AudioStreamPlayer in _players:
		_release_player(player)
	for i in range(_connected_signals.size()):
		if _connected_signals[i].is_connected(_connected_callables[i]):
			_connected_signals[i].disconnect(_connected_callables[i])
	_connected_signals.clear()
	_connected_callables.clear()


## Replaces the active cue map and rebuilds the runtime lookup — used by
## tests to inject fixtures without touching real content authoring.
func set_cue_map(map: AudioCueMap) -> void:
	cue_map = map
	_rebuild_lookup()


func _rebuild_lookup() -> void:
	_lookup.clear()
	for entry: AudioCueEntry in cue_map.entries:
		_lookup[entry.event_name] = entry


func _dispatch_windup_warning() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_windup_warning_msec < WINDUP_WARNING_MIN_GAP_MSEC:
		return
	_last_windup_warning_msec = now
	dispatch_cue(&"monster_windup_warning")


## A hero skill hit that applies a status: `hero_status_<effect>` when authored,
## else the generic `hero_status_applied`; one per HERO_STATUS_MIN_GAP_MSEC.
func _dispatch_hero_status(payload: HeroSkillAttackEvent) -> void:
	var data: HeroSkillEffectResource = payload.effect
	if data == null:
		var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(payload.skill_id)
		data = skill.effect_data if skill != null else null
	if data == null or not HERO_STATUS_EFFECTS.has(data.secondary_effect):
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_hero_status_msec < HERO_STATUS_MIN_GAP_MSEC:
		return
	_last_hero_status_msec = now
	_dispatch_with_variant(StringName("hero_status_%s" % data.secondary_effect), &"hero_status_applied")


## The death-sound family of a monster (monster sounds, 2026-12-20): flyers are
## &"flutter", everything else follows its 3D body's gait (UnitModel3D.GaitStyle):
## &"march" (goblins and other walkers), &"stomp" (brutes and bosses), &"hop"
## (slimes and sacs) or &"scurry" (small critters).
## Example: `AudioCueDispatcher.monster_sound_family(&"bog_slime")` -> &"hop"
static func monster_sound_family(monster_id: StringName) -> StringName:
	var res: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
	var flying: bool = res != null and res.is_flying()
	var model_id: StringName = UnitModel3D.MODEL_ALIAS.get(monster_id, monster_id)
	match UnitModel3D.gait_style_for(model_id, flying):
		UnitModel3D.GaitStyle.FLUTTER:
			return &"flutter"
		UnitModel3D.GaitStyle.STOMP:
			return &"stomp"
		UnitModel3D.GaitStyle.HOP:
			return &"hop"
		UnitModel3D.GaitStyle.SCURRY:
			return &"scurry"
	return &"march"


## True for a boss whose steps are felt: a heavy walker, not a flyer or a slime.
## Example: if AudioCueDispatcher.is_heavy_boss(payload.monster_id): shake()
static func is_heavy_boss(monster_id: StringName) -> bool:
	var res: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
	return res != null and res.tier == MissionRating.BOSS_TIER and monster_sound_family(monster_id) == &"stomp"


## Plays a death cue for each killed monster in `payloads`: `monster_died_<family>`
## (see monster_sound_family) from where it fell, or the generic `monster_died`
## when the family has no cue. A burst collapses to one cue per family per
## MONSTER_DIED_MIN_GAP_MSEC window, so a mixed pack still reads as goblins plus
## slimes. Monsters swept away at wave end (kill_source "wave_end") are silent.
func _dispatch_monster_deaths(payloads: Array) -> void:
	var now: int = Time.get_ticks_msec()
	for payload: MonsterDiedEvent in payloads:
		if payload != null:
			_forget_monster(payload.entity_id)
		if payload == null or payload.kill_source == "wave_end":
			continue
		var variant := StringName("monster_died_%s" % monster_sound_family(payload.monster_id))
		var cue: StringName = variant if _lookup.has(variant) else &"monster_died"
		if now - _last_monster_died_msec.get(cue, -MONSTER_DIED_MIN_GAP_MSEC) < MONSTER_DIED_MIN_GAP_MSEC:
			continue
		_last_monster_died_msec[cue] = now
		var cell := Vector2i(floori(payload.world_position.x / MonsterManager.CELL_SIZE),
				floori(payload.world_position.y / MonsterManager.CELL_SIZE))
		dispatch_cue(cue, _hero_distance_to(cell))


## Remembers a spawned monster's id, cell and HP for its later grunt and yelp cues.
func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	if payload == null:
		return
	_monster_ids[payload.entity_id] = payload.monster_id
	_monster_cells[payload.entity_id] = payload.grid_position
	_monster_hp_max[payload.entity_id] = payload.hp_max
	if monster_sound_family(payload.monster_id) == &"stomp":
		_stomper_ids[payload.entity_id] = is_heavy_boss(payload.monster_id)


func _forget_monster(entity_id: int) -> void:
	_monster_ids.erase(entity_id)
	_monster_cells.erase(entity_id)
	_monster_hp_max.erase(entity_id)
	_stomper_ids.erase(entity_id)
	_pending_hurt.erase(entity_id)


## Updates a live monster's cell and, for the stomp family, plays a footfall from that cell
## (throttled across all stompers, see MONSTER_FOOTSTEP_MIN_GAP_MSEC).
## Example: `_on_monster_cell_entered(7, Vector2i(4, 2))` thuds if monster 7 is a brute.
func _on_monster_cell_entered(entity_id: int, grid_cell: Vector2i) -> void:
	if not _monster_ids.has(entity_id):
		return
	_monster_cells[entity_id] = grid_cell
	if not _stomper_ids.has(entity_id) or not _lookup.has(MONSTER_FOOTSTEP_CUE):
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_monster_footstep_msec < MONSTER_FOOTSTEP_MIN_GAP_MSEC:
		return
	_last_monster_footstep_msec = now
	dispatch_cue(BOSS_FOOTSTEP_CUE if _stomper_ids[entity_id] else MONSTER_FOOTSTEP_CUE, _hero_distance_to(grid_cell))


## Plays `monster_<kind>_<family>` for a known live monster from its last cell, at most once per
## family per `min_gap_msec`. Unknown monsters and unauthored families stay silent.
## Example: `_dispatch_monster_vocal(7, &"grunt", MONSTER_GRUNT_MIN_GAP_MSEC)`
func _dispatch_monster_vocal(entity_id: int, kind: StringName, min_gap_msec: int) -> void:
	if not _monster_ids.has(entity_id):
		return
	var cue := StringName("monster_%s_%s" % [kind, monster_sound_family(_monster_ids[entity_id])])
	if not _lookup.has(cue):
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_monster_vocal_msec.get(cue, -min_gap_msec) < min_gap_msec:
		return
	_last_monster_vocal_msec[cue] = now
	dispatch_cue(cue, _hero_distance_to(_monster_cells.get(entity_id, _hero_cell)))


## Queues a pained yelp for a heavy hit (at least ImpactFeedback.HEAVY_HIT_FRACTION of the
## monster's max HP, as dealt after guard and before shields); flush_pending_hurt plays it a frame
## later if the monster is still alive.
func _on_monster_hit(entity_id: int, world_position: Vector2, amount: int) -> void:
	if not _monster_hp_max.has(entity_id):
		return
	if float(amount) < ImpactFeedback.HEAVY_HIT_FRACTION * _monster_hp_max[entity_id]:
		return
	if _pending_hurt.is_empty():
		_pending_hurt_frame = Engine.get_process_frames()
	_pending_hurt[entity_id] = world_position
	set_process(true)  # _process flushes it


## Plays the queued yelps of monsters that survived their heavy hit (deaths erase theirs), from
## where they were hit. Runs every frame from _process; entries from the current frame wait.
func flush_pending_hurt(force: bool = false) -> void:
	if _pending_hurt.is_empty() or (not force and Engine.get_process_frames() <= _pending_hurt_frame):
		return
	for entity_id: int in _pending_hurt:
		var pos: Vector2 = _pending_hurt[entity_id]
		_monster_cells[entity_id] = Vector2i(floori(pos.x / MonsterManager.CELL_SIZE),
				floori(pos.y / MonsterManager.CELL_SIZE))
		_dispatch_monster_vocal(entity_id, &"hurt", MONSTER_HURT_MIN_GAP_MSEC)
	_pending_hurt.clear()


## Every attempt (first launch or a Retry) starts the spatial cache clean — a tower cell or Hero
## position cached from a previous attempt must never leak into the next one.
func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_hero_cell = UNKNOWN_CELL
	_gate_strength = -1
	_mission_over = false
	_tower_cells.clear()
	_tower_shot_cues.clear()
	_trap_cells.clear()
	_trap_effects.clear()
	_monster_ids.clear()
	_monster_cells.clear()
	_monster_hp_max.clear()
	_stomper_ids.clear()
	_pending_hurt.clear()


## The firing cue of a placed tower, `tower_fired_<family>`: its AttackStyle look, so it sounds
## like the shot you see, with magic split by element (arcane when it has none).
## Example: a Frostbolt Turret -> &"tower_fired_frost", a Trebuchet -> &"tower_fired_siege"
static func tower_shot_cue(tower: TowerPlacedEvent) -> StringName:
	var family: String = AttackStyle.resolve(tower.archetype, tower.tier, tower.weapon_component_id)
	if family == AttackStyle.MAGIC:
		family = tower.element if tower.element != "" else "arcane"
	return StringName("tower_fired_%s" % family)


## Plays a tower's firing cue from where it stands. Boss towers whose weapon never looses a shot
## (maul, boulder, tongue...) have cues of their own and no entry here.
func _dispatch_tower_shot(tower_id: int) -> void:
	var cue: StringName = _tower_shot_cues.get(tower_id, &"")
	var now: int = Time.get_ticks_msec()
	if cue == &"" or now - _last_tower_shot_msec.get(cue, -TOWER_SHOT_MIN_GAP_MSEC) < TOWER_SHOT_MIN_GAP_MSEC:
		return
	_last_tower_shot_msec[cue] = now
	_dispatch_spatial(cue, _tower_cells[tower_id])


## Remembers a laid trap's cell and effect for its trigger cue.
func _on_trap_placed(trap_id: int, trap_kind: StringName, world_position: Vector2) -> void:
	var res: TrapResource = PathTraps.catalog().get(trap_kind) as TrapResource
	_trap_effects[trap_id] = res.effect if res != null else "spikes"
	_trap_cells[trap_id] = Vector2i(floori(world_position.x / MonsterManager.CELL_SIZE),
			floori(world_position.y / MonsterManager.CELL_SIZE))


## Plays the per-effect trap cue (spike thunk, tar squelch, jaw snap) at the trap's cell, at most
## once per TRAP_CUE_MIN_GAP_MSEC per kind.
func _dispatch_trap_triggered(trap_id: int) -> void:
	var cue: StringName = StringName("trap_triggered_%s" % _trap_effects.get(trap_id, "spikes"))
	var now: int = Time.get_ticks_msec()
	if now - _last_trap_cue_msec.get(cue, -TRAP_CUE_MIN_GAP_MSEC) < TRAP_CUE_MIN_GAP_MSEC:
		return
	_last_trap_cue_msec[cue] = now
	_dispatch_with_variant(cue, &"trap_triggered", _hero_distance_to(_trap_cells.get(trap_id, _hero_cell)))


## Plays `elemental_reaction_<reaction>` (Combust whoosh-boom, Shatter glass crack, Scald steam hiss) at the
## monster's cell, at most once per REACTION_CUE_MIN_GAP_MSEC per kind. Unauthored reactions
## stay silent (no generic fallback cue exists).
## Example: `_dispatch_elemental_reaction(&"combust", Vector2(320, 96))`
func _dispatch_elemental_reaction(reaction: StringName, world_position: Vector2) -> void:
	var cue: StringName = StringName("elemental_reaction_%s" % reaction)
	if not _lookup.has(cue):
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_reaction_cue_msec.get(cue, -REACTION_CUE_MIN_GAP_MSEC) < REACTION_CUE_MIN_GAP_MSEC:
		return
	_last_reaction_cue_msec[cue] = now
	var cell := Vector2i(floori(world_position.x / MonsterManager.CELL_SIZE),
			floori(world_position.y / MonsterManager.CELL_SIZE))
	dispatch_cue(cue, _hero_distance_to(cell))


## Plays `cue` heard from `world_position`, at most once per EVENT_CUE_MIN_GAP_MSEC.
func _dispatch_event_at(cue: StringName, world_position: Vector2) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_event_cue_msec.get(cue, -EVENT_CUE_MIN_GAP_MSEC) < EVENT_CUE_MIN_GAP_MSEC:
		return
	_last_event_cue_msec[cue] = now
	_dispatch_spatial(cue, Vector2i((world_position / MonsterManager.CELL_SIZE).floor()))


func _on_gate_changed(strength: int, _max_strength: int) -> void:
	if strength < _gate_strength:
		_dispatch_event_at(&"gate_struck", Vector2.ZERO)
	_gate_strength = strength


func _on_objective_changed(kind: StringName, _progress: int, _target: int, status: int) -> void:
	if status == _objective_status:
		return
	_objective_status = status
	if kind.is_empty() or _mission_over:
		return
	if status == MissionObjectives.Status.MET:
		dispatch_cue(&"objective_met")
	elif status == MissionObjectives.Status.FAILED:
		dispatch_cue(&"objective_lost")


## The cast sound of a skill without its own: by element, then by school.
## Example: _skill_cue(&"elem_frostbolt") -> &"hero_skill_activated_frost_nova"
static func _skill_cue(skill_id: StringName) -> StringName:
	var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(skill_id)
	if skill != null and skill.effect_data != null and CAST_BY_ELEMENT.has(skill.effect_data.damage_type):
		return CAST_BY_ELEMENT[skill.effect_data.damage_type]
	for school: String in CAST_BY_SCHOOL:
		if String(skill_id).begins_with(school):
			return CAST_BY_SCHOOL[school]
	return &"hero_skill_activated"


const CAST_BY_ELEMENT: Dictionary[String, StringName] = {
	"fire": &"hero_skill_activated_fireball", "ice": &"hero_skill_activated_frost_nova",
	"lightning": &"hero_skill_activated_chain_lightning", "poison": &"hero_skill_activated_poison",
	"arcane": &"hero_skill_activated_arcane",
}
const CAST_BY_SCHOOL: Dictionary[String, StringName] = {
	"phys_": &"hero_skill_activated_earth_slam", "rng_": &"hero_bolt_shot", "sup_": &"hero_skill_activated_blessing",
}


const DARE_CUES: Dictionary[int, StringName] = {
	WaveDares.State.TAKEN: &"dare_taken", WaveDares.State.WON: &"dare_won", WaveDares.State.LOST: &"dare_lost",
}


func _dispatch_aura(tower_id: int) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_aura_msec < AURA_MIN_GAP_MSEC:
		return
	_last_aura_msec = now
	_dispatch_spatial(&"tower_aura_pulse", _tower_cells.get(tower_id, _hero_cell))


func _dispatch_denied_event() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_denied_event_msec < DENIED_EVENT_MIN_GAP_MSEC:
		return
	_last_denied_event_msec = now
	dispatch_cue(UiAudioBinder.CUE_DENIED)


## Dispatches a spatial cue whose source sits at `source_cell`, with the real distance to the
## Hero (Formula F2's "camera focus point" — see this file's header doc). `_hero_cell` is unknown
## (sentinel) before the first hero_position_changed of a mission; dispatching at distance 0 in
## that narrow window is the same "full volume" fallback this dispatcher already used everywhere
## before this change, not a new failure mode.
func _dispatch_spatial(event_name: StringName, source_cell: Vector2i) -> void:
	dispatch_cue(event_name, _hero_distance_to(source_cell))


## Formula F2 distance from `cell` to the Hero, or 0.0 before the first hero_position_changed of
## a mission — the same full-volume fallback this dispatcher always used before this gap closed.
func _hero_distance_to(cell: Vector2i) -> float:
	if _hero_cell == UNKNOWN_CELL:
		return 0.0
	return Vector2(cell - _hero_cell).length()


## Audio follow-up (per-element/per-skill variants): dispatches `variant_name` when an
## AudioCueEntry exists for it, otherwise the generic `fallback_name` every such event already
## has. Lets content give one specific skill or status effect a distinct sound with no code
## change — author the variant's cue entry under that exact name and it is picked up
## automatically on the next load. Placeholder variants exist for every shipped skill and Power
## effect_type (2026-10-05); anything unauthored still falls back to the shared generic cue.
func _dispatch_with_variant(variant_name: StringName, fallback_name: StringName, distance: float = 0.0) -> void:
	dispatch_cue(variant_name if variant_name != &"" and _lookup.has(variant_name) else fallback_name, distance)


func _connect_all_events() -> void:
	if not _connected_signals.is_empty():
		return
	# The generic mission_phase_changed stays deliberately unmapped (music owns phase changes);
	# only the per-phase variants that carry a sting (MISSION_COMPLETE, DEFEAT) make a sound.
	_wire(GEventBus.mission_phase_changed, func(_a: String, new_phase: String, _c: float) -> void:
			_mission_over = new_phase in ["MISSION_COMPLETE", "DEFEAT"]
			_dispatch_with_variant(StringName("mission_phase_changed_%s" % new_phase), &"mission_phase_changed"))
	_wire(GEventBus.wave_countdown_warning, func(_a: int) -> void: dispatch_cue(&"wave_countdown_warning"))
	_wire(GEventBus.hero_skill_activated, func(skill_id: String, _b: Vector2) -> void:
			var own := StringName("hero_skill_activated_%s" % skill_id)
			dispatch_cue(own if _lookup.has(own) else _skill_cue(StringName(skill_id))))
	_wire(GEventBus.hero_stepped, func(wading: bool) -> void: dispatch_cue(&"hero_step_wade" if wading else &"hero_step"))
	_wire(GEventBus.cue_requested, dispatch_cue)
	_wire(GEventBus.hero_emoted, func(emote: StringName) -> void: dispatch_cue(StringName("hero_emoted_%s" % emote)))
	_wire(GEventBus.tower_aura_pulse, func(pulse: TowerAuraPulseEvent) -> void:
			_dispatch_aura(pulse.tower_id))
	_wire(GEventBus.hero_class_unlocked, func(_a: StringName, _b: bool) -> void: dispatch_cue(&"hero_class_unlocked"))
	_wire(GEventBus.mission_launched, _on_mission_launched)
	_wire(GEventBus.hero_position_changed, func(cell: Vector2i) -> void: _hero_cell = cell)
	_wire(GEventBus.tower_placed, func(payload: TowerPlacedEvent) -> void:
			_tower_cells[payload.tower_id] = payload.grid_position
			_tower_shot_cues[payload.tower_id] = tower_shot_cue(payload)
			_dispatch_spatial(&"tower_placed", payload.grid_position))
	_wire(GEventBus.tower_removed, func(tower_id: int, _b: Vector2i, _c: String, _d: String) -> void:
			_tower_cells.erase(tower_id)
			_tower_shot_cues.erase(tower_id))
	_wire(GEventBus.tower_destroyed, func(tower_id: int, grid_position: Vector2i, _c: String, _d: Array, _e: String) -> void:
			_tower_cells.erase(tower_id)
			_tower_shot_cues.erase(tower_id)
			_dispatch_spatial(&"tower_destroyed", grid_position))
	_wire(GEventBus.tower_projectile_fired, func(tower_id: int, _b: int, _c: bool) -> void: _dispatch_tower_shot(tower_id))
	_wire(GEventBus.tower_attacked, func(tower_id: int, _b: int, _c: float, _d: bool, _e: bool, effect_type: String, _g: float, _h: float, _i: float, _j: bool) -> void:
			var distance: float = _hero_distance_to(_tower_cells.get(tower_id, _hero_cell))
			var variant: StringName = StringName("tower_attacked_%s" % effect_type) if not effect_type.is_empty() else &""
			_dispatch_with_variant(variant, &"tower_attacked", distance))
	_wire(GEventBus.pre_placement_perk_activated, func(_a: int, _b: String) -> void: dispatch_cue(&"pre_placement_perk_activated"))
	_wire(GEventBus.boss_died, func(_a: int, _b: StringName, _c: int, cause: String) -> void:
		if cause == "killed":
			dispatch_cue(&"boss_died"))
	_wire(GEventBus.tower_sabotaged, func(tower_id: int, _b: float, _c: Vector2) -> void:
			_dispatch_spatial(&"tower_sabotaged", _tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.supply_cache_dropped, func(_a: int, _b: Vector2, _c: float) -> void: dispatch_cue(&"supply_cache_dropped"))
	_wire(GEventBus.supply_cache_collected, func(_a: int, _b: Vector2, _c: int, _d: int) -> void: dispatch_cue(&"supply_cache_opened"))
	_wire(GEventBus.ambush_announced, func(_a: PackedVector2Array, _b: float, _c: int) -> void: dispatch_cue(&"ambush_announced"))
	_wire(GEventBus.ambush_sprung, func(_a: Vector2, _b: int) -> void: dispatch_cue(&"ambush_sprung"))
	_wire(GEventBus.boulder_announced, func(_a: Vector2, _b: Vector2, _c: float) -> void: dispatch_cue(&"boulder_announced"))
	_wire(GEventBus.boulder_released, func(_a: Vector2, _b: Vector2) -> void: dispatch_cue(&"boulder_released"))
	_wire(GEventBus.boulder_ended, func(_a: Vector2, rolled: bool) -> void:
			if rolled:
				dispatch_cue(&"boulder_ended"))
	_wire(GEventBus.lava_vents_warned, func(_a: PackedInt32Array, _b: float) -> void: dispatch_cue(&"lava_vents_warned"))
	_wire(GEventBus.lava_vents_erupted, func(_a: PackedInt32Array, _b: float) -> void: dispatch_cue(&"lava_vents_erupted"))
	_wire(GEventBus.lava_vents_cooled, func(_a: PackedInt32Array) -> void: dispatch_cue(&"lava_vents_cooled"))
	_wire(GEventBus.flood_warned, func(_a: Array[Vector2i], _b: float) -> void: dispatch_cue(&"flood_warned"))
	_wire(GEventBus.flood_risen, func(_a: float) -> void: dispatch_cue(&"flood_risen"))
	_wire(GEventBus.flood_receded, func() -> void: dispatch_cue(&"flood_receded"))
	_wire(GEventBus.rubble_struck, func(cell: Vector2i, _b: int, _c: int) -> void: _dispatch_spatial(&"rubble_struck", cell))
	_wire(GEventBus.rubble_cleared, func(cell: Vector2i) -> void: _dispatch_spatial(&"rubble_cleared", cell))
	_wire(GEventBus.war_totem_rose, func(_a: StringName, _b: Vector2, _c: float, _d: float) -> void: dispatch_cue(&"war_totem_rose"))
	_wire(GEventBus.war_totem_struck, func(at: Vector2, _b: int, _c: int) -> void:
			_dispatch_spatial(&"trap_triggered_barricade", GGrid.world_to_cell(at)))
	_wire(GEventBus.war_totem_stood_up, func(_a: Vector2, _b: float) -> void: dispatch_cue(&"war_totem_rose"))
	_wire(GEventBus.war_totem_fell, func(_a: Vector2, _b: float) -> void: dispatch_cue(&"war_totem_broken"))
	_wire(GEventBus.war_totem_ended, func(_a: Vector2, _b: bool, gold: int) -> void:
			if gold > 0:  # a broken pair ends together, one report carries the gold
				dispatch_cue(&"war_totem_broken"))
	# Captives (2027-01-03) borrow cues: a worried voice, a cheer, a promotion.
	_wire(GEventBus.captive_taken, func(_a: int, _b: StringName) -> void: dispatch_cue(&"villager_chat"))
	_wire(GEventBus.captive_freed, func(_a: Vector2, _b: StringName) -> void: dispatch_cue(&"hero_emoted_wave"))
	_wire(GEventBus.captive_lost, func(_a: Vector2) -> void: dispatch_cue(&"objective_lost"))
	_wire(GEventBus.captive_manned_tower, func(_a: int, at: Vector2, _b: StringName) -> void:
			_dispatch_spatial(&"tower_ranked_up", GGrid.world_to_cell(at)))
	_wire(GEventBus.caravan_strength_changed, func(_a: int, _b: int, change: int) -> void:
			if change < 0:
				dispatch_cue(&"caravan_struck"))
	_wire(GEventBus.caravan_camped, func(_a: Vector2) -> void: dispatch_cue(&"caravan_camped"))
	_wire(GEventBus.caravan_lost, func(_a: Vector2) -> void: dispatch_cue(&"caravan_lost"))
	_wire(GEventBus.sanctuary_building_pressed, func(building_id: StringName) -> void:
			_dispatch_with_variant(StringName("town_building_%s" % building_id), &"ui_click"))
	_wire(GEventBus.trophy_raised, func(_a: StringName, _b: int) -> void: dispatch_cue(&"town_trophy_raised"))
	_wire(GEventBus.trophy_woken, func(_a: StringName) -> void: dispatch_cue(&"town_trophy_woken"))
	# Bounties (2026-12-26) reuse the discovery chime and the coins.
	_wire(GEventBus.bounty_completed, func(_a: StringName) -> void: dispatch_cue(&"recipe_discovered"))
	_wire(GEventBus.bounty_collected, func(_a: StringName) -> void: dispatch_cue(&"supply_cache_opened"))
	_wire(GEventBus.merchant_dealt, func(_a: StringName) -> void: dispatch_cue(&"supply_cache_opened"))
	# So do achievement medals.
	_wire(GEventBus.achievement_medal_won, func(_a: StringName, _b: int) -> void: dispatch_cue(&"recipe_discovered"))
	_wire(GEventBus.tower_skin_earned, func(_a: StringName, _b: StringName) -> void: dispatch_cue(&"recipe_discovered"))
	_wire(GEventBus.achievements_collected, func(_a: int) -> void: dispatch_cue(&"supply_cache_opened"))
	_wire(GEventBus.gate_marked, func(_a: Vector2i, _b: int) -> void: dispatch_cue(&"gate_marked"))
	_wire(GEventBus.gate_strength_changed, func(gate: Vector2i, _b: int, _c: int, change: int) -> void:
			if change < 0:
				_dispatch_spatial(&"gate_struck", gate))
	_wire(GEventBus.endless_gate_changed, _on_gate_changed)
	_wire(GEventBus.mission_objective_changed, _on_objective_changed)
	_wire(GEventBus.endless_record_broken, func(_a: String, _b: int) -> void: dispatch_cue(&"endless_record_broken"))
	_wire(GEventBus.boon_picked, func(_a: StringName, _b: int) -> void: dispatch_cue(&"boon_picked"))
	_wire(GEventBus.mission_star_landed, func(number: int) -> void:
			dispatch_cue(StringName("mission_star_landed_%d" % number)))
	_wire(GEventBus.final_kill_slowed, func() -> void: dispatch_cue(&"final_kill_slowed"))
	_wire(GEventBus.monster_feat, func(feat: StringName, at: Vector2) -> void:
			_dispatch_event_at(StringName("monster_feat_%s" % feat), at))
	_wire(GEventBus.monster_blinked, func(_a: int, from: Vector2, _c: Vector2) -> void: _dispatch_event_at(&"monster_blinked", from))
	_wire(GEventBus.monster_ward_broken, func(_a: int, at: Vector2, _c: int) -> void: _dispatch_event_at(&"monster_ward_broken", at))
	_wire(GEventBus.monster_finished, func(_a: int, at: Vector2) -> void: _dispatch_event_at(&"monster_finished", at))
	_wire(GEventBus.tower_moth_hatched, func(tower_id: int, _b: RefCounted) -> void:
			_dispatch_spatial(&"tower_moth_hatched", _tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.hero_skill_landed, func(damage_type: String, at: Vector2) -> void:
			var own := StringName("hero_skill_landed_%s" % damage_type)
			_dispatch_event_at(own if _lookup.has(own) else &"hero_skill_landed", at))
	_wire(GEventBus.hero_skill_out_of_reach, func(_a: int) -> void: _dispatch_denied_event())
	_wire(GEventBus.hero_ultimate_out_of_reach, _dispatch_denied_event)
	_wire(GEventBus.hero_taunt_out_of_reach, _dispatch_denied_event)
	_wire(GEventBus.lane_switch_denied, func(_a: float) -> void: _dispatch_denied_event())
	_wire(GEventBus.gate_heartbeat, func() -> void: dispatch_cue(&"gate_heartbeat"))
	_wire(GEventBus.wave_dare_changed, func(_a: StringName, state: int) -> void: dispatch_cue(DARE_CUES.get(state, &"")))
	_wire(GEventBus.gate_lost, func(_a: Vector2i) -> void: dispatch_cue(&"gate_lost"))
	_wire(GEventBus.lane_switched, func(fork: Vector2i, _b: int) -> void: _dispatch_spatial(&"lane_switched", fork))
	# Ambush burrowers (2026-12-19) burst out with the ambush cue.
	_wire(GEventBus.burrower_surfaced, func(_a: int, _b: Vector2) -> void: dispatch_cue(&"ambush_sprung"))
	# Sky drops (2026-12-20) dive in with the same ambush cue.
	_wire(GEventBus.sky_drop_landed, func(_a: int, _b: Vector2) -> void: dispatch_cue(&"ambush_sprung"))
	# Golden monster (2026-12-20) arrives with the supply-cache chime.
	_wire(GEventBus.golden_monster_spawned, func(_a: int, _b: StringName, _c: Vector2) -> void: dispatch_cue(&"supply_cache_dropped"))
	# Captains (2026-12-23) reuse the ambush warning, boss phase and cache cues.
	_wire(GEventBus.captain_spawned, func(_a: int, _b: StringName, _c: StringName, _d: float) -> void: dispatch_cue(&"ambush_announced"))
	_wire(GEventBus.captain_second_wind, func(_a: int, _b: StringName, _c: StringName) -> void: dispatch_cue(&"boss_phase_changed"))
	_wire(GEventBus.captain_slain, func(_a: int, _b: StringName) -> void: dispatch_cue(&"supply_cache_opened"))
	_wire(GEventBus.swarm_released, func(_a: int, _b: StringName, _c: int) -> void: dispatch_cue(&"swarm_released"))
	# Thieves (2026-12-16) reuse cues: the grab sounds like a gate hit, the
	# recovered gold like a pickup.
	_wire(GEventBus.gold_stolen, func(_a: int, _b: int, _c: Vector2) -> void: dispatch_cue(&"monster_breached"))
	_wire(GEventBus.stolen_gold_recovered, func(_a: int, _b: int, _c: Vector2) -> void: dispatch_cue(&"loot_picked_up"))
	_wire(GEventBus.monsters_raised, func(_a: int, _b: int, _c: Vector2) -> void: dispatch_cue(&"monster_feat_raise"))
	# Flying carrier (2026-12-18): its cargo lands with the tower-piece thud.
	_wire(GEventBus.carrier_dropped, func(_a: int, _b: int, _c: Vector2) -> void: dispatch_cue(&"tower_piece_landed"))
	_wire(GEventBus.boss_chest_landed, func(_a: Vector2) -> void: dispatch_cue(&"boss_chest_landed"))
	_wire(GEventBus.boss_chest_opened, func(_a: Vector2) -> void: dispatch_cue(&"boss_chest_opened"))
	_wire(GEventBus.loot_picked_up, func(_a: StringName) -> void: dispatch_cue(&"loot_picked_up"))
	_wire(GEventBus.tower_piece_landed, func(_a: int) -> void: dispatch_cue(&"tower_piece_landed"))
	# The Ogre's Maul borrows the thud of a tower piece.
	_wire(GEventBus.tower_quaked, func(_a: int, _b: float) -> void: dispatch_cue(&"tower_piece_landed"))
	# Quieter takes on the map boulder and the statue waking.
	_wire(GEventBus.tower_boulder_thrown, func(_a: int, _b: RefCounted) -> void: dispatch_cue(&"tower_boulder_thrown"))
	_wire(GEventBus.tower_spirits_changed, func(_a: int, count: int, _c: Vector2) -> void:
			if count > 0:
				dispatch_cue(&"tower_spirit_gathered"))
	# A bite sounds through tower_attacked. The maw borrows slimy monster voices.
	_wire(GEventBus.tower_tongue_lashed, func(_a: int, _b: int, _c: bool) -> void: dispatch_cue(&"tower_tongue_lashed"))
	_wire(GEventBus.monster_spat, func(_a: int, _b: int, landed: bool) -> void:
			if not landed:
				dispatch_cue(&"monster_spat"))
	# A hatchling chirps with a quiet scurrier's voice; a bite sounds through tower_attacked.
	_wire(GEventBus.tower_hatchling_sent, func(_a: int, _b: RefCounted) -> void: dispatch_cue(&"tower_hatchling_sent"))
	_wire(GEventBus.shadows_bound, func(_a: RefCounted) -> void: dispatch_cue(&"shadows_bound"))
	_wire(GEventBus.road_wall_raised, func(_a: RefCounted) -> void: dispatch_cue(&"road_wall_raised"))
	_wire(GEventBus.toadstool_burst, func(_a: int, _b: Vector2, _c: float) -> void: dispatch_cue(&"toadstool_burst"))
	_wire(GEventBus.rift_opened, func(_a: RefCounted) -> void: dispatch_cue(&"rift_opened"))
	_wire(GEventBus.tower_specialized, func(tower_id: int, _b: StringName) -> void:
			_dispatch_spatial(&"tower_specialized", _tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.tower_repaired, func(tower_id: int, _b: float, current_hp: float, max_hp: float) -> void:
			_dispatch_spatial(&"tower_repair_done" if current_hp >= max_hp else &"tower_repair_blow",
					_tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.tower_jam_shortened, func(tower_id: int, _b: float) -> void:
			_dispatch_spatial(&"tower_repair_blow", _tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.tower_ranked_up, func(tower_id: int, _b: int) -> void:
			_dispatch_spatial(&"tower_ranked_up", _tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.tower_overcharged, func(tower_id: int, _b: float) -> void:
			_dispatch_spatial(&"tower_overcharged", _tower_cells.get(tower_id, _hero_cell)))
	_wire(GEventBus.tower_overcharge_denied, func(_a: int, _b: StringName, _c: float, _d: int) -> void:
			_dispatch_denied_event())
	_wire(GEventBus.trap_placed, _on_trap_placed)
	_wire(GEventBus.elemental_reaction, func(reaction: StringName, world_position: Vector2, _c: int) -> void:
			_dispatch_elemental_reaction(reaction, world_position))
	_wire(GEventBus.trap_triggered, func(trap_id: int, _b: int, _c: int) -> void: _dispatch_trap_triggered(trap_id))
	_wire(GEventBus.trap_removed, func(trap_id: int, _b: bool) -> void:
			_trap_cells.erase(trap_id)
			_trap_effects.erase(trap_id))
	_wire(GEventBus.birds_scattered, func(_a: Vector2) -> void: dispatch_cue(&"birds_scattered"))
	_wire(GEventBus.boss_phase_changed, func(_a: int, _b: StringName, _c: int, _d: Vector2) -> void: dispatch_cue(&"boss_phase_changed"))
	# Boss Wrath (2026-12-23): a rising rumble, then the slam or the break.
	_wire(GEventBus.boss_wrath_started, func(_a: int, _b: StringName, _c: float, _d: float) -> void:
			dispatch_cue(&"boss_wrath_started"))
	_wire(GEventBus.boss_wrath_ended, func(_a: int, broken: bool) -> void:
			dispatch_cue(&"boss_wrath_broken" if broken else &"boss_wrath_landed"))
	_wire(GEventBus.hero_combo_struck, func(step: int, _b: Vector2, _c: float) -> void:
			dispatch_cue(&"hero_combo_slam" if step == Hero.COMBO_FINISHER else &"hero_combo_swing"))
	_wire(GEventBus.hero_bolt_shot, func(step: int, _b: Vector2, _c: Vector2) -> void:
			dispatch_cue(&"hero_bolt_pierce" if step == Hero.COMBO_FINISHER else &"hero_bolt_shot"))
	_wire(GEventBus.hero_stance_changed, func(_a: bool, _b: float, switched: bool) -> void:
			if switched:
				dispatch_cue(&"hero_stance_changed"))
	_wire(GEventBus.hero_taunted, func(_a: Vector2, _b: float, _c: float, _d: float) -> void: dispatch_cue(&"hero_taunted"))
	_wire(GEventBus.hero_rolled, func(_a: Vector2, _b: float, _c: float) -> void: dispatch_cue(&"hero_rolled"))
	_wire(GEventBus.hero_dodged_blow, func(_a: int) -> void: dispatch_cue(&"hero_dodged_blow"))
	_wire(GEventBus.hero_bomb_thrown, func(_a: Vector2, _b: Vector2, _c: float, _d: float) -> void: dispatch_cue(&"hero_bomb_thrown"))
	_wire(GEventBus.hero_bomb_exploded, func(_a: Vector2, _b: float, _c: int) -> void: dispatch_cue(&"hero_bomb_exploded"))
	_wire(GEventBus.companion_ability_used, func(_a: StringName, _b: Vector2, _c: float) -> void: dispatch_cue(&"companion_ability_used"))
	_wire(GEventBus.hero_damage_taken, func(_a: int, _b: int) -> void: dispatch_cue(&"hero_damage_taken"))
	_wire(GEventBus.monster_hero_attack_winding_up, func(_a: int, _b: float) -> void: _dispatch_windup_warning())
	_wire(GEventBus.monster_tower_attack_winding_up,
			func(_a: int, _b: int, _c: float) -> void: _dispatch_windup_warning())
	_wire(GEventBus.monster_hero_attack_resolved, func(entity_id: int, hit: bool) -> void:
			if hit:
				_dispatch_monster_vocal(entity_id, &"grunt", MONSTER_GRUNT_MIN_GAP_MSEC)
			else:
				dispatch_cue(&"monster_attack_whiff"))
	# Monster vocals (2026-12-20): cache who is where, yelp on heavy hits.
	_wire(GEventBus.monster_spawned, _on_monster_spawned)
	_wire(GEventBus.monster_cell_entered, func(entity_id: int, grid_cell: Vector2i, _step: int) -> void:
			_on_monster_cell_entered(entity_id, grid_cell))
	_wire(GEventBus.monster_damage_number_requested, func(hit: DamageNumberEvent) -> void:
			if not hit.over_time:
				_on_monster_hit(hit.entity_id, hit.world_position, hit.amount))
	_wire(GEventBus.tower_placement_blocked, func(_cells: Array, _cell: Vector2i) -> void: _dispatch_denied_event())
	_wire(GEventBus.item_pickup_rejected, func(_a: String, _b: String, _c: int, _d: String) -> void: _dispatch_denied_event())
	_wire(GEventBus.hero_died, func() -> void: dispatch_cue(&"hero_died"))
	_wire(GEventBus.hero_skill_attacked, _dispatch_hero_status)
	_wire(GEventBus.constellation_activated, func(_a: String, _b: Vector2i, _c: String, _d: float) -> void: dispatch_cue(&"constellation_activated"))
	_wire(GEventBus.component_crafted, func(_a: String, _b: String, _c: int) -> void: dispatch_cue(&"component_crafted"))
	_wire(GEventBus.component_repaired, func(_a: String, _b: String) -> void: dispatch_cue(&"component_repaired"))
	_wire(GEventBus.sanctuary_structure_built, func(_a: String, _b: String) -> void: dispatch_cue(&"sanctuary_structure_built"))
	_wire(GEventBus.hero_equipment_crafted, func(_a: String, _b: String, _c: int) -> void: dispatch_cue(&"hero_equipment_crafted"))
	# Story 004 (TR-buildupgrade-004, Rule 6a, AC-9): reuses this exact
	# generic-dispatch mechanism rather than adding chime logic inside
	# BuildingUpgrade.resolve_upgrade() -- Rule 6's "emits and does nothing
	# further" contract means the purchase-confirmation cue belongs entirely
	# to whoever already owns generic EventBus->audio dispatch, matching how
	# sanctuary_structure_built (the closest sibling, Defense Building's own
	# tech-node-unlock feedback) is wired the exact same way one line above.
	# AC-10a's own no-op-if-unmapped guarantee means this is safe to wire
	# even before a real "structure_upgraded" AudioCueMap entry is authored.
	_wire(GEventBus.structure_upgraded, func(_a: String, _b: String) -> void: dispatch_cue(&"structure_upgraded"))
	_wire(GEventBus.game_paused, func() -> void: dispatch_cue(&"game_paused"))
	_wire(GEventBus.game_unpaused, func() -> void: dispatch_cue(&"game_unpaused"))
	# Epic 06 Story 013 (tower-mastery.md Audio Requirement d): the
	# skill_unlocked chime half of this story's blocked "Audio stingers" item
	# -- reuses this exact mechanism (AC-10a's no-op-if-unmapped guarantee),
	# same precedent as structure_upgraded above.
	_wire(GEventBus.skill_unlocked, func(_a: String, _b: int) -> void: dispatch_cue(&"skill_unlocked"))
	# 2026-10-05 placeholder cue pass: events that had no cue at all. Each is a plain forward into
	# dispatch_cue(); the sound itself is data (assets/data/audio/cues/<event>.tres).
	_wire(GEventBus.wave_started, func(_a: int, _b: int, _c: float) -> void: dispatch_cue(&"wave_started"))
	_wire(GEventBus.wave_completed, func(_a: int, _b: int, _c: bool) -> void: dispatch_cue(&"wave_completed"))
	_wire(GEventBus.monster_died, func(payload: MonsterDiedEvent) -> void: _dispatch_monster_deaths([payload]))
	_wire(GEventBus.monsters_died_batch, func(payloads: Array) -> void: _dispatch_monster_deaths(payloads))
	_wire(GEventBus.monster_breached, func(entity_id: int, _b: StringName, _c: int) -> void:
			_forget_monster(entity_id)
			dispatch_cue(&"monster_breached"))
	_wire(GEventBus.hero_ultimate_unleashed, func(_a: StringName, _b: Vector2, _c: float) -> void: dispatch_cue(&"hero_ultimate_activated"))
	_wire(GEventBus.hero_leveled_up, func(_a: int) -> void: dispatch_cue(&"hero_leveled_up"))
	_wire(GEventBus.tower_sell_requested, func(_a: int) -> void: dispatch_cue(&"tower_sell_requested"))
	_wire(GEventBus.recipe_discovered, func(_a: String, _b: String) -> void: dispatch_cue(&"recipe_discovered"))
	_wire(GEventBus.tarot_rune_discovered, func(_a: String, _b: String) -> void: dispatch_cue(&"tarot_rune_discovered"))
	_wire(GEventBus.constellation_rune_discovered, func(_a: String, _b: String) -> void: dispatch_cue(&"constellation_rune_discovered"))
	_wire(GEventBus.constellation_deactivated, func(_a: String, _b: String) -> void: dispatch_cue(&"constellation_deactivated"))
	_wire(GEventBus.creature_fed, func(_a: int, _b: StringName, _c: bool) -> void: dispatch_cue(&"creature_fed"))
	_wire(GEventBus.creature_petted, func(_a: int, species: StringName) -> void:
			_dispatch_with_variant(StringName("creature_petted_%s" % species), &"creature_petted_glimmer_hare"))
	_wire(GEventBus.creature_bond_rank_up, func(_a: int, _b: int) -> void: dispatch_cue(&"creature_bond_rank_up"))
	_wire(GEventBus.creature_acquired, func(_a: int, _b: String) -> void: dispatch_cue(&"creature_acquired"))
	_wire(GEventBus.creature_bred, func(_a: int, _b: String) -> void: dispatch_cue(&"creature_bred"))
	_wire(GEventBus.creature_sacrificed, func(_a: int, _b: int) -> void: dispatch_cue(&"creature_sacrificed"))
	_wire(GEventBus.tech_unlocked, func(_a: String, _b: String) -> void: dispatch_cue(&"tech_unlocked"))
	_wire(GEventBus.item_rune_imbued, func(_a: String, _b: String, _c: String) -> void: dispatch_cue(&"item_rune_imbued"))
	_wire(GEventBus.tower_assembled, func(_a: String, _b: String) -> void: dispatch_cue(&"tower_assembled"))
	_wire(GEventBus.equipment_slot_changed, func(_a: String, _b: String, _c: String) -> void: dispatch_cue(&"equipment_slot_changed"))
	# The enter-range-tick/pause-descending-tone pair (2026-08-13): now
	# wireable since tower_mastery_proximity_changed's discrete edge-detection
	# signal exists (see event_bus.gd's own doc comment for why
	# mastery_progress_updated couldn't serve this role). Two distinct cue
	# names, matching the GDD's two distinct stingers -- entering plays a
	# short tick, exiting plays a descending tone, never the same sound.
	_wire(GEventBus.tower_mastery_proximity_changed, func(_a: String, in_range: bool) -> void:
			dispatch_cue(&"tower_mastery_proximity_entered" if in_range else &"tower_mastery_proximity_exited"))


func _wire(event_signal: Signal, callable: Callable) -> void:
	event_signal.connect(callable)
	_connected_signals.append(event_signal)
	_connected_callables.append(callable)


## The single generic dispatch entry point (Core Rule 4). `distance` only
## matters for cues marked `spatial == true` (Formula F2); ignored otherwise.
## AC-10a: an event with no matching map entry is a silent no-op — never an
## error. Cues with a `polyphony_group` also get Formula F1's concurrent-cue
## ducking applied, evaluated against the bus-wide voice count *after* this
## dispatch's own voice is registered (Formula F1's `N` is defined as
## "including this one"). Every dispatch also registers a Formula F3
## sidechain trigger against whichever cross-bus relationship its `bus`
## qualifies for (`&"SFX"` -> SFX_TO_AMBIENT, `&"UI"` -> UI_TO_MUSIC_AND_SFX)
## — the actual duck envelope is ticked separately, once per frame, by
## `_process()`.
func dispatch_cue(event_name: StringName, distance: float = 0.0) -> void:
	if not _lookup.has(event_name):
		return

	var entry: AudioCueEntry = _lookup[event_name]
	var base_volume: float = db_to_linear(entry.volume_db_offset)
	var effective_volume: float = base_volume
	if entry.spatial:
		effective_volume = base_volume * _world_space_attenuation(distance)

	var player: AudioStreamPlayer = null
	_last_dispatch_voice_id = -1
	if entry.stream != null and not _players.is_empty() and effective_volume > 0.0:
		player = _choose_player(entry)
		if player != null:
			_release_player(player)
			player.stop()
	if (player != null or entry.stream == null or _players.is_empty()) and entry.polyphony_group != &"":
		_last_dispatch_voice_id = voice_limiter.trigger_voice(entry.polyphony_group)
		var stolen: int = voice_limiter.get_last_stolen_voice_id()
		if stolen >= 0:
			var owner: AudioStreamPlayer = _voices.find_key(stolen) as AudioStreamPlayer
			if owner != null:
				owner.stop()
				_release_player(owner)
		var total_active_voices: int = voice_limiter.get_total_active_voice_count()
		effective_volume = VoiceLimiter.compute_ducked_volume(effective_volume, total_active_voices)

	var audible: bool = player != null or entry.stream == null or _players.is_empty()
	if audible and entry.bus == &"SFX" and event_name not in BACKGROUND_CUES:
		voice_limiter.trigger_sidechain(VoiceLimiter.SFX_TO_AMBIENT)
	elif audible and entry.bus == &"UI" and event_name != UiAudioBinder.CUE_HOVER and not get_tree().paused:
		# A hover tick must not dip the music each time the pointer crosses a button.
		set_process(true)
		# While paused the duck envelope cannot advance (_process is frozen) and Music/SFX are already
		# ducked by the pause controller, so arming it would only dip the mix after resume.
		voice_limiter.trigger_sidechain(VoiceLimiter.UI_TO_MUSIC_AND_SFX)

	_last_played_event = event_name
	_last_played_bus = entry.bus
	_last_effective_volume_linear = effective_volume
	_dispatch_count += 1

	if player != null:
		_play_stream(player, entry, effective_volume)
	elif entry.stream == null and _last_dispatch_voice_id >= 0:
		# Preserve routing diagnostics for silent cue maps without permanently
		# inflating the number of sounding voices.
		voice_limiter.release_voice.call_deferred(entry.polyphony_group, _last_dispatch_voice_id)


func _release_player(player: AudioStreamPlayer) -> void:
	if _voices.has(player):
		voice_limiter.release_voice(_families[player], _voices[player])
		_voices.erase(player)
		_families.erase(player)
	_priorities.erase(player)


## Warnings the player has to hear, on top of every UI cue but the hover tick.
const URGENT_CUES: Array[StringName] = [&"hero_died", &"monster_windup_warning", &"wave_countdown_warning",
		&"boss_phase_changed", &"boss_wrath_started", &"monster_breached", &"gate_struck", &"gate_lost", &"gate_heartbeat",
		&"lava_vents_warned", &"flood_warned"]
## Heard all the time: they never dip the ambience, which would pump with every step.
const BACKGROUND_CUES: Array[StringName] = [&"hero_step", &"hero_step_wade", &"tower_aura_pulse", &"gold_tick"]
## Crowd noise: many a second in a big wave, so any of them may be dropped.
const CROWD_PREFIXES: Array[String] = ["tower_attacked", "tower_fired", "monster_died", "monster_hurt", "monster_grunt", "monster_footstep", "hero_step", "tower_aura", "gold_tick"]


## 2 = always heard, 1 = normal, 0 = first to give up its player in a crowd.
static func _priority(entry: AudioCueEntry) -> int:
	if entry.event_name == UiAudioBinder.CUE_HOVER:
		return 0
	if entry.bus == &"UI" or entry.event_name in URGENT_CUES:
		return 2
	for prefix: String in CROWD_PREFIXES:
		if String(entry.event_name).begins_with(prefix):
			return 0
	return 1


## Protect warnings during crowded waves and never replace a paused world cue.
func _choose_player(entry: AudioCueEntry) -> AudioStreamPlayer:
	var best: int = -1
	var limit: int = _priority(entry)
	for offset: int in range(_players.size()):
		var index: int = (_next_player_index + offset) % _players.size()
		var candidate: AudioStreamPlayer = _players[index]
		if not _is_player_busy(candidate):
			best = index
			break
		if get_tree().paused and candidate.process_mode != Node.PROCESS_MODE_ALWAYS:
			continue
		var priority: int = _priorities.get(candidate, 0)
		if priority <= limit:
			best = index
			limit = priority - 1
	if best == -1:
		return null
	_next_player_index = (best + 1) % _players.size()
	return _players[best]


func _play_stream(player: AudioStreamPlayer, entry: AudioCueEntry, effective_volume: float) -> void:
	if _last_dispatch_voice_id >= 0:
		_voices[player] = _last_dispatch_voice_id
		_families[player] = entry.polyphony_group
	_priorities[player] = _priority(entry)
	var vary: bool = _priorities[player] == 0 and entry.bus == &"SFX"
	player.pitch_scale = _variation.randf_range(0.97, 1.03) if vary else 1.0
	player.process_mode = Node.PROCESS_MODE_ALWAYS if entry.bus == &"UI" else Node.PROCESS_MODE_INHERIT
	player.stream = entry.stream
	player.bus = entry.bus
	player.volume_db = linear_to_db(effective_volume) + (_variation.randf_range(-0.8, 0.0) if vary else 0.0)
	player.play()


## A player is busy while it plays or holds a live playback. `playing` alone reads false for an
## INHERIT player frozen mid-cue by a paused tree, so the live playback object is also checked.
func _is_player_busy(player: AudioStreamPlayer) -> bool:
	# has_stream_playback() (not get_stream_playback()) — the latter logs an engine error for a player
	# that has never called play().
	return player.playing or player.has_stream_playback()


## Formula F2 — World-Space Distance Attenuation (spatial cues only).
## `world_volume = base_volume * clamp(1 - distance / max_audible_radius, 0, 1)`
func _world_space_attenuation(distance: float) -> float:
	var clamped_distance: float = maxf(distance, 0.0)
	return clampf(1.0 - clamped_distance / MAX_AUDIBLE_RADIUS, 0.0, 1.0)


## Test/inspection accessor.
func get_last_played_event() -> StringName:
	return _last_played_event


## Test/inspection accessor.
func get_last_played_bus() -> StringName:
	return _last_played_bus


## Test/inspection accessor.
func get_last_effective_volume_linear() -> float:
	return _last_effective_volume_linear


## Test/inspection accessor (AC-10a) — total number of cues actually
## dispatched (map hits only; misses never increment this).
func get_dispatch_count() -> int:
	return _dispatch_count


## Test/inspection accessor (Story 004 wiring) — the voice ID
## `voice_limiter` assigned to the most recent dispatch, or -1 if that
## dispatch's entry had no `polyphony_group` (or was a lookup miss).
func get_last_dispatch_voice_id() -> int:
	return _last_dispatch_voice_id


## Test/inspection accessor (S9-03 playback pool) — number of pooled
## `AudioStreamPlayer`s the pool was actually built with (0 before `_ready()`
## has run, e.g. a dispatcher never `add_child()`-ed into a live tree).
func get_pool_size() -> int:
	return _players.size()


## Test/inspection accessor (S9-03 playback pool) — how many pooled players
## are currently mid-playback right now.
func get_active_player_count() -> int:
	var count: int = 0
	for player: AudioStreamPlayer in _players:
		if player.playing:
			count += 1
	return count
