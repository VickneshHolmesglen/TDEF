class_name WadingRipples
extends MultiMeshInstance3D

## Rings on the water round whoever wades (2026-12-30): monsters, the hero and his
## companion, in rivers, fords and floods. A body on the move leaves a row of rings
## that reads as a wake, one that stands still sends out a faint ring now and then,
## and stepping in makes a bigger one. No rings from flyers, or while burrowed,
## hidden or falling.
## The rings lie on the water in Hd2dScenery: the banks cut them off and bodies
## hide them. All of them are one MultiMesh. A map without scenery has none.
## Reduce Motion keeps them, like the rain's rings.
## Example:
##   var ripples := WadingRipples.new()
##   ripples.setup(scenery, func() -> Array[MonsterEntity]: return manager.active_monsters,
##           func() -> Array[Vector2]: return [hero.global_position])

const SHADER: Shader = preload("res://src/shaders/wading_ripple.gdshader")
const MAX_RINGS: int = 256
const RING_SECONDS: float = 1.5
## How far a ring spreads per px of body width, and its limits.
const REACH_PER_WIDTH: float = 0.75
const REACH_RANGE: Vector2 = Vector2(22.0, 52.0)
const HERO_REACH: float = 28.0
## Ground covered between two rings, as a share of the reach.
const GAP_PER_REACH: float = 0.7
## Seconds between two rings of a body that stands still, and the least between any two.
const CALM_SECONDS: float = 1.2
const MIN_SECONDS: float = 0.12
const CALM_STRENGTH: float = 0.55
const MOVING_STRENGTH: float = 0.9
const ENTRY_REACH: float = 1.35
## Half the width of a ring's line (px).
const LINE_PX: float = 1.9
## Above the water (px), so the rings don't flicker into it.
const HEIGHT_PX: float = 0.4
## A flood's edge is ragged: rings end this far before the last flooded cell does.
const FLOOD_EDGE_PX: float = 5.0

var _scenery: Hd2dScenery = null
var _monsters: Callable = Callable()
var _friends: Callable = Callable()
## Who is in the water -> {at: Vector2 (last ring), time: float (since then), reach: float}.
## Monsters go by entity_id, friends by -1 - their place in the list.
var _waders: Dictionary[int, Dictionary] = {}
## {at: Vector2, age, reach, strength, own: float}, oldest first.
var _rings: Array[Dictionary] = []


## `monsters` returns the live monsters, `friends` where the hero and his companion
## stand (Vector2.INF: not there). Adds itself to the scenery's dynamic root.
func setup(scenery: Hd2dScenery, monsters: Callable, friends: Callable) -> void:
	_scenery = scenery
	_monsters = monsters
	_friends = friends
	layers = Hd2dScenery.RENDER_LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Rings move every frame; a fixed box saves working out the bounds each time.
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 2  # over the river and the flood's sheet
	plane.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = MAX_RINGS
	reset()
	_scenery.get_dynamic_root().add_child(self)


## Clears every ring. Call after the scenery is built.
func reset() -> void:
	_waders.clear()
	_rings.clear()
	multimesh.visible_instance_count = 0


## One ring where something falls into the water (a shot, a bomb). True when it hit water.
## Example: if ripples.splash(at, 30.0): ...
func splash(at: Vector2, reach: float) -> bool:
	if not GGrid.is_wading(GGrid.world_to_cell(at)):
		return false
	_drop_ring(at, clampf(reach, REACH_RANGE.x, REACH_RANGE.y), 1.0)
	return true


## Rings still showing.
func get_ring_count() -> int:
	return _rings.size()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_follow_waders(delta)
	_age_rings(delta)
	_draw_rings()


func _follow_waders(delta: float) -> void:
	var wading: Dictionary[int, Dictionary] = {}
	# Untyped: a monster freed this frame may still be listed, and a typed loop cannot hold it.
	for listed: Variant in _monsters.call():
		if not is_instance_valid(listed):
			continue
		var entity := listed as MonsterEntity
		if entity.has_feet_on_ground():
			_follow(wading, entity.entity_id, entity.global_position, entity, delta)
	var friends: Array[Vector2] = _friends.call()
	for i: int in friends.size():
		if friends[i] != Vector2.INF:
			_follow(wading, -1 - i, friends[i], null, delta)
	_waders = wading  # forgets the dead and those back on land


## Drops the rings of one body; `entity` is null for the hero and his companion.
func _follow(wading: Dictionary[int, Dictionary], id: int, now: Vector2, entity: MonsterEntity, delta: float) -> void:
	if not GGrid.is_wading(GGrid.world_to_cell(now)):
		return
	if not _waders.has(id):
		var reach: float = HERO_REACH if entity == null \
				else clampf(entity.get_body_width() * REACH_PER_WIDTH, REACH_RANGE.x, REACH_RANGE.y)
		wading[id] = {"at": now, "time": 0.0, "reach": reach}
		_drop_ring(now, reach * ENTRY_REACH, 1.0)
		return
	var wader: Dictionary = _waders[id]
	wading[id] = wader
	var reach: float = wader["reach"]
	wader["time"] += delta
	var moving: bool = now.distance_to(wader["at"]) >= reach * GAP_PER_REACH
	if wader["time"] >= (MIN_SECONDS if moving else CALM_SECONDS):
		wader["at"] = now
		wader["time"] = 0.0
		_drop_ring(now, reach, MOVING_STRENGTH if moving else CALM_STRENGTH)


func _drop_ring(at: Vector2, reach: float, strength: float) -> void:
	if _rings.size() >= MAX_RINGS:
		_rings.pop_front()
	_rings.append({"at": at, "age": 0.0, "reach": minf(reach, _room_in_flood(at)),
			"strength": strength, "own": randf()})


## How far a ring at `at` may spread before it leaves the flood for dry road.
## A river needs no limit: its banks rise over the rings.
func _room_in_flood(at: Vector2) -> float:
	var cell: Vector2i = GGrid.world_to_cell(at)
	if not GGrid.is_flooded(cell):
		return INF
	var size: float = GGrid.get_cell_size()
	var inside: Vector2 = at - Vector2(cell) * size
	var room: float = INF
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			if not GGrid.is_wading(cell + Vector2i(x, y)):
				var gap := Vector2([inside.x, 0.0, size - inside.x][x + 1], [inside.y, 0.0, size - inside.y][y + 1])
				room = minf(room, gap.length())
	return maxf(room - FLOOD_EDGE_PX, LINE_PX * 3.0)


func _age_rings(delta: float) -> void:
	for ring: Dictionary in _rings:
		ring["age"] += delta / RING_SECONDS
	while not _rings.is_empty() and _rings[0]["age"] >= 1.0:
		_rings.pop_front()


func _draw_rings() -> void:
	for i: int in _rings.size():
		var ring: Dictionary = _rings[i]
		var at: Vector2 = ring["at"]
		var reach: float = ring["reach"]
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(reach, 1.0, reach)),
				_scenery.to_world(at, _water_height(at) + HEIGHT_PX)))
		multimesh.set_instance_custom_data(i, Color(ring["age"], LINE_PX / reach, ring["strength"], ring["own"]))
	multimesh.visible_instance_count = _rings.size()


## The surface at `at`: the flood lies on the ground, the river in its bed.
func _water_height(at: Vector2) -> float:
	if GGrid.is_flooded(GGrid.world_to_cell(at)):
		return RisingWaterVisual.SHEET_HEIGHT
	var terrain: TerrainSurface = _scenery.get_terrain()
	return terrain.water_level() if terrain != null else 0.0
