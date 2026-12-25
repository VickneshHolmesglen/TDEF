class_name BountyBoardView
extends TownBuildingView

## The bounty board standing in the Sanctuary town (bounty-board spec
## 2026-12-26). It behaves like a town building (hover, focus, bounce) but never
## grows; a gold badge over its roof counts the finished bounties waiting to be
## collected. The Diorama opens the BountyPanel when it is pressed.
##
## Example:
##   var view := BountyBoardView.new()
##   view.setup(load(BountyBoardView.PLOT_PATH))
##   view.set_waiting(GBountyBoard.done_count())

const PLOT_PATH: String = "res://assets/data/bounties/bounty_board_plot.tres"
const BADGE_RADIUS: float = 13.0
const BADGE_BOB_PX: float = 4.0
const BADGE_BOB_SECONDS: float = 0.7

var _badge: Label = null


func setup(res: SanctuaryBuildingResource) -> void:
	super.setup(res)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_badge = Label.new()
	_badge.name = "Badge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.size = Vector2.ONE * BADGE_RADIUS * 2.0
	_badge.position = Vector2(size.x * 0.5 - BADGE_RADIUS, -BADGE_RADIUS * 2.2)
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.add_theme_font_size_override("font_size", 15)
	_badge.add_theme_color_override("font_color", Color(0.22, 0.13, 0.05))
	var coin := StyleBoxFlat.new()
	coin.bg_color = Color(1.0, 0.8, 0.32)
	coin.border_color = Color(0.45, 0.27, 0.1)
	coin.set_border_width_all(2)
	coin.set_corner_radius_all(int(BADGE_RADIUS))
	_badge.add_theme_stylebox_override("normal", coin)
	_badge.visible = false
	add_child(_badge)
	if not ReduceMotion.enabled():
		var bob: Tween = _badge.create_tween().set_loops()
		bob.tween_property(_badge, "position:y", _badge.position.y - BADGE_BOB_PX, BADGE_BOB_SECONDS).set_trans(Tween.TRANS_SINE)
		bob.tween_property(_badge, "position:y", _badge.position.y, BADGE_BOB_SECONDS).set_trans(Tween.TRANS_SINE)


## Shows how many finished bounties wait; no badge for none.
func set_waiting(count: int) -> void:
	_badge.visible = count > 0
	_badge.text = str(count)


## The badge's number, 0 while it is hidden.
func get_waiting() -> int:
	return int(_badge.text) if _badge.visible else 0
