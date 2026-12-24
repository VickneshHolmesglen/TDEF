class_name ActiveBoonsStrip
extends Control

## Between-wave boons slice 3 (design/quick-specs/wave-boons-2026-12-07.md):
## a row of small chips at the bottom centre listing the boons taken this
## mission, e.g. "Sharpened Steel x2", each in its effect colour. Hidden while
## nothing is active and while the BoonPickPanel is open (it uses the same spot).
## Daily Challenge twists come first; until the first boon is taken their chips
## also spell out the rule.
## Display only: every node ignores the mouse so the map under it stays
## clickable.
##
## Mounted by MissionHud._ready(), self-subscribing like BoonPickPanel; reads
## the stacks from the mission's MissionBoons.
##
## Usage:
## [codeblock]
## hud.add_child(ActiveBoonsStrip.new())
## [/codeblock]

## Widest the chip row gets before it wraps upward.
const MAX_WIDTH: float = 620.0
const BOTTOM_MARGIN: float = 12.0
const CHIP_FONT_SIZE: int = 13
## Twist chips: one colour, apart from every boon effect colour.
const TWIST_COLOR: Color = Color(0.93, 0.5, 0.36)

var _flow: HFlowContainer


func _ready() -> void:
	name = &"ActiveBoonsStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flow = HFlowContainer.new()
	_flow.name = &"Chips"
	_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	_flow.add_theme_constant_override("h_separation", 6)
	_flow.add_theme_constant_override("v_separation", 4)
	add_child(_flow)
	visible = false
	GEventBus.boon_offer_changed.connect(_on_boon_offer_changed)
	resized.connect(_layout)


func _exit_tree() -> void:
	if GEventBus.boon_offer_changed.is_connected(_on_boon_offer_changed):
		GEventBus.boon_offer_changed.disconnect(_on_boon_offer_changed)


## Chip texts currently shown, in pick order (tests).
func get_chip_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for chip: Node in _flow.get_children():
		out.append((chip.get_child(0) as Label).text)
	return out


## Every pick, reroll, launch and mission end re-emits the offer, so the strip
## rebuilds from the current stacks here.
func _on_boon_offer_changed(offer: Array[StringName], _pending: int) -> void:
	for chip: Node in _flow.get_children():
		_flow.remove_child(chip)
		chip.queue_free()
	var boons: MissionBoons = MissionBoons.find(get_tree())
	if boons == null:
		visible = false
		return
	var held: Array[StringName] = boons.get_held()
	for twist: StringName in boons.get_twists():
		var text: String = tr(RunTwists.name_key(twist))
		if held.is_empty():
			text = tr("RUN_TWIST_LINE") % [text, tr(RunTwists.desc_key(twist))]
		_flow.add_child(_make_chip(text, TWIST_COLOR))
	for boon_id: StringName in held:
		_flow.add_child(_make_boon_chip(boon_id, boons.get_stacks(boon_id)))
	visible = offer.is_empty() and _flow.get_child_count() > 0
	_layout.call_deferred()


func _make_boon_chip(boon_id: StringName, stacks: int) -> PanelContainer:
	var text: String = tr(BoonCatalog.name_key(boon_id))
	if stacks > 1:
		text += " " + tr("HUD_BOONS_ACTIVE_STACKS") % stacks
	return _make_chip(text, BoonPickPanel.EFFECT_COLORS.get(BoonCatalog.effect(boon_id), BoonPickPanel.COLOR_GOLD))


func _make_chip(text: String, accent: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.06, 0.08, 0.82)
	box.border_color = accent.darkened(0.2)
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.content_margin_left = 7.0
	box.content_margin_right = 7.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_size_override("font_size", CHIP_FONT_SIZE)
	label.add_theme_color_override("font_color", accent.lightened(0.2))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 3)
	chip.add_child(label)
	return chip


## Bottom-centre, the same spot the BoonPickPanel uses (they never show together).
func _layout() -> void:
	if _flow == null:
		return
	var width: float = minf(MAX_WIDTH, size.x)
	_flow.size = Vector2(width, 0.0)
	_flow.reset_size()
	_flow.size.x = width
	var height: float = _flow.get_combined_minimum_size().y
	_flow.position = Vector2((size.x - width) * 0.5, size.y - BOTTOM_MARGIN - height)
