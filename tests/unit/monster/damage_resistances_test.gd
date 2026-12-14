## Damage-type resistances (backlog 2026-12-15): armoured monsters author
## elemental_resistances, negative values are weaknesses (down to -0.5),
## frost towers read the "ice" key, and the Next Wave card lists them.
extends GdUnitTestSuite

const MONSTER_DIR: String = "res://assets/data/monsters/"
const ARMOURED: Array[String] = ["armored_brute", "iron_colossus_elite", "goblin_shieldbearer",
		"forest_troll_elite", "goblin_warlord_boss", "rift_sentinel_boss"]


func _monster(resists: Dictionary, tag: StringName = &"") -> MonsterResource:
	var res := MonsterResource.new()
	res.monster_id = &"test_monster"
	res.display_name = "Test"
	res.archetype_tag = tag
	res.elemental_resistances = resists
	return res


func _resist_errors(res: MonsterResource) -> Array:
	return res.validate().filter(func(e: String) -> bool: return e.begins_with("elemental_resistances"))


func test_weakness_down_to_minus_half_validates() -> void:
	assert_array(_resist_errors(_monster({"lightning": -0.5, "poison": 0.9}))).is_empty()
	assert_array(_resist_errors(_monster({"lightning": -0.6}))).has_size(1)


func test_every_armoured_monster_has_a_weakness_and_a_resistance() -> void:
	for id: String in ARMOURED:
		var res: MonsterResource = load(MONSTER_DIR + id + ".tres") as MonsterResource
		assert_array(_resist_errors(res)).override_failure_message(id).is_empty()
		var values: Array = res.elemental_resistances.values()
		assert_bool(values.any(func(v: float) -> bool: return v < 0.0)).override_failure_message(id).is_true()
		assert_bool(values.any(func(v: float) -> bool: return v > 0.0)).override_failure_message(id).is_true()


func test_frost_towers_read_the_ice_key() -> void:
	assert_str(TowerSystem.canonical_element("frost")).is_equal("ice")
	assert_str(TowerSystem.canonical_element("fire")).is_equal("fire")
	var ts := TowerSystem.new()
	var entry: Dictionary = {"elemental_resistances": {"ice": 0.3, "lightning": -0.5}}
	assert_float(ts._resolve_element_resistance("frost", entry)).is_equal_approx(0.3, 0.0001)
	assert_float(ts._resolve_element_resistance("lightning", entry)).is_equal_approx(-0.5, 0.0001)
	assert_float(ts._resolve_element_resistance("", entry)).is_equal(0.0)
	ts.free()


func test_resist_lines_weak_first_then_resists_with_plate() -> void:
	var lines: Array[Dictionary] = PlanningCluster.resist_lines(
			_monster({"lightning": -0.5, "poison": 0.3}, &"armored"))
	assert_array(lines).has_size(3)
	assert_str(lines[0]["text"] as String).is_equal("Lightning +50%")
	assert_that(lines[0]["color"]).is_equal(PlanningCluster.RESIST_WEAK_COLOR)
	assert_str(lines[1]["text"] as String).is_equal("Plated -50%")
	assert_str(lines[2]["text"] as String).is_equal("Poison -30%")
	assert_that(lines[2]["color"]).is_equal(PlanningCluster.RESIST_STRONG_COLOR)


func test_plain_monster_has_no_lines() -> void:
	assert_array(PlanningCluster.resist_lines(_monster({}))).is_empty()
	assert_array(PlanningCluster.resist_lines(_monster({"fire": 0.0}))).is_empty()
