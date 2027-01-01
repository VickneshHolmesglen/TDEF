class_name GateTension
extends Node

## Watches whatever has to hold in this mission (the gate, both gates or the
## caravan) and says when it is close to breaking: a warning once for each
## (gate_failing, caravan_failing), and how bad it is right now
## (gate_tension_changed) for the battle music. Self-subscribing.
##
## Example: gameplay_root.add_child(GateTension.new())

## At or below this share of its strength a gate or the caravan is failing.
const WEAK_SHARE: float = 0.3
## Tension when it starts to fail; it grows to 1 as the rest wears away.
const FIRST_TENSION: float = 0.5
## Stands for the caravan among the gates.
const CARAVAN: Vector2i = Vector2i(-2, -2)

## Tension of each gate that is failing now.
var _failing: Dictionary[Vector2i, float] = {}
var _warned: Dictionary[Vector2i, bool] = {}
var _last_sent: float = 0.0


func _ready() -> void:
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.endless_gate_changed.connect(_on_endless_gate_changed)
	GEventBus.gate_strength_changed.connect(_on_gate_strength_changed)
	GEventBus.caravan_strength_changed.connect(_on_caravan_strength_changed)


## Leaving the mission takes the tension off.
func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.endless_gate_changed.disconnect(_on_endless_gate_changed)
	GEventBus.gate_strength_changed.disconnect(_on_gate_strength_changed)
	GEventBus.caravan_strength_changed.disconnect(_on_caravan_strength_changed)
	_send(0.0)


## True when it is close to breaking.
## Example: is_weak(7, 25) == true
static func is_weak(strength: int, max_strength: int) -> bool:
	return float(strength) <= float(max_strength) * WEAK_SHARE


## Tension 0..1 for one gate's strength.
## Example: tension_for(25, 25) == 0.0; tension_for(0, 25) == 1.0
static func tension_for(strength: int, max_strength: int) -> float:
	if not is_weak(strength, max_strength):
		return 0.0
	return lerpf(1.0, FIRST_TENSION, float(strength) / (float(max_strength) * WEAK_SHARE))


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_failing.clear()
	_warned.clear()
	_send(0.0)


func _on_endless_gate_changed(strength: int, max_strength: int) -> void:
	_update(TwoGates.NO_GATE, strength, max_strength)


func _on_gate_strength_changed(gate: Vector2i, strength: int, max_strength: int, _change: int) -> void:
	_update(gate, strength, max_strength)


func _on_caravan_strength_changed(strength: int, max_strength: int, _change: int) -> void:
	_update(CARAVAN, strength, max_strength)


func _update(gate: Vector2i, strength: int, max_strength: int) -> void:
	_failing[gate] = tension_for(strength, max_strength)
	_send(_failing.values().max())
	# At 0 it has fallen, and gate_lost or caravan_lost says so.
	if _failing[gate] == 0.0 or strength == 0 or _warned.has(gate):
		return
	_warned[gate] = true
	if gate == CARAVAN:
		GEventBus.caravan_failing.emit()
	else:
		GEventBus.gate_failing.emit(gate)


func _send(tension: float) -> void:
	if is_equal_approx(tension, _last_sent):
		return
	_last_sent = tension
	GEventBus.gate_tension_changed.emit(tension)
