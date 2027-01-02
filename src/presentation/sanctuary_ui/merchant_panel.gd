class_name MerchantPanel
extends TownPanel

## The travelling merchant's stall up close (travelling-merchant spec 2026-12-28): the
## merchant with a word to say on the left, his wares on the right (materials above,
## gear and a skill modifier below) and this
## visit's trade below. Opens over the town; Close, Cancel or leaving the town puts it
## away.
##
## Example:
##   var panel := MerchantPanel.new()
##   diorama.add_child(panel)
##   panel.open()

const EquipmentInfoPanel = preload("res://src/gameplay/ui/inventory_screen/equipment_info_panel.gd")

const CARD_HEIGHT: float = 170.0
## The upper row holds the four bundles, the lower one the rest.
const TOP_ROW: int = MerchantWareResource.Shelf.LURES + 1
const STALL_WIDTH: float = 760.0
const GAP: int = 8
## He looks a little past the player, toward his goods.
const PORTRAIT_YAW_DEG: float = 22.0
const PORTRAIT_SIZE: Vector2 = Vector2(190, 214)
const ICON_PX: float = 48.0
const COIN_PX: float = 18.0
const MAX_STATS: int = 3
const GREETINGS: int = 4
const POP_SECONDS: float = 0.22

const CLOTH: Color = Color(0.1, 0.24, 0.24)
const EDGE: Color = Color(0.68, 0.5, 0.22)
const CARD: Color = Color(0.17, 0.13, 0.12)
const CARD_EDGE: Color = Color(0.42, 0.31, 0.2)
const BARGAIN_RED: Color = Color(0.78, 0.24, 0.16)
const MUTED: Color = Color(0.74, 0.69, 0.6)
const SHORT_RED: Color = Color(1.0, 0.55, 0.47)
const GOLD_ICON: Texture2D = preload("res://assets/art/ui/gold_coin.png")
## Slots not named after what they hold. Rings go on either hand; the first stands for both.
const WORN_SLOT_FOR: Dictionary[String, String] = {"ring": "ring_1", "weapon": "main_hand"}

## Defaults to the GMerchant autoload.
var merchant: TravellingMerchant = null

var _portrait: UnitViewport3D = null
var _speech: Label = null
var _rows: Array[HBoxContainer] = []
var _trade_box: PanelContainer = null
var _hint: Label = null
var _greeting: int = 0


func _ready() -> void:
	name = "MerchantPanel"
	if merchant == null:
		merchant = GMerchant
	super._ready()


func open() -> void:
	super()
	_greeting = _greeting % GREETINGS + 1
	_say(tr("MERCHANT_SAY_HELLO_%d" % _greeting))
	merchant.mark_seen()
	GEventBus.cue_requested.emit(&"merchant_greeting")


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

func _build() -> void:
	var column: VBoxContainer = _build_frame(tr("MERCHANT_NAME"), CLOTH, EDGE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	row.add_child(_build_merchant())
	var stall := VBoxContainer.new()
	stall.custom_minimum_size.x = STALL_WIDTH
	stall.add_theme_constant_override("separation", GAP)
	row.add_child(stall)
	for shelf: int in 2:
		var goods := HBoxContainer.new()
		goods.add_theme_constant_override("separation", GAP)
		stall.add_child(goods)
		_rows.append(goods)
	_trade_box = PanelContainer.new()
	_trade_box.name = "Trade"
	_trade_box.add_theme_stylebox_override("panel", _box(CARD, CARD_EDGE, 2, 7))
	column.add_child(_trade_box)
	_hint = _label("", 13, MUTED)
	_hint.name = "Hint"
	column.add_child(_hint)


## The merchant in person over a slip of paper with what he says.
func _build_merchant() -> Control:
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", _box(CLOTH.lightened(0.12), EDGE, 2, 2))
	var figure: SubViewportContainer = UnitViewport3D.make_marching_figure(MerchantWagonView.FIGURE_ID, PORTRAIT_SIZE, 0.0)
	_portrait = figure.get_node(^"UnitViewport3D") as UnitViewport3D
	_portrait.spin_speed_deg = 0.0
	_portrait.turntable.rotation.y = deg_to_rad(PORTRAIT_YAW_DEG)
	plate.add_child(figure)
	side.add_child(plate)
	var paper := PanelContainer.new()
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override("panel", _box(PAPER, PAPER_DARK, 2, 8))
	_speech = _label("", 14, INK)
	_speech.name = "Speech"
	_speech.custom_minimum_size.x = PORTRAIT_SIZE.x - 20.0
	paper.add_child(_speech)
	side.add_child(paper)
	return side


func _clear() -> void:
	for card: Node in _rows[0].get_children() + _rows[1].get_children() + _trade_box.get_children():
		card.get_parent().remove_child(card)
		card.queue_free()


func _refresh() -> void:
	_clear()
	for slot: int in merchant.ware_count():
		_rows[0 if slot < TOP_ROW else 1].add_child(_card(slot))
	_trade_box.add_child(_trade_row())
	var left: int = merchant.missions_left()
	_hint.text = tr("MERCHANT_STAYS_LAST") if left == 1 else tr("MERCHANT_STAYS") % left


func _card(slot: int) -> Control:
	var item: ItemDefinitionResource = merchant.get_item(slot)
	var sold: bool = merchant.is_sold(slot)
	var bargain: bool = merchant.is_bargain(slot) and not sold
	var card := PanelContainer.new()
	card.name = "Ware%d" % slot
	card.custom_minimum_size.y = CARD_HEIGHT
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.0
	card.add_theme_stylebox_override("panel", _box(CARD, BARGAIN_RED if bargain else CARD_EDGE, 3 if bargain else 2, 9))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	top.add_child(_icon(item.icon, ICON_PX))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	top.add_child(words)
	var is_modifier: bool = item.skill_modifier != null
	var is_gear: bool = item.is_unique_instance
	words.add_child(_left(item.display_name if is_gear
			else tr("MERCHANT_BUNDLE") % [merchant.get_quantity(slot), item.display_name], 16, PAPER))
	words.add_child(_left(tr("SKILL_MOD_KIND") if is_modifier else _gear_kind(item) if is_gear
			else tr("MERCHANT_OWNED") % merchant.inventory.count_by_material_id(item.item_id), 13, MUTED))
	var middle: Control = _modifier_text(item) if is_modifier else _stats(item) if is_gear else Control.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)
	column.add_child(_price_row(slot, sold, bargain))
	if sold:
		top.modulate.a = 0.4
		middle.modulate.a = 0.4
	return card


## The old price struck out beside a bargain, and the button that pays.
func _price_row(slot: int, sold: bool, bargain: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	if bargain:
		var tag: Label = _label("%s\n%s" % [tr("MERCHANT_BARGAIN"), tr("MERCHANT_WAS") % merchant.full_price(slot)], 12, PAPER)
		tag.name = "Bargain"
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		tag.add_theme_stylebox_override("normal", _box(BARGAIN_RED, BARGAIN_RED, 0, 4))
		row.add_child(tag)
	var button := Button.new()
	button.name = "Buy"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text = tr("MERCHANT_SOLD") if sold else tr("MERCHANT_PRICE") % merchant.get_price(slot)
	button.disabled = sold
	button.focus_mode = Control.FOCUS_NONE if sold else Control.FOCUS_ALL
	if not sold:
		button.icon = GOLD_ICON
		button.expand_icon = false
		button.add_theme_constant_override("icon_max_width", int(COIN_PX))
		button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)  # a deal has its own sound
		button.pressed.connect(_on_buy_pressed.bind(slot))
		if merchant.can_buy(slot) == TravellingMerchant.Deal.NO_GOLD:
			for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
				button.add_theme_color_override(state, SHORT_RED)
	row.add_child(button)
	return row


## "Helmet, quality 2"
func _gear_kind(item: ItemDefinitionResource) -> String:
	return tr("MERCHANT_GEAR_KIND") % [tr("EQUIP_SLOT_%s" % item.equipment_category.to_upper()), merchant.get_quality(item.item_id)]


## Its main stats, each with the difference to what the hero wears there.
func _stats(item: ItemDefinitionResource) -> Control:
	var slot_name: String = WORN_SLOT_FOR.get(item.equipment_category, item.equipment_category)
	var worn: Dictionary[StringName, float] = EquipmentBonuses.item_stats(merchant.inventory.get_equipped_item(slot_name))
	var lines: PackedStringArray = PackedStringArray()
	for stat: StringName in EquipmentInfoPanel.ordered_stats(item.base_stats).slice(0, MAX_STATS):
		lines.append(EquipmentInfoPanel.compared_line(stat, item.base_stats[stat], worn.get(stat, 0.0)))
	var text := RichTextLabel.new()
	text.name = "Stats"
	text.bbcode_enabled = true
	text.scroll_active = false
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.tooltip_text = tr("MERCHANT_GEAR_NOTE")
	text.add_theme_font_size_override("normal_font_size", 13)
	text.add_theme_constant_override("line_separation", -1)
	text.text = "\n".join(lines)
	return text


## What a skill modifier does and which skills take it.
func _modifier_text(item: ItemDefinitionResource) -> Control:
	var text: Label = _left("%s %s" % [SkillEffectText.describe_modifier(item), SkillEffectText.describe_fit(item)], 13, PAPER)
	text.name = "Modifier"
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.add_theme_constant_override("line_spacing", -1)
	return text


func _trade_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var done: bool = merchant.can_trade() == TravellingMerchant.Deal.SOLD
	var title: Label = _label(tr("MERCHANT_TRADE"), 18, EDGE.lightened(0.35), HEADING_FONT)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(title)
	var owned: int = merchant.inventory.count_by_material_id(merchant.trade_wants().item_id)
	row.add_child(_goods(merchant.trade_wants(), merchant.trade_wants_quantity(), tr("MERCHANT_OWNED") % owned))
	var arrow := Control.new()
	arrow.custom_minimum_size = Vector2(44, 20)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.draw.connect(func() -> void:
			arrow.draw_line(Vector2(2, 10), Vector2(30, 10), PAPER, 4.0)
			arrow.draw_colored_polygon(PackedVector2Array([Vector2(28, 1), Vector2(42, 10), Vector2(28, 19)]), PAPER))
	row.add_child(arrow)
	var gives: ItemDefinitionResource = merchant.trade_gives()
	row.add_child(_goods(gives, merchant.trade_gives_quantity(),
			tr("MERCHANT_OWNED") % merchant.inventory.count_by_material_id(gives.item_id)))
	if done:
		for part: Node in row.get_children():
			(part as Control).modulate.a = 0.45
	var button := Button.new()
	button.name = "TradeButton"
	button.text = tr("MERCHANT_TRADE_DONE" if done else "MERCHANT_TRADE_BUTTON")
	button.custom_minimum_size.x = 120.0
	button.disabled = done
	button.focus_mode = Control.FOCUS_NONE if done else Control.FOCUS_ALL
	button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)
	button.pressed.connect(_on_trade_pressed)
	row.add_child(button)
	return row


func _goods(item: ItemDefinitionResource, quantity: int, below: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_icon(item.icon, 36.0))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	for line: Label in [_left(tr("MERCHANT_BUNDLE") % [quantity, item.display_name], 16, PAPER), _left(below, 13, MUTED)]:
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		words.add_child(line)
	row.add_child(words)
	return row


static func _left(text: String, font_size: int, color: Color) -> Label:
	var label: Label = _label(text, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


# ---------------------------------------------------------------------------
# Pressing things
# ---------------------------------------------------------------------------

func _on_buy_pressed(slot: int) -> void:
	match merchant.can_buy(slot):
		TravellingMerchant.Deal.NO_GOLD:
			_refuse(tr("MERCHANT_SAY_NO_GOLD") % (merchant.get_price(slot) - GSanctuaryGold.get_balance()))
		TravellingMerchant.Deal.NO_ROOM:
			_refuse(tr("MERCHANT_SAY_NO_ROOM"))
		TravellingMerchant.Deal.OK:
			if merchant.buy(slot):
				_struck(tr("MERCHANT_SAY_MODIFIER" if merchant.get_item(slot).skill_modifier != null else "MERCHANT_SAY_BOUGHT"))
				_pop(_get_card(slot))


func _on_trade_pressed() -> void:
	match merchant.can_trade():
		TravellingMerchant.Deal.NO_GOODS:
			var wants: StringName = merchant.trade_wants().item_id
			_refuse(tr("MERCHANT_SAY_NO_GOODS") % [merchant.trade_wants_quantity(), merchant.inventory.count_by_material_id(wants)])
		TravellingMerchant.Deal.NO_ROOM:
			_refuse(tr("MERCHANT_SAY_NO_ROOM"))
		TravellingMerchant.Deal.OK:
			if merchant.trade():
				_struck(tr("MERCHANT_SAY_TRADED"))
				_pop(_trade_box)


func _refuse(words: String) -> void:
	_say(words)
	if GAudioSystem.cue_dispatcher != null:
		GAudioSystem.cue_dispatcher.dispatch_cue(UiAudioBinder.CUE_DENIED)


## A deal: the stall shows what is left, he hops for joy.
func _struck(words: String) -> void:
	_refresh()
	_focus_first()
	_say(words)
	if _portrait.model != null and not ReduceMotion.enabled():
		_portrait.model.play_hop()


func _pop(card: Control) -> void:
	if ReduceMotion.enabled():
		return
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2.ONE * 1.06
	card.create_tween().tween_property(card, "scale", Vector2.ONE, POP_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _say(words: String) -> void:
	_speech.text = words


## Keyboard and gamepad start at the first ware still for sale, else at Close.
func _focus_first() -> void:
	for slot: int in merchant.ware_count():
		if not merchant.is_sold(slot):
			get_buy_button(slot).grab_focus()
			return
	_close_button.grab_focus()


## The price button of `slot` (for tests and live checks).
func get_buy_button(slot: int) -> Button:
	return _get_card(slot).find_child("Buy", true, false) as Button


func _get_card(slot: int) -> Control:
	return _rows[0].get_child(slot) if slot < TOP_ROW else _rows[1].get_child(slot - TOP_ROW)


func get_trade_button() -> Button:
	return _trade_box.find_child("TradeButton", true, false) as Button


func get_speech_text() -> String:
	return _speech.text
