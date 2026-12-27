class_name TowerSkins
extends Node

## Tower looks (tower-looks spec 2026-12-28). Every tower has a mastery of its
## own, read from the lifetime kills and builds Achievements keeps, so an older
## save has earned its looks already. Each mark along it opens a look, for that
## tower only; which one it wears is picked in the Hall of Deeds.
##
## Autoload GTowerSkins (save key "tower_skins"): only the picks are saved.
## Not the GDD's proximity-based TowerMastery, which no scene runs.
##
## Usage:
## [codeblock]
## GTowerSkins.mastery(&"archer")                  # points
## GTowerSkins.wear(&"archer", &"mossgrown")       # false while it is not earned
## GTowerSkins.worn(&"archer")                     # TowerSkinResource, or null
## [/codeblock]

const CATALOG_PATH: String = "res://assets/data/tower_skins/tower_skin_catalog.tres"
const RESTORE_ORDER: int = 41
const SUPPORT_ARCHETYPE: String = "support"

## Defaults to the autoload; tests inject their own.
var achievements: Achievements = null

var _catalog: TowerSkinCatalog = preload(CATALOG_PATH)
## Skin id per blueprint id; a tower in its own colours is not in it.
var _worn: Dictionary[StringName, StringName] = {}


func _ready() -> void:
	if achievements == null:
		achievements = GAchievements
	for error: String in _catalog.validate():
		push_error("[TowerSkins] %s" % error)
	achievements.tally_counted.connect(_on_tally_counted)
	GSavePersistence.register(self, RESTORE_ORDER)


func _exit_tree() -> void:
	GSavePersistence.unregister(self)


func get_catalog() -> TowerSkinCatalog:
	return _catalog


## The tower's mastery points.
func mastery(blueprint_id: StringName) -> int:
	return achievements.get_tally(Achievements.TOWER_KILLS, blueprint_id) * _catalog.points_per_kill \
			+ achievements.get_tally(Achievements.TOWER_BUILDS, blueprint_id) * build_points(blueprint_id)


## Points for building this tower once.
func build_points(blueprint_id: StringName) -> int:
	var blueprint: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(blueprint_id)
	var helps_only: bool = blueprint != null and blueprint.foundation.archetype == SUPPORT_ARCHETYPE
	return _catalog.points_per_support_build if helps_only else _catalog.points_per_build


func is_earned(blueprint_id: StringName, skin: TowerSkinResource) -> bool:
	return mastery(blueprint_id) >= skin.mastery


## How many looks this tower has earned.
func earned_count(blueprint_id: StringName) -> int:
	var points: int = mastery(blueprint_id)
	return _catalog.skins.filter(func(skin: TowerSkinResource) -> bool: return points >= skin.mastery).size()


## The look the tower wears, or null for its own colours.
func worn(blueprint_id: StringName) -> TowerSkinResource:
	var skin: TowerSkinResource = _catalog.find(_worn.get(blueprint_id, &""))
	return skin if skin != null and is_earned(blueprint_id, skin) else null


## Puts a look on the tower, &"" for its own colours. False while it is not earned.
func wear(blueprint_id: StringName, skin_id: StringName) -> bool:
	if skin_id == &"":
		_worn.erase(blueprint_id)
		return true
	var skin: TowerSkinResource = _catalog.find(skin_id)
	if skin == null or not is_earned(blueprint_id, skin):
		return false
	_worn[blueprint_id] = skin_id
	return true


## The line for a look just earned. Example: "Archer Tower: Mossgrown"
func earned_line(blueprint_id: StringName, skin_id: StringName) -> String:
	var blueprint: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(blueprint_id)
	return tr("ACHV_MEDAL_LINE") % [blueprint.display_name if blueprint != null else String(blueprint_id),
			_catalog.find(skin_id).title()]


## Announces every look this kill or build has just opened.
func _on_tally_counted(tally: StringName, id: StringName) -> void:
	var gained: int = 0
	if tally == Achievements.TOWER_KILLS:
		gained = _catalog.points_per_kill
	elif tally == Achievements.TOWER_BUILDS:
		gained = build_points(id)
	var points: int = mastery(id) if gained > 0 else 0
	for skin: TowerSkinResource in _catalog.skins:
		if points >= skin.mastery and points - gained < skin.mastery:
			GEventBus.tower_skin_earned.emit(id, skin.skin_id)


func get_save_key() -> String:
	return "tower_skins"


func get_save_data() -> Dictionary:
	var plain: Dictionary = {}
	for id: StringName in _worn:
		plain[String(id)] = String(_worn[id])
	return {"worn": plain}


## False on malformed data so SavePersistence falls back to reset_to_defaults().
func restore_save_data(data: Dictionary) -> bool:
	if not (data.get("worn") is Dictionary):
		return false
	var restored: Dictionary[StringName, StringName] = {}
	for id: Variant in data["worn"]:
		if not (id is String) or not (data["worn"][id] is String):
			return false
		restored[StringName(id)] = StringName(data["worn"][id])
	_worn = restored
	return true


func reset_to_defaults() -> void:
	_worn.clear()
