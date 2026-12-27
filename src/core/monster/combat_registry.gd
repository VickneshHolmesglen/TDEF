extends RefCounted

## Mission-local targeting view. The manager owns the dictionary and updates
## its entities in place. No signal ordering or second HP ledger is required.
var _entities: Dictionary[int, MonsterEntity]
var _distance_query: Callable


func _init(entities: Dictionary[int, MonsterEntity], distance_query: Callable) -> void:
	_entities = entities
	_distance_query = distance_query


## A cache entry can outlive its monster until the batched death event arrives.
func is_targetable(entity_id: int) -> bool:
	var entity: MonsterEntity = _entities.get(entity_id) as MonsterEntity
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and entity.current_hp > 0.0 and not entity.burrowed


## Read resolved health after shields, resistances, status effects and heals.
func current_hp(entity_id: int) -> float:
	var entity: MonsterEntity = _entities.get(entity_id) as MonsterEntity
	return entity.current_hp if is_instance_valid(entity) else 0.0


## Compare the path still to travel, including progress within the current cell.
func distance_to_goal(entity_id: int) -> float:
	var entity: MonsterEntity = _entities.get(entity_id) as MonsterEntity
	if not is_instance_valid(entity) or not _distance_query.is_valid():
		return INF
	return _distance_query.call(entity) as float


## Small waves cost less to scan directly. Larger waves share one lazy index
## between the hero and every tower until the manager advances the lane.
const BUCKET_SIZE: float = 192.0
const INDEX_THRESHOLD: int = 16
var _buckets: Dictionary[Vector2i, Array] = {}
var _dirty: bool = true


func invalidate_positions() -> void:
	_dirty = true


func use_index() -> bool:
	return _entities.size() >= INDEX_THRESHOLD


func _bucket(point: Vector2) -> Vector2i:
	return Vector2i((point / BUCKET_SIZE).floor())


func _rebuild() -> void:
	_buckets.clear()
	for id: int in _entities:
		var entity: MonsterEntity = _entities[id]
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		var cell: Vector2i = _bucket(entity.global_position)
		if not _buckets.has(cell):
			_buckets[cell] = []
		_buckets[cell].append(id)
	_dirty = false


func _in_radius(id: int, center: Vector2, squared: float, include_hidden: bool) -> bool:
	var entity: MonsterEntity = _entities.get(id) as MonsterEntity
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and entity.current_hp > 0.0 and (include_hidden or not entity.burrowed) \
			and center.distance_squared_to(entity.global_position) <= squared


func nearby(center: Vector2, radius: float, include_hidden: bool = false) -> Array[int]:
	var ids: Array[int] = []
	if radius < 0.0 or not is_finite(radius):
		return ids
	if _dirty:
		_rebuild()
	var first: Vector2i = _bucket(center - Vector2.ONE * radius)
	var last: Vector2i = _bucket(center + Vector2.ONE * radius)
	var squared: float = radius * radius
	if (last.x - first.x + 1) * (last.y - first.y + 1) > _entities.size():
		for id: int in _entities:
			if _in_radius(id, center, squared, include_hidden):
				ids.append(id)
	else:
		for y: int in range(first.y, last.y + 1):
			for x: int in range(first.x, last.x + 1):
				var cell: Vector2i = Vector2i(x, y)
				if not _buckets.has(cell):
					continue
				for id: int in _buckets[cell]:
					if _in_radius(id, center, squared, include_hidden):
						ids.append(id)
	# Entity ids increase in spawn order. Bucket traversal must never break ties.
	ids.sort()
	return ids
