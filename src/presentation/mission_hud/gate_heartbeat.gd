class_name GateHeartbeat
extends Timer

## Keeps the heartbeat of a gate (or the escorted caravan) that is close to
## falling: while a wave runs, GEventBus.gate_heartbeat beats faster the weaker
## it is. The gate's line pulses on it (StrengthLine) and audio plays it. Runs on
## real time, so 3x speed does not rush it; a paused game holds it.
##
## Example: hud.add_child(GateHeartbeat.new())

## Seconds between beats when it has just become weak, and with almost nothing left.
const SLOW_SECONDS: float = 1.4
const FAST_SECONDS: float = 0.75

## Share of strength left (0..1) per gate; GATE_KEY is the one gate or the caravan.
const GATE_KEY: Vector2i = Vector2i(-1, -1)

var _shares: Dictionary[Vector2i, float] = {}
var _in_wave: bool = false


func _init() -> void:
	name = "GateHeartbeat"
	one_shot = true
	ignore_time_scale = true
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	timeout.connect(_on_timeout)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.endless_gate_changed.connect(_on_endless_gate_changed)
	GEventBus.caravan_strength_changed.connect(_on_caravan_strength_changed)
	GEventBus.gate_strength_changed.connect(_on_gate_strength_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.endless_gate_changed.disconnect(_on_endless_gate_changed)
	GEventBus.caravan_strength_changed.disconnect(_on_caravan_strength_changed)
	GEventBus.gate_strength_changed.disconnect(_on_gate_strength_changed)


## Seconds to the next beat with `share` of the strength left; 0 = no beat (it
## is strong, or has fallen).
## Example: beat_gap(0.3) == 1.4
static func beat_gap(share: float) -> float:
	if share <= 0.0 or share > StrengthLine.WEAK_SHARE:
		return 0.0
	return lerpf(FAST_SECONDS, SLOW_SECONDS, share / StrengthLine.WEAK_SHARE)


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_shares.clear()
	_refresh()


func _on_mission_phase_changed(_previous: String, new_phase: String, _timestamp: float) -> void:
	_in_wave = new_phase == "WAVE_ACTIVE"
	_refresh()


func _on_endless_gate_changed(strength: int, max_strength: int) -> void:
	_on_gate_strength_changed(GATE_KEY, strength, max_strength, 0)


func _on_caravan_strength_changed(strength: int, max_strength: int, _change: int) -> void:
	_on_gate_strength_changed(GATE_KEY, strength, max_strength, 0)


func _on_gate_strength_changed(gate: Vector2i, strength: int, max_strength: int, _change: int) -> void:
	_shares[gate] = float(strength) / float(maxi(max_strength, 1))
	_refresh()


## The shortest gap of all gates; 0 when none of them needs a beat now.
func _gap() -> float:
	var gap: float = 0.0
	if _in_wave:
		for share: float in _shares.values():
			var own: float = beat_gap(share)
			if own > 0.0 and (gap == 0.0 or own < gap):
				gap = own
	return gap


## Starts or stops the beat; a running one keeps its rhythm until the next beat.
func _refresh() -> void:
	var gap: float = _gap()
	if gap == 0.0:
		stop()
	elif is_stopped():
		start(gap)


func _on_timeout() -> void:
	GEventBus.gate_heartbeat.emit()
	_refresh()
