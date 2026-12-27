class_name ForgeAnvil
extends Control

## The middle of the Forge's Imbue tab: the chosen item lying on the anvil, and
## the moment a rune goes into it (equipment-forge.md, "The rune-imbuing
## moment"; design/quick-specs/rune-marks-2026-12-28.md, slice 2).
##
## Only a picture: the screen imbues the rune in EquipmentForge and then calls
## strike(), so leaving the room halfway through loses nothing. A new item or
## rune ends a running strike at once; it never blocks input. The timing below
## is also that of item_rune_imbued.wav (tools/audio/synth_rune_imbue.py).
##
## Example:
##     anvil.show_item(contents)                    # Inventory slot contents
##     anvil.stage_rune("tarot", row_centre)        # flies in, waits above it
##     anvil.strike(contents_with_the_rune)         # or anvil.unstage_rune()

## The rune's essence is in and its mark is lit.
signal rune_set

const ITEM_ETCH: Shader = preload("res://src/shaders/item_etch.gdshader")

const WIDTH: float = 290.0
## Heights inside the panel, in px from its top.
const RUNE_Y: float = 76.0
const FACE_Y: float = 296.0
const NAME_Y: float = 398.0
const ITEM_SIZE: float = 158.0
const RUNE_HEIGHT: float = 62.0
const SOCKET_SCALE: float = 2.0
const HINT_COLOR: Color = Color(ShellChromeStyle.UI_PARCHMENT, 0.75)

## Seconds a rune takes from the list to its place above the item.
const FLY_TIME: float = 0.42
## A strike, in seconds from its start: the rune rises and comes down, breaks,
## its essence gathers, the mark lights, all is quiet.
const RISE_TIME: float = 0.28
const HIT_AT: float = 0.45
const SET_AT: float = 1.15
const REVEAL_TIME: float = 0.45
const END_AT: float = 2.1

const MOTES: int = 22
const SPARKS: int = 16
const EMBERS: int = 9

static var _glow: GradientTexture2D = null

var _contents: Dictionary = {}
var _contents_after: Dictionary = {}
var _rune_source: String = ""
var _fly_from: Vector2 = Vector2.ZERO
var _fly_time: float = 0.0
## Seconds into the strike, or -1 when there is none.
var _strike_time: float = -1.0

var _item: TextureRect
var _etch: ShaderMaterial
var _sockets: RuneSocketRow
var _name_label: Label
var _hint_label: Label
## Draws the rune, sparks and essence over the item.
var _over: Control


func _init() -> void:
	custom_minimum_size.x = WIDTH
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1  # the rune flies over the list beside it
	_etch = ShaderMaterial.new()
	_etch.shader = ITEM_ETCH
	_item = TextureRect.new()
	_item.name = "Item"
	_item.material = _etch
	_item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_item)
	_name_label = _make_label("ItemName", ShellChromeStyle.UI_PARCHMENT, 18)
	_sockets = RuneSocketRow.new()
	_sockets.scale = Vector2(SOCKET_SCALE, SOCKET_SCALE)
	add_child(_sockets)
	_hint_label = _make_label("Hint", HINT_COLOR, 15)
	_over = Control.new()
	_over.name = "Over"
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	resized.connect(_lay_out)
	show_item({})


func _make_label(label_name: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label


func _lay_out() -> void:
	_item.pivot_offset = Vector2(ITEM_SIZE / 2.0, ITEM_SIZE)
	_item.size = Vector2(ITEM_SIZE, ITEM_SIZE)
	_name_label.position = Vector2(12.0, NAME_Y)
	_name_label.size = Vector2(size.x - 24.0, 26.0)
	_sockets.position = Vector2(0.0, NAME_Y + 32.0)
	_sockets.size = Vector2(size.x / SOCKET_SCALE, RuneSocketRow.STONE_SIZE.y + 2.0)
	_hint_label.position = Vector2(16.0, NAME_Y + 68.0)
	_hint_label.size = Vector2(size.x - 32.0, 60.0)
	_pose_item()


## Lays an item (Inventory.get_slot_contents() shape) on the anvil; {} clears
## it. Ends a running strike and sends a waiting rune away.
func show_item(contents: Dictionary) -> void:
	finish()
	unstage_rune()
	_contents = contents
	var definition: ItemDefinitionResource = null
	if not contents.is_empty():
		definition = GGameDataRegistry.get_item_definition(StringName(contents["item_id"]))
	_item.texture = definition.icon if definition != null else null
	_name_label.text = definition.display_name if definition != null else ""
	_etch.set_shader_parameter(&"held", definition != null and definition.equipment_category == "weapon")
	_show_marks()


## The line under the item: what to do next.
func set_hint(text: String) -> void:
	_hint_label.text = text


## Points at the hint when a press could not do anything.
func nudge_hint() -> void:
	var tween: Tween = _hint_label.create_tween()
	tween.tween_property(_hint_label, "modulate", Color(1.6, 1.3, 0.8), 0.08)
	tween.tween_property(_hint_label, "modulate", Color.WHITE, 0.5)


## Brings a rune from `from` (global position, its row in the list) to its
## place above the item, where it waits for strike() or unstage_rune().
func stage_rune(rune_source: String, from: Vector2) -> void:
	finish()
	_rune_source = rune_source
	_fly_from = from - global_position
	_fly_time = FLY_TIME if ReduceMotion.enabled() else 0.0


## Sends the waiting rune away.
func unstage_rune() -> void:
	if not is_striking():
		_rune_source = ""


## Drives the waiting rune into the item. `contents_after` is the item with the
## rune in it; its new mark shows when rune_set fires.
func strike(contents_after: Dictionary) -> void:
	_contents_after = contents_after
	_fly_time = FLY_TIME
	_strike_time = 0.0


func is_striking() -> bool:
	return _strike_time >= 0.0


## Skips to the end of a running strike.
func finish() -> void:
	if is_striking():
		_advance_strike(END_AT)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if is_striking():
		_advance_strike(delta)
	elif _rune_source != "":
		_fly_time = minf(_fly_time + delta, FLY_TIME)
	_pose_item()
	queue_redraw()
	_over.queue_redraw()


func _advance_strike(delta: float) -> void:
	var before: float = _strike_time
	_strike_time += delta
	if before < SET_AT and _strike_time >= SET_AT:
		_contents = _contents_after
		_show_marks()
		rune_set.emit()
	if _strike_time >= END_AT:
		_strike_time = -1.0
		_rune_source = ""
		_pose_item()


func _show_marks() -> void:
	_sockets.show_contents(_contents)
	_etch.set_shader_parameter(&"marks", _sockets.filled)
	_etch.set_shader_parameter(&"motion", 0.0 if ReduceMotion.enabled() else 1.0)


## The item jolts under the blow and shakes a little as the essence goes in.
func _pose_item() -> void:
	var offset := Vector2.ZERO
	var squash: float = 0.0
	var flash: float = 0.0
	var reveal: float = 1.0
	if is_striking():
		var since_hit: float = _strike_time - HIT_AT
		var since_set: float = _strike_time - SET_AT
		if since_hit >= 0.0:
			flash = 0.75 * exp(-since_hit * 9.0)
		if since_set >= 0.0:
			flash = 0.9 * exp(-since_set * 6.0)
			reveal = smoothstep(0.0, REVEAL_TIME, since_set)
		if not ReduceMotion.enabled() and since_hit >= 0.0:
			squash = 0.16 * exp(-since_hit * 9.0) * cos(since_hit * 34.0)
			var gather: float = smoothstep(0.15, SET_AT - HIT_AT, since_hit) if since_set < 0.0 else exp(-since_set * 14.0)
			offset.x = sin(_strike_time * 95.0) * 1.8 * gather
	_item.scale = Vector2(1.0 + squash * 0.6, 1.0 - squash)
	_item.position = Vector2((size.x - ITEM_SIZE) / 2.0, FACE_Y + 8.0 - ITEM_SIZE) + offset
	_etch.set_shader_parameter(&"flash", flash)
	_etch.set_shader_parameter(&"reveal", reveal)


func _item_centre() -> Vector2:
	return Vector2(size.x / 2.0, FACE_Y + 8.0 - ITEM_SIZE / 2.0)


# --- Behind the item: the hearth, the anvil on its log ---------------------------

func _draw() -> void:
	draw_style_box(ShellChromeStyle.skin_inset(), Rect2(Vector2.ZERO, size))
	var still: bool = ReduceMotion.enabled()
	var time: float = 0.0 if still else float(Time.get_ticks_msec()) / 1000.0
	var middle: float = size.x / 2.0
	var heat: float = 1.0 + 0.10 * sin(time * 3.1) + 0.06 * sin(time * 7.7)
	if is_striking() and _strike_time >= HIT_AT:
		heat += 0.9 * exp(-(_strike_time - HIT_AT) * 3.0)
	_draw_glow(self, Vector2(middle, FACE_Y - 30.0), 142.0, Color(0.95, 0.42, 0.10, 0.24 * heat))
	if not still:
		_draw_embers(time, middle)
	_draw_anvil(middle)


func _draw_embers(time: float, middle: float) -> void:
	for i: int in EMBERS:
		var seed_share: float = fposmod(float(i) * 0.618, 1.0)
		var life: float = fposmod(time * (0.12 + 0.08 * seed_share) + seed_share, 1.0)
		var x: float = middle + (seed_share - 0.5) * 210.0 + sin(time * 1.3 + float(i)) * 9.0
		var y: float = lerpf(FACE_Y + 30.0, 40.0, life)
		draw_circle(Vector2(x, y), 2.3 - life * 1.0, Color(1.0, 0.58, 0.20, 0.65 * sin(PI * life)))


func _draw_anvil(middle: float) -> void:
	var at := Transform2D(0.0, Vector2(middle, FACE_Y))
	# The log it stands on.
	draw_colored_polygon(at * PackedVector2Array([Vector2(-58, 62), Vector2(58, 62), Vector2(64, 96), Vector2(-64, 96)]), Color(0.05, 0.04, 0.05))
	draw_colored_polygon(at * PackedVector2Array([Vector2(-55, 64), Vector2(55, 64), Vector2(60, 93), Vector2(-60, 93)]), Color(0.27, 0.17, 0.12))
	draw_colored_polygon(at * PackedVector2Array([Vector2(-55, 64), Vector2(-20, 64), Vector2(-24, 93), Vector2(-60, 93)]), Color(0.38, 0.25, 0.16))
	draw_colored_polygon(at * PackedVector2Array([Vector2(-59, 74), Vector2(59, 74), Vector2(60, 80), Vector2(-60, 80)]), Color(0.16, 0.16, 0.20))
	# The anvil: horn to the left, a square heel, a narrow waist, a broad foot.
	var outline := PackedVector2Array([Vector2(-122, 4), Vector2(-72, -3), Vector2(92, -3), Vector2(92, 22),
			Vector2(46, 28), Vector2(30, 42), Vector2(34, 52), Vector2(56, 58), Vector2(56, 70),
			Vector2(-56, 70), Vector2(-56, 58), Vector2(-34, 52), Vector2(-30, 42), Vector2(-46, 28), Vector2(-84, 20)])
	draw_colored_polygon(at * outline, Color(0.05, 0.05, 0.07))
	draw_colored_polygon(at * PackedVector2Array([Vector2(-115, 5), Vector2(-71, 0), Vector2(89, 0), Vector2(89, 19),
			Vector2(44, 25), Vector2(26, 42), Vector2(31, 54), Vector2(53, 60), Vector2(53, 67),
			Vector2(-53, 67), Vector2(-53, 60), Vector2(-31, 54), Vector2(-26, 42), Vector2(-44, 25), Vector2(-82, 17)]), Color(0.26, 0.28, 0.34))
	# Lit from above by the hearth: the face, the top of the foot, one flank.
	draw_colored_polygon(at * PackedVector2Array([Vector2(-115, 5), Vector2(-71, 0), Vector2(89, 0), Vector2(89, 7), Vector2(-70, 7)]), Color(0.60, 0.58, 0.60))
	draw_colored_polygon(at * PackedVector2Array([Vector2(-31, 54), Vector2(31, 54), Vector2(53, 60), Vector2(-53, 60)]), Color(0.40, 0.41, 0.47))
	draw_colored_polygon(at * PackedVector2Array([Vector2(-44, 25), Vector2(-26, 42), Vector2(-31, 54), Vector2(-14, 54), Vector2(-10, 42), Vector2(-22, 25)]), Color(0.37, 0.38, 0.44))
	draw_line(at * Vector2(-71, 0), at * Vector2(89, 0), Color(0.95, 0.72, 0.48, 0.8), 1.5, true)


# --- Over the item: the rune, its breaking, its essence ------------------------

func _draw_over() -> void:
	if _rune_source == "":
		return
	var rest := Vector2(size.x / 2.0, RUNE_Y)
	var glow: Color = RuneFrame.essence_color(_rune_source)
	if not is_striking():
		var share: float = smoothstep(0.0, 1.0, _fly_time / FLY_TIME)
		var hover: float = 0.0 if ReduceMotion.enabled() else sin(float(Time.get_ticks_msec()) / 1000.0 * 2.4) * 3.0 * share
		# A physical arc: up and over, not a straight slide.
		var at: Vector2 = _fly_from.lerp(rest, share) - Vector2(0.0, sin(PI * share) * 90.0 - hover)
		_draw_glow(_over, at, 64.0 * share, Color(glow, 0.55))
		RuneFrame.paint(_over, _rune_source, at, lerpf(30.0, RUNE_HEIGHT, share), sin(PI * share) * 0.5)
		return
	if _strike_time < HIT_AT:
		_draw_falling_rune(rest, glow)
		return
	var since_hit: float = _strike_time - HIT_AT
	if ReduceMotion.enabled():
		return
	_draw_blow(since_hit)
	if since_hit < 0.75:
		RuneFrame.paint_broken(_over, _rune_source, _item_centre(), RUNE_HEIGHT, since_hit / 0.75)
	if _strike_time < SET_AT + 0.12:
		_draw_essence(since_hit / (SET_AT - HIT_AT), glow)


func _draw_falling_rune(rest: Vector2, glow: Color) -> void:
	if ReduceMotion.enabled():
		RuneFrame.paint(_over, _rune_source, rest, RUNE_HEIGHT, 0.0, 1.0 - _strike_time / HIT_AT)
		return
	var rise: float = smoothstep(0.0, RISE_TIME, _strike_time)
	var fall: float = clampf((_strike_time - RISE_TIME) / (HIT_AT - RISE_TIME), 0.0, 1.0)
	var top: Vector2 = rest - Vector2(0.0, 22.0 * rise)
	var at: Vector2 = top.lerp(_item_centre(), fall * fall * fall)
	if fall > 0.0:
		var tail := Color(glow, 0.0)
		var head := Color(glow, 0.6 * fall)
		_over.draw_polygon(PackedVector2Array([top, at + Vector2(17.0, 0.0), at - Vector2(17.0, 0.0)]), PackedColorArray([tail, head, head]))
	_draw_glow(_over, at, 64.0 + 24.0 * rise, Color(glow, 0.55 + 0.25 * rise))
	RuneFrame.paint(_over, _rune_source, at, RUNE_HEIGHT * (1.0 + 0.18 * rise), -0.16 * rise * (1.0 - fall))


## Sparks and a ring where the rune hits.
func _draw_blow(since_hit: float) -> void:
	var centre: Vector2 = _item_centre()
	var ring: float = clampf(since_hit / 0.35, 0.0, 1.0)
	if ring < 1.0:
		_over.draw_arc(centre, 24.0 + 96.0 * (1.0 - pow(1.0 - ring, 3.0)), 0.0, TAU, 48, Color(1.0, 0.88, 0.62, 0.8 * (1.0 - ring)), 4.0 * (1.0 - ring) + 1.0, true)
	var life: float = since_hit / 0.6
	if life >= 1.0:
		return
	for i: int in SPARKS:
		var share: float = fposmod(float(i) * 0.618, 1.0)
		var heading: Vector2 = Vector2.from_angle(TAU * (float(i) + 0.4 * share) / float(SPARKS))
		var speed: float = 210.0 + 190.0 * share
		var at: Vector2 = centre + heading * speed * since_hit + Vector2(0.0, 430.0 * since_hit * since_hit)
		var tail: Vector2 = (heading * speed + Vector2(0.0, 860.0 * since_hit)) * 0.035
		_over.draw_line(at - tail, at, Color(1.0, 0.72 + 0.2 * share, 0.38, 1.0 - life), 2.2, true)


## The essence spills out of the broken frame, circles once and is drawn in.
## It keeps the rune's own colour until it is gone: the mark never takes it.
func _draw_essence(share: float, glow: Color) -> void:
	var centre: Vector2 = _item_centre()
	for i: int in MOTES:
		var own: float = fposmod(float(i) * 0.618, 1.0)
		var life: float = clampf(share * 1.12 - 0.12 * own, 0.0, 1.0)
		var reach: float = sin(PI * pow(life, 0.62)) * (58.0 + 46.0 * own)
		var turn: float = TAU * float(i) / float(MOTES) + life * life * 4.2
		var at: Vector2 = centre + Vector2.from_angle(turn) * Vector2(reach, reach * 0.72)
		var behind: Vector2 = centre + Vector2.from_angle(turn - 0.30) * Vector2(reach, reach * 0.72) * 1.05
		var alpha: float = smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.93, 1.0, life))
		_over.draw_line(behind, at, Color(glow, 0.35 * alpha), 3.0, true)
		_over.draw_circle(at, 5.5, Color(glow, 0.22 * alpha), true, -1.0, true)
		_over.draw_circle(at, 2.3, Color(glow.lerp(Color.WHITE, 0.45), alpha), true, -1.0, true)


static func _draw_glow(canvas: CanvasItem, centre: Vector2, radius: float, color: Color) -> void:
	canvas.draw_texture_rect(_glow_texture(), Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## A soft round light, white in the middle and gone at the rim.
static func _glow_texture() -> GradientTexture2D:
	if _glow == null:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.52), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = fade
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow
