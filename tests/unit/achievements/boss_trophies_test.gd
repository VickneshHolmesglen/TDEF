## Which bosses have a statue and of what metal (design/quick-specs/
## trophy-court-2026-12-27.md).
extends GdUnitTestSuite

const WARLORD: StringName = &"goblin_warlord_boss"

var _select: MissionSelect
var _achv: Achievements
var _trophies: BossTrophies


## Not in the tree: nodes stay off the real save system and event bus.
func before_test() -> void:
	_select = auto_free(MissionSelect.new())
	_achv = auto_free(Achievements.new())
	_achv.mission_select = _select
	_achv.sanctuary_gold = auto_free(SanctuaryGold.new())
	_achv.encyclopedia = auto_free(Encyclopedia.new())
	_achv.defense_building = auto_free(DefenseBuilding.new())
	_trophies = BossTrophies.new(_achv, _select)


func _beat(boss: StringName, times: int = 1) -> void:
	for i: int in times:
		var event := MonsterDiedEvent.new()
		event.monster_id = boss
		event.kill_source = "tower"
		event.tier = Achievements.BOSS_TIER
		_achv._on_monster_died(event)


func test_trophies_every_boss_in_the_game_has_a_plinth_and_a_model() -> void:
	var bosses: Array[StringName] = _trophies.bosses()
	for boss: StringName in bosses:
		assert_bool(UnitModel3D.has_model(boss)).override_failure_message("no model: %s" % boss).is_true()
	for file: String in ResourceLoader.list_directory("res://assets/data/monsters"):
		var monster := load("res://assets/data/monsters/" + file) as MonsterResource
		if monster != null and monster.tier == Achievements.BOSS_TIER:
			assert_array(bosses).contains([monster.monster_id])


func test_trophies_metal_follows_defeats() -> void:
	assert_int(_trophies.metal(WARLORD)).is_equal(0)
	var seen: Array[int] = []
	for i: int in 8:
		_beat(WARLORD)
		seen.append(_trophies.metal(WARLORD))
	assert_array(seen).is_equal([1, 1, 2, 2, 2, 2, 2, 3])
	assert_int(_trophies.metal(&"cairn_ogre_boss")).is_equal(0)


func test_trophies_fresh_until_shown_and_again_with_a_better_metal() -> void:
	_beat(WARLORD)
	assert_array(_trophies.fresh()).is_equal([WARLORD])
	_trophies.mark_shown(WARLORD)
	assert_array(_trophies.fresh()).is_empty()
	_beat(WARLORD, 2)
	assert_array(_trophies.fresh()).is_equal([WARLORD])


func test_trophies_map_cleared_before_defeats_were_counted_gives_bronze() -> void:
	_select.record_completion("the_foothills", 2, 60.0)
	assert_int(_trophies.metal(&"cairn_ogre_boss")).is_equal(1)
	assert_int(_trophies.metal(WARLORD)).is_equal(0)


func test_trophies_shown_survives_saving() -> void:
	_beat(WARLORD, 3)
	_trophies.mark_shown(WARLORD)
	var data: Dictionary = _achv.get_save_data()
	_achv.reset_to_defaults()
	assert_int(_trophies.shown(WARLORD)).is_equal(0)
	assert_bool(_achv.restore_save_data(data)).is_true()
	assert_int(_trophies.shown(WARLORD)).is_equal(2)
	assert_array(_trophies.fresh()).is_empty()


func test_trophies_info_names_boss_or_only_its_map() -> void:
	assert_str(_trophies.info(WARLORD)).contains("The Gap").not_contains("Warlord")
	_beat(WARLORD, 2)
	assert_str(_trophies.info(WARLORD)).contains("Goblin Warlord").contains("2").contains("3")
	_beat(WARLORD, 6)
	assert_str(_trophies.info(WARLORD)).contains("Gold").contains("8")
