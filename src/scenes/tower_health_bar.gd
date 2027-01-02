class_name TowerHealthBar
extends Node2D

## The HP bar over a damaged tower (GDD tower.md "Tower HP Bar") and, while the
## hero stands beside it, the hint naming the repair key (hero.md Rule 26d).
## A child of the TowerInstance, so it goes with the tower. Appears on the first
## hit, turns red below LOW_SHARE, and leaves when the tower is whole again.
## A lost chunk lingers pale for a moment; a repaired one glows green.
##
## Example: var bar := TowerHealthBar.new(); tower_vis.add_child(bar); bar.set_health(60.0, 100.0)

const SIZE: Vector2 = Vector2(50.0, 8.0)
## GDD: "neutral fill transitioning to red below 30% HP".
const LOW_SHARE: float = 0.3
## The bar floats this far above the crown.
const RISE: float = 12.0
## The hint sits this far below the tower's foot.
const HINT_DROP: float = 26.0
## Share of the bar the fill moves per second after a change.
const CATCH_UP_PER_SECOND: float = 0.6
const FADE_SECONDS: float = 0.4
const BACK_COLOR: Color = Color(0.1, 0.07, 0.05, 0.9)
const FILL_COLOR: Color = Color(0.93, 0.8, 0.52)
const LOW_COLOR: Color = Color(0.92, 0.25, 0.18)
const LOST_COLOR: Color = Color(1.0, 0.95, 0.85, 0.85)
const GAIN_COLOR: Color = Color(0.5, 0.95, 0.45)
const HINT_COLOR: Color = Color(1.0, 0.97, 0.86)

var _share: float = 1.0
## The share the moving edge of the bar shows; catches up with _share.
var _trailing: float = 1.0
var _hint: Label = null
var _fade_left: float = -1.0


func _ready() -> void:
	name = "TowerHealthBar"
	z_index = 6
	position.y = SabotageEffect.crown_y_for(get_parent()) - RISE


## Shows `current` of `maximum` HP. A full tower's bar fades out and frees itself.
## Example: bar.set_health(60.0, 100.0)
func set_health(current: float, maximum: float) -> void:
	_share = clampf(current / maxf(maximum, 0.001), 0.0, 1.0)
	_fade_left = FADE_SECONDS if _share >= 1.0 else -1.0
	modulate.a = 1.0
	if _share >= 1.0 and is_hint_shown():
		show_hint(false)
	queue_redraw()


## Shows or hides the repair key hint at the tower's foot.
func show_hint(shown: bool) -> void:
	if _hint == null:
		if not shown:
			return
		_hint = _build_hint()
	_hint.visible = shown
	if _share >= 1.0:  # a whole but jammed tower: the bar only carries the hint
		_fade_left = -1.0 if shown else FADE_SECONDS
		modulate.a = 1.0


## Share of max HP shown (0-1).
func get_share() -> float:
	return _share


## True while the repair hint is up.
func is_hint_shown() -> bool:
	return _hint != null and _hint.visible


func _build_hint() -> Label:
	var label := Label.new()
	label.name = "RepairHint"
	label.text = tr("REPAIR_HINT")
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", HINT_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	label.size = label.get_minimum_size()
	label.position = Vector2(-label.size.x * 0.5, HINT_DROP - position.y)
	return label


func _process(delta: float) -> void:
	if _trailing != _share:
		_trailing = move_toward(_trailing, _share, CATCH_UP_PER_SECOND * delta)
		queue_redraw()
	if _fade_left < 0.0 or _trailing < 1.0:
		return
	_fade_left -= delta
	modulate.a = clampf(_fade_left / FADE_SECONDS, 0.0, 1.0)
	if _fade_left <= 0.0:
		queue_free()


func _draw() -> void:
	var at := Vector2(-SIZE.x * 0.5, -SIZE.y)
	draw_rect(Rect2(at - Vector2(2.0, 2.0), SIZE + Vector2(4.0, 4.0)), BACK_COLOR)
	var solid: float = minf(_share, _trailing)
	draw_rect(Rect2(at, Vector2(SIZE.x * solid, SIZE.y)), Colourblind.pick(LOW_COLOR, Colourblind.BAD) if _share < LOW_SHARE else FILL_COLOR)
	if _trailing != _share:
		var width: float = absf(_trailing - _share) * SIZE.x
		draw_rect(Rect2(at + Vector2(SIZE.x * solid, 0.0), Vector2(width, SIZE.y)),
				Colourblind.pick(GAIN_COLOR, Colourblind.GOOD) if _trailing < _share else LOST_COLOR)
