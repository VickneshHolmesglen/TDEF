class_name PathTraps
extends Node

## Path traps (2026-12-13, Queue "Path traps", slice 1): the player lays
## traps on lane (PATH) cells between waves, paying gold like a tower. During
## a wave an armed trap fires when a ground monster steps onto it, hits every
## ground monster in reach, then rearms; after its last charge it breaks.
## Flyers pass over traps and burrowed monsters tunnel under them.
##
## Kinds are TrapResource data (assets/data/traps/, listed in TRAP_PATHS).
## Slice 1 ships the Spike Trap (damage); slice 2 adds the Tar Pit (a slow
## zone: one refreshed slow per monster via MonsterManager.apply_zone_slow)
## and the Bear Trap (roots the nearest monster via MonsterManager.apply_stun). Damage goes through
## monster_damage_taken (source_type 2, so a Shield-bearer's guard, which
## only blocks tower shots, does not apply) and kills count as tower kills.
##
## Barricade (2026-12-14, Queue "Barricade piece"): holds every ground
## monster that reaches it (MonsterManager.apply_block, refreshed each tick
## for BLOCK_HOLD_SECONDS) until their strikes use up its charges; a boss
## smashes it at once. Breaking it releases the pile.
##
## Mission-scoped: MissionScene creates one and injects the MonsterManager.
## Nothing is saved; traps clear on mission_launched and at mission end.
##
## Usage:
## [codeblock]
## var traps := PathTraps.new()
## traps.monster_manager = monster_manager
## add_child(traps)
## traps.place_trap(&"spike_trap", Vector2i(4, 6))
## [/codeblock]

const GROUP_NAME: StringName = &"path_traps"
const GOLD_SOURCE: StringName = &"trap_placed"
const TRAP_PATHS: Array[String] = [
	"res://assets/data/traps/spike_trap.tres",
	"res://assets/data/traps/tar_pit.tres",
	"res://assets/data/traps/bear_trap.tres",
	"res://assets/data/traps/barricade.tres",
]
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
## MonsterDamageTaken.source_type for trap damage (0 tower, 1 hero, 2 other).
const DAMAGE_SOURCE_TYPE: int = 2
## A barricade re-holds the monsters at it every tick for this long, so the
## hold lapses a moment after it breaks whatever the node order.
const BLOCK_HOLD_SECONDS: float = 0.2
## _hold()'s answer when a boss reached the barricade.
const BOSS_AT_BARRICADE: int = -1

## The grid traps are laid on; defaults to the GGrid autoload.
var grid: Grid = null
## Anything with an `active_monsters: Array[MonsterEntity]` plus
## apply_zone_slow(), apply_stun() and apply_block() (the mission's MonsterManager).
## Unset: traps never fire.
var monster_manager = null
## Gold check; defaults to GMissionEconomy.can_afford. Tests inject a stub.
var can_afford: Callable = Callable()

## trap_id -> {"kind": StringName, "cell": Vector2i, "center": Vector2,
## "charges": int, "rearm": float}
var _traps: Dictionary[int, Dictionary] = {}
var _cell_to_trap: Dictionary[Vector2i, int] = {}
var _next_id: int = 1
var _phase: String = ""
var _wave_number: int = 1

static var _catalog: Dictionary[StringName, TrapResource] = {}


## Every shipped trap kind by id, loaded once.
## Example: PathTraps.catalog()[&"spike_trap"].cost == 15
static func catalog() -> Dictionary[StringName, TrapResource]:
	if _catalog.is_empty():
		for path: String in TRAP_PATHS:
			var res: TrapResource = load(path) as TrapResource
			if res != null:
				_catalog[res.trap_id] = res
	return _catalog


## The mission's PathTraps, or null outside a mission.
static func find(tree: SceneTree) -> PathTraps:
	return tree.get_first_node_in_group(GROUP_NAME) as PathTraps


func _ready() -> void:
	add_to_group(GROUP_NAME)
	if grid == null:
		grid = GGrid
	if not can_afford.is_valid():
		can_afford = GMissionEconomy.can_afford
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## True when a trap of `kind` may be laid on `cell` now: a known kind, not
## mid-wave or after the mission, a lane (PATH) cell with no trap, and the
## gold is there.
func can_place(kind: StringName, cell: Vector2i) -> bool:
	var res: TrapResource = catalog().get(kind) as TrapResource
	if res == null or _phase == "WAVE_ACTIVE" or END_PHASES.has(_phase):
		return false
	if grid.get_cell_type(cell) != Grid.CellType.PATH or _cell_to_trap.has(cell):
		return false
	return can_afford.call(res.cost)


## Lays a trap of `kind` on `cell` and charges its price. Returns the new
## trap's id, or -1 when can_place() refuses.
func place_trap(kind: StringName, cell: Vector2i) -> int:
	if not can_place(kind, cell):
		return -1
	var res: TrapResource = catalog()[kind]
	var trap_id: int = _next_id
	_next_id += 1
	var center: Vector2 = grid.cell_to_world(cell)
	_traps[trap_id] = {"kind": kind, "cell": cell, "center": center, "charges": res.charges, "rearm": 0.0}
	_cell_to_trap[cell] = trap_id
	GEventBus.resources_changed.emit(-res.cost, GOLD_SOURCE)
	GEventBus.trap_placed.emit(trap_id, kind, center)
	return trap_id


## Number of traps on the lane.
func trap_count() -> int:
	return _traps.size()


## Charges left on trap `trap_id` (0 when it is gone).
func charges_left(trap_id: int) -> int:
	return int(_traps[trap_id]["charges"]) if _traps.has(trap_id) else 0


## The trap on `cell`, or -1.
func trap_at(cell: Vector2i) -> int:
	return _cell_to_trap.get(cell, -1)


## True when the lane runs left-right through `cell` (a lane, spawn or goal
## cell on its left or right), so a barricade's palisade stands across it.
## Example: on a lane along row 3, lane_runs_horizontal(Vector2i(4, 3)) == true
func lane_runs_horizontal(cell: Vector2i) -> bool:
	for dx: int in [-1, 1]:
		var t: Grid.CellType = grid.get_cell_type(cell + Vector2i(dx, 0))
		if t == Grid.CellType.PATH or t == Grid.CellType.SPAWN or t == Grid.CellType.GOAL:
			return true
	return false


## Removes every trap (each emits trap_removed(id, false)).
func clear_traps() -> void:
	for trap_id: int in _traps.keys():
		_traps.erase(trap_id)
		GEventBus.trap_removed.emit(trap_id, false)
	_cell_to_trap.clear()


## Advances rearm timers and fires armed traps with a ground monster on
## them. Only runs mid-wave. Runs from _physics_process; tests call it.
func tick(delta: float) -> void:
	if _phase != "WAVE_ACTIVE" or monster_manager == null:
		return
	var cell_size: float = grid.get_cell_size()
	for trap_id: int in _traps.keys():
		var trap: Dictionary = _traps[trap_id]
		var rearm: float = float(trap["rearm"]) - delta
		trap["rearm"] = rearm
		var res: TrapResource = catalog()[trap["kind"]]
		var center: Vector2 = trap["center"]
		var hits: int = 0
		var left: int = 0
		if res.effect == "barricade":
			# Holding runs every tick; only the strike round waits for the rearm.
			hits = _hold(center, res.trigger_radius_cells * cell_size)
			if hits == 0 or (rearm > 0.0 and hits != BOSS_AT_BARRICADE):
				continue
			left = 0 if hits == BOSS_AT_BARRICADE else int(trap["charges"]) - mini(hits, res.max_strikers)
			hits = 1 if hits == BOSS_AT_BARRICADE else hits
		else:
			if rearm > 0.0 or not _any_in_reach(center, res.trigger_radius_cells * cell_size):
				continue
			hits = _fire(res, center, res.hit_radius_cells * cell_size)
			left = int(trap["charges"]) - 1
		left = maxi(left, 0)
		trap["charges"] = left
		trap["rearm"] = res.rearm_seconds
		GEventBus.trap_triggered.emit(trap_id, hits, left)
		if left <= 0:
			_traps.erase(trap_id)
			_cell_to_trap.erase(trap["cell"])
			GEventBus.trap_removed.emit(trap_id, true)


func _physics_process(delta: float) -> void:
	tick(delta)


## True for a monster a trap can touch: alive, walking on the ground, above ground.
static func _can_touch(entity: MonsterEntity) -> bool:
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and not entity.burrowed and entity.resource != null and not entity.resource.is_flying()


## Barricade: holds every touchable monster within `radius` of `center`.
## Returns how many are held, or BOSS_AT_BARRICADE when a boss reached it
## (the boss is not held: it smashes straight through).
func _hold(center: Vector2, radius: float) -> int:
	var held: int = 0
	for entity: MonsterEntity in monster_manager.active_monsters:
		if not _can_touch(entity) or entity.global_position.distance_to(center) > radius:
			continue
		if entity.resource.tier == 2:
			return BOSS_AT_BARRICADE
		monster_manager.apply_block(entity.entity_id, BLOCK_HOLD_SECONDS)
		held += 1
	return held


func _any_in_reach(center: Vector2, radius: float) -> bool:
	for entity: MonsterEntity in monster_manager.active_monsters:
		if _can_touch(entity) and entity.global_position.distance_to(center) <= radius:
			return true
	return false


## Applies `res`'s effect to the touchable monsters within `radius` of
## `center` (every one, or only the nearest for a snare). Returns how many
## were hit.
func _fire(res: TrapResource, center: Vector2, radius: float) -> int:
	var victims: Array[MonsterEntity] = []
	var nearest: MonsterEntity = null
	var nearest_distance: float = INF
	for entity: MonsterEntity in monster_manager.active_monsters:
		if not _can_touch(entity):
			continue
		var distance: float = entity.global_position.distance_to(center)
		if distance > radius:
			continue
		victims.append(entity)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = entity
	if res.effect == "snare":
		victims.clear()
		if nearest != null:
			victims.append(nearest)
	var amount: int = res.damage_for_wave(_wave_number)
	for entity: MonsterEntity in victims:
		match res.effect:
			"tar":
				monster_manager.apply_zone_slow(entity.entity_id, res.trap_id, res.slow_value, res.effect_seconds)
			"snare":
				monster_manager.apply_stun(entity.entity_id, res.effect_seconds)
		if amount > 0:
			var ev := MonsterDamageTaken.new()
			ev.entity_id = entity.entity_id
			ev.amount = amount
			ev.source_type = DAMAGE_SOURCE_TYPE
			GEventBus.monster_damage_taken.emit(ev)
	return victims.size()


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	clear_traps()
	_wave_number = 1


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_wave_number = wave_number
	for trap: Dictionary in _traps.values():
		trap["rearm"] = 0.0


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_phase = new_phase
	if END_PHASES.has(new_phase):
		clear_traps()
