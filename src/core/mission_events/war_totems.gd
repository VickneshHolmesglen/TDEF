class_name WarTotems
extends Node

## War totems (design/quick-specs/war-totems-2027-01-03.md): in every second wave
## the enemy raises a totem beside the lane, where the player's towers stand
## thickest. While it stands, every monster in reach but a boss is stronger: the
## Fury Totem hastens, the Mending Totem heals, the Stone Totem turns tower shots
## away. Towers can't hit it. The hero hammers it down (HeroRepair) for gold, or a
## bomb breaks it at once. What still stands when the wave ends crumbles, unpaid.
##
## Totems of the land: most maps add a kind of their own (MissionEntry.land_totem), and
## it is the first to rise there. The Ember Totem burns the tower nearest to it down, the
## Frost Totem slows the towers in reach, and round the Mire Totem the fallen leave slimelets.
##
## Bound pairs: from wave `pair_from_wave` two totems of different kinds rise a short
## walk apart. One that falls alone only lies there and rises again, whole, after
## `bound_window_s`; fell both within that time and they are gone and pay for two.
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var totems := WarTotems.new()
## totems.monster_manager = monster_manager
## totems.tower_system = tower_system
## add_child(totems)  # wires itself to the EventBus, GGrid and pathfinding
## totems.strike(totems.reachable_from(hero.global_position))  # one hammer blow
## [/codeblock]

const NUMBERS_PATH: String = "res://assets/data/mission_events/war_totem.tres"
const GOLD_SOURCE: StringName = &"war_totem"
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
const NO_CELL: Vector2i = Vector2i(-1, -1)
const FURY: StringName = &"fury"
const MENDING: StringName = &"mending"
const STONE: StringName = &"stone"
const EMBER: StringName = &"ember"
const FROST: StringName = &"frost"
const MIRE: StringName = &"mire"
## The kinds every map has, and the ones that belong to a land.
const KINDS: Array[StringName] = [FURY, MENDING, STONE]
const LAND_KINDS: Array[StringName] = [EMBER, FROST, MIRE]
## Each kind's colour: its ring, its motes and its note.
const COLORS: Dictionary[StringName, Color] = {
	FURY: Color(1.0, 0.24, 0.16),
	MENDING: Color(0.6, 0.95, 0.3),
	STONE: Color(0.5, 0.85, 1.0),
	EMBER: Color(1.0, 0.62, 0.12),
	FROST: Color(0.9, 0.97, 1.0),
	MIRE: Color(0.2, 0.9, 0.7),
}
## How far beside the lane it may stand, in cells.
const LANE_GAP_CELLS: int = 2

var monster_manager: MonsterManager = null
## The towers Ember and Frost work on.
var tower_system: TowerSystem = null
## The totem's numbers; defaults to NUMBERS_PATH.
var numbers: WarTotemResource = null
## The grid it stands on; defaults to the GGrid autoload.
var grid: Grid = null
## Returns the lane (Array[Vector2i], spawn cell first) it rises beside.
## Default: a random spawn cell's route from GPathfindingSystem.
var lane_source: Callable
## False on maps whose MissionEntry turns mission events off (the_gap).
var events_enabled: bool = true
## This map's own kind, or &"" (MissionEntry.land_totem).
var land_kind: StringName = &""

## One totem on the map.
class Totem:
	var kind: StringName = &""
	var cell: Vector2i = NO_CELL
	var blows_left: int = 0
	## Seconds until it takes effect, until its next pulse, and until it rises
	## again when it fell without its twin (0 = it stands).
	var rise_left: float = 0.0
	var pulse_left: float = 0.0
	var down_left: float = 0.0


## The totems on the map: none, one, or a bound pair.
var _totems: Array[Totem] = []
var _last_kind: StringName = &""
var _wave: int = 0
## Seconds until the announced totem rises (0 = none due).
var _delay_left: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if numbers == null:
		numbers = load(NUMBERS_PATH) as WarTotemResource
	if grid == null:
		grid = GGrid
	if not lane_source.is_valid():
		lane_source = func() -> Array[Vector2i]: return GPathfindingSystem.random_lane(_rng)
	_rng.randomize()
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.hero_bomb_exploded.connect(_on_hero_bomb_exploded)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.hero_bomb_exploded.disconnect(_on_hero_bomb_exploded)


## True when a totem rises in `wave`.
## Example: totems.is_totem_wave(4) == true; totems.is_totem_wave(5) == false
func is_totem_wave(wave: int) -> bool:
	return wave >= numbers.first_wave and (wave - numbers.first_wave) % numbers.wave_step == 0


## True when the totems of `wave` are a bound pair.
## Example: totems.is_pair_wave(8) == true; totems.is_pair_wave(6) == false
func is_pair_wave(wave: int) -> bool:
	return wave >= numbers.pair_from_wave and is_totem_wave(wave)


## Gold for each totem broken in `wave`.
## Example: totems.gold_for_wave(4) == 16
func gold_for_wave(wave: int) -> int:
	return numbers.gold_base + numbers.gold_per_wave * maxi(wave, 0)


## The open cell near the middle of `lane` with the most towers around it, at random
## among the `choices` best; NO_CELL when the lane is built up on both sides. With
## `twin`, only cells a bound pair's walk away from it (`pair_min_cells` to
## `pair_max_cells`) count.
## Example: WarTotems.pick_cell(GGrid, lane, load(WarTotems.NUMBERS_PATH), rng)
static func pick_cell(on_grid: Grid, lane: Array[Vector2i], with: WarTotemResource,
		rng: RandomNumberGenerator, twin: Vector2i = NO_CELL) -> Vector2i:
	var towers: Dictionary[Vector2i, int] = {}
	var reach: int = ceili(with.tower_draw_cells)
	for index: int in range(floori(lane.size() * with.lane_from), floori(lane.size() * with.lane_to)):
		for dy: int in range(-LANE_GAP_CELLS, LANE_GAP_CELLS + 1):
			for dx: int in range(-LANE_GAP_CELLS, LANE_GAP_CELLS + 1):
				var cell: Vector2i = lane[index] + Vector2i(dx, dy)
				if towers.has(cell) or not AmbushGroups.is_open_ground(on_grid, cell):
					continue
				if twin != NO_CELL and not _is_walk_apart(cell, twin, with):
					continue
				var near: Dictionary[int, bool] = {}
				for y: int in range(-reach, reach + 1):
					for x: int in range(-reach, reach + 1):
						var tower_id: int = on_grid.get_occupant(cell + Vector2i(x, y))
						if tower_id != -1 and Vector2(x, y).length() <= with.tower_draw_cells:
							near[tower_id] = true
				towers[cell] = near.size()
	if towers.is_empty():
		return NO_CELL
	var ranked: Array[Vector2i] = []
	ranked.assign(towers.keys())
	for i: int in range(ranked.size() - 1, 0, -1):  # shuffled first, so equal cells take turns
		var other: int = rng.randi_range(0, i)
		var held: Vector2i = ranked[i]
		ranked[i] = ranked[other]
		ranked[other] = held
	ranked.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return towers[a] > towers[b])
	return ranked[rng.randi_range(0, mini(with.choices, ranked.size()) - 1)]


static func _is_walk_apart(cell: Vector2i, twin: Vector2i, with: WarTotemResource) -> bool:
	var apart: float = Vector2(cell).distance_to(twin)
	return apart >= with.pair_min_cells and apart <= with.pair_max_cells


## Raises one totem of `kind` on `cell` at once, replacing any other.
## Example: totems.raise(WarTotems.FURY, Vector2i(6, 4), 4)
func raise(kind: StringName, cell: Vector2i, wave: int) -> void:
	_end(false)
	_wave = wave
	_last_kind = kind
	_add(kind, cell)


## Raises a bound pair at once, replacing any other totem.
## Example: totems.raise_pair(WarTotems.FURY, Vector2i(6, 4), WarTotems.STONE, Vector2i(10, 4), 8)
func raise_pair(kind: StringName, cell: Vector2i, twin_kind: StringName, twin_cell: Vector2i, wave: int) -> void:
	raise(kind, cell, wave)
	_add(twin_kind, twin_cell)
	GEventBus.war_totems_bound.emit(get_center(cell), get_center(twin_cell), numbers.bound_window_s)


## The kinds of the totems on the map, fallen twins included.
func get_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for totem: Totem in _totems:
		kinds.append(totem.kind)
	return kinds


## The cells of the totems on the map, fallen twins included.
func get_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for totem: Totem in _totems:
		cells.append(totem.cell)
	return cells


## True while the totem on `cell` lies fallen, waiting for its twin.
func is_fallen(cell: Vector2i) -> bool:
	var totem: Totem = _find(cell)
	return totem != null and totem.down_left > 0.0


## The centre (world units) of the totem on `cell`.
func get_center(cell: Vector2i) -> Vector2:
	return grid.cell_to_world(cell)


## How far a totem's power reaches from its centre (world units).
func get_reach() -> float:
	return numbers.reach_cells * grid.get_cell_size()


## The cell of the nearest totem the hero at `source` can hammer on, or NO_CELL.
func reachable_from(source: Vector2) -> Vector2i:
	var best: Vector2i = NO_CELL
	var best_distance: float = numbers.hammer_reach_cells * grid.get_cell_size()
	for totem: Totem in _totems:
		var distance: float = source.distance_to(get_center(totem.cell))
		if totem.down_left <= 0.0 and distance <= best_distance:
			best = totem.cell
			best_distance = distance
	return best


## One hammer blow on the totem on `cell`, which may still be rising. Returns true
## when it falls: for good (it pays), or as the first of a bound pair.
func strike(cell: Vector2i) -> bool:
	var totem: Totem = _find(cell)
	if totem == null or totem.down_left > 0.0:
		return false
	totem.blows_left -= 1
	if totem.blows_left <= 0:
		_fell(totem)
		return true
	GEventBus.war_totem_struck.emit(get_center(cell), totem.blows_left, numbers.blows)
	return false


## Advances the totems by `delta` s. Runs from _physics_process; tests call it.
func tick(delta: float) -> void:
	if _delay_left > 0.0:
		_delay_left -= delta
		if _delay_left <= 0.0:
			_rise_somewhere()
		return
	for totem: Totem in _totems:
		if totem.down_left > 0.0:
			totem.down_left -= delta
			if totem.down_left <= 0.0:
				_stand_up(totem)
		elif totem.rise_left > 0.0:
			totem.rise_left -= delta
		else:
			totem.pulse_left -= delta
			if totem.pulse_left <= 0.0:
				totem.pulse_left += numbers.pulse_s
				_pulse(totem)


func _physics_process(delta: float) -> void:
	tick(delta)


func _rise_somewhere() -> void:
	var lane: Array[Vector2i] = lane_source.call()
	var cell: Vector2i = pick_cell(grid, lane, numbers, _rng)
	if cell == NO_CELL:
		return
	var kinds: Array[StringName] = KINDS.duplicate()
	if land_kind != &"":
		kinds.append(land_kind)
	kinds.erase(_last_kind)
	var kind: StringName = kinds[_rng.randi_range(0, kinds.size() - 1)]
	if _last_kind == &"" and land_kind != &"":  # the mission's first is the land's own
		kind = land_kind
	kinds.erase(kind)
	var twin: Vector2i = pick_cell(grid, lane, numbers, _rng, cell) if is_pair_wave(_wave) else NO_CELL
	if twin == NO_CELL:
		raise(kind, cell, _wave)
	else:
		raise_pair(kind, cell, kinds[_rng.randi_range(0, kinds.size() - 1)], twin, _wave)


func _add(kind: StringName, cell: Vector2i) -> void:
	var totem := Totem.new()
	totem.kind = kind
	totem.cell = cell
	totem.blows_left = numbers.blows
	totem.rise_left = numbers.rise_s
	_totems.append(totem)
	GEventBus.war_totem_rose.emit(kind, get_center(cell), get_reach(), numbers.rise_s)


func _find(cell: Vector2i) -> Totem:
	for totem: Totem in _totems:
		if totem.cell == cell:
			return totem
	return null


func _pulse(totem: Totem) -> void:
	var center: Vector2 = get_center(totem.cell)
	match totem.kind:
		FURY:
			monster_manager.haste_around(center, get_reach(), numbers.fury_speed_multiplier, numbers.linger_s)
		MENDING:
			monster_manager.mend_around(center, get_reach(), numbers.mending_share_per_s * numbers.pulse_s)
		STONE:
			monster_manager.shield_around(center, get_reach(), numbers.stone_reduction, numbers.linger_s)
		MIRE:
			monster_manager.mire_around(center, get_reach(), numbers.mire_slimelets,
					numbers.mire_slimelet_hp_share, numbers.linger_s)
		EMBER:
			var tower_id: int = tower_system.nearest_tower(center, get_reach())
			if tower_id == -1:
				_grip(totem, [])
				return
			_grip(totem, [tower_system.get_tower_position(tower_id)])
			tower_system.damage_tower(tower_id, tower_system.get_tower_max_hp(tower_id) * numbers.ember_share_per_s * numbers.pulse_s)
		FROST:
			_grip(totem, tower_system.chill_towers(center, get_reach(), numbers.frost_slow, numbers.linger_s))


## Tells the scene which towers (world centres) `totem` has hold of now.
func _grip(totem: Totem, towers: Array[Vector2]) -> void:
	GEventBus.war_totem_gripped.emit(get_center(totem.cell), towers)


## The player brought `totem` down. While its twin stands it only lies there.
func _fell(totem: Totem) -> void:
	for twin: Totem in _totems:
		if twin != totem and twin.down_left <= 0.0:
			totem.down_left = numbers.bound_window_s
			GEventBus.war_totem_fell.emit(get_center(totem.cell), numbers.bound_window_s)
			return
	_end(true, totem)


func _stand_up(totem: Totem) -> void:
	totem.down_left = 0.0
	totem.blows_left = numbers.blows
	totem.rise_left = numbers.rise_s
	totem.pulse_left = 0.0
	GEventBus.war_totem_stood_up.emit(get_center(totem.cell), numbers.rise_s)


## Takes every totem away, `broken` by the player or crumbled. A broken pair pays
## for both at the `last` one to fall.
func _end(broken: bool, last: Totem = null) -> void:
	_delay_left = 0.0
	var gone: Array[Totem] = _totems
	_totems = []
	var gold: int = gold_for_wave(_wave) * gone.size() if broken else 0
	if gold > 0:
		GEventBus.resources_changed.emit(gold, GOLD_SOURCE)
	for totem: Totem in gone:
		GEventBus.war_totem_ended.emit(get_center(totem.cell), broken, gold if totem == last else 0)


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_end(false)
	_last_kind = &""
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	events_enabled = MissionEntry.events_enabled_for(entry)
	land_kind = entry.land_totem if entry != null else &""


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_end(false)
	_wave = wave_number
	if events_enabled and is_totem_wave(wave_number):
		_delay_left = numbers.delay_s


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_end(false)


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES:
		_end(false)


func _on_hero_bomb_exploded(at: Vector2, radius: float, _hits: int) -> void:
	for totem: Totem in _totems.duplicate():
		if totem.down_left <= 0.0 and get_center(totem.cell).distance_to(at) <= radius:
			_fell(totem)
