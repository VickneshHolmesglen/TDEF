class_name TownCreatureCareView
extends CreatureCareView

## CreatureCareView over a creature walking in the Sanctuary town: the same
## glove, hearts and rank words, smaller, anchored to TownCreatureRoamer's model
## (design/quick-specs/creature-care-2026-12-28.md). TownCreatureTouch keeps it
## centred on the creature.
##
## Example:
##     var care := TownCreatureCareView.new(roamer, creature_id)
##     button.add_child(care)
##     care.play_pet(&"duskfang_fox", true)

const AREA: Vector2 = Vector2(130.0, 96.0)
const TOWN_MARK_SCALE: float = 0.65
const TOWN_GLOVE_SCALE: float = 0.4
## Else the glove hides a hare or a toad.
const TOWN_GLOVE_LIFT_PX: float = 5.0

var _roamer: TownCreatureRoamer = null
var _creature_id: int = -1


func _init(roamer: TownCreatureRoamer, creature_id: int) -> void:
	super()
	_roamer = roamer
	_creature_id = creature_id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark_scale = TOWN_MARK_SCALE
	glove_scale = TOWN_GLOVE_SCALE
	glove_lift = TOWN_GLOVE_LIFT_PX
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -AREA.x * 0.5
	offset_right = AREA.x * 0.5
	offset_top = -AREA.y * 0.5
	offset_bottom = AREA.y * 0.5


func _model() -> UnitModel3D:
	return _roamer.get_model(_creature_id)


func _face(seconds: float) -> void:
	_roamer.attend(_creature_id, seconds)


func _point(share: Vector2) -> Vector2:
	return _roamer.figure_point(_creature_id, share) - position - (get_parent() as Control).position
