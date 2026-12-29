class_name BossEntranceCamera
extends Node

## Boss entrance (auto-improve 2026-12-21): when a BOSS-tier monster spawns, the
## mission camera eases in on it, holds while the WaveCallout name card plays,
## then eases back to the fitted map view.
##
## Moves Camera2D.position and .zoom only. ImpactFeedback owns .offset (shake),
## so the two never fight, and Hd2dScenery follows both every frame. The pan runs
## on real time (stepped from _process), so a hit stop can't stretch it.
## Presentation only: gameplay keeps running underneath. ReduceMotion skips the
## pan (the name card still shows). A second boss during a pan is ignored.
## FinalKillMoment plays the same pan on the kill that wins the mission.
##
## A killed boss also gets a zoom punch (auto-improve 2026-12-30): the view snaps
## in on the spot where it fell, stays there while the kill freezes the game, then
## settles back. It lies on top of a pan, so a boss kill that wins the mission
## has both. ReduceMotion skips it too.
##
## Usage:
##   var entrance := BossEntranceCamera.new()
##   entrance.setup(_camera)
##   add_child(entrance)

const BOSS_TIER: int = 2  ## MonsterResource.tier: 0=STANDARD 1=ELITE 2=BOSS
## Real seconds for each leg of the pan.
const IN_SECONDS: float = 0.45
const HOLD_SECONDS: float = 1.1
const OUT_SECONDS: float = 0.55
## Zoom multiplier at the close-up, relative to the fitted view.
const ZOOM_FACTOR: float = 1.4
## Zoom multiplier at the height of a boss kill's punch.
const PUNCH_ZOOM: float = 1.15
## Real seconds the punch takes to snap in, to stay (the rest of the boss kill's
## hit stop) and to settle back.
const PUNCH_IN_SECONDS: float = 0.06
const PUNCH_HOLD_SECONDS: float = ImpactFeedback.KILL_HIT_STOP[BOSS_TIER] - PUNCH_IN_SECONDS
const PUNCH_OUT_SECONDS: float = 0.5
const WAVE_END_SOURCE: String = "wave_end"  ## MonsterDiedEvent.kill_source of a sweep, not a kill
## Longest real-time step counted per frame (a spawn hitch must not skip the pan).
const MAX_STEP: float = 1.0 / 30.0

var _camera: Camera2D = null
var _home_position: Vector2 = Vector2.ZERO
var _home_zoom: Vector2 = Vector2.ONE
var _target_position: Vector2 = Vector2.ZERO
var _target_zoom: Vector2 = Vector2.ONE
var _elapsed: float = -1.0  ## of the pan; < 0 = idle
var _punch_position: Vector2 = Vector2.ZERO
var _punch_elapsed: float = -1.0  ## < 0 = idle
var _last_usec: int = 0


## Close-up centre for a boss at `boss_position`: the boss, pulled inward so the
## zoomed view (the map shrunk by `zoom_factor`) stays inside `map_rect`.
static func framed_centre(boss_position: Vector2, map_rect: Rect2, zoom_factor: float) -> Vector2:
	var half: Vector2 = map_rect.size / (2.0 * maxf(zoom_factor, 1.0))
	var lo: Vector2 = map_rect.position + half
	var hi: Vector2 = map_rect.end - half
	return Vector2(clampf(boss_position.x, lo.x, hi.x), clampf(boss_position.y, lo.y, hi.y))


## Pan weight 0..1 at `elapsed` real seconds into the pan (smoothstep in, hold, smoothstep out).
static func weight_at(elapsed: float) -> float:
	return _in_hold_out(elapsed, IN_SECONDS, HOLD_SECONDS, OUT_SECONDS)


## Punch weight 0..1 at `elapsed` real seconds after the boss kill.
static func punch_weight_at(elapsed: float) -> float:
	return _in_hold_out(elapsed, PUNCH_IN_SECONDS, PUNCH_HOLD_SECONDS, PUNCH_OUT_SECONDS)


static func _in_hold_out(elapsed: float, in_seconds: float, hold_seconds: float, out_seconds: float) -> float:
	if elapsed < in_seconds:
		return smoothstep(0.0, in_seconds, elapsed)
	return 1.0 - smoothstep(0.0, out_seconds, elapsed - in_seconds - hold_seconds)


## camera: the mission Camera2D to pan.
func setup(camera: Camera2D) -> void:
	_camera = camera


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.grid_initialized.connect(_on_grid_initialized)


func _exit_tree() -> void:
	if GEventBus.monster_spawned.is_connected(_on_monster_spawned):
		GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	if GEventBus.monster_died.is_connected(_on_monster_died):
		GEventBus.monster_died.disconnect(_on_monster_died)
	if GEventBus.monsters_died_batch.is_connected(_on_monsters_died_batch):
		GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	if GEventBus.grid_initialized.is_connected(_on_grid_initialized):
		GEventBus.grid_initialized.disconnect(_on_grid_initialized)
	finish()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	step(float(now - _last_usec) / 1000000.0)
	_last_usec = now


## Starts a pan to a boss at `boss_position` (world units), framed inside
## `map_rect`. Returns false (and does nothing) under ReduceMotion, with no
## camera, or while a pan is already playing.
func play(boss_position: Vector2, map_rect: Rect2) -> bool:
	if is_playing() or not _can_move():
		return false
	_remember_home()
	_target_zoom = _home_zoom * ZOOM_FACTOR
	_target_position = framed_centre(boss_position, map_rect, ZOOM_FACTOR)
	_elapsed = 0.0
	return true


## Punches the zoom in on `at` (world units), which keeps its place on screen.
## A second punch starts over from its own spot. Returns false (and does nothing)
## under ReduceMotion or with no camera.
func punch(at: Vector2) -> bool:
	if not _can_move():
		return false
	_remember_home()
	_punch_position = at
	_punch_elapsed = 0.0
	return true


## True while a pan is in progress.
func is_playing() -> bool:
	return _elapsed >= 0.0


## True while a boss kill's zoom punch is in progress.
func is_punching() -> bool:
	return _punch_elapsed >= 0.0


## Advances the pan and the punch by `real_delta` real seconds (capped at MAX_STEP).
## Called every frame; tests call it directly for deterministic stepping.
func step(real_delta: float) -> void:
	if not is_playing() and not is_punching():
		return
	if _camera == null or not is_instance_valid(_camera):
		_go_idle()
		return
	real_delta = minf(real_delta, MAX_STEP)
	if is_playing():
		_elapsed += real_delta
		if _elapsed >= IN_SECONDS + HOLD_SECONDS + OUT_SECONDS:
			_elapsed = -1.0
	if is_punching():
		_punch_elapsed += real_delta
		if _punch_elapsed >= PUNCH_IN_SECONDS + PUNCH_HOLD_SECONDS + PUNCH_OUT_SECONDS:
			_punch_elapsed = -1.0
	var pan: float = weight_at(_elapsed)
	var punch_zoom: float = lerpf(1.0, PUNCH_ZOOM, punch_weight_at(_punch_elapsed))
	# Dividing the distance to the punched spot by the extra zoom keeps it still on screen.
	_camera.position = _punch_position + (_home_position.lerp(_target_position, pan) - _punch_position) / punch_zoom
	_camera.zoom = _home_zoom.lerp(_target_zoom, pan) * punch_zoom
	if not is_playing() and not is_punching():
		_restore_home()


## Ends any pan and punch at once and puts the camera back on the fitted view.
func finish() -> void:
	if not is_playing() and not is_punching():
		return
	_go_idle()
	if _camera != null and is_instance_valid(_camera):
		_restore_home()


func _can_move() -> bool:
	return _camera != null and is_instance_valid(_camera) and not ReduceMotion.enabled()


## The fitted view is only what the camera shows while nothing is moving it.
func _remember_home() -> void:
	if is_playing() or is_punching():
		return
	_home_position = _camera.position
	_home_zoom = _camera.zoom


func _restore_home() -> void:
	_camera.position = _home_position
	_camera.zoom = _home_zoom


func _go_idle() -> void:
	_elapsed = -1.0
	_punch_elapsed = -1.0


func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	if payload == null:
		return
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	if resource == null or resource.tier != BOSS_TIER:
		return
	play(GGrid.cell_to_world(payload.grid_position), GGrid.get_world_rect())


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	if payload.tier == BOSS_TIER and payload.kill_source != WAVE_END_SOURCE:
		punch(payload.world_position)


func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


## A new or retried mission re-fits the camera itself: drop the move without
## restoring the old view over the new fit.
func _on_grid_initialized(_cols: int, _rows: int, _cell_size: float) -> void:
	_go_idle()
