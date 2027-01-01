extends GdUnitTestSuite
## Daily twists (design/quick-specs/daily-twists-2026-12-24.md): the rules a
## Daily Challenge plays under, and what towers and gold make of them.


func test_run_twists_totals_sum_the_twists_and_ignore_other_modifiers() -> void:
	var twists: RunTwists = RunTwists.load_default()
	var modifiers := PackedStringArray(["endless", "stampede", "heavy_shot"])
	assert_array(twists.ids_in(modifiers)).contains_exactly([&"stampede", &"heavy_shot"])
	assert_float(twists.total(modifiers, &"monster_speed")).is_equal_approx(0.3, 0.001)
	assert_float(twists.total(modifiers, &"tower_damage")).is_equal_approx(0.6, 0.001)
	assert_float(twists.total(PackedStringArray(), &"tower_damage")).is_equal(0.0)


func test_run_twists_descriptions_state_every_number_in_the_data() -> void:
	var twists: RunTwists = RunTwists.load_default()
	for group: Dictionary[StringName, Dictionary] in [twists.monster, twists.defence, twists.difficulty, twists.dare, twists.great_dare]:
		for id: StringName in group:
			var text: String = tr(RunTwists.desc_key(id))
			assert_str(tr(RunTwists.name_key(id))).is_not_equal(RunTwists.name_key(id))
			for effect: StringName in group[id]:
				var value: float = absf(group[id][effect])
				var shown: String = str(roundi(value)) if effect in [&"kill_gold", &"tower_range", &"monster_bond_cells"] else "%d%%" % roundi(value * 100.0)
				assert_str(text).contains(shown)


func test_run_twists_reach_towers_and_gold_and_end_with_the_next_mission() -> void:
	# Arrange
	var boons: MissionBoons = auto_free(MissionBoons.new())
	add_child(boons)
	# Act + Assert: twists add to boons
	boons._on_mission_launched("the_gap", PackedStringArray(["stampede", "heavy_shot"]), 1)
	boons.grant(&"sharpened_steel")
	assert_float(boons.damage_mult()).is_equal_approx(1.72, 0.001)
	assert_float(boons.attack_speed_mult()).is_equal_approx(0.75, 0.001)
	assert_array(boons.get_twists()).contains_exactly([&"stampede", &"heavy_shot"])
	boons._on_mission_launched("the_gap", PackedStringArray(["blood_money"]), 1)
	assert_int(boons.kill_gold()).is_equal(1)
	boons._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_float(boons.attack_speed_mult()).is_equal(1.0)
	assert_array(boons.get_twists()).is_empty()
