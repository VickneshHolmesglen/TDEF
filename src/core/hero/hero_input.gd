extends RefCounted

const RULES = preload("res://src/core/combat_rules.tres")

## A short queue per slot lets a press just before readiness survive one
## cooldown. Time limits use player time, independent of mission fast-forward.
var buffer_ms: int = RULES.skill_buffer_ms
var _expires: Dictionary[int, int] = {}


func queue(slot: int, remaining: float, scale: float) -> void:
	if buffer_ms > 0 and scale > 0.0 and remaining * 1000.0 <= float(buffer_ms) * scale:
		_expires[slot] = Time.get_ticks_msec() + buffer_ms + 35  # one slow frame of timer jitter


func consume(slot: int) -> bool:
	var expiry: int = _expires.get(slot, -1)
	_expires.erase(slot)
	return Time.get_ticks_msec() <= expiry


func cancel(slot: int = -1) -> void:
	if slot < 0:
		_expires.clear()
	else:
		_expires.erase(slot)


static func movement() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")


static func constrain(pos: Vector2, rect: Rect2, radius: float) -> Vector2:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return pos
	var inset: float = minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	return pos.clamp(rect.position + Vector2.ONE * inset, rect.end - Vector2.ONE * inset)


## Only unmodified number presses that survived GUI handling are commands.
static func skill_slot(event: InputEventKey) -> int:
	if not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed:
		return -1
	var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	return key - KEY_1 if key >= KEY_1 and key <= KEY_4 else -1
