class_name LavaVentVisual
extends Node2D

## One lava vent on the lane (map-hazards spec 2026-12-25). MissionScene places
## one per vent on GEventBus.lava_vents_opened and drives it from the
## warned / erupted / cooled events.
##   1. Calm: a patch of cracked rock with a dim glow, there all mission.
##   2. warn(): the cracks spread and brighten, steam rises, and a ring shows
##      exactly how far the eruption reaches.
##   3. erupt(): a fountain of lava, then a molten pool to that same ring.
##   4. cool(): the pool shrinks back into the cracks.
## The ground patch lies in Hd2dScenery (lava_vent.gdshader), so units stand on
## it; the fountain and steam are drawn here. Without scenery the patch is a
## flat ellipse. Reduce Motion: a small fountain and no steam or drifting crust.
##
## Example:
##   vent.setup(center, 70.0, _terrain_lift, scenery)
##   vent.warn(2.4)

const SHADER_PATH: String = "res://src/shaders/lava_vent.gdshader"
## Matches EDGE in the shader: the patch is this much wider than the reach.
const PATCH_EDGE: float = 1.08
const PATCH_STEPS: int = 12
## Above the ground (px), so the patch doesn't flicker into it.
const PATCH_HEIGHT: float = 1.5
const POOL_GROW_SECONDS: float = 0.22
const COOL_SECONDS: float = 1.1
const JET_SECONDS: float = 0.75
const JET_HEIGHT: float = 170.0
const GRAVITY: float = 900.0
const BLOB_COUNT: int = 26
const STEAM_SECONDS: float = 1.2
## Bits thrown up per second while the pool burns / the vent warns.
const EMBERS_PER_SECOND: float = 9.0
const STEAM_PER_SECOND: float = 11.0
const HOT: Color = Color(1.0, 0.88, 0.42)
const MID: Color = Color(1.0, 0.50, 0.10)
const DEEP: Color = Color(0.72, 0.15, 0.05)
const STEAM: Color = Color(0.86, 0.80, 0.76)
const ROCK: Color = Color(0.23, 0.19, 0.20)

enum State { CALM, WARNING, BURNING }

var _reach: float = 70.0
var _lift: float = 0.0
var _still: bool = false
var _state: State = State.CALM
var _time: float = 0.0
## Seconds since the state changed, and how long a warning lasts.
var _state_time: float = 0.0
var _warning_seconds: float = 1.0
var _heat: float = 0.0
var _pool: float = 0.0
var _ring: float = 0.0
var _patch: MeshInstance3D = null
var _material: ShaderMaterial = null
## Lava blobs and embers: {"at", "velocity": Vector2, "ground", "size", "age", "life": float}
var _blobs: Array[Dictionary] = []
## Steam: {"at": Vector2, "age": float, "size": float}
var _steam: Array[Dictionary] = []


## Lays the vent at `center` (world units); it hurts within `reach`.
## `lift_source` tells how far the terrain raises a point on screen.
func setup(center: Vector2, reach: float, lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_reach = reach
	_lift = lift_source.call(center) if lift_source.is_valid() else 0.0
	_still = ReduceMotion.enabled()
	position = center
	z_index = 1
	if scenery != null:
		_build_patch(center, scenery)
	_apply()


## The vent starts to glow; it erupts in `seconds`.
func warn(seconds: float) -> void:
	_warning_seconds = maxf(seconds, 0.1)
	_enter(State.WARNING)


## Lava shoots up and floods the ground up to the ring.
func erupt() -> void:
	_enter(State.BURNING)
	var count: int = 8 if _still else BLOB_COUNT
	for i: int in count:
		var out := Vector2.from_angle(TAU * (i + randf()) / count)
		_throw(out * randf_range(4.0, 16.0), out * randf_range(20.0, 105.0) - Vector2(0.0, randf_range(260.0, 560.0)),
				out.y * _reach * 0.55 * randf(), randf_range(5.0, 12.0))


## The lava sinks back, or a warning is called off.
func cool() -> void:
	_enter(State.CALM)


## How molten the ground is (0 to 1).
func get_pool() -> float:
	return _pool


## The ground patch in the scenery, or null without one.
func get_patch() -> MeshInstance3D:
	return _patch


## The patch lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_patch):
		_patch.queue_free()
	_patch = null


func _enter(state: State) -> void:
	_state = state
	_state_time = 0.0


## A small sheet that follows the terrain, UV 0..1 across the vent.
func _build_patch(center: Vector2, scenery: Hd2dScenery) -> void:
	var half: float = _reach * PATCH_EDGE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y: int in PATCH_STEPS + 1:
		for x: int in PATCH_STEPS + 1:
			var uv := Vector2(x, y) / PATCH_STEPS
			var p: Vector2 = center + (uv * 2.0 - Vector2.ONE) * half
			st.set_uv(uv)
			st.set_normal(Vector3.UP)
			st.add_vertex(scenery.to_world(p, scenery.ground_height(p) + PATCH_HEIGHT))
	var row: int = PATCH_STEPS + 1
	for y: int in PATCH_STEPS:
		for x: int in PATCH_STEPS:
			var i: int = y * row + x
			for corner: int in [i, i + 1, i + row, i + 1, i + row + 1, i + row]:
				st.add_index(corner)
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
	_material.set_shader_parameter(&"seed", fposmod(center.x * 0.013 + center.y * 0.029, TAU))
	_patch = MeshInstance3D.new()
	_patch.name = "LavaVentPatch"
	_patch.mesh = st.commit()
	_patch.material_override = _material
	_patch.layers = Hd2dScenery.RENDER_LAYER
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery.get_dynamic_root().add_child(_patch)


func _process(delta: float) -> void:
	_time += delta
	_state_time += delta
	match _state:
		State.CALM:
			_heat = move_toward(_heat, 0.0, delta / COOL_SECONDS)
			_pool = move_toward(_pool, 0.0, delta / COOL_SECONDS)
			_ring = move_toward(_ring, 0.0, delta / 0.3)
		State.WARNING:
			var progress: float = clampf(_state_time / _warning_seconds, 0.0, 1.0)
			_heat = progress if _still else clampf(progress + 0.07 * sin(_time * 14.0) * progress, 0.0, 1.0)
			_ring = clampf(_state_time / 0.25, 0.0, 1.0)
			if not _still and randf() < delta * STEAM_PER_SECOND * (0.4 + progress):
				_puff()
		State.BURNING:
			_heat = 1.0
			_pool = move_toward(_pool, 1.0, delta / POOL_GROW_SECONDS)
			_ring = 1.0
			if not _still and randf() < delta * EMBERS_PER_SECOND:
				var spot := Vector2.from_angle(randf() * TAU) * Vector2(1.0, 0.6) * _reach * 0.75 * sqrt(randf())
				_throw(spot, Vector2(randf_range(-25.0, 25.0), randf_range(-190.0, -90.0)), spot.y, randf_range(2.5, 5.0))
	_advance_bits(delta)
	_apply()
	if _state != State.CALM or not _blobs.is_empty() or not _steam.is_empty() or _material == null:
		queue_redraw()


func _apply() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"heat", _heat)
	_material.set_shader_parameter(&"pool", _pool)
	_material.set_shader_parameter(&"ring", _ring)
	_material.set_shader_parameter(&"flow_time", 0.0 if _still else _time)


## A blob of lava from `at` (screen offset from the vent) landing at `ground`.
func _throw(at: Vector2, velocity: Vector2, ground: float, size: float) -> void:
	_blobs.append({"at": at, "velocity": velocity, "ground": ground, "size": size, "age": 0.0})


func _puff() -> void:
	_steam.append({"at": Vector2(randf_range(-0.4, 0.4) * _reach, randf_range(-0.2, 0.2) * _reach), "age": 0.0,
			"size": randf_range(7.0, 13.0)})


func _advance_bits(delta: float) -> void:
	for i: int in range(_blobs.size() - 1, -1, -1):
		var blob: Dictionary = _blobs[i]
		blob["age"] += delta
		blob["velocity"].y += GRAVITY * delta
		blob["at"] += blob["velocity"] * delta
		if blob["velocity"].y > 0.0 and blob["at"].y >= blob["ground"]:
			_blobs.remove_at(i)
	for i: int in range(_steam.size() - 1, -1, -1):
		_steam[i]["age"] += delta
		if _steam[i]["age"] >= STEAM_SECONDS:
			_steam.remove_at(i)


func _draw() -> void:
	draw_set_transform(Vector2(0.0, -_lift))
	if _patch == null:
		_draw_flat_patch()
	for puff: Dictionary in _steam:
		var age: float = puff["age"] / STEAM_SECONDS
		draw_circle(puff["at"] - Vector2(0.0, 70.0 * age), puff["size"] * (0.7 + 1.1 * age), Color(STEAM, 0.4 * (1.0 - age)))
	if _state == State.BURNING and _state_time < JET_SECONDS and not _still:
		_draw_jet(_state_time / JET_SECONDS)
	for blob: Dictionary in _blobs:
		var tail: Vector2 = blob["velocity"].limit_length(420.0) * 0.045
		var size: float = blob["size"]
		draw_line(blob["at"] - tail, blob["at"], DEEP, size * 1.3, true)
		draw_circle(blob["at"], size, MID, true, -1.0, true)
		draw_circle(blob["at"] - Vector2(0.0, size * 0.2), size * 0.55, HOT, true, -1.0, true)


## The fountain: a flame-shaped column that shoots up and collapses.
func _draw_jet(progress: float) -> void:
	var height: float = JET_HEIGHT * sin(PI * pow(progress, 0.6))
	var fade: float = 1.0 - smoothstep(0.7, 1.0, progress)
	for layer: Array in [[DEEP, 1.0], [MID, 0.72], [HOT, 0.4]]:
		var scale_by: float = layer[1]
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i: int in 9:
			var t: float = i / 8.0
			var half: float = 26.0 * scale_by * (1.0 - t * t) + 2.0
			var sway: float = sin(_time * 22.0 + t * 7.0) * 5.0 * t
			var y: float = -height * t * lerpf(0.75, 1.0, scale_by)
			left.append(Vector2(sway - half, y))
			right.append(Vector2(sway + half, y))
		right.reverse()
		left.append_array(right)
		if height > 6.0:
			draw_colored_polygon(left, Color(layer[0], fade))


func _draw_flat_patch() -> void:
	var size: float = _reach * lerpf(0.52, 0.93, maxf(_heat, _pool))
	draw_set_transform(Vector2(0.0, -_lift), 0.0, Vector2(1.0, 0.7))
	draw_circle(Vector2.ZERO, size, ROCK)
	draw_circle(Vector2.ZERO, size * maxf(0.25, maxf(_heat * 0.6, _pool)), DEEP.lerp(MID, _heat))
	if _ring > 0.0:
		draw_arc(Vector2.ZERO, _reach, 0.0, TAU, 48, Color(MID, _ring), 3.0, true)
	draw_set_transform(Vector2(0.0, -_lift))
