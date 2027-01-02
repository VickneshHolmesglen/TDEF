## Integration tests for Story 007 (TR-hud-000, ADR-0031): Wave Composition
## Preview Display (Core Rules Group 3c, Rules 11f-11i; Confirmed Signal
## Contract PC-5, composition half). Closes tower.md Rule 8's composition-
## bucketing mandate.
##
## MissionHud IS added to the test's own scene tree (add_child()), matching
## this epic's established convention (mission_hud_test_helper.gd). Real
## GameDataRegistry monster content is used (goblin_runner=STANDARD,
## forest_troll_elite=ELITE, goblin_warlord_boss=BOSS) so tier resolution
## exercises the genuine data path, not a test double.
extends GdUnitTestSuite

const SPAWN_CELL := Vector2i(0, 0)


func _make_config() -> GridConfig:
	var cfg := GridConfig.new()
	cfg.cols = 1
	cfg.rows = 1
	cfg.cell_size = 64.0
	cfg.cells = {SPAWN_CELL: Grid.CellType.SPAWN}
	return cfg


var _hud: MissionHud


func before_test() -> void:
	GGrid.initialize(_make_config())
	_hud = MissionHudTestHelper.build_hud()
	add_child(_hud)


func after_test() -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.queue_free()
	_hud = null


func _composition() -> Array:
	return [
		{"monster_id": &"goblin_runner", "count": 3},
		{"monster_id": &"forest_troll_elite", "count": 1},
	]


# ---------------------------------------------------------------------------
# AC-36: SCOUT mount -> full per-monster breakdown, no aggregation
# ---------------------------------------------------------------------------

## Player-requested 2026-08-16 ("UI Changes.PNG" red box): each row is an
## HBoxContainer (picture + count), not a plain Label with the monster's name.
## 2026-12-05: monsters with a 3D model (both of these) show it marching in a
## "Figure3D" view, like the lane and Mission Select's roster, instead of the
## old 2D sprite; the row's tooltip names the monster.
func test_scout_mount_renders_full_per_monster_breakdown() -> void:
	_hud._on_mission_phase_changed("IDLE", "SCOUT", 0.0)

	GEventBus.wave_preview_available.emit(1, _composition(), Vector2i(-1, -1))

	var host: VBoxContainer = _hud._planning_cluster._composition_preview_host
	assert_int(host.get_child_count()).is_equal(2)
	var row0 := host.get_child(0) as HBoxContainer
	var row1 := host.get_child(1) as HBoxContainer
	assert_object(row0).is_not_null()
	assert_object(row1).is_not_null()
	assert_int(row0.get_child_count()).is_equal(2)  # figure + count label
	assert_str((row0.get_child(1) as Label).text).is_equal("x3")
	# The Forest Troll has damage-type resistances (2026-12-15): its count
	# sits on top of a column with one line per type.
	var column := row1.get_child(1) as VBoxContainer
	assert_object(column).is_not_null()
	assert_str((column.get_child(0) as Label).text).is_equal("x1")
	assert_str((column.get_child(1) as Label).text).is_equal("Fire +50%")
	assert_str((column.get_child(2) as Label).text).is_equal("Poison -40%")


func test_scout_rows_show_marching_3d_figures_named_by_tooltip() -> void:
	_hud._on_mission_phase_changed("IDLE", "SCOUT", 0.0)

	GEventBus.wave_preview_available.emit(1, _composition(), Vector2i(-1, -1))

	var host: VBoxContainer = _hud._planning_cluster._composition_preview_host
	var ids: Array[StringName] = [&"goblin_runner", &"forest_troll_elite"]
	for i: int in ids.size():
		var row := host.get_child(i) as HBoxContainer
		var view := row.get_node_or_null("Figure3D/UnitViewport3D") as UnitViewport3D
		assert_object(view).is_not_null()
		assert_object(view.model).is_not_null()
		assert_float(view.march_speed_px).is_greater(0.0)
		assert_str(row.tooltip_text).starts_with(GGameDataRegistry.get_monster_resource(ids[i]).display_name)
		assert_int(row.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)


# ---------------------------------------------------------------------------
# AC-35: INTERMISSION mount -> tier-bucketed totals, one line per non-zero tier
# ---------------------------------------------------------------------------

func test_intermission_mount_renders_tier_bucketed_totals() -> void:
	_hud._on_mission_phase_changed("IDLE", "SCOUT", 0.0)
	_hud._on_mission_phase_changed("SCOUT", "PRE_WAVE", 0.0)
	_hud._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_hud._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)

	GEventBus.wave_preview_available.emit(2, _composition(), Vector2i(-1, -1))

	var host: VBoxContainer = _hud._planning_cluster._composition_preview_host
	assert_int(host.get_child_count()).is_equal(3)  # 2 non-zero buckets, no BOSS line, and what the wave is weak to
	assert_str((host.get_child(0) as Label).text).is_equal(tr("HUD_PREVIEW_TIER_COUNT") % [3, tr("HUD_TIER_STANDARD")])
	assert_str((host.get_child(1) as Label).text).is_equal(tr("HUD_PREVIEW_TIER_COUNT") % [1, tr("HUD_TIER_ELITE")])


# ---------------------------------------------------------------------------
# AC-37: branch determined by mount phase, not payload inspection
# ---------------------------------------------------------------------------

func test_same_payload_renders_differently_by_mount_phase_alone() -> void:
	_hud._on_mission_phase_changed("IDLE", "SCOUT", 0.0)
	GEventBus.wave_preview_available.emit(1, _composition(), Vector2i(-1, -1))
	var scout_host: VBoxContainer = _hud._planning_cluster._composition_preview_host
	var scout_line_count: int = scout_host.get_child_count()

	_hud._on_mission_phase_changed("SCOUT", "PRE_WAVE", 0.0)
	_hud._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_hud._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)
	GEventBus.wave_preview_available.emit(2, _composition(), Vector2i(-1, -1))
	var intermission_host: VBoxContainer = _hud._planning_cluster._composition_preview_host

	assert_int(scout_line_count).is_equal(2)  # full breakdown: 1 line per monster type
	assert_int(intermission_host.get_child_count()).is_equal(3)  # tier-bucketed: 1 line per tier, and the weakness line
	assert_str((intermission_host.get_child(0) as Label).text).is_equal(tr("HUD_PREVIEW_TIER_COUNT") % [3, tr("HUD_TIER_STANDARD")])


# ---------------------------------------------------------------------------
# AC-38: fresh repopulation, no carryover across Planning Cluster instances
# ---------------------------------------------------------------------------

func test_fresh_planning_cluster_starts_with_no_composition_display() -> void:
	_hud._on_mission_phase_changed("IDLE", "SCOUT", 0.0)
	GEventBus.wave_preview_available.emit(1, _composition(), Vector2i(-1, -1))

	_hud._on_mission_phase_changed("SCOUT", "PRE_WAVE", 0.0)
	_hud._on_mission_phase_changed("PRE_WAVE", "WAVE_ACTIVE", 0.0)
	_hud._on_mission_phase_changed("WAVE_ACTIVE", "INTERMISSION", 0.0)

	# New instance, no wave_preview_available received yet — must start empty.
	var host: VBoxContainer = _hud._planning_cluster._composition_preview_host
	assert_int(host.get_child_count()).is_equal(0)


func test_the_weakness_line_does_not_stretch_the_card() -> void:
	for phase: Array in [["IDLE", "SCOUT"], ["SCOUT", "PRE_WAVE"], ["PRE_WAVE", "WAVE_ACTIVE"], ["WAVE_ACTIVE", "INTERMISSION"]]:
		_hud._on_mission_phase_changed(phase[0], phase[1], 0.0)
	GEventBus.wave_preview_available.emit(2, _composition(), Vector2i(-1, -1))
	await await_idle_frame()
	await await_idle_frame()
	assert_float(_hud._planning_cluster._composition_card.size.y).is_less(150.0)
