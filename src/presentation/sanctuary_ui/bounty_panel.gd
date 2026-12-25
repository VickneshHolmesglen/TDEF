class_name BountyPanel
extends Control

## The bounty board up close (bounty-board spec 2026-12-26): three notices, each
## with a picture, what it asks for, how far along it is and what it pays.
## Opens over the town; Close, Cancel or leaving the town puts it away.
##
## Example:
##   var panel := BountyPanel.new()
##   diorama.add_child(panel)
##   panel.open()

signal closed

const NOTICE_SIZE: Vector2 = Vector2(272, 400)
const PICTURE_SIZE: Vector2 = Vector2(150, 118)
const REWARD_ICON_PX: float = 26.0
const MARCH_SPEED: float = 26.0
## Tighter than the default: the picture is small.
const PICTURE_MARGIN: float = 1.02
## How long the "Paid" stamp shows before the next notice is pinned up.
const STAMP_SECONDS: float = 0.75
const PIN_SECONDS: float = 0.22

const DIM: Color = Color(0.05, 0.04, 0.07, 0.62)
const WOOD: Color = Color(0.5, 0.33, 0.19)
const WOOD_EDGE: Color = Color(0.27, 0.17, 0.1)
const PAPER: Color = Color(0.95, 0.89, 0.73)
const PAPER_DARK: Color = Color(0.86, 0.77, 0.58)
const INK: Color = Color(0.24, 0.16, 0.12)
const STAMP_RED: Color = Color(0.72, 0.16, 0.14)
const DONE_GREEN: Color = Color(0.2, 0.42, 0.16)
## Heading and pin colour per BountyResource.Group.
const GROUP_COLORS: Array[Color] = [Color(0.25, 0.42, 0.2), Color(0.68, 0.17, 0.14), Color(0.2, 0.35, 0.6)]
const GROUP_KEYS: Array[String] = ["BOUNTY_GROUP_HUNT", "BOUNTY_GROUP_WANTED", "BOUNTY_GROUP_FEAT"]
const HEADING_FONT: Font = preload("res://assets/ui/fonts/Cinzel-Variable.ttf")
const GOLD_ICON: Texture2D = preload("res://assets/art/ui/gold_coin.png")

## Defaults to the GBountyBoard autoload.
var board: BountyBoard = null

var _row: HBoxContainer = null
var _hint: Label = null
var _close_button: Button = null
## True while a paid notice shows its stamp: no second press lands meanwhile.
var _stamping: bool = false


func _ready() -> void:
	name = "BountyPanel"
	if board == null:
		board = GBountyBoard
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	visibility_changed.connect(_on_visibility_changed)


## Shows the board with its current bounties.
func open() -> void:
	_stamping = false
	visible = true
	_refresh()
	_focus_first()


## Puts it away. Emits closed.
func close() -> void:
	if not visible:
		return
	visible = false
	_clear_notices()
	closed.emit()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## The town went out of sight (a side tab, a launch): don't come back open.
func _on_visibility_changed() -> void:
	if visible and not is_visible_in_tree():
		close()


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = DIM
	dim.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed:
				close())
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.offset_bottom = -SanctuaryUI.LAUNCH_BUTTON_SIZE.y - 28.0  # clear of Launch Mission
	var frame := PanelContainer.new()
	frame.name = "Frame"
	frame.add_theme_stylebox_override("panel", _box(WOOD, WOOD_EDGE, 8, 18))
	centre.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	frame.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var title: Label = _label(tr("BOUNTY_BOARD_NAME"), 24, PAPER, HEADING_FONT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = tr("BOUNTY_CLOSE")
	_close_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_close_button.pressed.connect(close)
	top.add_child(_close_button)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 16)
	column.add_child(_row)
	_hint = _label("", 14, PAPER)
	_hint.name = "Hint"
	column.add_child(_hint)


func _clear_notices() -> void:
	for notice: Node in _row.get_children():
		_row.remove_child(notice)
		notice.queue_free()


func _refresh() -> void:
	_clear_notices()
	for slot: int in BountyBoard.SLOT_COUNT:
		_row.add_child(_notice(slot))
	_hint.text = tr("BOUNTY_SWAP_READY" if board.is_swap_ready() else "BOUNTY_SWAP_SPENT")


func _notice(slot: int) -> Control:
	var bounty: BountyResource = board.get_bounty(slot)
	var done: bool = board.is_done(slot)
	var color: Color = GROUP_COLORS[bounty.group]
	var paper := PanelContainer.new()
	paper.name = "Notice%d" % slot
	paper.custom_minimum_size = NOTICE_SIZE
	paper.pivot_offset = Vector2(NOTICE_SIZE.x * 0.5, 0.0)
	var sheet: StyleBoxFlat = _box(PAPER, PAPER_DARK, 3, 14)
	sheet.shadow_color = Color(0, 0, 0, 0.35)
	sheet.shadow_size = 3
	sheet.shadow_offset = Vector2(3, 4)
	paper.add_theme_stylebox_override("panel", sheet)
	paper.draw.connect(func() -> void: _draw_pin(paper, color))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	paper.add_child(column)
	column.add_child(_label(tr(GROUP_KEYS[bounty.group]).to_upper(), 16, color, HEADING_FONT))
	column.add_child(_picture(bounty))
	var title: Label = _label(bounty.title(), 19, INK)
	title.name = "Title"
	column.add_child(title)
	var task: Label = _label(bounty.task(), 15, INK)
	task.name = "Task"
	task.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(task)
	column.add_child(_progress_bar(slot, bounty, done))
	column.add_child(_rewards(bounty))
	column.add_child(_action(slot, done))
	return paper


## The first monster it asks for, walking on the spot, or an item's icon.
func _picture(bounty: BountyResource) -> Control:
	var plate := PanelContainer.new()
	plate.custom_minimum_size = PICTURE_SIZE
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", _box(PAPER_DARK, INK.lightened(0.25), 2, 4))
	var monster: MonsterResource = null
	if not bounty.monster_ids.is_empty():
		monster = GGameDataRegistry.get_monster_resource(bounty.monster_ids[0])
	if monster != null and UnitModel3D.has_model(monster.monster_id):
		plate.add_child(UnitViewport3D.make_marching_figure(monster.monster_id, PICTURE_SIZE - Vector2.ONE * 8.0,
				MARCH_SPEED, monster.movement_type == "flying", PICTURE_MARGIN))
	else:
		plate.add_child(_icon(_item_icon(bounty.icon_item_id), PICTURE_SIZE.y - 20.0))
	return plate


func _progress_bar(slot: int, bounty: BountyResource, done: bool) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.max_value = bounty.target
	bar.value = board.get_progress(slot)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _box(PAPER_DARK, INK.lightened(0.25), 1, 0))
	bar.add_theme_stylebox_override("fill", _box(Color(0.55, 0.76, 0.38) if done else Color(0.93, 0.7, 0.3), INK.lightened(0.25), 1, 0))
	var text: String = tr("BOUNTY_DONE") if done else tr("BOUNTY_PROGRESS") % [board.get_progress(slot), bounty.target]
	var count: Label = _label(text, 14, DONE_GREEN.darkened(0.3) if done else INK)
	count.name = "Count"
	bar.add_child(count)
	count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return bar


func _rewards(bounty: BountyResource) -> Control:
	var rows := VBoxContainer.new()
	rows.name = "Rewards"
	rows.add_theme_constant_override("separation", 0)
	rows.add_child(_reward_row(GOLD_ICON, tr("BOUNTY_REWARD_GOLD") % bounty.gold))
	if bounty.material_quantity > 0:
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(bounty.material_id)
		rows.add_child(_reward_row(item.icon, tr("BOUNTY_REWARD_MATERIAL") % [bounty.material_quantity, item.display_name]))
	return rows


func _reward_row(icon: Texture2D, text: String) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_icon(icon, REWARD_ICON_PX))
	var label: Label = _label(text, 15, INK)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(label)
	return row


## Collect for a finished bounty, Swap for an open one.
func _action(slot: int, done: bool) -> Button:
	var button := Button.new()
	button.name = "Action"
	button.text = tr("BOUNTY_COLLECT" if done else "BOUNTY_SWAP")
	if done:
		button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button(&"active"))
		button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)  # bounty_collected has its own
		button.pressed.connect(_on_collect_pressed.bind(slot))
	else:
		button.disabled = not board.is_swap_ready() or not board.can_offer_another(slot)
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		button.pressed.connect(_on_swap_pressed.bind(slot))
	return button


func _label(text: String, font_size: int, color: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)  # smears dark ink on paper
	if font != null:
		label.add_theme_font_override("font", font)
	return label


func _icon(texture: Texture2D, px: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2.ONE * px
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _item_icon(item_id: StringName) -> Texture2D:
	var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(item_id)
	return item.icon if item != null else null


func _box(fill: Color, edge: Color, edge_px: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(edge_px)
	box.set_corner_radius_all(3)
	box.set_content_margin_all(margin)
	return box


func _draw_pin(paper: Control, color: Color) -> void:
	var at := Vector2(paper.size.x * 0.5, 4.0)
	paper.draw_circle(at + Vector2(2, 3), 7.0, Color(0, 0, 0, 0.3))
	paper.draw_circle(at, 7.0, color.darkened(0.25))
	paper.draw_circle(at, 5.5, color.lightened(0.15))
	paper.draw_circle(at - Vector2(1.5, 1.5), 1.8, Color(1, 1, 1, 0.7))


# ---------------------------------------------------------------------------
# Pressing things
# ---------------------------------------------------------------------------

func _on_collect_pressed(slot: int) -> void:
	if _stamping:
		return
	if not board.collect(slot):
		_hint.text = tr("BOUNTY_BAG_FULL")
		return
	if ReduceMotion.enabled():
		_refresh()
		_focus_first()
		return
	_stamping = true
	var notice: Control = _row.get_child(slot)
	var stamp: Label = _label(tr("BOUNTY_PAID").to_upper(), 40, STAMP_RED, HEADING_FONT)
	var ring: StyleBoxFlat = _box(Color(PAPER, 0.75), STAMP_RED, 4, 6)
	stamp.add_theme_stylebox_override("normal", ring)
	stamp.autowrap_mode = TextServer.AUTOWRAP_OFF
	stamp.top_level = true  # the notice is a container; the stamp lands across it
	notice.add_child(stamp)
	stamp.size = stamp.get_minimum_size()
	stamp.pivot_offset = stamp.size * 0.5
	stamp.global_position = notice.get_global_rect().get_center() - stamp.size * 0.5
	stamp.rotation_degrees = -14.0
	stamp.scale = Vector2.ONE * 2.2
	var tween: Tween = stamp.create_tween()
	tween.tween_property(stamp, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(STAMP_SECONDS)
	tween.tween_callback(_pin_up_next.bind(slot))


func _on_swap_pressed(slot: int) -> void:
	if not _stamping and board.swap(slot):
		_pin_up_next(slot)


## Rebuilds the notices; the one in `slot` is new and drops into place.
func _pin_up_next(slot: int) -> void:
	_stamping = false
	_refresh()
	_focus_first()
	if ReduceMotion.enabled():
		return
	var notice: Control = _row.get_child(slot)
	notice.scale = Vector2(1.12, 1.12)
	notice.modulate.a = 0.0
	var tween: Tween = notice.create_tween().set_parallel()
	tween.tween_property(notice, "scale", Vector2.ONE, PIN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(notice, "modulate:a", 1.0, PIN_SECONDS * 0.6)


## Keyboard and gamepad start at the first finished bounty, else at Close.
func _focus_first() -> void:
	for slot: int in BountyBoard.SLOT_COUNT:
		if board.is_done(slot):
			get_action_button(slot).grab_focus()
			return
	_close_button.grab_focus()


## The Collect or Swap button of `slot` (for tests and live checks).
func get_action_button(slot: int) -> Button:
	return _row.get_child(slot).find_child("Action", true, false) as Button


func get_hint_text() -> String:
	return _hint.text
