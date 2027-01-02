class_name TownVillagers
extends Node

## Townsfolk living in the Sanctuary town (2026-12-26): rigged 3D villagers
## (tools/asset-pipeline/blender/villagers.py) in the town scenery's dynamic
## root. They run errands between the buildings, stop to chat in pairs, turn
## and hop when the hero passes, and all hop when a building grows. The town
## starts with MIN_VILLAGERS and gains one per TIERS_PER_VILLAGER building
## tiers, so it fills up as the player builds it.
##
## Shares TownHeroWalker's cell rules and route finder, so nobody stands where
## a building's art would cover them. Owned by Hd2dTownBackdrop, which calls
## setup() after each scenery (re)build; the diorama calls set_blockers(),
## set_count() and cheer() when the town changes.
##
## Example:
##   var folk := TownVillagers.new()
##   add_child(folk)
##   folk.setup(scenery, cells, 40.0, blockers, doors, hero_walker)
##   folk.set_count(TownVillagers.count_for(tier_sum, 7))

## Who lives here, in the order they move in.
const VILLAGERS: Array[StringName] = [
	&"villager_farmer", &"villager_goodwife", &"villager_boy", &"villager_elder",
	&"villager_smith", &"villager_girl", &"villager_goodwife_b", &"villager_farmer_b",
]
## Walking speed in town pixels per second (the hero walks at 34).
const WALK_SPEED_PX: float = 24.0
const SPEED_SCALE: Dictionary[StringName, float] = {
	&"villager_elder": 0.6, &"villager_boy": 1.9, &"villager_girl": 1.9,
}
const MIN_VILLAGERS: int = 3
## Building tiers (summed over the town, above tier 1 each) per extra villager.
const TIERS_PER_VILLAGER: int = 3
const PAUSE_MIN_S: float = 1.5
const PAUSE_MAX_S: float = 5.0
## Share of walks that go to a building's door, and to somebody idle to chat.
const ERRAND_CHANCE: float = 0.5
const CHAT_CHANCE: float = 0.3
const CHAT_MIN_S: float = 4.0
const CHAT_MAX_S: float = 8.0
## How far apart two people stand while they talk (town px).
const CHAT_GAP_PX: float = 24.0
## Villagers walk up to this far off the lane's middle, each on a line of
## their own, so two who meet don't walk through each other.
const LANE_OFFSET_PX: float = 7.0
## The hero passing this close is greeted, at most once per GREET_EVERY_S each.
const GREET_RADIUS_PX: float = 55.0
const GREET_S: float = 1.4
const GREET_EVERY_S: float = 25.0
## A cheering town doesn't hop in step: each hop starts up to this much later.
const CHEER_SPREAD_S: float = 0.5
const CHEER_HOPS: int = 3
const CHEER_HOP_GAP_S: float = 0.42


## One villager's state.
class Villager:
	var id: StringName
	var model: UnitModel3D
	## The model's own box, nose toward +X.
	var box: AABB
	var pos: Vector2
	var offset: Vector2
	var route: Array[Vector2] = []
	var pause: float = 0.0
	## Where to look while standing (town px direction); ZERO keeps the facing.
	var look: Vector2 = Vector2.ZERO
	## Look to take once the walk ends (toward a door).
	var arrive_look: Vector2 = Vector2.ZERO
	## The person walked to or talked with; null when alone.
	var partner: Villager = null
	var greet_left: float = 0.0
	var greet_cooldown: float = 0.0
	var hops_left: int = 0
	var hop_in: float = 0.0
	## Seconds still standing for the player who pointed at or spoke to them.
	var hold: float = 0.0


var _scenery: Hd2dScenery = null
var _hero: TownHeroWalker = null
var _cells: Dictionary = {}
var _cell: float = 40.0
var _scale: float = 1.0
var _walkable: Dictionary[Vector2i, float] = {}
## Lane cells everybody can reach (the town's biggest connected stretch).
var _lanes: Array[Vector2i] = []
## Each building's doorstep: nearest lane cell -> the building's foot (px).
var _doorsteps: Dictionary[Vector2i, Vector2] = {}
var _doors: Array[Vector2] = []
var _folk: Array[Villager] = []
var _rng := RandomNumberGenerator.new()


func _exit_tree() -> void:
	_free_from(0)


## Villagers for a town whose buildings' tiers add up to `tier_sum`, with
## `buildings` buildings at tier 1 or above.
static func count_for(tier_sum: int, buildings: int) -> int:
	return clampi(MIN_VILLAGERS + maxi(tier_sum - buildings, 0) / TIERS_PER_VILLAGER,
			MIN_VILLAGERS, VILLAGERS.size())


## Prepares the town: `cells` (Vector2i -> Grid.CellType at `cell` px),
## `blockers` (screen rects to stay clear of) and `doors` (each building's
## bottom centre, px). Everybody already living here is placed again.
## `hero` may be null (nobody to greet).
func setup(scenery: Hd2dScenery, cells: Dictionary, cell: float, blockers: Array[Rect2],
		doors: Array[Vector2], hero: TownHeroWalker = null) -> void:
	var count: int = _folk.size()
	_free_from(0)
	_scenery = scenery
	_hero = hero
	_cells = cells
	_cell = cell
	_scale = cell / TownHeroWalker.MISSION_CELL
	_doors = doors
	set_blockers(blockers)
	set_count(count)


## Replaces the blockers (e.g. a building grew a tier): walks are dropped and
## anybody now standing on a covered cell moves to a clear lane.
func set_blockers(blockers: Array[Rect2]) -> void:
	var grown: Array[Rect2] = []
	for r: Rect2 in blockers:
		grown.append(r.grow(LANE_OFFSET_PX))
	_walkable = TownHeroWalker.walkable_cells(_cells, _cell, grown)
	_lanes = _largest_lanes()
	_doorsteps.clear()
	for door: Vector2 in _doors:
		if not _lanes.is_empty():
			_doorsteps[_nearest_lane(door)] = door
	for v: Villager in _folk:
		_stand(v, _rng.randf_range(PAUSE_MIN_S, PAUSE_MAX_S))
		if not _walkable.has(_cell_of(v.pos)) and not _lanes.is_empty():
			v.pos = _spot(_random_lane(), v)


## Shows the first `count` villagers. The first people are spread over the
## lanes; later arrivals walk in from the lane nearest the town gate.
func set_count(count: int) -> void:
	var target: int = clampi(count, 0, VILLAGERS.size())
	_free_from(target)
	if _scenery == null or _lanes.is_empty():
		return
	var settled: bool = not _folk.is_empty()
	while _folk.size() < target:
		var id: StringName = VILLAGERS[_folk.size()]
		if not UnitModel3D.has_model(id):
			push_warning("[TownVillagers] no model for %s" % id)
			return
		var v := Villager.new()
		v.id = id
		var line: float = -1.0 + 2.0 * float(_folk.size() % 4) / 3.0
		v.offset = Vector2.ONE * line * LANE_OFFSET_PX
		v.pos = _spot(_gate_lane() if settled else _random_lane(), v)
		v.pause = _rng.randf_range(0.0, PAUSE_MAX_S)
		v.model = UnitModel3D.new()
		v.model.name = "TownVillager_%d" % _folk.size()
		_scenery.get_dynamic_root().add_child(v.model)
		v.model.build(id, _scale)
		v.box = v.model.bounds()  # before it turns
		v.model.advance(_world(v.pos), Vector2(_rng.randf_range(-1.0, 1.0), 1.0), 1.0, _scenery.get_z_stretch())
		_folk.append(v)


## Villager `index` stops and hops twice for joy.
func rejoice(index: int) -> void:
	_folk[index].hops_left = 2
	_folk[index].hop_in = 0.0


## Everybody stops and hops for joy (a building grew).
func cheer() -> void:
	for v: Villager in _folk:
		v.hops_left = CHEER_HOPS
		v.hop_in = _rng.randf_range(0.0, CHEER_SPREAD_S)


## The villagers' models, in the order they moved in.
func get_models() -> Array[UnitModel3D]:
	var out: Array[UnitModel3D] = []
	for v: Villager in _folk:
		out.append(v.model)
	return out


## Where each villager stands, in town pixels.
func get_positions_px() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for v: Villager in _folk:
		out.append(v.pos)
	return out


## Villagers living here now.
func get_count() -> int:
	return _folk.size()


## Who villager `index` is, e.g. &"villager_elder".
func get_id(index: int) -> StringName:
	return _folk[index].id


## Villager `index` stops for `seconds` and looks at the player.
func attend(index: int, seconds: float) -> void:
	_folk[index].hold = maxf(_folk[index].hold, seconds)


## The rect villager `index` covers in the town, in town pixels.
func screen_rect(index: int) -> Rect2:
	var model: UnitModel3D = _folk[index].model
	var box: AABB = _folk[index].box
	var turn := Basis(Vector3.UP, model.rotation.y)
	var rect := Rect2(_scenery.to_screen(model.position + turn * box.position), Vector2.ZERO)
	for corner: int in range(1, 8):
		rect = rect.expand(_scenery.to_screen(model.position + turn * box.get_endpoint(corner)))
	return rect


## The pairs talking right now, as [index, index].
func get_chats() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in _folk.size():
		var v: Villager = _folk[i]
		if v.partner == null or v.partner.partner != v or not v.route.is_empty() or not v.partner.route.is_empty():
			continue
		var other: int = _folk.find(v.partner)
		if other > i:
			out.append(Vector2i(i, other))
	return out


## Pairs talking right now.
func get_chat_count() -> int:
	var talking: int = 0
	for v: Villager in _folk:
		if v.partner != null and v.route.is_empty() and v.partner.partner == v and v.partner.route.is_empty():
			talking += 1
	return talking / 2


func _process(delta: float) -> void:
	if _scenery == null:
		return
	for v: Villager in _folk:
		_step(v, delta)


func _step(v: Villager, delta: float) -> void:
	var z_stretch: float = _scenery.get_z_stretch()
	v.greet_cooldown -= delta
	if v.hops_left > 0:
		v.hop_in -= delta
		if v.hop_in <= 0.0:
			v.hops_left -= 1
			v.hop_in = CHEER_HOP_GAP_S
			v.model.play_hop()
		v.model.advance(_world(v.pos), Vector2.ZERO, delta, z_stretch)
		return
	if v.hold > 0.0:
		v.hold -= delta
		v.model.advance(_world(v.pos), Vector2.ZERO, delta, z_stretch)
		v.model.turn_toward(Vector2.DOWN, delta, z_stretch)
		return
	if _greets_hero(v, delta):
		v.model.advance(_world(v.pos), Vector2.ZERO, delta, z_stretch)
		v.model.turn_toward(_hero.get_position_px() - v.pos, delta, z_stretch)
		return
	if v.route.is_empty():
		v.model.advance(_world(v.pos), Vector2.ZERO, delta, z_stretch)
		v.model.turn_toward(v.look, delta, z_stretch)
		v.pause -= delta
		if v.pause <= 0.0:
			_pick_walk(v)
		return
	var target: Vector2 = v.route[0]
	var speed: float = WALK_SPEED_PX * SPEED_SCALE.get(v.id, 1.0)
	var step: Vector2 = v.pos.move_toward(target, speed * delta) - v.pos
	v.pos += step
	# advance() strides per mission pixel; scale the step to the villager's size.
	v.model.advance(_world(v.pos), step / _scale, delta, z_stretch)
	if v.pos.is_equal_approx(target):
		v.route.pop_front()
		if v.route.is_empty():
			_arrive(v)


## True while `v` stands facing the hero; starts a greeting when he is close.
func _greets_hero(v: Villager, delta: float) -> bool:
	if v.greet_left > 0.0:
		v.greet_left -= delta
		return _hero != null and _hero.get_model() != null
	if v.greet_cooldown > 0.0 or v.partner != null or _hero == null or _hero.get_model() == null:
		return false
	if v.pos.distance_to(_hero.get_position_px()) > GREET_RADIUS_PX:
		return false
	v.greet_left = GREET_S
	v.greet_cooldown = GREET_EVERY_S
	v.model.play_hop()
	return true


func _arrive(v: Villager) -> void:
	if v.partner == null:
		v.look = v.arrive_look
		v.pause = _rng.randf_range(PAUSE_MIN_S, PAUSE_MAX_S)
		return
	var seconds: float = _rng.randf_range(CHAT_MIN_S, CHAT_MAX_S)
	for one: Villager in [v, v.partner]:
		one.look = one.partner.pos - one.pos
		one.pause = seconds


## Ends any chat and leaves `v` standing for `seconds`.
func _stand(v: Villager, seconds: float) -> void:
	if v.partner != null:
		v.partner.partner = null
		v.partner.route.clear()
		v.partner.pause = seconds
		v.partner = null
	v.route.clear()
	v.arrive_look = Vector2.ZERO
	v.pause = seconds


func _pick_walk(v: Villager) -> void:
	_stand(v, PAUSE_MIN_S)
	if _lanes.size() < 2:
		return
	var roll: float = _rng.randf()
	if roll < CHAT_CHANCE and _walk_to_chat(v):
		return
	var to: Vector2i = _random_lane()
	if roll < CHAT_CHANCE + ERRAND_CHANCE and not _doorsteps.is_empty():
		to = _doorsteps.keys()[_rng.randi_range(0, _doorsteps.size() - 1)]
	v.route = _route(v, to)
	if _doorsteps.has(to):
		v.arrive_look = _doorsteps[to] - TownHeroWalker.cell_center(to, _cell)


## Sends `v` to somebody who stands idle and alone; that person waits.
func _walk_to_chat(v: Villager) -> bool:
	var idle: Array[Villager] = []
	for other: Villager in _folk:
		if other != v and other.partner == null and other.route.is_empty():
			idle.append(other)
	if idle.is_empty():
		return false
	var other: Villager = idle[_rng.randi_range(0, idle.size() - 1)]
	var side: float = CHAT_GAP_PX if v.pos.x > other.pos.x else -CHAT_GAP_PX
	for gap: float in [side, -side]:
		var spot: Vector2 = other.pos + Vector2(gap, 0.0)
		if not _walkable.has(_cell_of(spot)):
			continue
		var route: Array[Vector2] = _route(v, _cell_of(spot))
		if route.is_empty() and _cell_of(spot) != _cell_of(v.pos):
			continue
		if not route.is_empty():
			route.pop_back()  # straight to the spot, not over the cell's middle
		route.append(spot)
		v.route = route
		v.partner = other
		other.partner = v
		other.look = Vector2.ZERO
		other.pause = INF  # _arrive() sets how long they talk
		return true
	return false


## Route for `v` along its own line of the lane.
func _route(v: Villager, to: Vector2i) -> Array[Vector2]:
	var route: Array[Vector2] = TownHeroWalker.find_route(_walkable, _cell_of(v.pos), to, _cell)
	for i: int in route.size():
		route[i] += v.offset
	return route


func _spot(c: Vector2i, v: Villager) -> Vector2:
	return TownHeroWalker.cell_center(c, _cell) + v.offset


func _random_lane() -> Vector2i:
	return _lanes[_rng.randi_range(0, _lanes.size() - 1)]


## The lane cell furthest down the screen: the gate road.
func _gate_lane() -> Vector2i:
	var best: Vector2i = _lanes[0]
	for c: Vector2i in _lanes:
		if c.y > best.y:
			best = c
	return best


func _nearest_lane(p: Vector2) -> Vector2i:
	var best: Vector2i = _lanes[0]
	for c: Vector2i in _lanes:
		if TownHeroWalker.cell_center(c, _cell).distance_squared_to(p) \
				< TownHeroWalker.cell_center(best, _cell).distance_squared_to(p):
			best = c
	return best


func _largest_lanes() -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var seen: Dictionary[Vector2i, bool] = {}
	for c: Vector2i in _walkable:
		if _walkable[c] != 1.0 or seen.has(c):
			continue
		var lanes: Array[Vector2i] = TownHeroWalker.lane_targets(_walkable, c)
		for l: Vector2i in lanes:
			seen[l] = true
		if lanes.size() > best.size():
			best = lanes
	return best


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i((p / _cell).floor())


func _world(p: Vector2) -> Vector3:
	return _scenery.to_world(p, _scenery.ground_height(p))


## Removes the villagers from index `from` on.
func _free_from(from: int) -> void:
	while _folk.size() > from:
		var v: Villager = _folk.pop_back()
		_stand(v, 0.0)
		if is_instance_valid(v.model):
			v.model.queue_free()
