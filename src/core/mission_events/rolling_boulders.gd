class_name RollingBoulders
extends Node

## Map hazard, slice 1 (map-hazards spec 2026-12-25): on maps whose MissionEntry
## names the "boulders" hazard, a boulder comes down on the lane now and then
## during a wave and rolls up it toward the portal. It hurts, stuns and shoves
## back every monster on the ground in its way, and hits the hero too:
## stay clear or dodge-roll through it.
##
## The stretch is the longest straight run of the lane (longest_run), so it is
## the same place all mission: a spot to hold monsters in with a taunt or traps.
## With two entrances each boulder picks one of the two lanes.
## It is marked for `warning_seconds` before the boulder moves.
##
## Mission-scoped: MissionScene creates one and injects the sources. Nothing is
## saved.
##
## Usage:
## [codeblock]
## var boulders := RollingBoulders.new()
## boulders.monster_manager = monster_manager
## boulders.hero_position_source = func() -> Vector2: return hero.global_position
## boulders.hero_max_hp_source = hero.get_max_hp
## boulders.hero_invulnerable_source = hero.is_invulnerable
## add_child(boulders)  # wires itself to the EventBus, GGrid and pathfinding
## [/codeblock]

const HAZARD_ID: StringName = &"boulders"
const BOULDER_PATH: String = "res://assets/data/mission_events/rolling_boulder.tres"
## MonsterDamageTaken / HeroIncomingDamageEvent source_type: the environment.
const DAMAGE_SOURCE_TYPE: int = 2
## Lane cells left alone at the portal and at the gate.
const LANE_END_MARGIN: int = 1
## Seconds before asking again while no monster is on the map yet.
const RETRY_SECONDS: float = 1.0

enum State { IDLE, WAITING, WARNING, ROLLING }

var monster_manager: MonsterManager = null
## Returns the living hero's world position, or Vector2.INF.
var hero_position_source: Callable
var hero_max_hp_source: Callable
## Returns true while the hero is in a dodge roll.
var hero_invulnerable_source: Callable
## The grid the lane lies on; defaults to the GGrid autoload.
var grid: Grid = null
## Returns the lane (Array[Vector2i], spawn cell first). Default: a random
## spawn cell's route from GPathfindingSystem.
var lane_source: Callable
## The hazard's numbers; defaults to BOULDER_PATH.
var boulder: RollingBoulderResource = null
## True on maps with this hazard. Set on mission_launched.
var hazard_enabled: bool = false

var _state: State = State.IDLE
var _timer: float = 0.0
## Where the boulder starts and stops (world units).
var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _travelled: float = 0.0
var _hit_ids: Dictionary[int, bool] = {}
var _hero_met: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if boulder == null:
		boulder = load(BOULDER_PATH) as RollingBoulderResource
	if grid == null:
		grid = GGrid
	if not lane_source.is_valid():
		lane_source = _default_lane
	_rng.randomize()
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## The longest straight run of `lane`, without its first and last
## LANE_END_MARGIN cells: at most `max_cells` cells, taken from the middle of a
## longer run, in lane order. [] when none is `min_cells` long. The first of
## equally long runs wins.
## Example: RollingBoulders.longest_run(lane, 3, 8)
static func longest_run(lane: Array[Vector2i], min_cells: int, max_cells: int) -> Array[Vector2i]:
	var best_from: int = 0
	var best_size: int = 0
	var last: int = lane.size() - 1 - LANE_END_MARGIN
	var from: int = LANE_END_MARGIN
	for i: int in range(LANE_END_MARGIN, last + 1):
		if i - from >= 2 and lane[i] - lane[i - 1] != lane[i - 1] - lane[i - 2]:
			from = i - 1  # a corner cell ends one run and starts the next
		if i - from + 1 > best_size:
			best_size = i - from + 1
			best_from = from
	if best_size < maxi(min_cells, 2):
		return []
	if best_size > max_cells:
		best_from += (best_size - max_cells) / 2
		best_size = max_cells
	return lane.slice(best_from, best_from + best_size)


## Current step of the hazard (IDLE between waves).
func get_state() -> State:
	return _state


## Where the rolling boulder is (world units), its start point while the lane
## is only marked, or Vector2.INF with no boulder about.
func get_boulder_position() -> Vector2:
	if _state != State.WARNING and _state != State.ROLLING:
		return Vector2.INF
	return _from.move_toward(_to, _travelled)


## Seeds the pauses and the lane pick (tests; a mission seeds randomly).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Marks the lane now: the boulder rolls after the warning. Returns false when
## the lane has no straight stretch long enough.
func start() -> bool:
	var run: Array[Vector2i] = longest_run(lane_source.call(), boulder.min_run_cells, boulder.max_run_cells)
	if run.is_empty():
		return false
	# Against the monsters: from the gate's end of the run toward the portal.
	_from = grid.cell_to_world(run[run.size() - 1])
	_to = grid.cell_to_world(run[0])
	_travelled = 0.0
	_hit_ids.clear()
	_hero_met = false
	_state = State.WARNING
	_timer = boulder.warning_seconds
	GEventBus.boulder_announced.emit(_from, _to, boulder.warning_seconds)
	return true


## Ends the hazard; a boulder on the lane breaks up where it is.
func cancel() -> void:
	var at: Vector2 = get_boulder_position()
	var was_rolling: bool = _state == State.ROLLING
	_state = State.IDLE
	if at != Vector2.INF:
		GEventBus.boulder_ended.emit(at, was_rolling)


## Advances the hazard by `delta` s. Runs from _process; tests call it.
func tick(delta: float) -> void:
	match _state:
		State.WAITING:
			_timer -= delta
			if _timer <= 0.0 and (monster_manager == null or monster_manager.active_monsters.is_empty()):
				_timer = RETRY_SECONDS
			elif _timer <= 0.0 and not start():
				_state = State.IDLE  # no stretch on this lane
		State.WARNING:
			_timer -= delta
			if _timer <= 0.0:
				_state = State.ROLLING
				GEventBus.boulder_released.emit(_from, _to)
		State.ROLLING:
			_travelled += boulder.speed_cells * grid.get_cell_size() * delta
			var at: Vector2 = get_boulder_position()
			_strike_monsters(at)
			_strike_hero(at)
			if at == _to and _state == State.ROLLING:  # the blow may have ended the mission
				_state = State.WAITING
				_timer = _rng.randf_range(boulder.interval_min, boulder.interval_max)
				GEventBus.boulder_ended.emit(at, true)


func _process(delta: float) -> void:
	tick(delta)


func _strike_monsters(at: Vector2) -> void:
	if monster_manager == null:
		return
	var reach: float = boulder.hit_radius_cells * grid.get_cell_size()
	for entity: MonsterEntity in monster_manager.active_monsters:
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE \
				or entity.burrowed or entity.resource.is_flying() or _hit_ids.has(entity.entity_id) \
				or entity.global_position.distance_to(at) > reach:
			continue
		_hit_ids[entity.entity_id] = true
		var tier: int = entity.resource.tier
		if tier < 2:
			monster_manager.apply_stun(entity.entity_id, boulder.stun_seconds)
			monster_manager.apply_knockback(entity.entity_id, boulder.knockback_cells)
		var ev := MonsterDamageTaken.new()
		ev.entity_id = entity.entity_id
		ev.amount = maxi(1, roundi(entity.scaled_hp * boulder.damage_share_for_tier(tier)))
		ev.source_type = DAMAGE_SOURCE_TYPE
		GEventBus.monster_damage_taken.emit(ev)
		GEventBus.boulder_struck.emit(entity.global_position)


## One meeting per boulder: the first contact either hurts or is rolled through.
func _strike_hero(at: Vector2) -> void:
	if _hero_met or not hero_position_source.is_valid():
		return
	var hero_at: Vector2 = hero_position_source.call()
	if hero_at == Vector2.INF or hero_at.distance_to(at) > boulder.hit_radius_cells * grid.get_cell_size():
		return
	_hero_met = true
	if hero_invulnerable_source.is_valid() and hero_invulnerable_source.call():
		GEventBus.hero_dodged_blow.emit(-1)
		return
	var ev := HeroIncomingDamageEvent.new()
	ev.amount = float(hero_max_hp_source.call()) * boulder.hero_damage_share
	ev.damage_type = "physical"
	ev.source_type = DAMAGE_SOURCE_TYPE
	GEventBus.boulder_struck.emit(hero_at)
	GEventBus.hero_incoming_damage.emit(ev)


func _default_lane() -> Array[Vector2i]:
	return lane_in_use(monster_manager.active_monsters if monster_manager != null else [],
			GPathfindingSystem.random_lane(_rng))


## The lane of the walker nearest its gate, `fallback` with none: where two lanes
## lead to the gate, the boulder takes one that has monsters on it.
## Example: RollingBoulders.lane_in_use(manager.active_monsters, some_lane)
static func lane_in_use(monsters: Array[MonsterEntity], fallback: Array[Vector2i]) -> Array[Vector2i]:
	var lane: Array[Vector2i] = fallback
	var fewest: int = 0
	for entity: MonsterEntity in monsters:
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE \
				or entity.resource.is_flying() or entity.current_path.size() <= LANE_END_MARGIN * 2:
			continue
		var left: int = entity.current_path.size() - entity.path_step_index
		if fewest == 0 or left < fewest:
			fewest = left
			lane = entity.current_path
	return lane


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	cancel()
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	hazard_enabled = entry != null and entry.hazard == HAZARD_ID


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	if hazard_enabled and wave_number >= boulder.first_wave:
		_state = State.WAITING
		_timer = boulder.first_delay


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	cancel()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase != "WAVE_ACTIVE":
		cancel()
