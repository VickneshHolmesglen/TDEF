class_name StanceLine
extends Label

## Hero panel line naming the combat stance and the key that switches it
## (GDD hero.md Rule 6b). Self-subscribing.
##
## Example: chrome.add_child(StanceLine.new())

const CLOSE_COLOR: Color = Color(1.0, 0.8, 0.5)
const LONGSHOT_COLOR: Color = Color(0.62, 0.9, 1.0)
## Combo pips right of the text: one per blow, the third being the strong one.
const BLOWS: int = 3
const PIP_RADIUS: float = 2.6
const PIP_GAP: float = 7.0
const PIP_EMPTY_COLOR: Color = Color(1.0, 1.0, 1.0, 0.22)
const PIP_COLOR: Color = Color(0.95, 0.88, 0.7)
const PIP_READY_COLOR: Color = Color(1.0, 0.72, 0.2)

## Blows landed of the running combo, and the seconds it is still held.
var _landed: int = 0
var _hold: float = 0.0


func _ready() -> void:
	name = "StanceLine"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	GEventBus.hero_stance_changed.connect(_on_hero_stance_changed)
	GEventBus.hero_combo_struck.connect(_on_combo_struck)
	GEventBus.hero_bolt_shot.connect(_on_bolt_shot)
	_show_stance(false)


func _exit_tree() -> void:
	GEventBus.hero_stance_changed.disconnect(_on_hero_stance_changed)
	GEventBus.hero_combo_struck.disconnect(_on_combo_struck)
	GEventBus.hero_bolt_shot.disconnect(_on_bolt_shot)


func _process(delta: float) -> void:
	_hold -= delta
	if _hold <= 0.0:
		_set_landed(0)


## Blows of the combo already landed (0 to 2; the third starts it over).
func get_landed() -> int:
	return _landed


func _draw() -> void:
	var width: float = get_theme_font(&"font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			get_theme_font_size(&"font_size")).x
	var at := Vector2((size.x + width) * 0.5 + 4.0, size.y * 0.5)
	for blow: int in BLOWS:
		var color: Color = PIP_COLOR if blow < _landed else PIP_EMPTY_COLOR
		if _landed == BLOWS - 1 and blow == BLOWS - 1:
			color = PIP_READY_COLOR  # the next blow is the strong one
		draw_circle(at + Vector2(PIP_GAP * blow, 0.0), PIP_RADIUS, color, true, -1.0, true)


func _set_landed(blows: int) -> void:
	_landed = blows
	_hold = HeroTuning.load_default().combo_hold_s
	set_process(blows > 0)
	queue_redraw()


func _on_combo_struck(step: int, _target: Vector2, _splash_radius: float) -> void:
	_set_landed((step + 1) % BLOWS)


func _on_bolt_shot(step: int, _from: Vector2, _end: Vector2) -> void:
	_set_landed((step + 1) % BLOWS)


func _show_stance(longshot: bool) -> void:
	text = tr(&"HUD_STANCE_LONGSHOT" if longshot else &"HUD_STANCE_CLOSE")
	add_theme_color_override("font_color", LONGSHOT_COLOR if longshot else CLOSE_COLOR)


func _on_hero_stance_changed(longshot: bool, _reach: float, _switched: bool) -> void:
	_show_stance(longshot)
	_set_landed(0)
