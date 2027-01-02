class_name NightOverlay
extends Node2D

## Night missions (night-missions spec 2026-12-25): the darkness over the map,
## with a pool of light around each of NightLights' lights, and the glowing
## eyes of the monsters no tower can see. Dusk between waves, so the map can be
## read while building; full night during a wave.
##
## Usage:
## [codeblock]
## var overlay := NightOverlay.new()
## overlay.setup(night_lights, monster_manager, _terrain_lift)
## dynamic_visuals.add_child(overlay)
## [/codeblock]

const NightShader: Shader = preload("res://src/shaders/night.gdshader")
## Matches MAX_LIGHTS in night.gdshader. Later lights (burning monsters) go first.
const MAX_LIGHTS: int = 96
const DUSK_DARKNESS: float = 0.55
const NIGHT_DARKNESS: float = 0.9
## Seconds from dusk to night and back.
const FALL_SECONDS: float = 1.6
## Reaches far past the map, so no lit strip shows beside it.
const SHEET_MARGIN_PX: float = 2000.0
## Over every unit and tower, under the HUD (a CanvasLayer).
const OVERLAY_Z: int = 60

const FLASH_SECONDS: float = 0.5
const MAX_FLASHES: int = 12

const EYE_COLOR: Color = Color(1.0, 0.86, 0.35)
const ELITE_EYE_COLOR: Color = Color(1.0, 0.42, 0.22)
const EYE_HEIGHT_PX: float = 16.0
const EYE_GAP_PX: float = 5.5
const EYE_RADIUS_PX: float = 3.2
const BLINK_PERIOD: float = 2.9
const BLINK_SECONDS: float = 0.13

var _lights: NightLights = null
var _monster_manager: MonsterManager = null
var _lift_source: Callable = Callable()
var _material: ShaderMaterial = null
var _eyes: Node2D = null
var _darkness: float = 0.0
var _wave_running: bool = false
var _still: bool = false
var _time: float = 0.0
## The armed blueprint's light, x/y/radius; radius 0 = none.
var _ghost: Vector3 = Vector3.ZERO
## Short flashes of skills, bombs and fire: {light: Vector3, age: float, seconds: float}.
var _flashes: Array[Dictionary] = []
var _uniform: PackedVector3Array = PackedVector3Array()


## `lift_source(flat_map_point) -> float` is the terrain's screen lift there.
func setup(lights: NightLights, monster_manager: MonsterManager, lift_source: Callable) -> void:
	_lights = lights
	_monster_manager = monster_manager
	_lift_source = lift_source


func _ready() -> void:
	_still = ReduceMotion.enabled()
	z_index = OVERLAY_Z
	visible = false
	_uniform.resize(MAX_LIGHTS)
	_material = ShaderMaterial.new()
	_material.shader = NightShader
	_material.set_shader_parameter(&"motion", 0.0 if _still else 1.0)
	material = _material
	_eyes = Node2D.new()
	_eyes.name = "Eyes"
	_eyes.draw.connect(_draw_eyes)
	add_child(_eyes)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## Shows how far the tower about to be built would shine; radius 0 hides it.
## Example: overlay.show_ghost_light(Vector2(96, 96), WorldRange.radius_px(2))
func show_ghost_light(center: Vector2, radius: float) -> void:
	_ghost = Vector3(center.x, center.y - _lift(center), radius)


## Lights the map round `at` for a moment (a skill, a bomb, a fire shot). Looks only: the
## towers see no further for it. The pool shrinks away over `seconds`.
## Example: overlay.flash(Vector2(96, 96), 120.0)
func flash(at: Vector2, radius: float, seconds: float = FLASH_SECONDS) -> void:
	if not visible or radius <= 0.0:
		return
	if _flashes.size() >= MAX_FLASHES:
		_flashes.pop_front()
	_flashes.append({"light": Vector3(at.x, at.y - _lift(at), radius), "age": 0.0, "seconds": seconds})


func get_flash_count() -> int:
	return _flashes.size()


## Current darkness, 0 (day) to NIGHT_DARKNESS.
func get_darkness() -> float:
	return _darkness


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	var target: float = NIGHT_DARKNESS if _wave_running else DUSK_DARKNESS
	_darkness = target if _still else move_toward(_darkness, target,
			delta * (NIGHT_DARKNESS - DUSK_DARKNESS) / FALL_SECONDS)
	_material.set_shader_parameter(&"darkness", _darkness)
	for burst: Dictionary in _flashes:
		burst["age"] += delta / burst["seconds"]
	_flashes = _flashes.filter(func(burst: Dictionary) -> bool: return burst["age"] < 1.0)
	_push_lights()
	_eyes.queue_redraw()


func _push_lights() -> void:
	var centers: PackedVector2Array = _lights.get_light_centers()
	var radii: PackedFloat32Array = _lights.get_light_radii()
	var count: int = mini(centers.size(), MAX_LIGHTS - 1 - _flashes.size())
	for i: int in count:
		_uniform[i] = Vector3(centers[i].x, centers[i].y - _lift(centers[i]), radii[i])
	if _ghost.z > 0.0:
		_uniform[count] = _ghost
		count += 1
	for burst: Dictionary in _flashes:
		var light: Vector3 = burst["light"]
		light.z *= 1.0 - pow(burst["age"], 2.0)
		_uniform[count] = light
		count += 1
	_material.set_shader_parameter(&"lights", _uniform)
	_material.set_shader_parameter(&"light_count", count)


func _lift(point: Vector2) -> float:
	return _lift_source.call(point) if _lift_source.is_valid() else 0.0


func _draw() -> void:
	var map_size: Vector2 = Vector2(GGrid.get_grid_cols(), GGrid.get_grid_rows()) * WorldRange.CELL_PX
	draw_rect(Rect2(Vector2.ZERO, map_size).grow(SHEET_MARGIN_PX), Color.WHITE)


## Two glowing eyes over each monster in the dark. Hidden stalkers and
## burrowers keep their secret.
func _draw_eyes() -> void:
	for entity: MonsterEntity in _monster_manager.active_monsters:
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if entity.burrowed or entity.stealth_hidden or entity.ambush_surface_remaining > 0.0 \
				or not _lights.is_in_dark(entity.entity_id):
			continue
		if not _still and fmod(_time + float(entity.entity_id) * 0.73, BLINK_PERIOD) < BLINK_SECONDS:
			continue
		var elite: bool = entity.resource.tier == 1
		var size: float = 1.45 if elite else 1.0
		var height: float = EYE_HEIGHT_PX * size + (MonsterInstance.FLY_HEIGHT_PX if entity.resource.is_flying() else 0.0)
		var at: Vector2 = entity.global_position - Vector2(0.0, _lift(entity.global_position) + height)
		var color: Color = ELITE_EYE_COLOR if elite else EYE_COLOR
		for side: float in [-1.0, 1.0]:
			var eye: Vector2 = at + Vector2(EYE_GAP_PX * size * side, 0.0)
			_eyes.draw_circle(eye, EYE_RADIUS_PX * size * 2.1, Color(color, 0.22))
			_eyes.draw_circle(eye, EYE_RADIUS_PX * size, color)


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	visible = modifiers.has(NightLights.MODIFIER_ID)
	_darkness = DUSK_DARKNESS
	_ghost = Vector3.ZERO
	_flashes.clear()
	queue_redraw()  # the map's size may have changed


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_wave_running = new_phase == "WAVE_ACTIVE"
