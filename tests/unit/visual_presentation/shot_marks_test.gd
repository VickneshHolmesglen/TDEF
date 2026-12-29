extends GdUnitTestSuite

## Shadows under tower shots and the marks they leave (2026-12-30): ShotMarks
## follows a ProjectileVisual from its tower's foot to where it lands.

const ProjectileVisualScene: PackedScene = preload("res://src/scenes/ProjectileVisual.tscn")
const PROFILE_PATH := "res://assets/data/hd2d/the_gap_scenery.tres"
const CELL: float = 64.0
const FOOT := Vector2(2.5 * CELL, 2.5 * CELL)
const CROWN := FOOT - Vector2(0.0, 60.0)
const ON_ROAD := Vector2(5.5 * CELL, 5.5 * CELL)
## Columns 8 to 12 of the test map are a river.
const IN_RIVER := Vector2(10.5 * CELL, 5.5 * CELL)

var _marks: ShotMarks
var _target: MonsterEntity


func before_test() -> void:
	var cfg := GridConfig.new()
	cfg.cols = 20
	cfg.rows = 10
	cfg.cell_size = CELL
	for row: int in cfg.rows:
		for col: int in cfg.cols:
			cfg.cells[Vector2i(col, row)] = Grid.CellType.PATH
			if col >= 8 and col < 13:
				cfg.water[Vector2i(col, row)] = true
	cfg.cells[Vector2i(0, 5)] = Grid.CellType.SPAWN
	cfg.cells[Vector2i(19, 5)] = Grid.CellType.GOAL
	GGrid.initialize(cfg)
	var scenery: Hd2dScenery = auto_free(Hd2dScenery.new())
	scenery.profile = load(PROFILE_PATH) as Hd2dSceneryProfile
	scenery.set_terrain(TerrainSurface.from_config(cfg, TerrainTuning.load_default()))
	add_child(scenery)
	_marks = ShotMarks.new()
	_marks.setup(scenery)
	_marks.set_process(false)
	_target = auto_free(MonsterEntity.new())
	_target.resource = MonsterResource.new()
	_target.position = ON_ROAD
	add_child(_target)


func after_test() -> void:
	var dry: Array[Vector2i] = []
	GGrid.set_flooded_cells(dry)


func _shoot(style: StringName, element: String = "", type: String = "BALLISTIC") -> ProjectileVisual:
	var shot: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(shot)
	shot.set_process(false)
	shot.configure("elemental" if element != "" else "physical", type, CROWN, _target, 0.0, element, false, style)
	_marks.follow(shot, FOOT)
	return shot


## Shoots and lets the shot arrive.
func _hit(style: StringName, element: String = "", type: String = "BALLISTIC") -> void:
	_shoot(style, element, type)._process(10.0)


func test_each_shot_leaves_the_mark_of_its_kind() -> void:
	var expected: Array = [
		[AttackStyle.CANNON, "", ShotMarks.Kind.HOLE], [AttackStyle.SIEGE, "", ShotMarks.Kind.HOLE],
		[AttackStyle.MAGIC, "fire", ShotMarks.Kind.BURN], [AttackStyle.MAGIC, "lightning", ShotMarks.Kind.BURN],
		[AttackStyle.MAGIC, "arcane", ShotMarks.Kind.BURN], [AttackStyle.MAGIC, "frost", ShotMarks.Kind.FROST],
		[AttackStyle.MAGIC, "poison", ShotMarks.Kind.SPLAT], [AttackStyle.ARROW, "", ShotMarks.Kind.NONE],
		[AttackStyle.AXE, "", ShotMarks.Kind.NONE], [AttackStyle.SPIRIT, "", ShotMarks.Kind.NONE],
	]
	for row: Array in expected:
		_marks.reset()
		_hit(row[0], row[1])
		var kinds: Array = _marks._marks.map(func(mark: Dictionary) -> int: return mark["kind"])
		assert_array(kinds).override_failure_message("%s %s left %s" % [row[0], row[1], kinds]) \
				.is_equal([] if row[2] == ShotMarks.Kind.NONE else [row[2]])


func test_the_mark_lies_where_the_shot_landed_and_fades() -> void:
	_hit(AttackStyle.SIEGE, "", "HOMING")
	assert_vector(_marks._marks[0]["at"]).is_equal(ON_ROAD)
	_marks._process(ShotMarks.MARK_SECONDS * 0.9)
	assert_int(_marks.multimesh.visible_instance_count).is_equal(1)
	_marks._process(ShotMarks.MARK_SECONDS * 0.2)
	assert_int(_marks.multimesh.visible_instance_count).is_equal(0)


func test_hits_on_one_spot_renew_the_mark() -> void:
	_hit(AttackStyle.CANNON)
	_marks._process(3.0)
	_target.position += Vector2(6.0, 0.0)
	_hit(AttackStyle.CANNON)
	assert_int(_marks.get_mark_count()).is_equal(1)
	assert_float(_marks._marks[0]["age"]).is_equal(0.0)
	_hit(AttackStyle.MAGIC, "fire")  # another kind: a mark of its own
	_target.position += Vector2(CELL, 0.0)
	_hit(AttackStyle.CANNON)
	assert_int(_marks.get_mark_count()).is_equal(3)


func test_no_mark_in_water_under_a_flyer_or_from_a_shot_that_lost_its_target() -> void:
	_target.position = IN_RIVER
	_hit(AttackStyle.CANNON)
	_target.position = ON_ROAD
	_target.resource.movement_type = &"flying"
	_hit(AttackStyle.CANNON)
	_target.resource.movement_type = &"ground"
	var lost: ProjectileVisual = _shoot(AttackStyle.SIEGE, "", "HOMING")
	_target.free()
	lost._process(0.01)
	lost._process(10.0)
	assert_int(_marks.get_mark_count()).is_equal(0)


func test_a_flood_washes_marks_away() -> void:
	_hit(AttackStyle.CANNON)
	var flood: Array[Vector2i] = [GGrid.world_to_cell(ON_ROAD)]
	GGrid.set_flooded_cells(flood)
	_marks._process(0.01)
	assert_int(_marks.get_mark_count()).is_equal(0)


func test_the_shadow_runs_from_the_foot_of_the_tower_to_the_target() -> void:
	var shot: ProjectileVisual = _shoot(AttackStyle.CANNON)
	assert_vector(shot.ground_point()).is_equal(FOOT)
	shot._process(shot._flight_duration * 0.5)
	assert_vector(shot.ground_point()).is_equal_approx((FOOT + ON_ROAD) * 0.5, Vector2.ONE * 0.01)
	assert_float(shot.ground_point().y).is_greater(shot.global_position.y)
	_marks._process(0.01)
	assert_int(_marks.multimesh.visible_instance_count).is_equal(1)
	shot.free()
	_marks._process(0.01)
	assert_int(_marks.get_shadow_count()).is_equal(0)


func test_glowing_shots_light_the_ground_and_beams_do_neither() -> void:
	assert_int(ShotMarks.shadow_kind_of(AttackStyle.MAGIC)).is_equal(ShotMarks.Kind.GLOW)
	assert_int(ShotMarks.shadow_kind_of(AttackStyle.CANNON)).is_equal(ShotMarks.Kind.SHADOW)
	_shoot(AttackStyle.MAGIC, "lightning", "BEAM")
	assert_int(_marks.get_shadow_count()).is_equal(0)


func test_a_barrage_stays_within_the_caps() -> void:
	for i: int in ShotMarks.MAX_MARKS + 10:
		_marks.add_mark(Vector2(20.0 + float(i % 11) * 40.0, 20.0 + floorf(i / 11.0) * 40.0), ShotMarks.Kind.HOLE, 20.0, Color.WHITE)
	assert_int(_marks.get_mark_count()).is_equal(ShotMarks.MAX_MARKS)
	for i: int in ShotMarks.MAX_SHADOWS + 10:
		_shoot(AttackStyle.ARROW)
	_marks._process(0.01)
	assert_int(_marks.multimesh.visible_instance_count).is_equal(ShotMarks.MAX_MARKS + ShotMarks.MAX_SHADOWS)
	_marks.reset()
	assert_int(_marks.multimesh.visible_instance_count).is_equal(0)
