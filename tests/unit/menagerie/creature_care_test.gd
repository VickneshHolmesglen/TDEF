## Feeding, petting and bond (design/quick-specs/creature-care-2026-12-28.md).
extends GdUnitTestSuite

var _menagerie: Menagerie


func before_test() -> void:
	_menagerie = auto_free(Menagerie.new())


func _creature(state: CreatureInstance.CreatureState = CreatureInstance.CreatureState.HABITAT) -> CreatureInstance:
	var creature := CreatureInstance.new()
	creature.creature_id = _menagerie._next_creature_id
	_menagerie._next_creature_id += 1
	creature.species = &"duskfang_fox"
	creature.state = state
	creature.happiness = 50.0
	_menagerie._creatures.append(creature)
	return creature


func _other_treat(creature: CreatureInstance) -> StringName:
	for treat: StringName in Menagerie.CARE.treats:
		if treat != Menagerie.favourite_treat(creature):
			return treat
	return &""


func test_creature_care_favourite_after_another_treat_earns_only_the_difference() -> void:
	var creature: CreatureInstance = _creature()

	assert_bool(_menagerie.feed_creature(creature.creature_id, _other_treat(creature))).is_true()
	assert_int(creature.bond).is_equal(1)
	assert_bool(creature.favourite_known).is_false()
	_menagerie.feed_creature(creature.creature_id, Menagerie.favourite_treat(creature))
	_menagerie.feed_creature(creature.creature_id, Menagerie.favourite_treat(creature))

	assert_int(creature.bond).is_equal(2)
	assert_bool(creature.favourite_known).is_true()
	assert_float(creature.happiness).is_equal(100.0)  # every treat still tends


func test_creature_care_bond_is_earned_again_after_a_mission_starts() -> void:
	var creature: CreatureInstance = _creature()
	for i: int in 2:
		_menagerie.pet_creature(creature.creature_id)
		_menagerie.feed_creature(creature.creature_id, Menagerie.favourite_treat(creature))
	assert_int(creature.bond).is_equal(3)
	assert_bool(Menagerie.is_content(creature)).is_true()

	_menagerie._on_mission_launched("the_gap", PackedStringArray(), 1)

	assert_bool(Menagerie.is_content(creature)).is_false()
	_menagerie.pet_creature(creature.creature_id)
	assert_int(creature.bond).is_equal(4)


func test_creature_care_rejects_creatures_away_from_the_habitat_and_unknown_treats() -> void:
	var away: CreatureInstance = _creature(CreatureInstance.CreatureState.RESERVE)
	var home: CreatureInstance = _creature()

	assert_bool(_menagerie.feed_creature(away.creature_id, &"berries")).is_false()
	assert_bool(_menagerie.pet_creature(away.creature_id)).is_false()
	assert_bool(_menagerie.feed_creature(home.creature_id, &"gravel")).is_false()
	assert_int(away.bond + home.bond).is_equal(0)
	assert_float(home.happiness).is_equal(50.0)


func test_creature_care_rank_up_is_announced_once_at_the_mark() -> void:
	var ranks: Array[int] = []
	var on_rank := func(_id: int, rank: int) -> void: ranks.append(rank)
	GEventBus.creature_bond_rank_up.connect(on_rank)
	var creature: CreatureInstance = _creature()
	creature.bond = Menagerie.CARE.rank_marks[0] - 1

	_menagerie.pet_creature(creature.creature_id)
	_menagerie.feed_creature(creature.creature_id, _other_treat(creature))
	GEventBus.creature_bond_rank_up.disconnect(on_rank)

	assert_array(ranks).is_equal([1])


func test_creature_care_every_treat_is_somebodys_favourite() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for i: int in 30:
		seen[Menagerie.favourite_treat(_creature())] = true
	assert_int(seen.size()).is_equal(Menagerie.CARE.treats.size())


func test_creature_care_survives_a_save_and_older_saves_start_shy() -> void:
	var creature: CreatureInstance = _creature()
	_menagerie.pet_creature(creature.creature_id)
	_menagerie.feed_creature(creature.creature_id, Menagerie.favourite_treat(creature))
	var data: Dictionary = _menagerie.get_save_data()

	assert_bool(_menagerie.restore_save_data(data)).is_true()
	var restored: CreatureInstance = _menagerie.get_creature(creature.creature_id)
	assert_int(restored.bond).is_equal(3)
	assert_bool(restored.favourite_known).is_true()
	assert_bool(Menagerie.is_content(restored)).is_true()

	for key: String in ["bond", "favourite_known", "fed_bond", "petted"]:
		(data["creatures"][0] as Dictionary).erase(key)
	assert_bool(_menagerie.restore_save_data(data)).is_true()
	assert_int(_menagerie.get_creature(creature.creature_id).bond).is_equal(0)


func test_creature_care_bonded_companion_recharges_faster() -> void:
	var companion: MissionCompanion = auto_free(MissionCompanion.new())
	var creature: CreatureInstance = _creature()
	creature.bond = Menagerie.CARE.rank_marks[2]

	companion.bring(creature)

	var full: float = CompanionAbilityResource.for_species(&"duskfang_fox").cooldown_s
	assert_float(companion._cooldown_s).is_equal_approx(full * 0.76, 0.001)


func test_creature_care_every_motion_ends_where_it_started() -> void:
	for species: StringName in [&"glimmer_hare", &"mossback_toad", &"duskfang_fox", &"emberwing_moth", &"aurora_stag", &"other"]:
		var pose: Dictionary = {}
		for beat: Dictionary in CreatureMotions.joy(species):
			pose.merge(beat["to"], true)
		for property: String in pose:
			var end: Variant = pose[property]
			if property == "scale":
				assert_vector(end).is_equal(Vector3.ONE)
			else:
				assert_float(absf(wrapf(end, -PI, PI))).override_failure_message("%s %s" % [species, property]).is_equal_approx(0.0, 0.001)
