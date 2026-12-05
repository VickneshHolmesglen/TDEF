extends GdUnitTestSuite

## Mission Select's "Enemy Forces" roster shows each monster that has a rigged
## 3D model marching in place (UnitViewport3D, 2026-12-01) instead of its sprite.

const MISSION_THE_GAP: String = "the_gap"

var _runner: GdUnitSceneRunner
var _screen: Control


func before_test() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect.campaign_locks_enabled = false
	_runner = scene_runner("res://src/gameplay/ui/mission_select_screen/MissionSelectScreen.tscn")
	_screen = _runner.scene() as Control
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", MISSION_THE_GAP)


func after_test() -> void:
	GMissionSelect.campaign_locks_enabled = true
	GMissionSelect.reset_to_defaults()


func _figures() -> Array[UnitViewport3D]:
	var out: Array[UnitViewport3D] = []
	var roster: Node = _screen.find_child("IntelRoster", true, false)
	for slot: Node in roster.get_children():
		var view := slot.get_node_or_null("Figure3D/UnitViewport3D") as UnitViewport3D
		if view != null:
			out.append(view)
	return out


func test_intel_roster_shows_a_3d_figure_for_every_modelled_monster() -> void:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(MISSION_THE_GAP)
	var screen_script: GDScript = load("res://src/gameplay/ui/mission_select_screen/mission_select_screen.gd")
	var ids: Array[StringName] = screen_script.call("mission_monster_ids", entry)
	var modelled: int = 0
	for id: StringName in ids:
		if UnitModel3D.has_model(id) and GGameDataRegistry.get_monster_resource(id) != null:
			modelled += 1
	assert_int(modelled).is_greater(0)
	assert_int(_figures().size()).is_equal(modelled)


func test_intel_roster_figures_march_in_place_framed_whole() -> void:
	var view: UnitViewport3D = _figures()[0]
	assert_object(view.model).is_not_null()
	var start: float = view.model._phase
	view._process(0.25)
	assert_float(view.model._phase).is_not_equal(start)  # the walk cycle advanced
	assert_vector(view.model.position).is_equal(Vector3.ZERO)  # ...on the spot
	var box: AABB = view.model.bounds()
	assert_float(view.camera.size).is_greater_equal(maxf(box.size.y, box.size.x))


func test_intel_roster_flyer_is_seen_from_higher_up_and_framed_whole() -> void:
	# Arrange: The Ashfields sends the Ashwing Moth (a flyer).
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_mission_pressed", "the_ashfields")
	var flyer: UnitViewport3D = null
	var walker: UnitViewport3D = null
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry("the_ashfields")
	var screen_script: GDScript = load("res://src/gameplay/ui/mission_select_screen/mission_select_screen.gd")
	var ids: Array[StringName] = screen_script.call("mission_monster_ids", entry)
	var slots: Array[Node] = _screen.find_child("IntelRoster", true, false).get_children()
	var index: int = 0
	for id: StringName in ids:
		var res: MonsterResource = GGameDataRegistry.get_monster_resource(id)
		if res == null:
			continue
		var view := slots[index].get_node_or_null("Figure3D/UnitViewport3D") as UnitViewport3D
		index += 1
		if view == null:
			continue
		if res.is_flying():
			flyer = view
		else:
			walker = view
	# Assert: the flyer's camera is raised so its wings don't read edge-on;
	# walkers keep the low camera.
	assert_object(flyer).is_not_null()
	assert_float(flyer.camera.rotation_degrees.x).is_equal_approx(-UnitViewport3D.FLYER_PITCH_DEG, 0.01)
	if walker != null:
		assert_float(walker.camera.rotation_degrees.x).is_equal_approx(-UnitViewport3D.PITCH_DEG, 0.01)
	# ...and the frame holds the wings' depth seen from above.
	var box: AABB = flyer.model.bounds()
	var pitch: float = deg_to_rad(UnitViewport3D.FLYER_PITCH_DEG)
	assert_float(flyer.camera.size).is_greater_equal(box.size.y * cos(pitch) + box.size.z * sin(pitch))
