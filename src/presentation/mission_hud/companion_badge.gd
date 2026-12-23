class_name CompanionBadge
extends Control

## Hero panel line for the Menagerie companion: its portrait, name and a bar
## that fills as its ability recharges. Hidden when nobody came along.
## Self-subscribing; reads the recharge from the MissionCompanion's group.

const PORTRAIT_PX: float = 24.0
const BAR_HEIGHT: float = 4.0
const BAR_BACK: Color = Color(0.1, 0.1, 0.13, 0.6)
const SPECIES_ART: String = "res://assets/art/species/%s.png"

var _companion: MissionCompanion = null
var _portrait: Texture2D = null
var _label: Label = null


func _ready() -> void:
	name = "CompanionBadge"
	custom_minimum_size = Vector2(0, 28)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_label = Label.new()
	_label.name = "CompanionLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.clip_text = true
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = PORTRAIT_PX + 8.0
	GEventBus.companion_joined.connect(_on_joined)


func _exit_tree() -> void:
	GEventBus.companion_joined.disconnect(_on_joined)


func _on_joined(species_id: StringName) -> void:
	_companion = get_tree().get_first_node_in_group(MissionCompanion.GROUP_NAME) as MissionCompanion
	visible = species_id != &"" and _companion != null
	if not visible:
		return
	_label.text = String(species_id).capitalize()
	var path: String = SPECIES_ART % species_id
	_portrait = load(path) as Texture2D if ResourceLoader.exists(path) else null


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_companion) or _companion.get_ability() == null:
		return
	if _portrait != null:
		var fit: Vector2 = _portrait.get_size() * (PORTRAIT_PX / maxf(_portrait.get_width(), _portrait.get_height()))
		draw_texture_rect(_portrait, Rect2(Vector2(2.0, 2.0) + (Vector2.ONE * PORTRAIT_PX - fit) * 0.5, fit), false)
	var ready_share: float = _companion.get_readiness()
	var bar := Rect2(PORTRAIT_PX + 8.0, size.y - BAR_HEIGHT - 3.0, size.x - PORTRAIT_PX - 12.0, BAR_HEIGHT)
	draw_rect(bar, BAR_BACK)
	bar.size.x *= ready_share
	var color: Color = _companion.get_ability().color
	draw_rect(bar, color if ready_share >= 1.0 else Color(color, 0.6))
