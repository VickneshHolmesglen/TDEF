class_name BlueprintReveal
extends Control

## The blueprint a boss gives up when it is beaten for the first time
## (boss-blueprints spec 2026-12-27): as the boss's chest bursts open, a blue
## drawing unrolls at the top of the screen with the new tower turning on it, its
## name and what it does. Listens for boss_blueprint_won itself; one at a time,
## a second one waits its turn. The victory panel waits for seconds_left().
## Reduce Motion: the drawing is simply there and the tower stands still.
## Example: add_child(BlueprintReveal.new())

const GROUP_NAME: StringName = &"blueprint_reveal"
const CARD_SIZE: Vector2 = Vector2(300.0, 296.0)
const TOP_SHARE: float = 0.1
const PICTURE_PX: int = 176
## Just after the lid flies open.
const SHOW_AT: float = BossLootChest.OPEN_AT + 0.25
const UNROLL_SECONDS: float = 0.35
const HOLD_SECONDS: float = 3.8
const LEAVE_SECONDS: float = 0.3
const TURN_SECONDS: float = 5.0
const PAPER: Color = Color(0.13, 0.29, 0.52, 0.97)
const PAPER_EDGE: Color = Color(0.86, 0.93, 1.0)
const LINES: Color = Color(0.72, 0.86, 1.0, 0.16)
const GOLD: Color = Color(1.0, 0.86, 0.42)
const GRID_PX: float = 19.0

var _waiting: Array[StringName] = []
var _card: Control = null
var _time: float = 0.0


## Seconds until the victory panel may cover the card (0 with none on show).
static func seconds_left(tree: SceneTree) -> float:
	var left: float = 0.0
	for node: Node in tree.get_nodes_in_group(GROUP_NAME):
		var reveal := node as BlueprintReveal
		if reveal != null and not reveal._waiting.is_empty():
			left += _total() * reveal._waiting.size() - reveal._time
	return left


static func _total() -> float:
	return SHOW_AT + UNROLL_SECONDS + HOLD_SECONDS + LEAVE_SECONDS


## The card on screen, or null.
func get_card() -> Control:
	return _card


func _ready() -> void:
	name = "BlueprintReveal"
	add_to_group(GROUP_NAME)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GEventBus.boss_blueprint_won.connect(_on_boss_blueprint_won)
	GEventBus.mission_launched.connect(_clear.unbind(3))
	set_process(false)


func _on_boss_blueprint_won(tower_id: StringName) -> void:
	_waiting.append(tower_id)
	set_process(true)


func _clear() -> void:
	_waiting.clear()
	_time = 0.0
	if _card != null:
		_card.queue_free()
		_card = null
	set_process(false)


func _process(delta: float) -> void:
	_time += delta
	if _time < SHOW_AT:
		return
	if _card == null:
		_card = _build_card(GGameDataRegistry.get_tower_blueprint(_waiting[0]))
		add_child(_card)
	if _time >= _total():
		var rest: Array[StringName] = _waiting.slice(1)
		_clear()
		for tower_id: StringName in rest:
			_on_boss_blueprint_won(tower_id)
		return
	_pose()


## Unrolls sideways, stands, then slips away upwards.
func _pose() -> void:
	var unroll: float = clampf((_time - SHOW_AT) / UNROLL_SECONDS, 0.0, 1.0)
	var leave: float = clampf((_time - (_total() - LEAVE_SECONDS)) / LEAVE_SECONDS, 0.0, 1.0)
	_card.position = Vector2((size.x - CARD_SIZE.x) * 0.5, size.y * TOP_SHARE)
	_card.modulate.a = 1.0 - leave
	if ReduceMotion.enabled():
		return
	_card.scale = Vector2(maxf(0.04, _overshoot(unroll)), 1.0)
	_card.position.y -= 40.0 * leave


## 0 to 1 with a small bounce past the end.
static func _overshoot(t: float) -> float:
	var back: float = t - 1.0
	return 1.0 + 2.2 * back * back * back + 1.2 * back * back


func _build_card(blueprint: TowerBlueprintData) -> Control:
	var card := Control.new()
	card.name = "BlueprintCard"
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(_draw_paper.bind(card))
	card.add_child(_line(tr("BLUEPRINT_REVEAL_TITLE"), 14.0, 17, GOLD))
	card.add_child(_line(blueprint.display_name, 210.0, 23, Color.WHITE))
	card.add_child(_line(blueprint.weapon.rule_summary(), 243.0, 13, PAPER_EDGE))
	var view: TowerViewport3D = TowerViewport3D.for_blueprint(blueprint, PICTURE_PX)
	if view != null:
		var holder := SubViewportContainer.new()
		holder.name = "Picture"
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		holder.position = Vector2((CARD_SIZE.x - PICTURE_PX) * 0.5, 35.0)
		view.msaa_3d = Viewport.MSAA_4X
		holder.add_child(view)
		card.add_child(holder)
		holder.ready.connect(func() -> void:  # framing needs the model in the tree
				view.show_blueprint(blueprint)
				if not ReduceMotion.enabled():
					holder.create_tween().set_loops().tween_property(view.turntable, "rotation:y", TAU, TURN_SECONDS).from(0.0))
	return card


func _line(text: String, y: float, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # before the size, or the text sets it
	label.text = text
	label.position = Vector2(18.0, y)
	label.size = Vector2(CARD_SIZE.x - 36.0, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## Blue drafting paper: a grid, a double border and a curl at both ends.
func _draw_paper(card: Control) -> void:
	card.draw_rect(Rect2(Vector2(5.0, 7.0), CARD_SIZE), Color(0.0, 0.0, 0.0, 0.35))
	card.draw_rect(Rect2(Vector2.ZERO, CARD_SIZE), PAPER)
	var x: float = GRID_PX
	while x < CARD_SIZE.x:
		card.draw_line(Vector2(x, 0.0), Vector2(x, CARD_SIZE.y), LINES, 1.0)
		x += GRID_PX
	var y: float = GRID_PX
	while y < CARD_SIZE.y:
		card.draw_line(Vector2(0.0, y), Vector2(CARD_SIZE.x, y), LINES, 1.0)
		y += GRID_PX
	card.draw_rect(Rect2(Vector2.ONE * 7.0, CARD_SIZE - Vector2.ONE * 14.0), Color(PAPER_EDGE, 0.75), false, 1.5)
	card.draw_arc(Vector2(CARD_SIZE.x * 0.5, 123.0), 80.0, 0.0, TAU, 48, Color(PAPER_EDGE, 0.3), 1.2, true)
	for end: float in [-5.0, CARD_SIZE.x - 5.0]:
		card.draw_rect(Rect2(end, -4.0, 10.0, CARD_SIZE.y + 8.0), PAPER.lightened(0.28))
		card.draw_rect(Rect2(end + 6.0, -4.0, 4.0, CARD_SIZE.y + 8.0), PAPER.darkened(0.25))
