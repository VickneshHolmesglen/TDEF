class_name BoonPickPanel
extends Control

## Between-wave boon choice (design/quick-specs/wave-boons-2026-12-07.md):
## three cards at the bottom centre of the screen; clicking one takes that boon
## for the rest of the mission. Shown whenever MissionBoons has an open offer
## (boon_offer_changed), hidden otherwise. Cards are focusable Buttons, so
## mouse, keyboard and gamepad all work. Reduce Motion skips the spring-in.
## Rare and Epic cards get a tag and a border in the rarity colour, and show
## their scaled value; a Reroll button under the cards spends the mission's
## free reroll.
##
## Mounted by MissionHud._ready(), self-subscribing like WaveReport. Finds the
## mission's MissionBoons via its group when a card is clicked.
##
## Usage:
## [codeblock]
## hud.add_child(BoonPickPanel.new())
## [/codeblock]

const CARD_SIZE: Vector2 = Vector2(196.0, 84.0)
## Gap between the panel's bottom and the screen's bottom edge.
const BOTTOM_MARGIN: float = 10.0
const COLOR_DESC: Color = Color(0.86, 0.84, 0.8)
const COLOR_GOLD: Color = Color(0.95, 0.78, 0.35)
## Tag + border colour per rarity (Common uses the effect accent, no tag).
const RARITY_COLORS: Array[Color] = [Color(0.86, 0.84, 0.8), Color(0.45, 0.72, 1.0), Color(0.92, 0.5, 1.0)]
## Card accent per boon effect (border + name colour).
const EFFECT_COLORS: Dictionary[StringName, Color] = {
	&"tower_damage": Color(0.95, 0.45, 0.35),
	&"tower_attack_speed": Color(0.45, 0.85, 0.95),
	&"tower_range": Color(0.55, 0.9, 0.5),
	&"tower_crit": Color(0.95, 0.85, 0.4),
	&"kill_gold": Color(1.0, 0.75, 0.25),
	&"gold_now": Color(1.0, 0.75, 0.25),
	&"physical_tower_damage": Color(0.8, 0.8, 0.85),
	&"elemental_tower_damage": Color(0.75, 0.5, 0.95),
	&"hero_attack": Color(0.95, 0.6, 0.85),
	&"hero_move_speed": Color(0.6, 0.95, 0.75),
}

var _panel: PanelContainer
var _title: Label
var _cards: HBoxContainer
var _reroll: Button
var _offer: Array[StringName] = []


func _ready() -> void:
	name = &"BoonPickPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false
	GEventBus.boon_offer_changed.connect(_on_boon_offer_changed)


func _exit_tree() -> void:
	if GEventBus.boon_offer_changed.is_connected(_on_boon_offer_changed):
		GEventBus.boon_offer_changed.disconnect(_on_boon_offer_changed)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.08, 0.88)
	style.border_color = COLOR_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	_panel.add_child(body)
	_title = Label.new()
	_title.name = &"Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", COLOR_GOLD)
	body.add_child(_title)
	_cards = HBoxContainer.new()
	_cards.name = &"Cards"
	_cards.add_theme_constant_override("separation", 8)
	body.add_child(_cards)
	_reroll = Button.new()
	_reroll.name = &"Reroll"
	_reroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reroll.add_theme_font_size_override("font_size", 14)
	_reroll.pressed.connect(_on_reroll_pressed)
	body.add_child(_reroll)


## Gives the first card focus (gamepad). Returns false when no offer is open.
func focus_first_card() -> bool:
	if not visible or _cards.get_child_count() == 0:
		return false
	(_cards.get_child(0) as Button).grab_focus()
	return true


## The part of the screen the cards take, for whatever shares the bottom centre.
func get_card_area() -> Control:
	return _panel


## Screen y of the cards' top edge.
func get_top() -> float:
	return _panel.position.y


## Number of cards currently shown (tests).
func get_card_count() -> int:
	return _cards.get_child_count()


## Clicks the Reroll button (tests).
func press_reroll() -> void:
	if not _reroll.disabled:
		_reroll.pressed.emit()


## Whether the Reroll button can be pressed (tests).
func can_reroll() -> bool:
	return not _reroll.disabled


## Clicks card [param index] (tests and gamepad shortcuts).
func press_card(index: int) -> void:
	if index >= 0 and index < _cards.get_child_count():
		(_cards.get_child(index) as Button).pressed.emit()


func _on_boon_offer_changed(offer: Array[StringName], pending: int) -> void:
	_offer = offer.duplicate()
	var focused: Control = get_viewport().gui_get_focus_owner()
	var had_focus: bool = focused != null and is_ancestor_of(focused)
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	if _offer.is_empty():
		visible = false
		return
	_title.text = tr("HUD_BOON_TITLE") if pending <= 1 else tr("HUD_BOON_TITLE_PENDING") % pending
	var boons: MissionBoons = MissionBoons.find(get_tree())
	if boons != null and boons.is_prize_offer():
		_title.text = tr("HUD_DARE_WON_TITLE")
	var rarities: Array[int] = boons.get_offer_rarities() if boons != null else []
	for i: int in _offer.size():
		var rarity: int = rarities[i] if i < rarities.size() else BoonCatalog.COMMON
		_cards.add_child(_make_card(_offer[i], i, rarity))
	var rerolls: int = boons.get_rerolls_left() if boons != null else 0
	_reroll.disabled = rerolls <= 0
	_reroll.text = tr("HUD_BOON_REROLL") % rerolls if rerolls > 0 else tr("HUD_BOON_REROLL_NONE")
	var was_visible: bool = visible
	visible = true
	_layout()
	if had_focus:
		focus_first_card()  # the next offer, or the rerolled one
	if not was_visible:
		_play_open()


func _make_card(boon_id: StringName, index: int, rarity: int) -> Button:
	var accent: Color = EFFECT_COLORS.get(BoonCatalog.effect(boon_id), COLOR_GOLD)
	var border: Color = accent if rarity == BoonCatalog.COMMON else RARITY_COLORS[rarity]
	var card := Button.new()
	card.name = &"Card%d" % index
	card.custom_minimum_size = CARD_SIZE
	var held: int = 0
	var boons: MissionBoons = MissionBoons.find(get_tree())
	if boons != null:
		held = boons.get_stacks(boon_id)
	var title: String = tr(BoonCatalog.name_key(boon_id))
	if BoonCatalog.max_stacks(boon_id) > 1:
		title += "  " + tr("HUD_BOON_STACKS") % [held + 1, BoonCatalog.max_stacks(boon_id)]
	var text_box := VBoxContainer.new()
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_box.add_theme_constant_override("separation", 2)
	card.add_child(text_box)
	if rarity != BoonCatalog.COMMON:
		var tag: Label = _card_label(tr(BoonCatalog.rarity_key(rarity)).to_upper(), 11, RARITY_COLORS[rarity])
		tag.name = &"Rarity"
		text_box.add_child(tag)
	text_box.add_child(_card_label(title, 17, accent.lightened(0.15)))
	text_box.add_child(_card_label(BoonCatalog.describe(boon_id, BoonCatalog.scaled_value(boon_id, rarity)), 13, COLOR_DESC))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.12, 0.11, 0.1, 0.95) if state == "normal" else Color(0.2, 0.18, 0.14, 0.98)
		box.border_color = border if state != "normal" or rarity != BoonCatalog.COMMON else border.darkened(0.35)
		box.set_border_width_all(3 if state != "normal" or rarity != BoonCatalog.COMMON else 2)
		box.set_corner_radius_all(6)
		box.set_content_margin_all(8)
		card.add_theme_stylebox_override(state, box)
	card.pressed.connect(_on_card_pressed.bind(index))
	return card


func _card_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _on_card_pressed(index: int) -> void:
	var boons: MissionBoons = MissionBoons.find(get_tree())
	if boons != null:
		boons.pick(index)


func _on_reroll_pressed() -> void:
	var boons: MissionBoons = MissionBoons.find(get_tree())
	if boons != null:
		boons.reroll()


## Bottom-centre, between the Ultimate and Ready buttons.
func _layout() -> void:
	_panel.reset_size()
	_panel.position = Vector2((size.x - _panel.size.x) * 0.5, size.y - BOTTOM_MARGIN - _panel.size.y)


func _play_open() -> void:
	_panel.pivot_offset = _panel.size * 0.5
	if ReduceMotion.enabled():
		return
	_panel.scale = Vector2(0.6, 0.6)
	_panel.modulate.a = 0.0
	var tween: Tween = _panel.create_tween().set_parallel(true)
	tween.tween_property(_panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_panel, "modulate:a", 1.0, 0.18)
