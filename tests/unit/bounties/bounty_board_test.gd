## The bounty board (design/quick-specs/bounty-board-2026-12-26.md): what it may
## offer, what fills a bounty, paying, swapping, and saving.
extends GdUnitTestSuite

const HUNT: int = BountyResource.Group.HUNT
const WANTED: int = BountyResource.Group.WANTED
const FEAT: int = BountyResource.Group.FEAT

var _select: MissionSelect
var _gold: SanctuaryGold
var _bag: Inventory
var _board: BountyBoard


## Not in the tree: nodes stay off the real save system and event bus.
func before_test() -> void:
	_select = auto_free(MissionSelect.new())
	_gold = auto_free(SanctuaryGold.new())
	_bag = auto_free(Inventory.new())
	_bag.reset_to_defaults()
	_board = _make_board()


func _make_board() -> BountyBoard:
	var board: BountyBoard = auto_free(BountyBoard.new())
	board.mission_select = _select
	board.sanctuary_gold = _gold
	board.inventory = _bag
	board.reset_to_defaults()
	return board


func _pin(bounty_id: StringName, progress: int = 0) -> int:
	var bounty: BountyResource = _board._catalog.find(bounty_id)
	_board._open[bounty.group] = bounty
	_board._progress[bounty.group] = progress
	return bounty.group


func _kill(monster_id: StringName, source: String = "tower") -> void:
	var event := MonsterDiedEvent.new()
	event.monster_id = monster_id
	event.kill_source = source
	_board._on_monster_died(event)


func _clear(mission_id: String, tier: int = 1) -> void:
	_select.record_completion(mission_id, tier, 60.0)


func test_bounties_catalog_is_valid_and_every_text_exists() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for bounty: BountyResource in _board._catalog.bounties:
		assert_array(bounty.validate()).is_empty()
		assert_bool(seen.has(bounty.bounty_id)).override_failure_message("twice: %s" % bounty.bounty_id).is_false()
		seen[bounty.bounty_id] = true
		for text: String in [bounty.title(), bounty.task()]:
			assert_str(text).is_not_empty().not_contains("BOUNTY_").not_contains("%")
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(bounty.material_id)
		assert_object(item).override_failure_message("no item %s" % bounty.material_id).is_not_null()
		assert_bool(item.is_unique_instance).is_false()
		if bounty.monster_ids.is_empty():
			assert_object(GGameDataRegistry.get_item_definition(bounty.icon_item_id).icon).is_not_null()


func test_bounties_on_monsters_can_be_filled_on_the_map_that_opens_them() -> void:
	for bounty: BountyResource in _board._catalog.bounties:
		var entry: MissionEntry = GGameDataRegistry.get_mission_entry(bounty.from_map)
		assert_object(entry).is_not_null()
		var waves: String = FileAccess.get_file_as_string(entry.wave_config_path)
		var found: bool = bounty.monster_ids.is_empty()
		for monster_id: StringName in bounty.monster_ids:
			assert_object(GGameDataRegistry.get_monster_resource(monster_id)).is_not_null()
			found = found or waves.contains("monster_id = &\"%s\"" % monster_id)
		assert_bool(found).override_failure_message("%s has none on %s" % [bounty.bounty_id, bounty.from_map]).is_true()


func test_bounties_new_board_shows_one_of_each_kind_from_open_maps_only() -> void:
	for attempt: int in 30:
		_board.reset_to_defaults()
		for slot: int in BountyBoard.SLOT_COUNT:
			assert_int(_board.get_bounty(slot).group).is_equal(slot)
			assert_str(_board.get_bounty(slot).from_map).is_equal("the_gap")
			assert_int(_board.get_bounty(slot).min_tier).is_equal(1)
	assert_int(_board.candidates(WANTED).size()).is_equal(1)
	_clear("the_gap")
	assert_int(_board.candidates(WANTED).size()).is_equal(2)
	assert_array(_board.candidates(FEAT)).contains([_board._catalog.find(&"the_hard_way")])


func test_bounties_hunt_counts_its_monsters_whoever_kills_them() -> void:
	var slot: int = _pin(&"goblin_raiders")
	_pin(&"three_victories")
	_kill(&"goblin_runner")
	_kill(&"goblin_mender", "hero")
	_kill(&"forest_troll_elite")
	_kill(&"goblin_runner", "wave_end")
	assert_int(_board.get_progress(slot)).is_equal(2)


func test_bounties_batch_of_deaths_counts_every_one() -> void:
	var slot: int = _pin(&"own_hand")
	var batch: Array[MonsterDiedEvent] = []
	for i: int in 25:
		var event := MonsterDiedEvent.new()
		event.kill_source = "hero" if i < 20 else "tower"
		batch.append(event)
	_board._on_monsters_died_batch(batch)
	assert_int(_board.get_progress(slot)).is_equal(20)


func test_bounties_every_feat_moves_on_its_event() -> void:
	_select._last_stars = 3
	var events: Dictionary[StringName, Callable] = {
		&"own_hand": _kill.bind(&"goblin_runner", "hero"),
		&"no_waiting": _board._on_wave_called_early.bind(1, 5.0, 1.0),
		&"chain_of_elements": _board._on_elemental_reaction.bind(&"combust", Vector2.ZERO, 1),
		&"captains_heads": _board._on_captain_slain.bind(1, &"X"),
		&"lost_supplies": _board._on_supply_cache_collected.bind(1, Vector2.ZERO, 5, 0),
		&"idols_down": _board._on_war_totem_ended.bind(Vector2.ZERO, true, 20),
		&"cut_the_ropes": _board._on_captive_freed.bind(Vector2.ZERO, &"villager_elder"),
		&"three_victories": _board._on_mission_completion_recorded.bind("the_gap", 1),
		&"not_one_through": _board._on_mission_completion_recorded.bind("the_gap", 1),
		&"the_hard_way": _board._on_mission_completion_recorded.bind("the_gap", 2),
	}
	for bounty: BountyResource in _board._catalog.bounties:
		if bounty.group == FEAT:
			assert_bool(events.has(bounty.bounty_id)).override_failure_message("untested: %s" % bounty.bounty_id).is_true()
	for id: StringName in events:
		_pin(id)
		events[id].call()
		assert_int(_board.get_progress(FEAT)).override_failure_message(String(id)).is_equal(1)
	_pin(&"idols_down")
	_board._on_war_totem_ended(Vector2.ZERO, false, 0)  # crumbled, not broken
	assert_int(_board.get_progress(FEAT)).is_equal(0)
	# A plain two-star win on Normal is neither perfect nor hard.
	_select._last_stars = 2
	for id: StringName in [&"not_one_through", &"the_hard_way"]:
		_pin(id)
		_board._on_mission_completion_recorded("the_gap", 1)
		assert_int(_board.get_progress(FEAT)).is_equal(0)


func test_bounties_finishing_is_announced_once_and_progress_stops_there() -> void:
	var slot: int = _pin(&"troll_cull", 7)
	var announced: Array[StringName] = []
	var listen: Callable = func(id: StringName) -> void: announced.append(id)
	GEventBus.bounty_completed.connect(listen)
	_kill(&"forest_troll_elite")
	_kill(&"forest_troll_elite")
	GEventBus.bounty_completed.disconnect(listen)
	assert_array(announced).is_equal([&"troll_cull"])
	assert_int(_board.get_progress(slot)).is_equal(8)
	assert_int(_board.done_count()).is_equal(1)


func test_bounties_collect_pays_once_and_pins_up_another() -> void:
	var slot: int = _pin(&"goblin_raiders", 39)
	assert_bool(_board.collect(slot)).is_false()
	_kill(&"goblin_runner")
	assert_bool(_board.collect(slot)).is_true()
	assert_int(_gold.get_balance()).is_equal(50)
	assert_int(_bag.count_by_material_id(&"goblin_fang")).is_equal(8)
	assert_str(String(_board.get_bounty(slot).bounty_id)).is_equal("troll_cull")
	assert_int(_board.get_progress(slot)).is_equal(0)
	assert_bool(_board.collect(slot)).is_false()
	assert_int(_gold.get_balance()).is_equal(50)


func test_bounties_full_bag_keeps_the_bounty_and_pays_nothing() -> void:
	var slot: int = _pin(&"goblin_raiders", 40)
	var filler: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	for i: int in _bag.get_slot_count():
		_bag.add_unique_item(filler)
	assert_bool(_board.collect(slot)).is_false()
	assert_int(_gold.get_balance()).is_equal(0)
	assert_bool(_board.is_done(slot)).is_true()


func test_bounties_one_swap_per_mission_and_never_a_finished_or_only_one() -> void:
	var hunt: int = _pin(&"goblin_raiders", 12)
	assert_bool(_board.swap(WANTED)).is_false()  # The Gap has one boss
	assert_bool(_board.is_swap_ready()).is_true()
	assert_bool(_board.swap(hunt)).is_true()
	assert_str(String(_board.get_bounty(hunt).bounty_id)).is_equal("troll_cull")
	assert_int(_board.get_progress(hunt)).is_equal(0)
	assert_bool(_board.swap(hunt)).is_false()
	_board._on_mission_phase_changed("WAVE_ACTIVE", "DEFEAT", 0.0)
	assert_bool(_board.is_swap_ready()).is_true()
	_pin(&"goblin_raiders", 40)
	assert_bool(_board.swap(hunt)).is_false()


func test_bounties_save_round_trip_keeps_bounties_progress_and_swap() -> void:
	_pin(&"rift_pack", 5)
	_pin(&"wanted_pyrewing")
	_pin(&"lost_supplies", 4)
	_board._swap_ready = false
	var other: BountyBoard = _make_board()
	assert_bool(other.restore_save_data(bytes_to_var(var_to_bytes(_board.get_save_data())))).is_true()
	for slot: int in BountyBoard.SLOT_COUNT:
		assert_object(other.get_bounty(slot)).is_same(_board.get_bounty(slot))
		assert_int(other.get_progress(slot)).is_equal(_board.get_progress(slot))
	assert_bool(other.is_swap_ready()).is_false()


func test_bounties_restore_replaces_a_retired_bounty_and_rejects_junk() -> void:
	var data: Dictionary = _board.get_save_data()
	data["slots"][HUNT] = {"id": "no_such_bounty", "progress": 3}
	data["slots"][FEAT] = {"id": "own_hand", "progress": 9999}
	assert_bool(_board.restore_save_data(data)).is_true()
	assert_int(_board.get_bounty(HUNT).group).is_equal(HUNT)
	assert_int(_board.get_progress(HUNT)).is_equal(0)
	assert_int(_board.get_progress(FEAT)).is_equal(40)
	for junk: Dictionary in [{"slots": []}, {"slots": [1, 2, 3], "swap_ready": true}, {"slots": data["slots"]}]:
		assert_bool(_board.restore_save_data(junk)).is_false()
