class_name LavaVents
extends Node

## Map hazard, slice 2 (map-hazards spec 2026-12-25): on maps whose MissionEntry
## names the "lava_vents" hazard, a few vents lie open on the lane from the
## moment the map loads. During a wave some of them glow, then erupt: the burst
## hurts every monster and the hero on it (flyers too, lava shoots high), and
## the lava left behind sets walkers alight and burns the hero while he stands
## in it. A dodge roll passes through both.
##
## The vents never move, so towers can be planned around them. The burn is the
## ordinary one: poison on a burning monster combusts, chill scalds.
##
## Mission-scoped: MissionScene creates one and injects the sources. Nothing is
## saved.
##
## Usage:
## [codeblock]
## var vents := LavaVents.new()
## vents.monster_manager = monster_manager
## vents.hero_position_source = func() -> Vector2: return hero.global_position
## vents.hero_max_hp_source = hero.get_max_hp
## vents.hero_invulnerable_source = hero.is_invulnerable
## add_child(vents)  # wires itself to the EventBus, GGrid and pathfinding
## [/codeblock]

const HAZARD_ID: StringName = &"lava_vents"
const VENT_PATH: String = "res://assets/data/mission_events/lava_vent.tres"
## MonsterDamageTaken / HeroIncomingDamageEvent source_type: the environment.
const DAMAGE_SOURCE_TYPE: int = 2
## Lane cells left alone at the portal and at the gate.
const LANE_END_MARGIN: int = 2
## Seconds before asking again while no monster is on the map yet.
const RETRY_SECONDS: float = 1.0

enum State { IDLE, WAITING, WARNING, BURNING }

var monster_manager: MonsterManager = null
## Returns the living hero's world position, or Vector2.INF.
var hero_position_source: Callable
var hero_max_hp_source: Callable
## Returns true while the hero is in a dodge roll.
var hero_invulnerable_source: Callable
## The grid the lanes lie on; defaults to the GGrid autoload.
var grid: Grid = null
## Returns every lane (Array of Array[Vector2i], spawn cell first). Default:
## each spawn cell's route from GPathfindingSystem.
var lanes_source: Callable
## The hazard's numbers; defaults to VENT_PATH.
var vent: LavaVentResource = null
## True on maps with this hazard. Set on mission_launched.
var hazard_enabled: bool = false

var _state: State = State.IDLE
var _timer: float = 0.0
var _hero_tick: float = 0.0
## Vent centres (world units).
var _centers: PackedVector2Array = PackedVector2Array()
## Indices into _centers of the vents glowing or burning now.
var _active: PackedInt32Array = PackedInt32Array()
## Monsters this eruption has already set alight.
var _lit_ids: Dictionary[int, bool] = {}
## Set by the first wave: a path rebuild after that doesn't move the vents.
var _settled: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if vent == null:
		vent = load(VENT_PATH) as LavaVentResource
	if grid == null:
		grid = GGrid
	if not lanes_source.is_valid():
		lanes_source = _default_lanes
	_rng.randomize()
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.templates_ready.connect(_on_templates_ready)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.templates_ready.disconnect(_on_templates_ready)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## Up to `count` lane cells, taken from the lanes in turn and spread evenly
## along each, at least `spacing` cells apart and never within LANE_END_MARGIN
## of a lane's ends. `is_allowed(cell) -> bool` can rule cells out. Fewer when
## the lanes don't have room.
## Example: LavaVents.pick_cells([lane], 4, 3.0)
static func pick_cells(lanes: Array, count: int, spacing: float, is_allowed: Callable = Callable()) -> Array[Vector2i]:
	var picked: Array[Vector2i] = []
	if lanes.is_empty():
		return picked
	var per_lane: int = ceili(float(count) / lanes.size())
	for slot: int in per_lane:
		for lane: Array in lanes:
			var inner: int = lane.size() - 2 * LANE_END_MARGIN
			if inner <= 0 or picked.size() >= count:
				continue
			var ideal: int = LANE_END_MARGIN + int((slot + 0.5) / per_lane * inner)
			for step: int in inner:  # onward from the ideal cell, wrapping round
				var cell: Vector2i = lane[LANE_END_MARGIN + (ideal - LANE_END_MARGIN + step) % inner]
				if _is_clear_of(picked, cell, spacing) and (not is_allowed.is_valid() or is_allowed.call(cell)):
					picked.append(cell)
					break
	return picked


static func _is_clear_of(cells: Array[Vector2i], cell: Vector2i, spacing: float) -> bool:
	for other: Vector2i in cells:
		if Vector2(other).distance_to(Vector2(cell)) < spacing:
			return false
	return true


## No river on the cell or beside it: lava and water don't share a spot.
func _is_dry(cell: Vector2i) -> bool:
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if grid.is_water(cell + offset):
			return false
	return true


## Current step of the hazard (IDLE between waves).
func get_state() -> State:
	return _state


## Every vent's centre (world units); empty on maps without vents.
func get_centers() -> PackedVector2Array:
	return _centers


## Centres of the vents glowing or burning now (world units).
func get_active_centers() -> PackedVector2Array:
	var out := PackedVector2Array()
	for index: int in _active:
		out.append(_centers[index])
	return out


## How far from a vent's centre it hurts (world units).
func get_radius() -> float:
	return vent.radius_cells * grid.get_cell_size()


## Seeds the pauses and the vent picks (tests; a mission seeds randomly).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Lays the vents on the current lanes and announces them.
func place_vents() -> void:
	cancel()
	_centers = PackedVector2Array()
	for cell: Vector2i in pick_cells(lanes_source.call(), vent.vent_count, vent.min_spacing_cells, _is_dry):
		_centers.append(grid.cell_to_world(cell))
	GEventBus.lava_vents_opened.emit(_centers)


## Makes the next vents glow now; they erupt after the warning. Returns false
## when the map has none.
func start() -> bool:
	if _centers.is_empty():
		return false
	var pool: Array = range(_centers.size())
	_active = PackedInt32Array()
	while _active.size() < vent.vents_per_eruption and not pool.is_empty():
		_active.append(pool.pop_at(_rng.randi_range(0, pool.size() - 1)))
	_lit_ids.clear()
	_state = State.WARNING
	_timer = vent.warning_seconds
	GEventBus.lava_vents_warned.emit(_active, vent.warning_seconds)
	return true


## Ends the hazard: glowing vents calm down and lava cools at once.
func cancel() -> void:
	_state = State.IDLE
	_cool()


## Advances the hazard by `delta` s. Runs from _process; tests call it.
func tick(delta: float) -> void:
	match _state:
		State.WAITING:
			_timer -= delta
			if _timer <= 0.0 and (monster_manager == null or monster_manager.active_monsters.is_empty()):
				_timer = RETRY_SECONDS
			elif _timer <= 0.0 and not start():
				_state = State.IDLE
		State.WARNING:
			_timer -= delta
			if _timer <= 0.0:
				_erupt()
		State.BURNING:
			_timer -= delta
			_burn_walkers()
			_burn_hero(delta)
			if _timer <= 0.0 and _state == State.BURNING:  # the burn may have ended the mission
				_state = State.WAITING
				_timer = _rng.randf_range(vent.interval_min, vent.interval_max)
				_cool()


func _process(delta: float) -> void:
	tick(delta)


func _cool() -> void:
	if _active.is_empty():
		return
	var cooled: PackedInt32Array = _active
	_active = PackedInt32Array()
	GEventBus.lava_vents_cooled.emit(cooled)


func _erupt() -> void:
	_state = State.BURNING
	_timer = vent.pool_seconds
	_hero_tick = vent.hero_tick_seconds
	GEventBus.lava_vents_erupted.emit(_active, vent.pool_seconds)
	if monster_manager != null:
		for entity: MonsterEntity in monster_manager.active_monsters:
			if not _can_hit(entity):
				continue
			var ev := MonsterDamageTaken.new()
			ev.entity_id = entity.entity_id
			ev.amount = maxi(1, roundi(entity.scaled_hp * vent.burst_share_for_tier(entity.resource.tier)))
			ev.source_type = DAMAGE_SOURCE_TYPE
			ev.element = &"fire"
			GEventBus.monster_damage_taken.emit(ev)
	if _hero_in_reach():
		if hero_invulnerable_source.is_valid() and hero_invulnerable_source.call():
			GEventBus.hero_dodged_blow.emit(-1)
		else:
			_hurt_hero(vent.hero_burst_share)


## Sets each walker in the lava alight, once per eruption.
func _burn_walkers() -> void:
	if monster_manager == null:
		return
	# Backwards: a reaction's burst can kill, and a death leaves active_monsters.
	for i: int in range(monster_manager.active_monsters.size() - 1, -1, -1):
		if i >= monster_manager.active_monsters.size():
			continue
		var entity: MonsterEntity = monster_manager.active_monsters[i]
		if not _can_hit(entity) or entity.resource.is_flying() or _lit_ids.has(entity.entity_id):
			continue
		_lit_ids[entity.entity_id] = true
		monster_manager.apply_dot(entity.entity_id, "burn", vent.burn_share_for_tier(entity.resource.tier),
				vent.burn_seconds, &"tower", true)


func _burn_hero(delta: float) -> void:
	if not _hero_in_reach():
		_hero_tick = 0.0  # stepping in burns at once
		return
	_hero_tick -= delta
	if _hero_tick > 0.0 or (hero_invulnerable_source.is_valid() and hero_invulnerable_source.call()):
		return
	_hero_tick = vent.hero_tick_seconds
	_hurt_hero(vent.hero_tick_share)


func _hurt_hero(share: float) -> void:
	var ev := HeroIncomingDamageEvent.new()
	ev.amount = float(hero_max_hp_source.call()) * share
	ev.damage_type = "fire"
	ev.source_type = DAMAGE_SOURCE_TYPE
	GEventBus.hero_incoming_damage.emit(ev)


func _can_hit(entity: MonsterEntity) -> bool:
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and not entity.burrowed and _is_in_reach(entity.global_position)


func _hero_in_reach() -> bool:
	if not hero_position_source.is_valid():
		return false
	var hero_at: Vector2 = hero_position_source.call()
	return hero_at != Vector2.INF and _is_in_reach(hero_at)


func _is_in_reach(at: Vector2) -> bool:
	var reach: float = get_radius()
	for index: int in _active:
		if _centers[index].distance_to(at) <= reach:
			return true
	return false


func _default_lanes() -> Array:
	var lanes: Array = []
	if not GPathfindingSystem.is_templates_ready():
		return lanes
	for spawn: Vector2i in grid.get_spawn_cells():
		for goal: Vector2i in grid.get_goal_cells():
			var lane: Array[Vector2i] = [spawn]
			lane.append_array(GPathfindingSystem.find_path_to(spawn, goal))
			lanes.append(lane)
	return lanes


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	hazard_enabled = entry != null and entry.hazard == HAZARD_ID
	_settled = false
	if hazard_enabled:
		place_vents()
	elif not _centers.is_empty():
		cancel()
		_centers = PackedVector2Array()
		GEventBus.lava_vents_opened.emit(_centers)


## The lanes can be ready before or after mission_launched reaches this node;
## the last one before the first wave decides.
func _on_templates_ready(_spawn_count: int, _build_duration_ms: float) -> void:
	if hazard_enabled and not _settled:
		place_vents()


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_settled = true
	if hazard_enabled and wave_number >= vent.first_wave:
		_state = State.WAITING
		_timer = vent.first_delay


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	cancel()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase != "WAVE_ACTIVE":
		cancel()
