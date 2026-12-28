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
## Longest real-time step counted per frame (a spawn hitch must not skip the pan).
const MAX_STEP: float = 1.0 / 30.0

var _camera: Camera2D = null
var _home_position: Vector2 = Vector2.ZERO
var _home_zoom: Vector2 = Vector2.ONE
var _target_position: Vector2 = Vector2.ZERO
var _target_zoom: Vector2 = Vector2.ONE
var _elapsed: float = -1.0  ## < 0 = idle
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
	if elapsed <= 0.0:
		return 0.0
	if elapsed < IN_SECONDS:
		return smoothstep(0.0, 1.0, elapsed / IN_SECONDS)
	if elapsed < IN_SECONDS + HOLD_SECONDS:
		return 1.0
	var out_t: float = (elapsed - IN_SECONDS - HOLD_SECONDS) / OUT_SECONDS
	return 1.0 - smoothstep(0.0, 1.0, minf(out_t, 1.0))


## camera: the mission Camera2D to pan.
func setup(camera: Camera2D) -> void:
	_camera = camera


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.grid_initialized.connect(_on_grid_initialized)


func _exit_tree() -> void:
	if GEventBus.monster_spawned.is_connected(_on_monster_spawned):
		GEventBus.monster_spawned.disconnect(_on_monster_spawned)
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
	if _camera == null or not is_instance_valid(_camera) or is_playing() or ReduceMotion.enabled():
		return false
	_home_position = _camera.position
	_home_zoom = _camera.zoom
	_target_zoom = _home_zoom * ZOOM_FACTOR
	_target_position = framed_centre(boss_position, map_rect, ZOOM_FACTOR)
	_elapsed = 0.0
	return true


## True while a pan is in progress.
func is_playing() -> bool:
	return _elapsed >= 0.0


## Advances the pan by `real_delta` real seconds (capped at MAX_STEP). Called
## every frame; tests call it directly for deterministic stepping.
func step(real_delta: float) -> void:
	if not is_playing():
		return
	if _camera == null or not is_instance_valid(_camera):
		_elapsed = -1.0
		return
	_elapsed += minf(real_delta, MAX_STEP)
	if _elapsed >= IN_SECONDS + HOLD_SECONDS + OUT_SECONDS:
		finish()
		return
	var w: float = weight_at(_elapsed)
	_camera.position = _home_position.lerp(_target_position, w)
	_camera.zoom = _home_zoom.lerp(_target_zoom, w)


## Ends any pan at once and puts the camera back on the fitted view.
func finish() -> void:
	if not is_playing():
		return
	_elapsed = -1.0
	if _camera != null and is_instance_valid(_camera):
		_camera.position = _home_position
		_camera.zoom = _home_zoom


func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	if payload == null:
		return
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	if resource == null or resource.tier != BOSS_TIER:
		return
	play(GGrid.cell_to_world(payload.grid_position), GGrid.get_world_rect())


## A new or retried mission re-fits the camera itself: drop the pan without
## restoring the old view over the new fit.
func _on_grid_initialized(_cols: int, _rows: int, _cell_size: float) -> void:
	_elapsed = -1.0
