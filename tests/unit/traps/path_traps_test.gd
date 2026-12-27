## Path traps slice 1 (2026-12-13): Spike Traps laid on lane (PATH) cells
## between waves. A trap fires when a ground monster steps on it, hits every
## ground monster in reach, rearms, and breaks after its last charge.
extends GdUnitTestSuite

const CELL := 64.0
const COLS := 10
const ROWS := 6
const PATH_ROW := 3
const SPIKES: StringName = &"spike_trap"
const TAR: StringName = &"tar_pit"
const BEAR: StringName = &"bear_trap"
const BARRICADE: StringName = &"barricade"


class MonsterSource:
	extends RefCounted
	var active_monsters: Array[MonsterEntity] = []
	## [entity_id, source, value, duration] per apply_zone_slow call.
	var slows: Array = []
	## [entity_id, duration] per apply_stun call.
	var stuns: Array = []

	func apply_zone_slow(entity_id: int, source: StringName, value: float, duration: float) -> void:
		slows.append([entity_id, source, value, duration])

	func apply_stun(entity_id: int, duration: float) -> void:
		stuns.append([entity_id, duration])

	## [entity_id, duration] per apply_block call (barricade).
	var blocks: Array = []

	func apply_block(entity_id: int, duration: float) -> void:
		blocks.append([entity_id, duration])


var _grid: Grid
var _traps: PathTraps
var _source: MonsterSource
var _gold: int = 100
var _gold_events: Array = []
var _damage: Array[MonsterDamageTaken] = []
var _triggered: Array = []
var _removed: Array = []


func before_test() -> void:
	var cfg := GridConfig.new()
	cfg.cols = COLS
	cfg.rows = ROWS
	cfg.cell_size = CELL
	var cells: Dictionary[Vector2i, int] = {}
	for x: int in COLS:
		for y: int in ROWS:
			cells[Vector2i(x, y)] = Grid.CellType.PATH if y == PATH_ROW else Grid.CellType.PLACEABLE
	cfg.cells = cells
	_grid = Grid.new()
	_grid.initialize(cfg)
	_gold = 100
	_gold_events.clear()
	_damage.clear()
	_triggered.clear()
	_removed.clear()
	_source = MonsterSource.new()
	_traps = PathTraps.new()
	_traps.grid = _grid
	_traps.monster_manager = _source
	_traps.can_afford = func(cost: int) -> bool: return _gold >= cost
	add_child(_traps)
	_traps.set_physics_process(false)
	GEventBus.resources_changed.connect(_on_gold)
	GEventBus.monster_damage_taken.connect(_on_damage)
	GEventBus.trap_triggered.connect(_on_triggered)
	GEventBus.trap_removed.connect(_on_removed)
	_set_phase("INTERMISSION")


func after_test() -> void:
	GEventBus.resources_changed.disconnect(_on_gold)
	GEventBus.monster_damage_taken.disconnect(_on_damage)
	GEventBus.trap_triggered.disconnect(_on_triggered)
	GEventBus.trap_removed.disconnect(_on_removed)
	for entity: MonsterEntity in _source.active_monsters:
		entity.free()
	_traps.free()
	_grid.free()


func _on_gold(gold: int, source: StringName) -> void:
	_gold_events.append([gold, source])


func _on_damage(payload: MonsterDamageTaken) -> void:
	_damage.append(payload)


func _on_triggered(trap_id: int, hit_count: int, charges_left: int) -> void:
	_triggered.append([trap_id, hit_count, charges_left])


func _on_removed(trap_id: int, broken: bool) -> void:
	_removed.append([trap_id, broken])


func _set_phase(phase: String) -> void:
	GEventBus.mission_phase_changed.emit("", phase, 0.0)


func _start_wave(wave_number: int) -> void:
	GEventBus.wave_started.emit(wave_number, 10, 1.0)
	_set_phase("WAVE_ACTIVE")


func _monster(at: Vector2, flying: bool = false, entity_id: int = -1) -> MonsterEntity:
	var entity := MonsterEntity.new()
	var res := MonsterResource.new()
	res.movement_type = "flying" if flying else "ground"
	entity.resource = res
	entity.entity_id = entity_id if entity_id >= 0 else _source.active_monsters.size() + 1
	entity.lifecycle_state = MonsterEntity.State.ACTIVE
	add_child(entity)
	entity.global_position = at
	_source.active_monsters.append(entity)
	return entity


func _lane(col: int) -> Vector2i:
	return Vector2i(col, PATH_ROW)


func test_catalog_ships_the_spike_trap() -> void:
	var res: TrapResource = PathTraps.catalog().get(SPIKES) as TrapResource
	assert_object(res).is_not_null()
	assert_str(res.effect).is_equal("spikes")
	assert_int(res.cost).is_greater(0)
	assert_int(res.charges).is_greater(0)


func test_traps_go_only_on_free_lane_cells_between_waves_with_the_gold() -> void:
	assert_bool(_traps.can_place(SPIKES, _lane(2))).is_true()
	assert_bool(_traps.can_place(SPIKES, Vector2i(2, 0))).override_failure_message("build cell").is_false()
	assert_bool(_traps.can_place(&"nope", _lane(2))).is_false()
	_traps.place_trap(SPIKES, _lane(2))
	assert_bool(_traps.can_place(SPIKES, _lane(2))).override_failure_message("occupied").is_false()
	_gold = 5
	assert_bool(_traps.can_place(SPIKES, _lane(4))).override_failure_message("no gold").is_false()
	_gold = 100
	_set_phase("WAVE_ACTIVE")
	assert_bool(_traps.can_place(SPIKES, _lane(4))).override_failure_message("mid-wave").is_false()
	assert_int(_traps.place_trap(SPIKES, _lane(4))).is_equal(-1)


func test_placing_charges_the_price_and_records_the_trap() -> void:
	var trap_id: int = _traps.place_trap(SPIKES, _lane(3))
	assert_int(trap_id).is_greater(0)
	assert_int(_traps.trap_at(_lane(3))).is_equal(trap_id)
	assert_int(_traps.charges_left(trap_id)).is_equal(PathTraps.catalog()[SPIKES].charges)
	assert_array(_gold_events).contains([[-PathTraps.catalog()[SPIKES].cost, PathTraps.GOLD_SOURCE]])


func test_a_ground_monster_sets_it_off_and_everyone_on_it_is_hit() -> void:
	var trap_id: int = _traps.place_trap(SPIKES, _lane(5))
	var center: Vector2 = _grid.cell_to_world(_lane(5))
	_monster(center + Vector2(5, 0), false, 11)
	_monster(center + Vector2(-30, 0), false, 12)  # in hit reach, outside trigger reach
	_monster(center + Vector2(200, 0), false, 13)  # elsewhere on the lane
	_start_wave(3)
	_traps.tick(0.016)
	assert_int(_damage.size()).is_equal(2)
	var expected: int = PathTraps.catalog()[SPIKES].damage_for_wave(3)
	for ev: MonsterDamageTaken in _damage:
		assert_int(ev.amount).is_equal(expected)
		assert_int(ev.source_type).is_equal(PathTraps.DAMAGE_SOURCE_TYPE)
	assert_array(_triggered).is_equal([[trap_id, 2, PathTraps.catalog()[SPIKES].charges - 1]])
	# Rearming: no second trigger until rearm_seconds pass.
	_traps.tick(0.5)
	assert_int(_triggered.size()).is_equal(1)
	_traps.tick(PathTraps.catalog()[SPIKES].rearm_seconds)
	assert_int(_triggered.size()).is_equal(2)


func test_flyers_and_burrowed_monsters_pass_safely() -> void:
	_traps.place_trap(SPIKES, _lane(5))
	var center: Vector2 = _grid.cell_to_world(_lane(5))
	_monster(center, true)
	var digger: MonsterEntity = _monster(center)
	digger.burrowed = true
	_start_wave(1)
	_traps.tick(0.016)
	assert_array(_triggered).is_empty()
	assert_array(_damage).is_empty()


func test_traps_never_fire_between_waves() -> void:
	_traps.place_trap(SPIKES, _lane(5))
	_monster(_grid.cell_to_world(_lane(5)))
	_traps.tick(0.016)
	assert_array(_triggered).is_empty()


func test_the_last_charge_breaks_the_trap_and_frees_the_cell() -> void:
	var trap_id: int = _traps.place_trap(SPIKES, _lane(5))
	_monster(_grid.cell_to_world(_lane(5)))
	_start_wave(1)
	var charges: int = PathTraps.catalog()[SPIKES].charges
	for i: int in charges:
		_traps.tick(10.0)
	assert_int(_triggered.size()).is_equal(charges)
	assert_array(_removed).is_equal([[trap_id, true]])
	assert_int(_traps.trap_count()).is_equal(0)
	assert_int(_traps.trap_at(_lane(5))).is_equal(-1)


func test_damage_grows_with_the_wave() -> void:
	var res: TrapResource = PathTraps.catalog()[SPIKES]
	assert_int(res.damage_for_wave(1)).is_equal(roundi(res.damage))
	assert_int(res.damage_for_wave(6)).is_greater(res.damage_for_wave(1))
	assert_int(res.damage_for_wave(0)).is_equal(res.damage_for_wave(1))


func test_a_new_mission_clears_the_lane() -> void:
	var trap_id: int = _traps.place_trap(SPIKES, _lane(1))
	# This fixture owns only a lane. A global launch also starts WaveManager
	# against an uninitialised mission grid and leaks unrelated scene nodes.
	assert_bool(GEventBus.mission_launched.is_connected(_traps._on_mission_launched)).is_true()
	_traps._on_mission_launched("the_gap", PackedStringArray(), 1)
	assert_array(_removed).is_equal([[trap_id, false]])
	assert_int(_traps.trap_count()).is_equal(0)


func test_visual_spikes_shoot_up_then_sink_and_a_break_frees_it() -> void:
	var vis: PathTrapVisual = auto_free(PathTrapVisual.new())
	add_child(vis)
	vis.configure(SPIKES, 15)
	vis.trigger(14, 1)
	assert_int(vis.get_charges()).is_equal(14)
	# Polled with a deadline, not fixed waits: a frame hitch in the runner
	# would otherwise skip past the short rise/hold window.
	var peak: float = 0.0
	var deadline: int = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline and vis.get_extension() < 0.99:
		await get_tree().process_frame
	peak = vis.get_extension()
	assert_float(peak).is_greater(0.99)
	deadline = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline and vis.get_extension() > 0.0:
		await get_tree().process_frame
	assert_float(vis.get_extension()).is_equal(0.0)
	vis.remove(true)
	deadline = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline and is_instance_valid(vis):
		await get_tree().process_frame
	assert_bool(is_instance_valid(vis)).is_false()


# --- Slice 2 (2026-12-13): Tar Pit and Bear Trap -----------------------------

func test_catalog_ships_the_tar_pit_and_bear_trap() -> void:
	var tar: TrapResource = PathTraps.catalog().get(TAR) as TrapResource
	var bear: TrapResource = PathTraps.catalog().get(BEAR) as TrapResource
	assert_str(tar.effect).is_equal("tar")
	assert_float(tar.slow_value).is_between(0.1, 0.8)
	assert_str(bear.effect).is_equal("snare")
	assert_float(bear.effect_seconds).is_greater(0.0)
	assert_float(bear.rearm_seconds).is_greater(bear.effect_seconds)
	assert_str(tar.summary()).contains("slows")
	assert_str("\n".join(bear.stat_lines())).contains("Root")


func test_tar_slows_everyone_in_it_without_damage_and_pulses_while_occupied() -> void:
	var trap_id: int = _traps.place_trap(TAR, _lane(5))
	var center: Vector2 = _grid.cell_to_world(_lane(5))
	_monster(center + Vector2(4, 0), false, 21)
	_monster(center + Vector2(-30, 0), false, 22)
	_monster(center + Vector2(200, 0), false, 23)
	_monster(center, true, 24)  # flyer passes over
	_start_wave(2)
	_traps.tick(0.016)
	var res: TrapResource = PathTraps.catalog()[TAR]
	assert_array(_source.slows).is_equal([[21, TAR, res.slow_value, res.effect_seconds],
			[22, TAR, res.slow_value, res.effect_seconds]])
	assert_array(_damage).is_empty()
	assert_array(_triggered).is_equal([[trap_id, 2, res.charges - 1]])
	_traps.tick(res.rearm_seconds)
	assert_int(_triggered.size()).override_failure_message("pulses again after rearm").is_equal(2)


func test_bear_trap_roots_only_the_nearest_monster_and_bites() -> void:
	var trap_id: int = _traps.place_trap(BEAR, _lane(5))
	var center: Vector2 = _grid.cell_to_world(_lane(5))
	_monster(center + Vector2(-20, 0), false, 31)
	_monster(center + Vector2(6, 0), false, 32)
	_start_wave(1)
	_traps.tick(0.016)
	var res: TrapResource = PathTraps.catalog()[BEAR]
	assert_array(_source.stuns).is_equal([[32, res.effect_seconds]])
	assert_int(_damage.size()).is_equal(1)
	assert_int(_damage[0].entity_id).is_equal(32)
	assert_int(_damage[0].amount).is_equal(res.damage_for_wave(1))
	assert_array(_triggered).is_equal([[trap_id, 1, res.charges - 1]])
	assert_array(_source.slows).is_empty()


func test_visual_jaws_snap_shut_hold_then_reopen() -> void:
	var vis: PathTrapVisual = auto_free(PathTrapVisual.new())
	add_child(vis)
	vis.configure(BEAR, 5)
	assert_str(vis.effect).is_equal("snare")
	vis.trigger(4, 1)
	var deadline: int = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < deadline and vis.get_extension() < 0.99:
		await get_tree().process_frame
	assert_float(vis.get_extension()).is_greater(0.99)
	# Still shut a second later (held for the root time).
	await get_tree().create_timer(1.0).timeout
	assert_float(vis.get_extension()).is_equal(1.0)
	deadline = Time.get_ticks_msec() + 4000
	# != not >: the springy reopen overshoots just below 0 before settling.
	while Time.get_ticks_msec() < deadline and vis.get_extension() != 0.0:
		await get_tree().process_frame
	assert_float(vis.get_extension()).is_equal(0.0)


func test_visual_tar_ripples_and_settles() -> void:
	var vis: PathTrapVisual = auto_free(PathTrapVisual.new())
	add_child(vis)
	vis.configure(TAR, 40)
	assert_str(vis.effect).is_equal("tar")
	vis.trigger(39, 2)
	var deadline: int = Time.get_ticks_msec() + 1500
	var peak: float = 0.0
	while Time.get_ticks_msec() < deadline and (peak < 0.99 or vis.get_extension() > 0.0):
		peak = maxf(peak, vis.get_extension())
		await get_tree().process_frame
	assert_float(peak).is_greater(0.5)
	assert_float(vis.get_extension()).is_equal(0.0)


# --- Slice 3 (2026-12-13): charges-left badge ---------------------------------

func test_visual_badge_sits_on_the_plate_and_tracks_charges() -> void:
	# Arrange
	var vis: PathTrapVisual = auto_free(PathTrapVisual.new())
	add_child(vis)
	vis.configure(SPIKES, 15)
	# Act
	vis.trigger(3, 1)
	await get_tree().process_frame
	# Assert: the badge is inside the plate's half-size box and shows the new count.
	var badge: Vector2 = vis.get_badge_center()
	assert_float(absf(badge.x)).is_less_equal(PathTrapVisual.HALF_SIZE)
	assert_float(absf(badge.y)).is_less_equal(PathTrapVisual.HALF_SIZE * PathTrapVisual.Y_SQUASH)
	assert_int(vis.get_charges()).is_equal(3)


# --- Barricade (2026-12-14) -----------------------------------------------------

func test_barricade_catalog_ships_it_with_toughness_and_no_damage() -> void:
	# Arrange / Act
	var res: TrapResource = PathTraps.catalog().get(BARRICADE) as TrapResource
	# Assert
	assert_object(res).is_not_null()
	assert_str(res.effect).is_equal("barricade")
	assert_int(res.charges).is_equal(20)
	assert_int(res.damage_for_wave(5)).is_equal(0)
	assert_str(res.summary()).contains("holds ground monsters")
	assert_str(res.stat_lines()[2]).contains("Toughness: 20")


func test_barricade_holds_monsters_every_tick_and_strikes_wear_it_down() -> void:
	# Arrange: two ground monsters at the barricade, a flyer and a far monster.
	var trap_id: int = _traps.place_trap(BARRICADE, _lane(4))
	var center: Vector2 = _grid.cell_to_world(_lane(4))
	var a: MonsterEntity = _monster(center - Vector2(30.0, 0.0))
	var b: MonsterEntity = _monster(center - Vector2(34.0, 0.0))
	_monster(center - Vector2(20.0, 0.0), true)
	_monster(center - Vector2(200.0, 0.0))
	_start_wave(1)
	# Act: first contact strikes at once.
	_traps.tick(0.016)
	# Assert
	assert_int(_source.blocks.size()).is_equal(2)
	assert_array(_source.blocks.map(func(e: Array) -> int: return e[0])).contains_exactly_in_any_order([a.entity_id, b.entity_id])
	assert_int(_triggered.size()).is_equal(1)
	assert_int(_traps.charges_left(trap_id)).is_equal(18)
	assert_int(_damage.size()).is_equal(0)
	# Act: still held mid-rearm, no new strike.
	_traps.tick(0.5)
	assert_int(_source.blocks.size()).is_equal(4)
	assert_int(_triggered.size()).is_equal(1)
	# Act: the rearm runs out: the next strike round.
	_traps.tick(0.6)
	assert_int(_triggered.size()).is_equal(2)
	assert_int(_traps.charges_left(trap_id)).is_equal(16)


func test_barricade_strikes_are_capped_and_breaking_it_frees_the_lane() -> void:
	# Arrange: six monsters piled up; only max_strikers (4) strike per round.
	var trap_id: int = _traps.place_trap(BARRICADE, _lane(4))
	var center: Vector2 = _grid.cell_to_world(_lane(4))
	for i: int in 6:
		_monster(center - Vector2(25.0 + float(i), 0.0))
	_start_wave(1)
	_traps.tick(0.016)
	assert_int(_traps.charges_left(trap_id)).is_equal(16)
	# Act: four more rounds take the remaining 16.
	for i: int in 4:
		_traps.tick(1.0)
	# Assert
	assert_int(_traps.trap_count()).is_equal(0)
	assert_int(_traps.trap_at(_lane(4))).is_equal(-1)
	assert_array(_removed).contains([[trap_id, true]])
	# Act: nothing is held any more.
	var holds: int = _source.blocks.size()
	_traps.tick(1.0)
	assert_int(_source.blocks.size()).is_equal(holds)


func test_barricade_boss_smashes_it_at_once_without_being_held() -> void:
	# Arrange
	var trap_id: int = _traps.place_trap(BARRICADE, _lane(4))
	var boss: MonsterEntity = _monster(_grid.cell_to_world(_lane(4)) - Vector2(30.0, 0.0))
	boss.resource.tier = 2
	_start_wave(1)
	# Act
	_traps.tick(0.016)
	# Assert
	assert_int(_source.blocks.size()).is_equal(0)
	assert_array(_triggered).contains([[trap_id, 1, 0]])
	assert_array(_removed).contains([[trap_id, true]])


func test_barricade_lane_axis_follows_the_neighbouring_lane_cells() -> void:
	# Arrange / Act / Assert: the test lane runs along row PATH_ROW.
	assert_bool(_traps.lane_runs_horizontal(_lane(4))).is_true()
	assert_bool(_traps.lane_runs_horizontal(Vector2i(4, 0))).is_false()


func test_visual_barricade_loses_stakes_and_shakes_on_a_strike() -> void:
	# Arrange
	var vis: PathTrapVisual = auto_free(PathTrapVisual.new())
	add_child(vis)
	vis.configure(BARRICADE, 20)
	vis.set_lane_horizontal(false)
	assert_int(vis.stakes_standing()).is_equal(PathTrapVisual.STAKE_COUNT)
	# Act
	vis.trigger(9, 3)
	# Assert: about half the toughness -> 3 of 5 stakes; one left still shows the minimum.
	assert_int(vis.stakes_standing()).is_equal(3)
	assert_float(vis.get_extension()).is_greater(0.5)
	var deadline: int = Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < deadline and vis.get_extension() > 0.0:
		await get_tree().process_frame
	assert_float(vis.get_extension()).is_equal(0.0)
	vis.trigger(1, 1)
	assert_int(vis.stakes_standing()).is_equal(PathTrapVisual.STAKE_MIN)
