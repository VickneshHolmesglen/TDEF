## Tower upgrade branches, slice 2 (2026-12-12): the branch emblem on the
## tower, its pick flourish, and the pick sound cue.
extends GdUnitTestSuite

const TowerInstanceScene: PackedScene = preload("res://src/core/tower/TowerInstance.tscn")


func test_tower_branch_emblem_set_specialization_adds_one_emblem_beside_the_crown() -> void:
	var tower: TowerInstance = auto_free(TowerInstanceScene.instantiate())
	add_child(tower)
	tower.set_specialization(&"mortar", false)
	tower.set_specialization(&"mortar", false)  # re-applying never stacks emblems
	await get_tree().process_frame
	var emblems: Array[Node] = tower.get_children().filter(func(n: Node) -> bool: return n is TowerBranchEmblem)
	assert_int(emblems.size()).is_equal(1)
	var emblem: TowerBranchEmblem = emblems[0] as TowerBranchEmblem
	assert_str(String(tower.get_specialization())).is_equal("mortar")
	assert_float(emblem.position.y).is_less(0.0)  # above the foot, by the crown
	assert_float(emblem.position.x).is_less(0.0)  # left side; the perk badge sits right
	assert_bool(emblem.is_animating()).is_false()
	tower.set_specialization(&"")
	assert_str(String(tower.get_specialization())).is_equal("")


func test_tower_branch_emblem_animated_pick_pops_then_settles() -> void:
	var tower: TowerInstance = auto_free(TowerInstanceScene.instantiate())
	add_child(tower)
	tower.set_specialization(&"breacher", true)
	var emblem: TowerBranchEmblem = tower.get_node("BranchEmblem") as TowerBranchEmblem
	if ReduceMotion.enabled():
		assert_bool(emblem.is_animating()).is_false()
		return
	assert_bool(emblem.is_animating()).is_true()
	assert_float(emblem.scale.x).is_less(0.1)
	await get_tree().create_timer(TowerBranchEmblem.BURST_SECONDS + 0.15).timeout
	assert_bool(emblem.is_animating()).is_false()
	assert_float(emblem.scale.x).is_equal_approx(1.0, 0.01)


func test_tower_branch_emblem_pop_scale_overshoots_and_settles() -> void:
	assert_float(TowerBranchEmblem.pop_scale(0.0)).is_less(0.05)
	var peak: float = TowerBranchEmblem.pop_scale(TowerBranchEmblem.POP_SECONDS * 0.55)
	assert_float(peak).is_equal_approx(TowerBranchEmblem.POP_PEAK, 0.01)
	assert_float(TowerBranchEmblem.pop_scale(TowerBranchEmblem.POP_SECONDS)).is_equal_approx(1.0, 0.001)
	assert_float(TowerBranchEmblem.pop_scale(5.0)).is_equal_approx(1.0, 0.001)


func test_tower_branch_emblem_pick_has_a_sound_cue() -> void:
	var cue_map: AudioCueMap = load(AudioCueDispatcher.DEFAULT_CUE_MAP_PATH) as AudioCueMap
	var found: AudioCueEntry = null
	for entry: AudioCueEntry in cue_map.entries:
		if entry.event_name == &"tower_specialized":
			found = entry
	assert_object(found).is_not_null()
	assert_object(found.stream).is_not_null()
