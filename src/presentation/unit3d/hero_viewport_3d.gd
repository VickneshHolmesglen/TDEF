class_name HeroViewport3D
extends UnitViewport3D

## The hero's 3D model wearing whatever GInventory has equipped, on a slow
## turntable: the hero figure in the Inventory paperdoll. It re-dresses itself
## on every equipment change.
##
## Example:
##     var view := HeroViewport3D.new()
##     container.add_child(view)   # a SubViewportContainer with stretch = true
##     view.show_hero()


func _ready() -> void:
	if not GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed):
		GEventBus.equipment_slot_changed.connect(_on_equipment_slot_changed)


func _exit_tree() -> void:
	if GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed):
		GEventBus.equipment_slot_changed.disconnect(_on_equipment_slot_changed)


## Builds the hero model dressed in the equipped gear and frames it. Returns
## null when the hero has no 3D model file.
func show_hero() -> UnitModel3D:
	var shown: UnitModel3D = show_model(Hero.MODEL_ID, Hero.model_gear_ids())
	if shown != null:
		shown.name = "HeroModel3D"
	return shown


## Re-dresses the shown model in the currently equipped gear.
func refresh_gear() -> void:
	if model != null:
		model.set_attachments(Hero.model_gear_ids())


func _on_equipment_slot_changed(_slot: String, _new_item_id: String, _previous_item_id: String) -> void:
	refresh_gear()
