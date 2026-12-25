class_name EndlessGateLine
extends StrengthLine

## Mission panel lines for Endless mode (design/quick-specs/endless-mode-2026-12-24.md):
## the gate's remaining strength as text and a bar that flashes when a monster
## gets through. In an escort mission (never both) the same lines show the
## caravan. Hidden in normal missions. Self-subscribing.
##
## Example: chrome.add_child(EndlessGateLine.new())

## What has to hold: the text of the line, with strength and full strength.
var _text_key: String = "HUD_ENDLESS_GATE"


func _ready() -> void:
	name = "EndlessGateLine"
	visible = false
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.endless_gate_changed.connect(_on_endless_gate_changed)
	GEventBus.caravan_strength_changed.connect(_on_caravan_strength_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.endless_gate_changed.disconnect(_on_endless_gate_changed)
	GEventBus.caravan_strength_changed.disconnect(_on_caravan_strength_changed)


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	var escort: bool = modifiers.has(EscortCaravan.MODIFIER_ID)
	visible = escort or modifiers.has(EndlessWaves.MODIFIER_ID)
	if visible:
		_text_key = "HUD_CARAVAN" if escort else "HUD_ENDLESS_GATE"
		var full: int = (load(EscortCaravan.NUMBERS_PATH) as EscortCaravanResource).strength if escort \
				else (load(EndlessTuning.PATH) as EndlessTuning).gate_strength
		_show(full, full)


func _on_endless_gate_changed(strength: int, max_strength: int) -> void:
	_show(strength, max_strength)
	flash()


func _on_caravan_strength_changed(strength: int, max_strength: int, change: int) -> void:
	if change < 0:
		_on_endless_gate_changed(strength, max_strength)
	else:
		_show(strength, max_strength)


func _show(strength: int, max_strength: int) -> void:
	show_strength(tr(_text_key) % [strength, max_strength], strength, max_strength)
