class_name MerchantWagonView
extends TownBuildingView

## The travelling merchant's wagon in the Sanctuary town (travelling-merchant spec
## 2026-12-28), with him standing at the counter. It behaves like a town building
## (hover, focus, bounce) but never grows, and it is only there while he visits. A
## stall the player hasn't seen yet comes rolling in. The Diorama opens the
## MerchantPanel when it is pressed.
##
## Example:
##   var view := MerchantWagonView.new()
##   view.setup(load(MerchantWagonView.PLOT_PATH))
##   view.set_present(GMerchant.is_here())
##   view.show_in(scenery)
##   view.roll_in()

const PLOT_PATH: String = "res://assets/data/merchant/merchant_pitch.tres"
const FIGURE_ID: StringName = &"villager_merchant"
## Where he stands, from the middle of the wagon's front edge (town px).
const FIGURE_SPOT: Vector2 = Vector2(38.0, 6.0)
const FIGURE_SCALE: float = 0.75
const FIGURE_LOOK: Vector2 = Vector2(-0.35, 1.0)
const ROLL_FROM_PX: float = -200.0
const ROLL_SECONDS: float = 2.4
const ROLL_DELAY_S: float = 0.5
const JOLT_PX: float = 1.6
const JOLTS: float = 9.0

var _scenery: Hd2dScenery = null
var _figure: UnitModel3D = null
var _roll: Tween = null
## How far the wagon still has to roll (town px, 0 = on its pitch).
var _behind: float = 0.0


func _exit_tree() -> void:
	if is_instance_valid(_figure):
		_figure.queue_free()


## Shows or hides wagon and merchant.
func set_present(present: bool) -> void:
	visible = present
	if _model != null:
		_model.visible = present
	if _figure != null:
		_figure.visible = present


func show_in(scenery: Hd2dScenery) -> void:
	super(scenery)
	_scenery = scenery
	if _figure == null and UnitModel3D.has_model(FIGURE_ID):
		_figure = UnitModel3D.new()
		_figure.name = "TownMerchant"
		scenery.get_dynamic_root().add_child(_figure)
		_figure.build(FIGURE_ID, FIGURE_SCALE)
		_figure.advance(_spot(), FIGURE_LOOK, 0.0, scenery.get_z_stretch())
	set_present(visible)


func set_daylight(time: TownTimeResource) -> void:
	super(time)
	if _figure != null:
		_figure.set_base_tint(time.folk_tint)


## The wagon comes down the road to its pitch, the merchant walking beside it.
## Under Reduce Motion it simply stands there.
func roll_in() -> void:
	if _model == null or ReduceMotion.enabled():
		return
	if _roll != null:
		_roll.kill()
	_behind = ROLL_FROM_PX
	_name_label.modulate.a = 0.0
	_roll = create_tween()
	_roll.tween_interval(ROLL_DELAY_S)
	_roll.tween_property(self, "_behind", 0.0, ROLL_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_roll.tween_callback(play_reaction)
	_roll.tween_property(_name_label, "modulate:a", 1.0, 0.3)


func is_rolling() -> bool:
	return _behind != 0.0


func play_reaction() -> void:
	super()
	if _figure != null and not ReduceMotion.enabled():
		_figure.play_hop()


## The merchant beside the wagon, or null (for tests and live checks).
func get_figure() -> UnitModel3D:
	return _figure


func _process(delta: float) -> void:
	super(delta)
	if _scenery == null or not visible:
		return
	if _badge_mount != null:
		_badge_mount.modulate.a = _name_label.modulate.a  # not before he has parked
	var jolt: float = absf(sin(_behind / ROLL_FROM_PX * JOLTS * PI)) * JOLT_PX if is_rolling() else 0.0
	var foot: Vector2 = building.position + Vector2(_behind, 0.0)
	_model.position = _scenery.to_world(foot, _scenery.ground_height(building.position) + jolt)
	if _figure == null:
		return
	var spot: Vector3 = _spot()
	var moved: float = spot.x - _figure.position.x
	_figure.advance(spot, Vector2(moved / FIGURE_SCALE, 0.0), delta, _scenery.get_z_stretch())
	if not is_rolling():
		_figure.turn_toward(FIGURE_LOOK, delta, _scenery.get_z_stretch())


func _spot() -> Vector3:
	var at: Vector2 = building.position + FIGURE_SPOT
	return _scenery.to_world(at + Vector2(_behind, 0.0), _scenery.ground_height(at))
