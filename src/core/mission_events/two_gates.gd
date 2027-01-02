class_name TwoGates
extends Node

## Two-gate missions (two-gates spec 2026-12-26): a launch option that splits
## the lane toward a second gate (MapGenerator). Each gate has a strength of its
## own and losing either loses the mission (WaveManager listens to gate_lost).
##
## Before every wave one gate is marked: bosses, captains and most of the others
## go for it, every `stray_every`-th monster for the other one. The mark is known
## while building, so the player decides what to move and what to leave behind.
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var two_gates := TwoGates.new()
## two_gates.monster_manager = monster_manager
## add_child(two_gates)  # wires itself to the EventBus and GGrid
## [/codeblock]

## The launch modifier of a two-gate mission (mission_launched payload).
const MODIFIER_ID: StringName = &"two_gates"
const NUMBERS_PATH: String = "res://assets/data/mission_events/two_gates.tres"
const NO_GATE: Vector2i = Vector2i(-1, -1)

var monster_manager: MonsterManager = null
## The grid the gates stand on; defaults to the GGrid autoload.
var grid: Grid = null
## Its numbers; defaults to NUMBERS_PATH.
var numbers: TwoGatesResource = null

## The gate at the end of the main lane first. Empty in every other mission.
var _gates: Array[Vector2i] = []
var _strengths: Dictionary[Vector2i, int] = {}
## Swarm members through each gate.
var _swarm_leaks: Dictionary[Vector2i, int] = {}
var _marked: Vector2i = NO_GATE
var _same_in_a_row: int = 0
## Unmarked-by-rank monsters sent out this wave.
var _sent: int = 0
var _total_waves: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	if grid == null:
		grid = GGrid
	if numbers == null:
		numbers = load(NUMBERS_PATH) as TwoGatesResource
	_rng.randomize()
	if monster_manager != null:
		monster_manager.gate_source = choose_gate
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.gate_reached.connect(_on_gate_reached)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.gate_reached.disconnect(_on_gate_reached)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)


## Reward factor of a launch: the bonus with the two-gates modifier, else 1.
## Example: TwoGates.reward_mult_for(PackedStringArray(["two_gates"])) == 1.25
static func reward_mult_for(modifiers: PackedStringArray) -> float:
	return (load(NUMBERS_PATH) as TwoGatesResource).reward_mult if modifiers.has(MODIFIER_ID) else 1.0


## Localization key of a gate's name, after the map edge it stands on.
## Example: tr(TwoGates.name_key(Vector2i(9, 0), GGrid)) -> "North gate"
static func name_key(gate: Vector2i, on_grid: Grid) -> String:
	if gate.y == 0:
		return "GATE_NORTH"
	return "GATE_SOUTH" if gate.y == on_grid.get_grid_rows() - 1 else "GATE_EAST"


## True in a two-gate mission.
func is_active() -> bool:
	return not _gates.is_empty()


func get_gates() -> Array[Vector2i]:
	return _gates.duplicate()


## The gate the main attack of this wave (or, while building, the next) goes for.
func get_marked_gate() -> Vector2i:
	return _marked


func get_strength(gate: Vector2i) -> int:
	return _strengths.get(gate, 0)


## The gate a fresh monster goes for, NO_GATE outside two-gate missions.
## `leader`: a boss or a captain, which always takes the marked gate.
## Example: monster_manager.gate_source = two_gates.choose_gate
func choose_gate(leader: bool) -> Vector2i:
	if not is_active() or leader:
		return _marked
	_sent += 1
	return _marked if _sent % numbers.stray_every != 0 else _other(_marked)


func _other(gate: Vector2i) -> Vector2i:
	return _gates[1] if gate == _gates[0] else _gates[0]


func _change_strength(gate: Vector2i, change: int) -> void:
	var before: int = _strengths[gate]
	_strengths[gate] = clampi(before + change, 0, numbers.strength)
	if _strengths[gate] != before:
		GEventBus.gate_strength_changed.emit(gate, _strengths[gate], numbers.strength, _strengths[gate] - before)


func _mark(gate: Vector2i, wave_number: int) -> void:
	_same_in_a_row = _same_in_a_row + 1 if gate == _marked else 1
	_marked = gate
	GEventBus.gate_marked.emit(gate, wave_number)


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_gates.clear()
	_strengths.clear()
	_swarm_leaks.clear()
	_marked = NO_GATE
	_same_in_a_row = 0
	_sent = 0
	if modifiers.has(MODIFIER_ID):
		var goals: Array[Vector2i] = grid.get_goal_cells()
		if goals.size() == 2:
			_gates = goals
			if name_key(_gates[0], grid) != "GATE_EAST":
				_gates.reverse()
		else:
			push_error("[TwoGates] The map has %d gates instead of two." % goals.size())
	for gate: Vector2i in _gates:
		_strengths[gate] = numbers.strength
	GEventBus.gates_placed.emit(get_gates(), numbers.strength)
	if is_active():
		_mark(_gates[0], 1)


func _on_gate_reached(gate: Vector2i, tier: int, swarmling: bool) -> void:
	if get_strength(gate) <= 0:
		return
	if swarmling:
		_swarm_leaks[gate] = _swarm_leaks.get(gate, 0) + 1
		if _swarm_leaks[gate] % numbers.swarmlings_per_point != 0:
			return
	_change_strength(gate, -numbers.leak_cost(tier))
	if get_strength(gate) == 0:
		GEventBus.gate_lost.emit(gate)


func _on_wave_started(_wave_number: int, total_waves: int, _wave_difficulty: float) -> void:
	_total_waves = total_waves
	_sent = 0


func _on_wave_completed(wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	if not is_active() or wave_number >= _total_waves:
		return
	for gate: Vector2i in _gates:
		_change_strength(gate, numbers.mend_points)
	var stays: bool = _same_in_a_row < numbers.max_same_in_a_row and _rng.randf() < 0.5
	_mark(_marked if stays else _other(_marked), wave_number + 1)
