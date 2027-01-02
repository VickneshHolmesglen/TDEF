## Integration tests for MissionScene (src/scenes/mission_scene.gd) — the
## generic MISSION-context shell hosting both the Mission Select browsing/
## configuring screen and the live gameplay assembly, closing the real gap
## found and fixed 2026-07-25: `res://src/scenes/MissionScene.tscn`
## (SceneManager's own DEFAULT_MISSION_SCENE_PATH) never existed before this.
##
## Live-verified end-to-end via Godot MCP (run_project against this exact
## scene, real "the_gap" mission data): Grid initialized with the real
## authored GridConfig (1 real spawn cell), WaveManager transitioned to a
## real SCOUT phase, Hero spawned at the exact correct world position
## derived from the real spawn cell, and the content swap (browsing screen
## -> gameplay) fired correctly on mission_launched. These automated tests
## cover the same mechanism at the unit/integration level.
extends GdUnitTestSuite

var _runner: GdUnitSceneRunner
var _scene: Node2D


func before_test() -> void:
	GMissionSelect.reset_to_defaults()
	GMissionSelect._restore_completed = true
	_runner = scene_runner("res://src/scenes/MissionScene.tscn")
	@warning_ignore("unsafe_cast")
	_scene = _runner.scene() as Node2D


func after_test() -> void:
	GMissionSelect.reset_to_defaults()


func test_mission_select_screen_is_visible_and_gameplay_hidden_at_fresh_mount() -> void:
	var mission_select_screen: Control = _scene.get_node("MissionSelectLayer/MissionSelectScreen") as Control
	var gameplay_root: Node2D = _scene.get_node("GameplayRoot") as Node2D

	assert_bool(mission_select_screen.visible).is_true()
	assert_bool(gameplay_root.visible).is_false()


func test_confirming_a_real_launch_swaps_to_gameplay() -> void:
	GMissionSelect.select_mission("the_gap")

	# mission_launched is emitted synchronously inside confirm_launch() and
	# MissionScene connects to it directly (not CONNECT_DEFERRED) -- by the
	# time confirm_launch() returns, the content swap has already happened.
	# Awaiting the signal here would hang forever (it already fired).
	GMissionSelect.confirm_launch()

	var mission_select_screen: Control = _scene.get_node("MissionSelectLayer/MissionSelectScreen") as Control
	var gameplay_root: Node2D = _scene.get_node("GameplayRoot") as Node2D
	assert_bool(mission_select_screen.visible).is_false()
	assert_bool(gameplay_root.visible).is_true()


func test_confirming_a_real_launch_initializes_grid_from_the_real_mission_data() -> void:
	GMissionSelect.select_mission("the_gap")

	GMissionSelect.confirm_launch()

	# "the_gap"'s own authored GridConfig has exactly 1 SPAWN cell and 1 GOAL
	# cell (assets/data/missions/entries/the_gap_entry.tres) -- confirms Grid
	# was genuinely initialized from the real mission's data, not left stale.
	assert_int(GGrid.get_spawn_cells().size()).is_equal(1)
	assert_int(GGrid.get_goal_cells().size()).is_equal(1)


func test_hero_is_positioned_at_the_real_spawn_cell() -> void:
	GMissionSelect.select_mission("the_gap")

	GMissionSelect.confirm_launch()

	var hero: Hero = _scene.get_node("GameplayRoot/Hero") as Hero
	var expected_position: Vector2 = GGrid.cell_to_world(GGrid.get_spawn_cells()[0])
	assert_vector(hero.global_position).is_equal_approx(expected_position, Vector2(0.5, 0.5))


# ---------------------------------------------------------------------------
# Tower Build Panel wiring (2026-08-10) — replaces the previous hardcoded
# `place_tower(&"archer", cell)` debug behavior every grid click used to
# trigger regardless of intent. Real mouse-position-dependent grid-click
# dispatch is not exercised here (this project's own established precedent —
# every existing tower-placement test calls TowerSystem.place_tower()
# directly rather than fighting headless mouse-position control); this
# covers the one thing that's actually new: does the scene's pending
# selection state track the real tower_blueprint_selected signal correctly.
# ---------------------------------------------------------------------------

func test_no_blueprint_selected_by_default() -> void:
	assert_str(String(_scene.get("_selected_blueprint_id"))).is_equal("")


func test_tower_blueprint_selected_signal_updates_pending_selection() -> void:
	GEventBus.tower_blueprint_selected.emit(&"frostbolt_turret")

	assert_str(String(_scene.get("_selected_blueprint_id"))).is_equal("frostbolt_turret")


func test_a_starting_wave_puts_the_armed_tower_away() -> void:
	GEventBus.tower_blueprint_selected.emit(&"frostbolt_turret")
	GEventBus.wave_started.emit(1, 6, 1.0)

	assert_str(String(_scene.get("_selected_blueprint_id"))).is_equal("")


func test_later_selection_replaces_earlier_one() -> void:
	GEventBus.tower_blueprint_selected.emit(&"archer")
	GEventBus.tower_blueprint_selected.emit(&"longshot_sniper")

	assert_str(String(_scene.get("_selected_blueprint_id"))).is_equal("longshot_sniper")


## Regression guard (2026-08-10): a real live-play bug reported as "a red spot
## when I click on a tower" -- design/ux/interaction-patterns.md line 61
## requires a successful placement to "return cursor to free-cursor mode,"
## but the selection was never cleared. The player's mouse then sat over the
## tower just placed, and the next mouse-motion event re-ran the placement
## preview against that now-occupied cell -- rendering the invalid-placement
## (red) cursor directly on top of the tower that was just bought.
func test_successful_placement_clears_selection_and_returns_to_free_cursor() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	GEventBus.tower_blueprint_selected.emit(&"archer")

	var placed: bool = _place_selected_on_first_free_cell()

	assert_bool(placed).is_true()
	assert_str(String(_scene.get("_selected_blueprint_id"))).is_equal("")


## Regression guard (2026-08-10): a real live-play bug reported as "I can't
## place a tower" -- CombatCluster is a full-viewport Control (anchors_preset
## 15, covering the entire screen) left at Godot's default mouse_filter
## (STOP). Every mouse click and mouse-motion event over the grid was being
## silently consumed by this always-on background overlay before it could
## ever reach _unhandled_input() -- confirmed live via Godot MCP with a
## direct before/after comparison: a real simulated click over the grid
## produced zero effect with the default filter, and correctly reached
## _attempt_placement_at() once mouse_filter was set to IGNORE. This had
## nothing to do with mouse position tracking (a separate, unrelated MCP
## background-mode limitation) -- the click was never delivered at all.
## DamageNumberHost (a sibling full-viewport overlay) already sets
## mouse_filter=2 for the exact same reason; CombatCluster itself never did.
func test_combat_cluster_does_not_swallow_input_over_the_grid() -> void:
	var combat_cluster: Control = _scene.get_node("GameplayRoot/HUD/CombatCluster") as Control
	assert_int(combat_cluster.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


## Regression guard (2026-12-04, auto-improve): Retry after a DEFEAT re-launches
## inside the same MissionScene. Grid.initialize() wiped the tower cells, but
## TowerSystem kept the old towers (they kept firing from cells the grid no
## longer knew about) and the scene kept drawing their visuals on the new board.
func test_mission_scene_retry_clears_previous_attempt_towers_and_visuals() -> void:
	# Arrange
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	GEventBus.tower_blueprint_selected.emit(&"archer")
	assert_bool(_place_selected_on_first_free_cell()).is_true()
	var tower_system: TowerSystem = _scene.get_node("GameplayRoot/TowerSystem") as TowerSystem
	assert_int(tower_system.placed_towers.size()).is_equal(1)
	GMissionSelect.state = GMissionSelect.State.DORMANT_RETRY_ARMED

	# Act
	GMissionSelect.retry_current_mission()

	# Assert
	assert_int(tower_system.placed_towers.size()).is_equal(0)
	assert_int((_scene.get("_tower_visuals") as Dictionary).size()).is_equal(0)


## Maps are generated per launch (2026-11-03), so no fixed cell is always
## buildable. Seeds gold, then places the selected blueprint on the first cell
## the real placement path accepts. Returns false if none did.
func _place_selected_on_first_free_cell() -> bool:
	GEventBus.resources_changed.emit(10000, &"test_setup")
	var blueprint_id: StringName = _scene.get("_selected_blueprint_id")
	for row: int in range(GGrid.get_grid_rows()):
		for col: int in range(GGrid.get_grid_cols()):
			if not GGrid.is_placeable(Vector2i(col, row)):
				continue
			_scene.set("_selected_blueprint_id", blueprint_id)
			if _scene.call("_attempt_placement_at", Vector2i(col, row)):
				return true
	return false


func test_an_escort_mission_has_a_gatehouse_that_shows_its_leaks() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect._escort = true
	GMissionSelect.confirm_launch()

	var gate: Vector2i = GGrid.get_goal_cells()[0]
	var visual: GateVisual = _scene._gate_visuals[gate]
	assert_int(_scene._gate_visuals.size()).is_equal(1)
	GEventBus.gate_reached.emit(gate, 0, false)
	assert_float(visual.get_damage()).is_equal_approx(0.04, 0.001)
	# A thief that got home leaves by its entrance.
	GEventBus.gate_reached.emit(GGrid.get_spawn_cells()[0], 0, false)
	assert_float(visual.get_damage()).is_equal_approx(0.04, 0.001)


func test_a_gate_shows_its_strength_and_falls_when_lost() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()

	var gate: Vector2i = GGrid.get_goal_cells()[0]
	var visual: GateVisual = _scene._gate_visuals[gate]
	GEventBus.gate_reached.emit(gate, 1, false)
	GEventBus.endless_gate_changed.emit(5, 25)
	assert_float(visual.get_damage()).is_equal_approx(0.8, 0.001)
	assert_bool(visual._fallen).is_false()
	GEventBus.gate_lost.emit(gate)
	assert_bool(visual._fallen).is_true()


func test_a_running_monster_raises_dust_and_the_next_map_starts_without() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	var manager: MonsterManager = _scene._monster_manager
	var dust: MonsterDustTrails = _scene._monster_dust
	manager._is_wave_active = true
	manager.spawn_monster(&"spore_skitterling", GGrid.get_spawn_cells()[0], 1, 1)
	for i: int in 60:
		manager._physics_process(1.0 / 60.0)
		dust._process(1.0 / 60.0)
	assert_int(dust.get_puff_count()).is_greater(0)

	_scene._build_scenery(GGrid.get_grid_cols(), GGrid.get_grid_rows(), 64.0)
	assert_object(_scene._monster_dust).is_same(dust)
	assert_int(dust.get_puff_count()).is_equal(0)


func test_a_tower_shot_has_a_shadow_and_marks_the_road() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	GEventBus.resources_changed.emit(9999, &"test")
	var towers: TowerSystem = _scene._tower_system
	var built: bool = false
	for row: int in GGrid.get_grid_rows():
		for col: int in GGrid.get_grid_cols():
			built = built or towers.place_tower_at(&"bulwark", GGrid.cell_to_world(Vector2i(col, row)))
	assert_bool(built).is_true()
	var tower_id: int = towers.placed_towers.keys()[0]
	var target: MonsterEntity = _scene._monster_manager.spawn_monster(&"spore_skitterling", GGrid.get_spawn_cells()[0], 1, 1)
	_scene._on_tower_projectile_fired(tower_id, target.entity_id, false)
	var marks: ShotMarks = _scene._shot_marks
	assert_int(marks.get_shadow_count()).is_equal(1)
	var shot: ProjectileVisual = marks._shots[0]
	assert_vector(shot.ground_from).is_equal((towers.placed_towers[tower_id] as TowerMissionState).world_position)
	target.monster_instance._drop_lift = 0.0  # it has landed
	shot._process(10.0)
	assert_int(marks.get_mark_count()).is_equal(1)
	_scene._build_scenery(GGrid.get_grid_cols(), GGrid.get_grid_rows(), 64.0)
	assert_int(marks.get_mark_count()).is_equal(0)


func test_a_hero_fireball_scorches_the_spot_it_lands_on() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	var at: Vector2 = GGrid.cell_to_world(GGrid.get_spawn_cells()[0])
	_scene._on_hero_skill_cast(&"elem_firestorm", at + Vector2(100.0, 0.0), at,
			GGameDataRegistry.get_skill_definition(&"elem_firestorm").effect_data)
	var marks: ShotMarks = _scene._shot_marks
	assert_int(marks.get_mark_count()).is_equal(0)  # still in the air
	(_scene._dynamic_visuals_root.get_node("HeroSkillEffect") as HeroSkillEffect)._process(HeroSkillEffect.THROW_SECONDS)
	assert_int(marks.get_mark_count()).is_equal(1)
	assert_vector(marks._marks[0]["at"]).is_equal(at)


func test_the_wading_hero_makes_rings_and_no_dust() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	var ripples: WadingRipples = _scene._wading_ripples
	ripples._process(0.1)
	assert_int(ripples.get_ring_count()).is_equal(0)
	var flood: Array[Vector2i] = [GGrid.world_to_cell(_scene._hero.global_position)]
	GGrid.set_flooded_cells(flood)
	ripples._process(0.1)
	assert_int(ripples.get_ring_count()).is_equal(1)
	assert_bool(_scene._is_hero_wading()).is_true()
	flood.clear()
	GGrid.set_flooded_cells(flood)


func test_birds_and_critters_flee_a_flood_until_it_recedes() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	var cells: Array[Vector2i] = [Vector2i(5, 5), Vector2i(6, 5)]
	GEventBus.flood_warned.emit(cells, 3.0)
	assert_array(Array(_scene._scenery_threat_positions())).contains([GGrid.cell_to_world(cells[0]), GGrid.cell_to_world(cells[1])])
	assert_array(Array(_scene._scenery_pusher_positions())).not_contains([GGrid.cell_to_world(cells[0])])
	GEventBus.flood_receded.emit()
	assert_array(Array(_scene._scenery_threat_positions())).not_contains([GGrid.cell_to_world(cells[0])])


func test_the_gate_sign_stays_over_the_dark_at_night_only() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	var gate: Vector2i = GGrid.get_goal_cells()[0]
	var visual: GateVisual = _scene._gate_visuals[gate]
	GEventBus.gate_marked.emit(gate, 1)
	assert_int(visual.z_index).is_less(NightOverlay.OVERLAY_Z)
	_scene._night_lights.night = true
	GEventBus.gate_marked.emit(gate, 2)
	assert_int(visual.z_index).is_greater(NightOverlay.OVERLAY_Z)


# Captives, slice 3: the Send button, then a tower.
func test_the_send_button_arms_the_pick_and_a_tower_gets_the_villager() -> void:
	GMissionSelect.select_mission("the_gap")
	GMissionSelect.confirm_launch()
	var ids: Array[int] = []
	for y: int in range(2, 9):
		for x: int in range(3, 14):
			if ids.size() < 2 and _scene._tower_system.place_tower_at(&"archer", GGrid.cell_to_world(Vector2i(x, y))):
				ids.append(_scene._tower_system.placed_towers.keys()[-1])
	assert_array(ids).has_size(2)
	var captive := Captives.Captive.new()
	captive.villager = &"villager_farmer"
	captive.state = Captives.State.CREW
	captive.tower_id = ids[0]
	_scene._captives._captives.append(captive)
	_scene._inspect_tower(ids[0])
	_scene._refresh_crew_shown()
	var button: Button = (_scene._hud as MissionHud)._planning_cluster.get_crew_button()
	assert_bool(button.visible).is_true()
	button.pressed.emit()
	assert_int(_scene._captive_view.sending_from).is_equal(ids[0])
	button.pressed.emit()  # again: they stay
	assert_int(_scene._captive_view.sending_from).is_equal(Captives.NO_TOWER)
	button.pressed.emit()
	_scene.pick_crew_tower(ids[1])
	assert_int(captive.tower_id).is_equal(ids[1])
	assert_int(captive.state).is_equal(Captives.State.RUNNING)
	assert_int(_scene._captive_view.sending_from).is_equal(Captives.NO_TOWER)
	assert_int(_scene._inspected_id).is_equal(ids[1])
