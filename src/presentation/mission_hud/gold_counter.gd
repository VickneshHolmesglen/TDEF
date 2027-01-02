class_name GoldCounter
extends Node

## Makes a gold readout react to income: the number rolls up to the new balance
## while the coin beside it hops twice. Spending shows at once, so the readout
## never promises gold that is already gone.
##
## Only the picture lags behind; what the player can afford is always decided by
## GMissionEconomy. It ignores game speed, hit stop and pause. ReduceMotion shows
## every balance at once, without the hop.
##
## Example:
##   var counter := GoldCounter.new()
##   counter.bind(gold_label, gold_icon)
##   gold_label.add_child(counter)
##   counter.show_balance(140)

const ROLL_SECONDS: float = 0.6
const HOPS: float = 2.0
## Height of the first hop in pixels, and how much the coin grows in it.
const HOP_HEIGHT: float = 5.0
const HOP_GROWTH: float = 0.35

## The number ticks at most this often while it rolls.
const TICK_MIN_GAP_MSEC: int = 90

var _last_tick_msec: int = -TICK_MIN_GAP_MSEC
var _label: Label
var _icon: Control
var _balance: int = 0
var _roll_from: int = 0
var _shown: int = 0
var _tween: Tween
## Where the row puts the coin when it is at rest.
var _icon_home: Vector2 = Vector2.ZERO
## 0..1 through the current roll; 1 is at rest.
var progress: float = 1.0:
	set(value):
		progress = value
		_pose()


func _init() -> void:
	name = "GoldCounter"
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sets the label to write to and the coin to bounce (null for none).
func bind(label: Label, icon: Control) -> void:
	_label = label
	_icon = icon
	if _icon == null:
		return
	_icon_home = _icon.position
	var row := _icon.get_parent() as Container
	if row != null:
		# A container puts its children back at scale 1 each time the number changes width.
		row.sort_children.connect(_on_row_sorted)


## Shows a new balance: rolls up to a higher one, jumps to a lower one.
func show_balance(balance: int) -> void:
	var gained: bool = balance > _balance
	_balance = balance
	if _tween != null:
		_tween.kill()
	if not gained or ReduceMotion.enabled() or not is_inside_tree():
		progress = 1.0
		return
	_roll_from = _shown
	progress = 0.0
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "progress", 1.0, ROLL_SECONDS)


## The number to show at `at` (0..1) of a roll: fast at first, slow at the end.
static func value_at(from: int, to: int, at: float) -> int:
	return roundi(lerpf(from, to, 1.0 - pow(1.0 - clampf(at, 0.0, 1.0), 3.0)))


## How high the coin is at `at` (0..1): 0 on the ground, about 1 at the first peak.
static func hop(at: float) -> float:
	if at <= 0.0 or at >= 1.0:
		return 0.0
	return absf(sin(at * PI * HOPS)) * (1.0 - at) / (1.0 - 0.5 / HOPS)


func _on_row_sorted() -> void:
	_icon_home = _icon.position
	_pose()


func _pose() -> void:
	var before: int = _shown
	_shown = value_at(_roll_from, _balance, progress)
	if _shown > before and progress < 1.0 and Time.get_ticks_msec() - _last_tick_msec >= TICK_MIN_GAP_MSEC:
		_last_tick_msec = Time.get_ticks_msec()
		GEventBus.cue_requested.emit(&"gold_tick")
	_label.text = str(_shown)
	if _icon == null:
		return
	var height: float = hop(progress)
	_icon.pivot_offset = _icon.size * 0.5
	_icon.position = _icon_home + Vector2.UP * HOP_HEIGHT * height
	_icon.scale = Vector2.ONE * (1.0 + HOP_GROWTH * height)
