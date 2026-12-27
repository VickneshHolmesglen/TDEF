## Map stories in the Encyclopedia (map-lore spec 2026-12-28): what opens each
## page, unread marks, older saves and the texts.
extends GdUnitTestSuite

const GAP: String = "the_gap"

var _missions: MissionSelect
var _encyclopedia: Encyclopedia
var _spy: EventBusSpy


## Neither enters the tree: the real autoloads keep the save slot and the events.
func before_test() -> void:
	_missions = auto_free(MissionSelect.new())
	_encyclopedia = auto_free(Encyclopedia.new())
	_encyclopedia.mission_select = _missions
	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.encyclopedia_entry_added)


func after_test() -> void:
	_spy.disconnect_all()


func _win(tier: int, stars: int) -> void:
	_missions.record_completion(GAP, tier, 100.0, stars)
	_encyclopedia._on_mission_completion_recorded(GAP, tier)


func test_each_page_has_its_own_deed() -> void:
	_win(1, 2)
	assert_array(_encyclopedia.get_unread()).contains_exactly(["the_gap/place"])
	_win(1, 3)
	assert_array(_encyclopedia.get_unread()).contains_exactly(["the_gap/place", "the_gap/boss"])
	_win(2, 1)
	assert_array(_encyclopedia.get_unread()).contains_exactly(["the_gap/place", "the_gap/boss", "the_gap/log"])
	assert_int(_spy.count("encyclopedia_entry_added")).is_equal(3)
	_win(2, 3)
	assert_int(_spy.count("encyclopedia_entry_added")).is_equal(3)


func test_reading_a_page_keeps_it_found_and_survives_a_save() -> void:
	_win(1, 3)
	_encyclopedia.mark_read("the_gap/place")
	var fresh: Encyclopedia = auto_free(Encyclopedia.new())
	assert_bool(fresh.restore_save_data(_encyclopedia.get_save_data())).is_true()
	assert_array(fresh.get_unread()).contains_exactly(["the_gap/boss"])
	assert_bool(fresh.is_discovered(MapLore.CATEGORY, "the_gap/place")).is_true()
	fresh.reset_to_defaults()
	assert_array(fresh.get_unread()).is_empty()


func test_an_older_save_gets_the_pages_it_has_earned_quietly() -> void:
	assert_bool(_encyclopedia.restore_save_data({"entries": []})).is_true()
	_missions.record_completion(GAP, 3, 100.0, 0)
	_encyclopedia._on_sanctuary_state_restored(0)
	assert_array(_encyclopedia.get_unread()).contains_exactly(["the_gap/place", "the_gap/log"])
	assert_int(_spy.count("encyclopedia_entry_added")).is_equal(0)


func test_every_map_has_three_written_pages_and_a_boss() -> void:
	var trophies := BossTrophies.new(GAchievements, _missions)
	assert_int(MapLore.maps().size()).is_equal(12)
	for entry: MissionEntry in MapLore.maps():
		assert_str(String(trophies.boss_of(entry.mission_id))).is_not_empty()
		for page: int in MapLore.Page.values():
			var id: String = MapLore.page_id(entry.mission_id, page)
			assert_str(MapLore.title(id)).is_not_empty().not_contains("LORE_")
			assert_str(MapLore.text(id)).is_not_empty().not_contains("LORE_")
			assert_str(MapLore.how(entry, page)).contains(entry.display_name)
