class_name TowerSkinCatalog
extends Resource

## Every tower look, easiest first, and what mastery points are earned for
## (tower-looks spec 2026-12-28). Read from
## assets/data/tower_skins/tower_skin_catalog.tres.

@export var skins: Array[TowerSkinResource] = []
## Points for one of a tower's kills.
@export var points_per_kill: int = 1
## Points for each one built that still stands when a wave begins.
@export var points_per_build: int = 5
## The same for Support towers, which win no kills.
@export var points_per_support_build: int = 20


## The look called `skin_id`, or null.
func find(skin_id: StringName) -> TowerSkinResource:
	for skin: TowerSkinResource in skins:
		if skin.skin_id == skin_id:
			return skin
	return null


## Problems with the data, empty when it is fine.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var last: int = 0
	for skin: TowerSkinResource in skins:
		errors.append_array(skin.validate())
		if skin.mastery <= last:
			errors.append("%s: must ask for more mastery than the look before it" % skin.skin_id)
		last = skin.mastery
	return errors
