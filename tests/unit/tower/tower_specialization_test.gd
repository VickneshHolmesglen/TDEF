extends GdUnitTestSuite

## Tower upgrade branches (auto-improve 2026-12-12): each attack style offers
## two paths, specialising costs gold once per tower between waves, edits the
## mission copies only, and the HUD shows/hides the branch buttons.

const Combat = preload("res://tests/unit/tower/tower_combat_test.gd")

const BLUEPRINT_ID: StringName = &"spec_test_tower"

var _ts: TowerSystem
var _data: TowerBlueprintData
var _tower_id: int = -1


func before_test() -> void:
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)
	_ts = TowerSystem.new()
	_ts._grid = Combat._StubGrid.new()
	_ts._pathfinding = Combat._StubPath.new()
	_data = _make_data("physical", "weap_bulwark_t2", "BALLISTIC")
	_tower_id = _place(_data, 9999)


func after_test() -> void:
	_ts.free()
	_ts = null
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


func _make_data(archetype: String, weapon_id: String, projectile: String) -> TowerBlueprintData:
	var d := TowerBlueprintData.new()
	d.tower_id = BLUEPRINT_ID
	d.placement_cost = 100
	d.foundation = FoundationComponent.new()
	d.foundation.footprint = Vector2i(1, 1)
	d.foundation.archetype = archetype
	d.weapon = WeaponComponent.new()
	d.weapon.component_id = weapon_id
	d.weapon.projectile_type = projectile
	d.weapon.weapon_damage = 20.0
	d.weapon.attack_speed = 1.0
	d.weapon.aoe_radius_cells = 1
	d.weapon.status_proc_chance = 0.8
	d.focus = FocusComponent.new()
	d.focus.attack_range_cells = 3
	d.power = PowerComponent.new()
	d.power.effect_duration = 2.0
	return d


func _place(data: TowerBlueprintData, gold: int) -> int:
	_ts._tower_table[data.tower_id] = data
	GEventBus.resources_changed.emit(gold, &"test_setup")
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	_ts.place_tower(data.tower_id, Vector2i(0, 0))
	return _ts.placed_towers.keys()[0] as int


func _state() -> TowerMissionState:
	return _ts.placed_towers[_tower_id] as TowerMissionState


func test_spec_every_style_has_two_known_paths_with_strings() -> void:
	for style: StringName in TowerSpecialization.STYLE_PATHS:
		var paths: Array[StringName] = TowerSpecialization.paths_for_style(style)
		assert_int(paths.size()).override_failure_message(String(style)).is_equal(2)
		for path: StringName in paths:
			assert_bool(TowerSpecialization.PATH_EDITS.has(path)).is_true()
			var key: String = "TOWER_SPEC_" + String(path).to_upper()
			assert_str(TowerSpecialization.display_name(path)).override_failure_message(key).is_not_equal(key)
			assert_str(TowerSpecialization.description(path)).is_not_equal(key + "_DESC")


func test_spec_style_follows_attack_style_and_aura() -> void:
	assert_array(_ts.specialization_paths_for(_tower_id)).is_equal([&"mortar", &"rapid_shot"])
	var state := TowerMissionState.new()
	state.foundation = FoundationComponent.new()
	state.weapon = WeaponComponent.new()
	state.weapon.projectile_type = "AURA"
	assert_str(String(TowerSpecialization.style_of(state))).is_equal("support")
	state.weapon.projectile_type = "HOMING"
	state.foundation.archetype = "elemental"
	assert_str(String(TowerSpecialization.style_of(state))).is_equal("magic")
	state.foundation.archetype = "ranged"
	assert_str(String(TowerSpecialization.style_of(state))).is_equal("arrow")


func test_spec_mortar_edits_mission_copy_only_and_charges_gold() -> void:
	var gold_before: int = GMissionEconomy.get_gold_balance()
	var event_spy := EventBusSpy.new()
	event_spy.watch(GEventBus.tower_specialized)
	assert_int(_ts.specialization_cost(_tower_id)).is_equal(60)
	assert_bool(_ts.specialize_tower(_tower_id, &"mortar")).is_true()
	assert_int(_state().weapon.aoe_radius_cells).is_equal(2)
	assert_float(_state().weapon.weapon_damage).is_equal_approx(25.0, 0.001)
	assert_float(_state().weapon.attack_speed).is_equal_approx(0.8, 0.001)
	# Blueprint untouched (ADR-0008).
	assert_int(_data.weapon.aoe_radius_cells).is_equal(1)
	assert_float(_data.weapon.weapon_damage).is_equal(20.0)
	assert_int(GMissionEconomy.get_gold_balance()).is_equal(gold_before - 60)
	# Paid price grows, so selling refunds part of the branch too.
	assert_int(_state().placement_cost).is_equal(160)
	assert_str(String(_ts.get_specialization(_tower_id))).is_equal("mortar")
	assert_int((event_spy.emissions.get("tower_specialized", []) as Array).size()).is_equal(1)


func test_spec_only_once_per_tower() -> void:
	assert_bool(_ts.specialize_tower(_tower_id, &"rapid_shot")).is_true()
	assert_array(_ts.specialization_paths_for(_tower_id)).is_empty()
	assert_bool(_ts.specialize_tower(_tower_id, &"mortar")).is_false()
	assert_float(_state().weapon.attack_speed).is_equal_approx(1.5, 0.001)


func test_spec_rejects_wrong_style_wave_active_and_no_gold() -> void:
	assert_bool(_ts.specialize_tower(_tower_id, &"longbow")).is_false()
	_ts._current_phase = TowerSystem.Phase.WAVE_ACTIVE
	assert_bool(_ts.specialize_tower(_tower_id, &"mortar")).is_false()
	_ts._current_phase = TowerSystem.Phase.INTERMISSION
	GEventBus.resources_changed.emit(-GMissionEconomy.get_gold_balance() + 59, &"test_setup")
	assert_bool(_ts.specialize_tower(_tower_id, &"mortar")).is_false()
	assert_str(String(_ts.get_specialization(_tower_id))).is_equal("")
	assert_int(_state().weapon.aoe_radius_cells).is_equal(1)


func test_spec_edits_range_power_and_caps() -> void:
	var state: TowerMissionState = _state()
	TowerSpecialization.apply(state, &"longbow")
	assert_int(state.focus.attack_range_cells).is_equal(5)
	assert_float(state.weapon.crit_chance).is_equal_approx(0.15, 0.001)
	TowerSpecialization.apply(state, &"spellweaver")
	assert_float(state.weapon.status_proc_chance).is_equal(1.0)  # 0.8 + 0.35 capped
	assert_float(state.power.effect_duration).is_equal_approx(3.0, 0.001)
	assert_bool(TowerSpecialization.apply(state, &"no_such_path")).is_false()


func test_spec_hud_buttons_show_offer_and_hide_after_pick() -> void:
	var cluster: PlanningCluster = auto_free(
			load("res://src/presentation/mission_hud/planning_cluster.tscn").instantiate()) as PlanningCluster
	add_child(cluster)
	GEventBus.tower_inspected.emit(_tower_id, "CLOSEST_TO_GOAL")
	var paths: Array[StringName] = [&"mortar", &"rapid_shot"]
	GEventBus.tower_specialization_offered.emit(_tower_id, paths, 60, &"")
	var buttons: Array[Button] = cluster.get_spec_buttons()
	assert_int(buttons.size()).is_equal(2)
	assert_bool(buttons[0].visible and buttons[1].visible).is_true()
	assert_str(buttons[0].text).contains("Mortar").contains("60")
	assert_bool(buttons[0].disabled).is_false()
	var event_spy := EventBusSpy.new()
	event_spy.watch(GEventBus.tower_specialization_requested)
	buttons[1].pressed.emit()
	var requested: Array = event_spy.emissions.get("tower_specialization_requested", []) as Array
	assert_int(requested.size()).is_equal(1)
	GEventBus.tower_specialized.emit(_tower_id, &"rapid_shot")
	assert_bool(buttons[0].visible or buttons[1].visible).is_false()
	# Slice 2: the tower card names the branch where the buttons were.
	var taken: Label = cluster.get_spec_taken_label()
	assert_bool(taken.visible).is_true()
	assert_str(taken.text).contains("Rapid")
	GEventBus.tower_inspected.emit(-1, "")
	assert_bool(buttons[0].visible).is_false()
	assert_bool(taken.visible).is_false()


func test_spec_hud_reselecting_a_specialised_tower_shows_its_branch() -> void:
	var cluster: PlanningCluster = auto_free(
			load("res://src/presentation/mission_hud/planning_cluster.tscn").instantiate()) as PlanningCluster
	add_child(cluster)
	GEventBus.tower_inspected.emit(_tower_id, "CLOSEST_TO_GOAL")
	var none: Array[StringName] = []
	GEventBus.tower_specialization_offered.emit(_tower_id, none, 60, &"mortar")
	assert_bool(cluster.get_spec_buttons()[0].visible).is_false()
	assert_bool(cluster.get_spec_taken_label().visible).is_true()
	assert_str(cluster.get_spec_taken_label().text).contains("Mortar")


func test_spec_paths_of_a_style_have_distinct_emblem_colors() -> void:
	for style: StringName in TowerSpecialization.STYLE_PATHS:
		var paths: Array[StringName] = TowerSpecialization.paths_for_style(style)
		assert_bool(TowerSpecialization.PATH_COLORS.has(paths[0]) and TowerSpecialization.PATH_COLORS.has(paths[1])).is_true()
		assert_bool(TowerSpecialization.color_of(paths[0]).is_equal_approx(TowerSpecialization.color_of(paths[1]))).is_false()
		assert_bool(TowerBranchEmblem.GLYPHS.has(paths[0]) and TowerBranchEmblem.GLYPHS.has(paths[1])).is_true()
