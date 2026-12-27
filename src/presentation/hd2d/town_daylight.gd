class_name TownDaylight
extends Node

## The Sanctuary town's time of day (town-time spec 2026-12-28): turns and colours the
## scenery's sun, lights the street lamps and a light at every door, and brings the
## morning mist and the night's fireflies. After a mission won, the light travels from the
## time the player left to the new one while they watch.
##
## Owned by Hd2dTownBackdrop, which calls setup() after each scenery (re)build; the
## diorama calls show_wins() and passes `shone` on to its buildings.

## The light changed; every frame while it travels.
signal shone(time: TownTimeResource)

const LAMP_MODEL: String = "res://assets/art/sanctuary/town3d/lamp_post.glb"
const LAMP_SHADER: Shader = preload("res://src/shaders/town_building.gdshader")
const LAMP_COLOR: Color = Color(1.0, 0.66, 0.32)
## Height of the lamp's flame above its foot, and of a door light (town px).
const LAMP_HEIGHT_PX: float = 50.0
const DOOR_HEIGHT_PX: float = 24.0
## A door light hangs this far in front of the building's foot.
const DOOR_STEP_PX: Vector2 = Vector2(-14.0, 10.0)
const LAMP_ENERGY: float = 26.0
const DOOR_ENERGY: float = 14.0
const LAMP_RANGE_PX: float = 135.0
const DOOR_RANGE_PX: float = 95.0
const HALO: float = 0.9
## Share of the folk's night wash a lamp takes away from somebody right under it.
const LAMP_ON_FOLK: float = 0.45
const FIREFLY_COUNT: int = 46
const FIREFLY_COLOR: Color = Color(0.72, 1.0, 0.25, 1.0)
## The screen's fade-in passes before the light starts to move.
const TRAVEL_DELAY_S: float = 1.2
const TRAVEL_S: float = 5.0

## Missions won when the town was last on screen, across visits; -1 before the first.
static var _seen_wins: int = -1

var _day: TownDayResource = null
var _scenery: Hd2dScenery = null
var _current: TownTimeResource = null
var _target: TownTimeResource = null
var _lamp_paint: ShaderMaterial = null
var _lights: Array[OmniLight3D] = []
var _mist: Array[GPUParticles3D] = []
var _fireflies: GPUParticles3D = null
var _travel: Tween = null


## Hangs the lamps in a freshly built `scenery`: a post on each of the day's lamp spots
## and a light by each of `doors` (building feet, town px).
func setup(scenery: Hd2dScenery, day: TownDayResource, doors: Array[Vector2]) -> void:
	_scenery = scenery
	_day = day
	_lights.clear()
	_build_posts(day.lamp_spots)
	for spot: Vector2 in day.lamp_spots:
		_add_light(spot, LAMP_HEIGHT_PX, LAMP_RANGE_PX, LAMP_ENERGY)
	for door: Vector2 in doors:
		_add_light(door + DOOR_STEP_PX, DOOR_HEIGHT_PX, DOOR_RANGE_PX, DOOR_ENERGY)
	_mist = scenery.add_mist()
	_fireflies = scenery.add_motes(FIREFLY_COUNT, FIREFLY_COLOR, 2.0, 7.0)
	if _current != null:
		_shine(_current)


## Moves the town to its time after `wins` missions won. The light travels there when
## that is one win more than the player last saw here; otherwise (the first visit,
## another save, Reduce Motion) it is simply there.
func show_wins(wins: int) -> void:
	var time: TownTimeResource = _day.time_for(wins)
	var one_more: bool = wins == _seen_wins + 1 and _seen_wins >= 0
	_seen_wins = wins
	if time == _target:
		return
	_target = time
	if _travel != null:
		_travel.kill()
	if not one_more or ReduceMotion.enabled():
		_shine(time)
		return
	var from: TownTimeResource = _day.time_for(wins - 1)
	_shine(from)
	_travel = create_tween()
	_travel.tween_interval(TRAVEL_DELAY_S)
	_travel.tween_method(_travel_step.bind(from, time), 0.0, 1.0, TRAVEL_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Puts these people and creatures in the current light: darker at night, less so near a
## lamp. Call every frame.
func light_folk(models: Array[UnitModel3D]) -> void:
	if _current == null:
		return
	for model: UnitModel3D in models:
		var wash: Color = _current.folk_tint
		var lit: float = 0.0
		for light: OmniLight3D in _lights:
			var away: float = light.position.distance_to(model.position) / light.omni_range
			lit = maxf(lit, 1.0 - smoothstep(0.35, 1.0, away))
		wash.a *= 1.0 - lit * _current.lamps * LAMP_ON_FOLK
		model.set_base_tint(wash)


## The light on screen now; between two times while it travels. Null before show_wins().
func get_current() -> TownTimeResource:
	return _current


## The time the town is at, or on its way to.
func get_target() -> TownTimeResource:
	return _target


## Every lamp and door light, lamps first.
func get_lights() -> Array[OmniLight3D]:
	return _lights


func _travel_step(weight: float, from: TownTimeResource, to: TownTimeResource) -> void:
	_shine(to if weight >= 1.0 else TownTimeResource.blend(from, to, weight))


func _shine(time: TownTimeResource) -> void:
	_current = time
	if _scenery != null:
		for light: OmniLight3D in _lights:
			light.visible = time.lamps > 0.0
			light.light_energy = float(light.get_meta(&"full")) * time.lamps
		if _lamp_paint != null:
			_lamp_paint.set_shader_parameter(&"glow_energy", lerpf(0.15, time.window_glow * 1.3, time.lamps))
			_lamp_paint.set_shader_parameter(&"sky_color", time.sky_color)
		for layer: GPUParticles3D in _mist:
			_fade(layer, time.mist)
		_fade(_fireflies, time.fireflies)
		_scenery.set_daylight(time, HALO * time.lamps)
	shone.emit(time)


static func _fade(layer: GPUParticles3D, amount: float) -> void:
	layer.visible = amount > 0.0
	layer.transparency = 1.0 - amount


func _build_posts(spots: Array[Vector2]) -> void:
	if spots.is_empty() or not ResourceLoader.exists(LAMP_MODEL):
		return
	var source: Node = (load(LAMP_MODEL) as PackedScene).instantiate()
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	posts.mesh = (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	source.free()
	posts.instance_count = spots.size()
	for i: int in spots.size():
		posts.set_instance_transform(i, Transform3D(Basis.IDENTITY, _at(spots[i], 0.0)))
	_lamp_paint = ShaderMaterial.new()
	_lamp_paint.shader = LAMP_SHADER
	var row := MultiMeshInstance3D.new()
	row.name = "StreetLamps"
	row.multimesh = posts
	row.material_override = _lamp_paint
	row.layers = Hd2dScenery.RENDER_LAYER
	_scenery.add_child(row)


## Child of the scenery itself, so its next build() clears it and its halo is found.
func _add_light(spot: Vector2, height: float, reach: float, energy: float) -> void:
	var light := OmniLight3D.new()
	light.name = "TownLight"
	light.light_color = LAMP_COLOR
	light.omni_range = reach
	light.light_cull_mask = Hd2dScenery.RENDER_LAYER
	light.layers = Hd2dScenery.RENDER_LAYER  # lights are camera-culled by layers
	light.set_meta(&"full", energy)
	_scenery.add_child(light)
	light.position = _at(spot, height)
	_lights.append(light)


func _at(spot: Vector2, height: float) -> Vector3:
	return _scenery.to_world(spot, height + _scenery.ground_height(spot))
