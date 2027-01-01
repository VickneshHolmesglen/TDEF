class_name RollingBoulderVisual
extends Node2D

## What the player sees of a rolling boulder (map-hazards spec 2026-12-25).
## Placed by MissionScene on GEventBus.boulder_announced.
##   1. Warning: the stretch of lane is marked with a striped strip and
##      chevrons running the way the boulder will roll, pebbles patter down
##      and the boulder drops in at the start over the last DROP_SECONDS.
##   2. Rolling: the 3D boulder spins along the lane, throwing up dust.
##   3. Break-up: rubble and dust where it stopped.
## Without Hd2dScenery the boulder is drawn as a flat rock.
## Reduce Motion: the chevrons stand still and the boulder doesn't hop.
##
## Example:
##   fx.setup(from, to, 2.6, 45.0, boulders.get_boulder_position, _terrain_lift, scenery)

const MODEL_PATH: String = "res://assets/art/props3d/boulder.gltf"
const RADIUS_PX: float = 31.0
const STRIP_STEP: float = 16.0
const CHEVRON_GAP: float = 48.0
const CHEVRON_SPEED: float = 90.0
const DROP_SECONDS: float = 0.45
const DROP_HEIGHT: float = 420.0
const HOP_PX: float = 7.0
## Rolled distance between two hops (px).
const HOP_LENGTH: float = 105.0
const DUST_GAP_PX: float = 15.0
const DUST_SECONDS: float = 0.65
const RUBBLE_SECONDS: float = 0.8
const RUBBLE_GRAVITY: float = 620.0
const RUBBLE_COUNT: int = 14
const STRIKE_CHIPS: int = 5
const STRIP_COLOR: Color = Color(0.95, 0.42, 0.13)
const CHEVRON_COLOR: Color = Color(1.0, 0.86, 0.42)
const DUST: Color = Color(0.80, 0.72, 0.58)
const ROCK: Color = Color(0.60, 0.55, 0.48)
const ROCK_DARK: Color = Color(0.27, 0.24, 0.22)

enum State { WARNING, ROLLING, ENDED }

var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _direction: Vector2 = Vector2.RIGHT
var _warning_seconds: float = 1.0
## How far from its centre the boulder hits (px): the marked strip is this wide
## to each side and this much longer at each end, so what is marked is what hurts.
var _reach: float = 45.0
var _position_source: Callable
var _lift_source: Callable
var _scenery: Hd2dScenery = null
var _model: Node3D = null
var _still: bool = false
var _state: State = State.WARNING
var _time: float = 0.0
## Seconds since the boulder broke up.
var _end_time: float = 0.0
var _at: Vector2 = Vector2.ZERO
var _rolled: float = 0.0
var _height: float = 0.0
var _last_dust: float = 0.0
## Puffs: {"at": Vector2 (screen), "age": float, "size": float}
var _puffs: Array[Dictionary] = []
## Rubble: {"at", "velocity": Vector2, "ground": float, "size", "spin", "age": float}
var _rubble: Array[Dictionary] = []


## Marks the lane from `from` to `to` (world units); the boulder hits within
## `reach` of its centre. `position_source` returns
## the boulder's position while it is about; `lift_source` how far the terrain
## raises a point on screen.
func setup(from: Vector2, to: Vector2, warning_seconds: float, reach: float, position_source: Callable,
		lift_source: Callable, scenery: Hd2dScenery = null) -> void:
	_from = from
	_to = to
	_at = from
	_direction = from.direction_to(to)
	_warning_seconds = maxf(warning_seconds, 0.1)
	_reach = reach
	_position_source = position_source
	_lift_source = lift_source
	_scenery = scenery
	_still = ReduceMotion.enabled()
	z_index = 1
	if _scenery != null:
		_build_model()
	_pose()


## The boulder lands and starts to roll.
func release() -> void:
	_state = State.ROLLING
	for i: int in 7:
		_puff(_from + Vector2.from_angle(TAU * i / 7.0) * Vector2(26.0, 14.0), 15.0)


## Chips fly where it ran into something at `at`.
func strike(at: Vector2) -> void:
	_scatter(at, STRIKE_CHIPS, 0.6)


## The boulder breaks up at `at`, or the marks just fade when it never `rolled`.
func finish(at: Vector2, rolled: bool) -> void:
	_state = State.ENDED
	_end_time = 0.0
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null
	if rolled:
		_scatter(at, RUBBLE_COUNT, 1.0)
		for i: int in 8:
			_puff(at + Vector2.from_angle(TAU * i / 8.0) * Vector2(24.0, 14.0), 20.0)


## The 3D boulder, or null without scenery.
func get_model() -> Node3D:
	return _model


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _build_model() -> void:
	_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
	_model.name = "RollingBoulderModel"
	_scenery.get_dynamic_root().add_child(_model)
	for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
		(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	if _scenery.profile != null and _scenery.profile.art_style == "painted":
		TowerModel3D.repaint(_model)


func _process(delta: float) -> void:
	_time += delta
	match _state:
		State.WARNING:
			var left: float = clampf((_warning_seconds - _time) / DROP_SECONDS, 0.0, 1.0)
			_height = DROP_HEIGHT * (1.0 - (1.0 - left) * (1.0 - left))
			if not _still and randf() < delta * 14.0 * _time / _warning_seconds:
				_pebble()
		State.ROLLING:
			var now: Vector2 = _position_source.call()
			if now != Vector2.INF:
				_rolled += _at.distance_to(now)
				_at = now
			_height = 0.0 if _still else HOP_PX * absf(sin(PI * _rolled / HOP_LENGTH))
			if _rolled - _last_dust >= DUST_GAP_PX:
				_last_dust = _rolled
				var side: Vector2 = _direction.orthogonal() * randf_range(-20.0, 20.0)
				_puff(_at - _direction * 20.0 + side, randf_range(9.0, 15.0))
		State.ENDED:
			_end_time += delta
			if _end_time >= RUBBLE_SECONDS:
				queue_free()
				return
	_advance_bits(delta)
	_pose()
	queue_redraw()


func _advance_bits(delta: float) -> void:
	for i: int in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["age"] += delta
		if _puffs[i]["age"] >= DUST_SECONDS:
			_puffs.remove_at(i)
	for i: int in range(_rubble.size() - 1, -1, -1):
		var bit: Dictionary = _rubble[i]
		bit["age"] += delta
		bit["velocity"].y += RUBBLE_GRAVITY * delta
		bit["at"] += bit["velocity"] * delta
		if bit["at"].y > bit["ground"] and bit["velocity"].y > 0.0:
			bit["at"].y = bit["ground"]
			bit["velocity"] *= Vector2(0.5, -0.35)
		if bit["age"] >= RUBBLE_SECONDS:
			_rubble.remove_at(i)


func _pose() -> void:
	if not is_instance_valid(_model):
		return
	_model.visible = _state == State.ROLLING or _time >= _warning_seconds - DROP_SECONDS
	_model.position = _scenery.to_world(_at, _scenery.ground_height(_at) + RADIUS_PX * 0.86 + _height)
	# Rolling along +Z turns the top toward +Z, which is a positive turn about +X.
	var axis := Vector3(_direction.y, 0.0, -_direction.x)
	_model.basis = Basis(axis, _rolled / RADIUS_PX).scaled(Vector3.ONE * RADIUS_PX)


## Flat map point -> where the terrain draws it.
func _on_screen(p: Vector2) -> Vector2:
	return p - Vector2(0.0, _lift_source.call(p) if _lift_source.is_valid() else 0.0)


func _puff(at: Vector2, size: float) -> void:
	_puffs.append({"at": _on_screen(at), "age": 0.0, "size": size})


func _scatter(at: Vector2, count: int, strength: float) -> void:
	var spot: Vector2 = _on_screen(at)
	for i: int in count:
		var out := Vector2.from_angle(TAU * (i + randf()) / count)
		_rubble.append({
			"at": spot + out * 10.0 - Vector2(0.0, 14.0),
			"velocity": (out * randf_range(50.0, 150.0) - Vector2(0.0, randf_range(110.0, 260.0))) * strength,
			"ground": spot.y + out.y * 26.0,
			"size": randf_range(4.0, 10.0) * strength,
			"spin": randf_range(-9.0, 9.0),
			"age": 0.0,
		})


## A small stone skittering down at the start of the run.
func _pebble() -> void:
	var spot: Vector2 = _on_screen(_from + Vector2(randf_range(-30.0, 30.0), randf_range(-14.0, 14.0)))
	_rubble.append({"at": spot - Vector2(0.0, 90.0), "velocity": Vector2(randf_range(-20.0, 20.0), 60.0),
			"ground": spot.y, "size": randf_range(2.0, 4.0), "spin": randf_range(-9.0, 9.0), "age": 0.0})


func _draw() -> void:
	var batch := ShapeBatch.new()
	if _state != State.ENDED:
		_draw_lane(batch)
		_draw_shadow(batch)
	elif _end_time < 0.25:
		_draw_lane(batch, 1.0 - _end_time / 0.25)
	for puff: Dictionary in _puffs:
		var age: float = puff["age"] / DUST_SECONDS
		batch.circle(puff["at"] - Vector2(0.0, 12.0 * age), puff["size"] * (0.6 + 0.9 * age),
				Color(DUST, 0.5 * (1.0 - age)))
	if _model == null and _state != State.ENDED and (_state == State.ROLLING or _time >= _warning_seconds - DROP_SECONDS):
		_draw_flat_rock(batch, _on_screen(_at) - Vector2(0.0, RADIUS_PX * 0.86 + _height), RADIUS_PX, _rolled / RADIUS_PX, 1.0)
	for bit: Dictionary in _rubble:
		var fade: float = clampf((RUBBLE_SECONDS - bit["age"]) / 0.25, 0.0, 1.0)
		_draw_flat_rock(batch, bit["at"], bit["size"], bit["spin"] * bit["age"], fade)
	batch.flush(self)


## The strip of lane still ahead of the boulder, with chevrons on it.
func _draw_lane(batch: ShapeBatch, strength: float = 1.0) -> void:
	var start: Vector2 = _at - _direction * _reach if _state == State.WARNING else _at
	var stop: Vector2 = _to + _direction * _reach
	var length: float = start.distance_to(stop)
	var appear: float = clampf(_time / 0.25, 0.0, 1.0) * strength
	var beat: float = 1.0 if _still else 0.8 + 0.2 * sin(_time * 9.0)
	var side: Vector2 = _direction.orthogonal() * _reach
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps: int = maxi(1, ceili(length / STRIP_STEP))
	for i: int in steps + 1:
		var p: Vector2 = start.lerp(stop, float(i) / steps)
		left.append(_on_screen(p + side))
		right.append(_on_screen(p - side))
	var warning: Color = ColorblindColors.of(ColorblindColors.MARKS, &"danger", STRIP_COLOR)
	batch.strip(left, right, Color(warning, 0.24 * appear * beat))
	batch.polyline(left, Color(warning, 0.85 * appear), 3.0)
	batch.polyline(right, Color(warning, 0.85 * appear), 3.0)
	var offset: float = CHEVRON_GAP * 0.5 if _still else fmod(_time * CHEVRON_SPEED, CHEVRON_GAP)
	while offset < length - 6.0:
		var tip: Vector2 = start + _direction * offset
		var edge: float = clampf(minf(offset, length - offset) / 24.0, 0.0, 1.0)
		var back: Vector2 = tip - _direction * 13.0
		batch.polyline(PackedVector2Array([_on_screen(back + side * 0.5), _on_screen(tip), _on_screen(back - side * 0.5)]),
				Color(CHEVRON_COLOR, 0.9 * appear * edge), 5.0)
		offset += CHEVRON_GAP


## Grows under the falling boulder, then follows it.
func _draw_shadow(batch: ShapeBatch) -> void:
	var near: float = 1.0 - clampf(_height / DROP_HEIGHT, 0.0, 1.0)
	if _state == State.WARNING:
		near *= clampf(_time / _warning_seconds, 0.0, 1.0)
	if _model != null and _state == State.ROLLING:
		return  # the sun casts the real shadow
	batch.ellipse(_on_screen(_at), Vector2(1.0, 0.55) * RADIUS_PX * near, Color(0.1, 0.07, 0.05, 0.4 * near), 32)


func _draw_flat_rock(batch: ShapeBatch, at: Vector2, size: float, turn: float, alpha: float) -> void:
	var points := PackedVector2Array()
	for i: int in 7:
		points.append(at + Vector2.from_angle(turn + TAU * i / 7.0) * size * (1.0 if i % 2 == 0 else 0.82))
	batch.polygon(points, Color(ROCK, alpha))
	batch.polyline(points, Color(ROCK_DARK, alpha), maxf(1.0, size * 0.12), true)
