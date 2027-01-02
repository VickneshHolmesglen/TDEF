class_name HeroBombs
extends Node

## Throwable bombs (2026-12-24, GDD hero.md Rule 26c): opening a supply cache
## puts a bomb on the hero's belt. Thrown during a wave, it lands after a short
## flight and hits every monster above ground around it: damage, a stun and a
## shove back down the lane. The stun breaks boss wind-ups and Wrath, so a kept
## bomb is also an answer to those.
##
## Mission-scoped: MissionScene creates one in _ready() and injects the monster
## manager and the hero position. Nothing is saved; the belt empties on
## mission_launched.
##
## Usage:
## [codeblock]
## var bombs := HeroBombs.new()
## bombs.monster_manager = monster_manager
## bombs.hero_position_source = func() -> Vector2: return hero.global_position
## add_child(bombs)
## bombs.throw_at(pointer)  # false: no bomb, or no wave running
## [/codeblock]

const BOMB_PATH: String = "res://assets/data/mission_events/hero_bomb.tres"
## MonsterDamageTaken.source_type: the hero's hit, so kills count as the hero's.
const DAMAGE_SOURCE_TYPE: int = 1

var monster_manager: MonsterManager = null
## Returns the hero's world position (Vector2.INF: no hero, nothing is thrown).
var hero_position_source: Callable
## The bomb's numbers; defaults to BOMB_PATH.
var bomb: BombResource = null
## Cell size in world units; <= 0 reads the GGrid autoload.
var cell_size: float = 0.0

var _count: int = 0
var _wave_number: int = 1
var _phase: String = ""
## Bombs in the air: {"at": Vector2, "left": float}
var _in_flight: Array[Dictionary] = []


func _ready() -> void:
	if bomb == null:
		bomb = load(BOMB_PATH) as BombResource
	GEventBus.supply_cache_collected.connect(_on_supply_cache_collected)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.supply_cache_collected.disconnect(_on_supply_cache_collected)
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## Bombs on the belt.
func get_count() -> int:
	return _count


## Adds up to `amount` bombs, as many as fit. Returns how many were added.
## Example: bombs.add_bombs(1)
func add_bombs(amount: int) -> int:
	var added: int = clampi(amount, 0, maxi(bomb.capacity - _count, 0))
	if added > 0:
		_count += added
		GEventBus.hero_bombs_changed.emit(_count, bomb.capacity, true)
	return added


## Throws a bomb at `target` (world units), or as far toward it as the hero can
## throw. Returns false, keeping the bomb, with an empty belt, outside a wave
## or without a hero.
## Example: bombs.throw_at(get_global_mouse_position())
func throw_at(target: Vector2) -> bool:
	var from: Vector2 = _hero_position()
	if _count <= 0 or _phase != "WAVE_ACTIVE" or from == Vector2.INF or not target.is_finite():
		return false
	var landing: Vector2 = from + (target - from).limit_length(bomb.range_cells * _cell())
	_count -= 1
	_in_flight.append({"at": landing, "left": bomb.flight_seconds})
	GEventBus.hero_bombs_changed.emit(_count, bomb.capacity, false)
	GEventBus.hero_bomb_thrown.emit(from, landing, bomb.flight_seconds, bomb.blast_radius_cells * _cell())
	return true


## Where to throw without a pointer (gamepad): the nearest targetable monster in
## reach, led by the flight time. Vector2.INF when there is none.
func auto_aim() -> Vector2:
	var from: Vector2 = _hero_position()
	var nearest_id: int = -1
	var nearest: float = (bomb.range_cells + bomb.blast_radius_cells) * _cell()
	if from == Vector2.INF or monster_manager == null:
		return Vector2.INF
	for entity: MonsterEntity in monster_manager.active_monsters:
		if not _can_hit(entity) or not monster_manager.is_monster_targetable(entity.entity_id):
			continue
		var distance: float = entity.global_position.distance_to(from)
		if distance <= nearest:
			nearest = distance
			nearest_id = entity.entity_id
	return Vector2.INF if nearest_id == -1 \
			else monster_manager.predict_monster_world_position(nearest_id, bomb.flight_seconds)


## Advances the bombs in the air by `delta` s. Runs from _process; tests call it.
func tick(delta: float) -> void:
	for i: int in range(_in_flight.size() - 1, -1, -1):
		_in_flight[i]["left"] = float(_in_flight[i]["left"]) - delta
		if _in_flight[i]["left"] <= 0.0:
			var at: Vector2 = _in_flight[i]["at"]
			_in_flight.remove_at(i)
			_explode(at)


func _process(delta: float) -> void:
	if not _in_flight.is_empty():
		tick(delta)


static func _can_hit(entity: MonsterEntity) -> bool:
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and not entity.burrowed


func _explode(at: Vector2) -> void:
	var radius: float = bomb.blast_radius_cells * _cell()
	var hits: int = 0
	if monster_manager != null:
		var amount: int = bomb.damage_for_wave(_wave_number)
		for entity: MonsterEntity in monster_manager.active_monsters:
			if not _can_hit(entity) or entity.global_position.distance_to(at) > radius:
				continue
			hits += 1
			monster_manager.apply_stun(entity.entity_id, bomb.stun_seconds)
			monster_manager.apply_knockback(entity.entity_id, bomb.knockback_cells)
			var ev := MonsterDamageTaken.new()
			ev.entity_id = entity.entity_id
			ev.amount = amount
			ev.source_type = DAMAGE_SOURCE_TYPE
			ev.number_type = &"fire"
			GEventBus.monster_damage_taken.emit(ev)
	GEventBus.hero_bomb_exploded.emit(at, radius, hits)


func _cell() -> float:
	return cell_size if cell_size > 0.0 else float(GGrid.get_cell_size())


func _hero_position() -> Vector2:
	return hero_position_source.call() if hero_position_source.is_valid() else Vector2.INF


func _on_supply_cache_collected(_cache_id: int, _world_position: Vector2, _gold: int, _heal: int) -> void:
	add_bombs(bomb.per_cache)


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_count = 0
	_wave_number = 1
	_in_flight.clear()
	GEventBus.hero_bombs_changed.emit(0, bomb.capacity, false)


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_wave_number = wave_number


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_phase = new_phase
