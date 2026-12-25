class_name GateLines
extends VBoxContainer

## Mission panel lines of a two-gate mission (two-gates spec 2026-12-26): one
## StrengthLine per gate, the marked one with an arrow before its name. Hidden
## in every other mission. Self-subscribing.
##
## Example: chrome.add_child(GateLines.new())

const MARK: String = "» "

var _lines: Dictionary[Vector2i, StrengthLine] = {}
## Gate -> Vector2i(strength, full strength).
var _strengths: Dictionary[Vector2i, Vector2i] = {}
var _marked: Vector2i = TwoGates.NO_GATE


func _ready() -> void:
	name = "GateLines"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	GEventBus.gates_placed.connect(_on_gates_placed)
	GEventBus.gate_marked.connect(_on_gate_marked)
	GEventBus.gate_strength_changed.connect(_on_gate_strength_changed)


func _exit_tree() -> void:
	GEventBus.gates_placed.disconnect(_on_gates_placed)
	GEventBus.gate_marked.disconnect(_on_gate_marked)
	GEventBus.gate_strength_changed.disconnect(_on_gate_strength_changed)


## Test/live-check accessor: the text of `gate`'s line.
func get_text(gate: Vector2i) -> String:
	return _lines[gate].get_text()


func _on_gates_placed(gates: Array[Vector2i], strength: int) -> void:
	for line: StrengthLine in _lines.values():
		line.queue_free()
	_lines.clear()
	_strengths.clear()
	_marked = TwoGates.NO_GATE
	visible = not gates.is_empty()
	for gate: Vector2i in gates:
		_lines[gate] = StrengthLine.new()
		add_child(_lines[gate])
		_strengths[gate] = Vector2i(strength, strength)
		_refresh(gate)


func _on_gate_marked(gate: Vector2i, _wave_number: int) -> void:
	_marked = gate
	for each: Vector2i in _lines:
		_refresh(each)


func _on_gate_strength_changed(gate: Vector2i, strength: int, max_strength: int, change: int) -> void:
	if not _lines.has(gate):
		return
	_strengths[gate] = Vector2i(strength, max_strength)
	_refresh(gate)
	if change < 0:
		_lines[gate].flash()


func _refresh(gate: Vector2i) -> void:
	var held: Vector2i = _strengths[gate]
	var text: String = tr("HUD_GATE") % [tr(TwoGates.name_key(gate, GGrid)), held.x, held.y]
	_lines[gate].show_strength((MARK if gate == _marked else "") + text, held.x, held.y)
