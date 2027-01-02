class_name ImpactFeedback
extends Node

## Mission impact feel: one owner for screen shake, hit stop and slow motion.
##
## Screen shake uses a "trauma" value (0..1): events add trauma, it decays over
## time, and the camera offset is MAX_SHAKE_OFFSET * trauma^2 sampled from
## smooth noise. Squaring keeps small hits subtle and makes big ones punchy;
## stacked hits add up instead of restarting a tween. The offset goes on
## Camera2D.offset (never .position), so it can't fight whatever frames the
## camera, and Hd2dScenery follows it every frame.
##
## Hit stop briefly drops Engine.time_scale to HIT_STOP_SCALE times the current
## game speed, then restores the speed GameSpeed reports (1x when there is
## none). Both run on real time, so a stop never freezes its own recovery.
##
## Slow motion is the longer, softer version for the mission's winning kill
## (FinalKillMoment): SLOW_MOTION_SCALE, then an ease back to full speed. A hit
## stop inside it wins while it lasts. Pausing ends both, so menus never crawl.
##
## Triggers (subscribed here, presentation only, never changes game state):
##   heavy monster hits (a hit worth HEAVY_HIT_FRACTION of the monster's max HP,
##   or a crit), elite and boss kills, and the Hero's big hits (HeroFeedback
##   calls shake()/hit_stop() through set_impact()).
## ReduceMotion skips the shake; hit stop and slow motion (pauses, not motion) stay.
##
## Usage:
##   var impact := ImpactFeedback.new()
##   impact.setup(_camera, _monster_manager.get_monster_max_hp)
##   add_child(impact)

const GROUP_NAME: StringName = &"impact_feedback"
## Camera offset scale at trauma 1.0, in world units (simplex noise mostly stays
## within +-0.6, so a boss kill peaks around 6-8 units).
const MAX_SHAKE_OFFSET: float = 16.0
## Longest real-time step counted per frame: a hitch (e.g. the frame a boss dies
## and its loot spawns) must not swallow the whole hit stop and shake.
const MAX_STEP: float = 1.0 / 30.0
## Trauma lost per real second.
const TRAUMA_DECAY: float = 1.6
## Noise scroll speed (noise units per real second).
const NOISE_SPEED: float = 60.0
const HIT_STOP_SCALE: float = 0.05
const SLOW_MOTION_SCALE: float = 0.2
## Real seconds at SLOW_MOTION_SCALE, then easing back to full speed.
const SLOW_MOTION_HOLD: float = 1.3
const SLOW_MOTION_EASE: float = 0.7
## A hit that removes at least this share of the monster's max HP counts as heavy.
const HEAVY_HIT_FRACTION: float = 0.25
const HEAVY_HIT_TRAUMA_MIN: float = 0.25
const HEAVY_HIT_TRAUMA_MAX: float = 0.45
const CRIT_TRAUMA_BONUS: float = 0.1
const HEAVY_HIT_STOP: float = 0.03
## Real seconds before another heavy hit may stop time (a volley of crits must not stall the game).
const HEAVY_HIT_STOP_GAP: float = 0.25
## Kill feel per tier (0 STANDARD, 1 ELITE, 2 BOSS). Standard kills are too frequent to shake.
const KILL_TRAUMA: Array[float] = [0.0, 0.45, 0.9]
const KILL_HIT_STOP: Array[float] = [0.0, 0.06, 0.18]
const HERO_BIG_HIT_TRAUMA: float = 0.4
const HERO_BIG_HIT_STOP: float = 0.04
## A boss entering phase 2 (its roar): a strong jolt and a beat of freeze.
const BOSS_PHASE_TRAUMA: float = 0.8
const BOSS_PHASE_HIT_STOP: float = 0.14

## A boss's Wrath: a rumble as it plants itself, the slam, and the player breaking it.
const WRATH_START_TRAUMA: float = 0.45
const WRATH_LAND_TRAUMA: float = 1.0
const WRATH_BREAK_TRAUMA: float = 0.6
const WRATH_END_HIT_STOP: float = 0.12

## A boss putting a foot down: barely felt.
const BOSS_STEP_TRAUMA: float = 0.26

var _boss_ids: Dictionary[int, bool] = {}
var _camera: Camera2D = null
var _max_hp_provider: Callable = Callable()
var _trauma: float = 0.0
var _noise_time: float = 0.0
var _noise: FastNoiseLite = null
var _stop_left: float = 0.0
var _slow_left: float = 0.0  ## real seconds of slow motion still to play
var _since_heavy_stop: float = HEAVY_HIT_STOP_GAP
var _last_usec: int = 0


## Returns the mission's ImpactFeedback, or null when none is in the tree.
static func find(tree: SceneTree) -> ImpactFeedback:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GROUP_NAME) as ImpactFeedback


## Trauma for one hit on a monster: 0 for an ordinary hit; scaled by the share of
## max HP removed for a heavy hit; crits always register and get a bonus.
static func trauma_for_hit(amount: float, max_hp: float, is_crit: bool) -> float:
	var fraction: float = amount / max_hp if max_hp > 0.0 else 0.0
	if fraction < HEAVY_HIT_FRACTION and not is_crit:
		return 0.0
	var heavy: float = clampf(remap(fraction, HEAVY_HIT_FRACTION, 1.0, HEAVY_HIT_TRAUMA_MIN, HEAVY_HIT_TRAUMA_MAX),
			HEAVY_HIT_TRAUMA_MIN, HEAVY_HIT_TRAUMA_MAX) if fraction >= HEAVY_HIT_FRACTION else 0.0
	return heavy + (CRIT_TRAUMA_BONUS if is_crit else 0.0)


## Camera offset magnitude for a trauma value (squared falloff).
static func shake_offset_for(trauma: float) -> float:
	var t: float = clampf(trauma, 0.0, 1.0)
	return MAX_SHAKE_OFFSET * t * t


## camera: the mission Camera2D whose offset shakes. max_hp_provider:
## func(entity_id: int) -> float, the monster's max HP (0 when unknown).
func setup(camera: Camera2D, max_hp_provider: Callable) -> void:
	_camera = camera
	_max_hp_provider = max_hp_provider


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 0.5
	_last_usec = Time.get_ticks_usec()
	GEventBus.monster_damage_number_requested.connect(_on_monster_damage_number_requested)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.monster_cell_entered.connect(_on_monster_cell_entered)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.boss_phase_changed.connect(_on_boss_phase_changed)
	GEventBus.captain_second_wind.connect(_on_captain_second_wind)
	GEventBus.captain_slain.connect(_on_captain_slain)
	GEventBus.boss_wrath_started.connect(_on_boss_wrath_started)
	GEventBus.boss_wrath_ended.connect(_on_boss_wrath_ended)


func _exit_tree() -> void:
	if GEventBus.monster_damage_number_requested.is_connected(_on_monster_damage_number_requested):
		GEventBus.monster_damage_number_requested.disconnect(_on_monster_damage_number_requested)
	if GEventBus.monster_spawned.is_connected(_on_monster_spawned):
		GEventBus.monster_spawned.disconnect(_on_monster_spawned)
		GEventBus.monster_cell_entered.disconnect(_on_monster_cell_entered)
	if GEventBus.monster_died.is_connected(_on_monster_died):
		GEventBus.monster_died.disconnect(_on_monster_died)
	if GEventBus.monsters_died_batch.is_connected(_on_monsters_died_batch):
		GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	if GEventBus.boss_phase_changed.is_connected(_on_boss_phase_changed):
		GEventBus.boss_phase_changed.disconnect(_on_boss_phase_changed)
	if GEventBus.captain_slain.is_connected(_on_captain_slain):
		GEventBus.captain_slain.disconnect(_on_captain_slain)
	if GEventBus.captain_second_wind.is_connected(_on_captain_second_wind):
		GEventBus.captain_second_wind.disconnect(_on_captain_second_wind)
	if GEventBus.boss_wrath_started.is_connected(_on_boss_wrath_started):
		GEventBus.boss_wrath_started.disconnect(_on_boss_wrath_started)
		GEventBus.boss_wrath_ended.disconnect(_on_boss_wrath_ended)
	reset()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		reset()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	step(float(now - _last_usec) / 1000000.0)
	_last_usec = now


## Adds shake trauma (clamped to 1). Ignored under ReduceMotion.
func shake(trauma: float) -> void:
	if trauma <= 0.0 or ReduceMotion.enabled():
		return
	_trauma = minf(_trauma + trauma, 1.0)


## Slows the game to HIT_STOP_SCALE for `seconds` of real time. A shorter stop
## never cuts a longer one short.
func hit_stop(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_stop_left = maxf(_stop_left, seconds)
	_apply_time_factor()


## Plays the slow motion once from the start.
func slow_motion() -> void:
	_slow_left = SLOW_MOTION_HOLD + SLOW_MOTION_EASE
	_apply_time_factor()


## Real seconds of slow motion still to play (0 when none).
func slow_motion_left() -> float:
	return _slow_left


## Game speed factor with `seconds_left` real seconds of slow motion to go.
static func slow_motion_scale_at(seconds_left: float) -> float:
	return lerpf(1.0, SLOW_MOTION_SCALE, smoothstep(0.0, SLOW_MOTION_EASE, seconds_left))


## Advances shake, hit stop and slow motion by `real_delta` real seconds (capped at MAX_STEP).
## Called every frame; tests call it directly for deterministic stepping.
func step(real_delta: float) -> void:
	real_delta = minf(real_delta, MAX_STEP)
	_since_heavy_stop += real_delta
	if _stop_left > 0.0 or _slow_left > 0.0:
		_stop_left = maxf(_stop_left - real_delta, 0.0)
		_slow_left = maxf(_slow_left - real_delta, 0.0)
		_apply_time_factor()
	if _trauma > 0.0:
		_trauma = maxf(_trauma - TRAUMA_DECAY * real_delta, 0.0)
		_noise_time += NOISE_SPEED * real_delta
	_apply_offset()


## Current shake trauma (0..1).
func get_trauma() -> float:
	return _trauma


## True while a hit stop is slowing the game.
func is_hit_stopped() -> bool:
	return _stop_left > 0.0


## Ends any shake, hit stop and slow motion at once and puts the camera and game speed back.
func reset() -> void:
	_trauma = 0.0
	if _stop_left > 0.0 or _slow_left > 0.0:
		_stop_left = 0.0
		_slow_left = 0.0
		_apply_time_factor()
	_apply_offset()


func _apply_offset() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	if _trauma <= 0.0 or _noise == null:
		_camera.offset = Vector2.ZERO
		return
	var magnitude: float = shake_offset_for(_trauma)
	_camera.offset = Vector2(_noise.get_noise_2d(_noise_time, 0.0), _noise.get_noise_2d(0.0, _noise_time + 100.0)) * magnitude


## Scales GameSpeed's setting (1x without one) by the hit stop or slow motion in play.
func _apply_time_factor() -> void:
	var factor: float = HIT_STOP_SCALE if _stop_left > 0.0 else slow_motion_scale_at(_slow_left)
	GameSpeed.apply_impact(get_tree() if is_inside_tree() else null, factor)


func _on_monster_damage_number_requested(payload: DamageNumberEvent) -> void:
	if payload.over_time:
		return
	var max_hp: float = float(_max_hp_provider.call(payload.entity_id)) if _max_hp_provider.is_valid() else 0.0
	var trauma: float = trauma_for_hit(float(payload.amount), max_hp, payload.is_crit)
	if trauma <= 0.0:
		return
	shake(trauma)
	if _since_heavy_stop >= HEAVY_HIT_STOP_GAP:
		_since_heavy_stop = 0.0
		hit_stop(HEAVY_HIT_STOP)


func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	if payload != null and AudioCueDispatcher.is_heavy_boss(payload.monster_id):
		_boss_ids[payload.entity_id] = true


func _on_monster_cell_entered(entity_id: int, _grid_cell: Vector2i, _path_step_index: int) -> void:
	if _boss_ids.has(entity_id):
		shake(maxf(0.0, BOSS_STEP_TRAUMA - _trauma))


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	var tier: int = clampi(payload.tier, 0, KILL_TRAUMA.size() - 1)
	shake(KILL_TRAUMA[tier])
	hit_stop(KILL_HIT_STOP[tier])


func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


func _on_boss_phase_changed(_entity_id: int, _monster_id: StringName, _phase: int, _world_position: Vector2) -> void:
	shake(BOSS_PHASE_TRAUMA)
	hit_stop(BOSS_PHASE_HIT_STOP)


func _on_boss_wrath_started(_entity_id: int, _monster_id: StringName, _seconds: float, _break_damage: float) -> void:
	shake(WRATH_START_TRAUMA)


func _on_boss_wrath_ended(_entity_id: int, broken: bool) -> void:
	shake(WRATH_BREAK_TRAUMA if broken else WRATH_LAND_TRAUMA)
	hit_stop(WRATH_END_HIT_STOP)


## A captain falls with a punch between an elite's and a boss's.
func _on_captain_slain(_entity_id: int, _name_key: StringName) -> void:
	shake((KILL_TRAUMA[1] + KILL_TRAUMA[2]) * 0.5)
	hit_stop((KILL_HIT_STOP[1] + KILL_HIT_STOP[2]) * 0.5)


## A captain's second wind shakes half as hard as a boss phase, without the pause.
func _on_captain_second_wind(_entity_id: int, _name_key: StringName, _affix: StringName) -> void:
	shake(BOSS_PHASE_TRAUMA * 0.5)
