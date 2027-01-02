class_name WarTotems
extends Node

## War totems (design/quick-specs/war-totems-2027-01-03.md): in every second wave
## the enemy raises a totem beside the lane, where the player's towers stand
## thickest. While it stands, every monster in reach but a boss is stronger: the
## Fury Totem hastens, the Mending Totem heals, the Stone Totem turns tower shots
## away. Towers can't hit it. The hero hammers it down (HeroRepair) for gold, or a
## bomb breaks it at once. What still stands when the wave ends crumbles, unpaid.
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var totems := WarTotems.new()
## totems.monster_manager = monster_manager
## add_child(totems)  # wires itself to the EventBus, GGrid and pathfinding
## totems.strike()    # one hammer blow on the standing totem
## [/codeblock]

const NUMBERS_PATH: String = "res://assets/data/mission_events/war_totem.tres"
const GOLD_SOURCE: StringName = &"war_totem"
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
const NO_CELL: Vector2i = Vector2i(-1, -1)
const FURY: StringName = &"fury"
const MENDING: StringName = &"mending"
const STONE: StringName = &"stone"
const KINDS: Array[StringName] = [FURY, MENDING, STONE]
## Each kind's colour: its ring, its motes and its note.
const COLORS: Dictionary[StringName, Color] = {
	FURY: Color(1.0, 0.24, 0.16),
	MENDING: Color(0.6, 0.95, 0.3),
	STONE: Color(0.5, 0.85, 1.0),
}
## How far beside the lane it may stand, in cells.
const LANE_GAP_CELLS: int = 2

var monster_manager: MonsterManager = null
## The totem's numbers; defaults to NUMBERS_PATH.
var numbers: WarTotemResource = null
## The grid it stands on; defaults to the GGrid autoload.
var grid: Grid = null
## Returns the lane (Array[Vector2i], spawn cell first) it rises beside.
## Default: a random spawn cell's route from GPathfindingSystem.
var lane_source: Callable
## False on maps whose MissionEntry turns mission events off (the_gap).
var events_enabled: bool = true

## The standing totem's kind, &"" for none.
var _kind: StringName = &""
var _last_kind: StringName = &""
var _cell: Vector2i = NO_CELL
var _wave: int = 0
var _blows_left: int = 0
## Seconds until the announced totem rises (0 = none due), until a risen one
## takes effect, and until its next pulse.
var _delay_left: float = 0.0
var _rise_left: float = 0.0
var _pulse_left: float = 0.0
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


## Gold for breaking a totem in `wave`.
## Example: totems.gold_for_wave(4) == 16
func gold_for_wave(wave: int) -> int:
	return numbers.gold_base + numbers.gold_per_wave * maxi(wave, 0)


## The open cell near the middle of `lane` with the most towers around it, at random
## among the `choices` best; NO_CELL when the lane is built up on both sides.
## Example: WarTotems.pick_cell(GGrid, lane, load(WarTotems.NUMBERS_PATH), rng)
static func pick_cell(on_grid: Grid, lane: Array[Vector2i], with: WarTotemResource,
		rng: RandomNumberGenerator) -> Vector2i:
	var towers: Dictionary[Vector2i, int] = {}
	var reach: int = ceili(with.tower_draw_cells)
	for index: int in range(floori(lane.size() * with.lane_from), floori(lane.size() * with.lane_to)):
		for dy: int in range(-LANE_GAP_CELLS, LANE_GAP_CELLS + 1):
			for dx: int in range(-LANE_GAP_CELLS, LANE_GAP_CELLS + 1):
				var cell: Vector2i = lane[index] + Vector2i(dx, dy)
				if towers.has(cell) or not AmbushGroups.is_open_ground(on_grid, cell):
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


## Raises a totem of `kind` on `cell` at once, replacing any other.
## Example: totems.raise(WarTotems.FURY, Vector2i(6, 4), 4)
func raise(kind: StringName, cell: Vector2i, wave: int) -> void:
	_end(false)
	_kind = kind
	_last_kind = kind
	_cell = cell
	_wave = wave
	_delay_left = 0.0
	_blows_left = numbers.blows
	_rise_left = numbers.rise_s
	_pulse_left = 0.0
	GEventBus.war_totem_rose.emit(kind, get_center(), get_reach(), numbers.rise_s)


## The standing totem's kind, or &"".
func get_kind() -> StringName:
	return _kind


## The standing totem's centre (world units), or Vector2.INF.
func get_center() -> Vector2:
	return grid.cell_to_world(_cell) if _kind != &"" else Vector2.INF


## How far its power reaches from its centre (world units).
func get_reach() -> float:
	return numbers.reach_cells * grid.get_cell_size()


## True while a totem stands and the hero at `source` can hammer on it.
func is_in_reach(source: Vector2) -> bool:
	return _kind != &"" and source.distance_to(get_center()) <= numbers.hammer_reach_cells * grid.get_cell_size()


## One hammer blow; the last one breaks the totem and pays. It can be struck while
## it is still rising. Returns true when it is gone.
func strike() -> bool:
	if _kind == &"":
		return false
	_blows_left -= 1
	if _blows_left <= 0:
		_end(true)
		return true
	GEventBus.war_totem_struck.emit(get_center(), _blows_left, numbers.blows)
	return false


## Advances the totem by `delta` s. Runs from _physics_process; tests call it.
func tick(delta: float) -> void:
	if _delay_left > 0.0:
		_delay_left -= delta
		if _delay_left <= 0.0:
			_rise_somewhere()
		return
	if _kind == &"":
		return
	if _rise_left > 0.0:
		_rise_left -= delta
		return
	_pulse_left -= delta
	if _pulse_left <= 0.0:
		_pulse_left += numbers.pulse_s
		_pulse()


func _physics_process(delta: float) -> void:
	tick(delta)


func _rise_somewhere() -> void:
	var cell: Vector2i = pick_cell(grid, lane_source.call(), numbers, _rng)
	if cell == NO_CELL:
		return
	var kinds: Array[StringName] = KINDS.filter(func(kind: StringName) -> bool: return kind != _last_kind)
	raise(kinds[_rng.randi_range(0, kinds.size() - 1)], cell, _wave)


func _pulse() -> void:
	match _kind:
		FURY:
			monster_manager.haste_around(get_center(), get_reach(), numbers.fury_speed_multiplier, numbers.linger_s)
		MENDING:
			monster_manager.mend_around(get_center(), get_reach(), numbers.mending_share_per_s * numbers.pulse_s)
		STONE:
			monster_manager.shield_around(get_center(), get_reach(), numbers.stone_reduction, numbers.linger_s)


## Takes the totem away, `broken` by the player (it pays) or crumbled.
func _end(broken: bool) -> void:
	_delay_left = 0.0
	if _kind == &"":
		return
	var at: Vector2 = get_center()
	_kind = &""
	_cell = NO_CELL
	var gold: int = gold_for_wave(_wave) if broken else 0
	if gold > 0:
		GEventBus.resources_changed.emit(gold, GOLD_SOURCE)
	GEventBus.war_totem_ended.emit(at, broken, gold)


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_end(false)
	_last_kind = &""
	events_enabled = MissionEntry.events_enabled_for(GGameDataRegistry.get_mission_entry(mission_id))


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
	if _kind != &"" and get_center().distance_to(at) <= radius:
		_end(true)
