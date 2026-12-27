## Tower looks (design/quick-specs/tower-looks-2026-12-28.md): what mastery is
## made of, earning and wearing a look, the announcement, and saving.
extends GdUnitTestSuite

const ARCHER: StringName = &"archer"

var _achv: Achievements
var _skins: TowerSkins
var _earned: Array[String] = []


## Not in the tree: nodes stay off the real save system and event bus.
func before_test() -> void:
	_achv = auto_free(Achievements.new())
	_skins = auto_free(TowerSkins.new())
	_skins.achievements = _achv
	_achv.tally_counted.connect(_skins._on_tally_counted)
	_earned.clear()
	GEventBus.tower_skin_earned.connect(_on_earned)


func after_test() -> void:
	GEventBus.tower_skin_earned.disconnect(_on_earned)


func _on_earned(blueprint_id: StringName, skin_id: StringName) -> void:
	_earned.append("%s %s" % [blueprint_id, skin_id])


func _set_kills(blueprint_id: StringName, kills: int) -> void:
	_achv._set_total(Achievements._tally_key(Achievements.TOWER_KILLS, blueprint_id), kills)


func _support_id() -> StringName:
	for blueprint: TowerBlueprintData in GGameDataRegistry.get_all_tower_blueprints().values():
		if blueprint.foundation.archetype == TowerSkins.SUPPORT_ARCHETYPE:
			return blueprint.tower_id
	return &""


func test_tower_skins_catalog_is_valid_and_every_name_exists() -> void:
	var catalog: TowerSkinCatalog = _skins.get_catalog()
	assert_array(Array(catalog.validate())).is_empty()
	assert_int(catalog.skins.size()).is_equal(3)
	for skin: TowerSkinResource in catalog.skins:
		assert_str(skin.title()).is_not_equal("TOWER_SKIN_%s" % String(skin.skin_id).to_upper())


func test_tower_skins_catalog_refuses_marks_that_do_not_rise() -> void:
	var catalog: TowerSkinCatalog = _skins.get_catalog().duplicate(true)
	catalog.skins.reverse()
	assert_array(Array(catalog.validate())).is_not_empty()


func test_tower_skins_mastery_counts_kills_and_builds_and_support_builds_more() -> void:
	var support: StringName = _support_id()
	_set_kills(ARCHER, 7)
	_achv._count_tally(Achievements.TOWER_BUILDS, ARCHER)
	_achv._count_tally(Achievements.TOWER_BUILDS, support)
	assert_int(_skins.mastery(ARCHER)).is_equal(12)
	assert_int(_skins.mastery(support)).is_equal(20)
	assert_int(_skins.mastery(&"no_such_tower")).is_equal(0)


func test_tower_skins_only_an_earned_look_can_be_worn() -> void:
	_set_kills(ARCHER, 99)
	assert_bool(_skins.wear(ARCHER, &"mossgrown")).is_false()
	assert_object(_skins.worn(ARCHER)).is_null()
	_set_kills(ARCHER, 100)
	assert_bool(_skins.wear(ARCHER, &"mossgrown")).is_true()
	assert_bool(_skins.wear(ARCHER, &"no_such_look")).is_false()
	assert_str(_skins.worn(ARCHER).skin_id).is_equal("mossgrown")
	assert_object(_skins.worn(&"siege_cannon")).is_null()  # each tower earns its own
	assert_bool(_skins.wear(ARCHER, &"")).is_true()
	assert_object(_skins.worn(ARCHER)).is_null()


func test_tower_skins_a_look_is_announced_once_when_its_mark_is_passed() -> void:
	_set_kills(ARCHER, 98)
	_achv._count_tally(Achievements.TOWER_KILLS, ARCHER)
	assert_array(_earned).is_empty()
	_achv._count_tally(Achievements.TOWER_BUILDS, ARCHER)  # 99 -> 104, over the mark
	_achv._count_tally(Achievements.TOWER_KILLS, ARCHER)
	_achv._count_tally(Achievements.FOE_KILLS, ARCHER)  # another tally is no mastery
	assert_array(_earned).contains_exactly(["archer mossgrown"])


func test_tower_skins_autoload_hears_the_achievements_autoload() -> void:
	assert_bool(GAchievements.tally_counted.is_connected(GTowerSkins._on_tally_counted)).is_true()


func test_tower_skins_save_round_trips_and_malformed_data_is_refused() -> void:
	_set_kills(ARCHER, 400)
	_skins.wear(ARCHER, &"snowbound")
	var data: Dictionary = _skins.get_save_data()
	_skins.reset_to_defaults()
	assert_object(_skins.worn(ARCHER)).is_null()
	assert_bool(_skins.restore_save_data(data)).is_true()
	assert_str(_skins.worn(ARCHER).skin_id).is_equal("snowbound")
	for bad: Dictionary in [{}, {"worn": 3}, {"worn": {"archer": 1}}]:
		assert_bool(_skins.restore_save_data(bad)).is_false()
	assert_str(_skins.worn(ARCHER).skin_id).is_equal("snowbound")
	assert_bool(_skins.restore_save_data({"worn": {"archer": "retired_look"}})).is_true()
	assert_object(_skins.worn(ARCHER)).is_null()
