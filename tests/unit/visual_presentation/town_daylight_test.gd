extends GdUnitTestSuite

## The Sanctuary town's time of day (town-time spec 2026-12-28): its data, and how
## TownDaylight lights the town and moves on after a win.

const CELL := 40.0

var _day: TownDayResource
var _scenery: Hd2dScenery
var _light: TownDaylight


func before_test() -> void:
	TownDaylight._seen_wins = -1
	_day = load(TownDayResource.PATH)
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_scenery.profile = load(Hd2dTownBackdrop.PROFILE_PATH)
	var cells: Dictionary = {}
	for y: int in 9:
		for x: int in 12:
			cells[Vector2i(x, y)] = Grid.CellType.PLACEABLE
	_scenery.build(12, 9, CELL, cells)
	_light = _new_light()


func after_test() -> void:
	TownDaylight._seen_wins = -1
	_light.free()
	_scenery.free()


func _new_light() -> TownDaylight:
	var light := TownDaylight.new()
	add_child(light)
	light.setup(_scenery, _day, [Vector2(300, 200)] as Array[Vector2])
	return light


func _index(id: StringName) -> int:
	for i: int in _day.times.size():
		if _day.times[i].id == id:
			return i
	return -1


func test_shipped_day_is_valid_and_starts_at_midday() -> void:
	assert_array(_day.validate()).is_empty()
	assert_str(String(_day.time_for(0).id)).is_equal("day")
	for time: TownTimeResource in _day.times:
		assert_str(tr(time.name_key)).is_not_equal(time.name_key)


func test_every_win_moves_on_and_the_day_comes_round_again() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for wins: int in _day.times.size():
		seen[_day.time_for(wins).id] = true
	assert_int(seen.size()).is_equal(_day.times.size())
	assert_object(_day.time_for(_day.times.size())).is_same(_day.time_for(0))


func test_blend_goes_from_one_light_to_the_other() -> void:
	var a: TownTimeResource = _day.times[0]
	var b: TownTimeResource = _day.times[1]
	assert_float(TownTimeResource.blend(a, b, 0.0).sun_energy).is_equal_approx(a.sun_energy, 0.001)
	assert_float(TownTimeResource.blend(a, b, 1.0).lamps).is_equal_approx(b.lamps, 0.001)
	assert_float(TownTimeResource.blend(a, b, 0.5).lamps).is_equal_approx((a.lamps + b.lamps) * 0.5, 0.001)


func test_night_turns_the_sun_down_and_the_lamps_on() -> void:
	_light.show_wins(_index(&"day"))
	assert_int(_light.get_lights().size()).is_equal(_day.lamp_spots.size() + 1)
	assert_bool(_light.get_lights()[0].visible).is_false()
	var sun: DirectionalLight3D = _scenery.get_node("Sun")
	var by_day: float = sun.light_energy
	_light.show_wins(_index(&"night") + _day.times.size())
	assert_bool(_light.get_lights()[0].visible).is_true()
	assert_float(sun.light_energy).is_less(by_day)


func test_first_visit_and_another_save_are_simply_at_their_time() -> void:
	_light.show_wins(1)
	assert_object(_light.get_current()).is_same(_day.time_for(1))
	_light.show_wins(7)
	assert_object(_light.get_current()).is_same(_day.time_for(7))


func test_after_a_win_the_light_travels_from_the_time_the_player_left() -> void:
	_light.show_wins(1)
	var later: TownDaylight = _new_light()  # the town is a new scene after a mission
	later.show_wins(2)
	assert_object(later.get_target()).is_same(_day.time_for(2))
	assert_float(later.get_current().sun_energy).is_equal_approx(_day.time_for(1).sun_energy, 0.001)
	later._travel.custom_step(TownDaylight.TRAVEL_DELAY_S + TownDaylight.TRAVEL_S + 0.1)
	assert_object(later.get_current()).is_same(_day.time_for(2))
	later.free()


func test_people_are_darker_at_night_but_less_so_by_a_lamp() -> void:
	_light.show_wins(_index(&"night"))
	var near := _villager(_day.lamp_spots[0])
	var far := _villager(Vector2(-900, -900))
	_light.light_folk([near, far] as Array[UnitModel3D])
	assert_float(far._base_overlay.albedo_color.a).is_equal_approx(_day.times[_index(&"night")].folk_tint.a, 0.001)
	assert_float(near._base_overlay.albedo_color.a).is_less(far._base_overlay.albedo_color.a)
	_light.show_wins(_index(&"day"))
	_light.light_folk([near, far] as Array[UnitModel3D])
	assert_object(far._base_overlay).is_null()
	assert_object(far._meshes[0].material_overlay).is_null()


func _villager(at: Vector2) -> UnitModel3D:
	var model: UnitModel3D = auto_free(UnitModel3D.new())
	add_child(model)
	model.build(&"villager_farmer")
	model.position = _scenery.to_world(at)
	return model


func test_building_light_comes_from_its_lit_windows_and_fires() -> void:
	var smithy := load("res://assets/data/sanctuary_buildings/blacksmith.tres") as SanctuaryBuildingResource
	for tier: int in range(1, 6):
		var glow: BuildingGlow = BuildingGlow.of(smithy.get_tier_mesh(tier))
		assert_int(glow.spots.size()).is_between(1, BuildingGlow.LIMIT)
		assert_int(glow.colors.size()).is_equal(glow.spots.size())
		var flickers: bool = false
		for paint: Vector4 in glow.colors:
			flickers = flickers or paint.w > 0.0
		assert_bool(flickers).override_failure_message("tier %d has no fire" % tier).is_true()


func test_lanes_are_paved_to_the_stage_asked_for() -> void:
	var town: Hd2dTownBackdrop = auto_free(Hd2dTownBackdrop.new())
	town._scenery = _scenery
	town.set_lanes(4, false)
	var ground := _scenery.find_child("Ground", false, false) as MeshInstance3D
	assert_float((ground.material_override as ShaderMaterial).get_shader_parameter(&"paving")).is_equal(4.0)
	assert_float(town.get_lanes()).is_equal(4.0)
	town._scenery = null
