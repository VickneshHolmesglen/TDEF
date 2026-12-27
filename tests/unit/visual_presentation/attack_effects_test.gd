extends GdUnitTestSuite

## Unit tests for attack effects per weapon type (2026-12-08): AttackStyle
## sorting, AttackBurstVfx muzzle/impact bursts and ProjectileVisual's
## per-style arc and impact burst.

const ProjectileVisualScene: PackedScene = preload("res://src/scenes/ProjectileVisual.tscn")


func test_resolve_sorts_shipped_weapons_into_four_styles() -> void:
	assert_str(AttackStyle.resolve("physical", 1, "weap_archer_t1")).is_equal("arrow")
	assert_str(AttackStyle.resolve("ranged", 2, "weap_volley_t2")).is_equal("arrow")
	assert_str(AttackStyle.resolve("physical", 2, "weap_bulwark_t2")).is_equal("cannon")
	assert_str(AttackStyle.resolve("physical", 3, "weap_warbreaker_t3")).is_equal("cannon")
	assert_str(AttackStyle.resolve("physical", 4, "weap_siege_t4")).is_equal("siege")
	assert_str(AttackStyle.resolve("ranged", 4, "weap_railgun_t4")).is_equal("siege")
	assert_str(AttackStyle.resolve("elemental", 4, "weap_firestorm_t4")).is_equal("magic")
	assert_str(AttackStyle.resolve("elemental", 1, "weap_frostbolt_t1")).is_equal("magic")


func test_resolve_handles_odd_weapon_ids() -> void:
	assert_str(AttackStyle.resolve("physical", 1, "")).is_equal("cannon")
	assert_str(AttackStyle.resolve("physical", 1, "archer")).is_equal("cannon")
	assert_str(AttackStyle.resolve("physical", 2, "weap_archer_crafted_t2")).is_equal("arrow")


func test_every_style_has_complete_params() -> void:
	for style: StringName in [AttackStyle.ARROW, AttackStyle.CANNON, AttackStyle.MAGIC, AttackStyle.SIEGE]:
		var look: Dictionary = AttackStyle.params(style)
		for key: String in ["lob", "head", "trail_width", "trail_color", "muzzle", "impact", "debris", "smoke", "life", "flash"]:
			assert_bool(look.has(key)).override_failure_message("%s lacks %s" % [style, key]).is_true()
	assert_float(AttackStyle.params(AttackStyle.SIEGE)["impact"] as float) \
			.is_greater(AttackStyle.params(AttackStyle.CANNON)["impact"] as float)
	assert_dict(AttackStyle.params(&"nonsense")).is_equal(AttackStyle.params(AttackStyle.CANNON))


func test_impact_bursts_throw_debris_per_style_and_free_themselves() -> void:
	for style: StringName in [AttackStyle.ARROW, AttackStyle.CANNON, AttackStyle.MAGIC, AttackStyle.SIEGE]:
		var fx := AttackBurstVfx.new()
		add_child(fx)
		fx.setup(style, AttackBurstVfx.Kind.IMPACT, Color.RED, Vector2.RIGHT)
		assert_int(fx.get_debris_count()).is_equal(AttackStyle.params(style)["debris"] as int)
		assert_int(fx.get_smoke_count()).is_equal(AttackStyle.params(style)["smoke"] as int)
		fx._process(fx.get_lifetime() * 0.5)
		assert_bool(fx.is_queued_for_deletion()).is_false()
		fx._process(fx.get_lifetime())
		assert_bool(fx.is_queued_for_deletion()).is_true()


func test_muzzle_flashes_are_shorter_and_only_magic_throws_sparks() -> void:
	var cannon := AttackBurstVfx.new()
	add_child(cannon)
	cannon.setup(AttackStyle.CANNON, AttackBurstVfx.Kind.MUZZLE, Color.WHITE, Vector2.LEFT)
	assert_float(cannon.get_lifetime()).is_less(AttackStyle.params(AttackStyle.CANNON)["life"] as float)
	assert_int(cannon.get_debris_count()).is_equal(0)
	assert_int(cannon.get_smoke_count()).is_equal(3)
	var magic := AttackBurstVfx.new()
	add_child(magic)
	magic.setup(AttackStyle.MAGIC, AttackBurstVfx.Kind.MUZZLE, Color.BLUE, Vector2.ZERO)
	assert_int(magic.get_debris_count()).is_equal(4)
	cannon.free()
	magic.free()


func test_cannon_shot_arcs_and_lands_on_the_aim_point() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(300.0, 0.0)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(p)
	p.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.CANNON)
	var lob: float = AttackStyle.params(AttackStyle.CANNON)["lob"] as float
	assert_vector(p.ballistic_point(0.5)).is_equal_approx(Vector2(150.0, -lob), Vector2(0.01, 0.01))
	assert_vector(p.ballistic_point(1.0)).is_equal_approx(Vector2(300.0, 0.0), Vector2(0.01, 0.01))
	target.free()


func test_arrival_spawns_one_impact_burst_of_the_shot_style() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(200.0, 0.0)
	var root := Node2D.new()
	add_child(root)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	root.add_child(p)
	p.configure("elemental", "BALLISTIC", Vector2.ZERO, target, 0.0, "fire", false, AttackStyle.MAGIC)
	p._process(5.0)
	var bursts: Array[Node] = root.find_children("ImpactBurst*", "", false, false)
	assert_int(bursts.size()).is_equal(1)
	assert_float((bursts[0] as AttackBurstVfx).get_lifetime()).is_equal(AttackStyle.params(AttackStyle.MAGIC)["life"] as float)
	target.free()
	root.free()


func test_homing_shot_whose_target_died_fades_without_a_burst() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(200.0, 0.0)
	var root := Node2D.new()
	add_child(root)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	root.add_child(p)
	p.configure("ranged", "HOMING", Vector2.ZERO, target, 0.0, "", false, AttackStyle.ARROW)
	target.free()
	p._process(0.01)
	p._process(1.0)
	assert_int(root.find_children("ImpactBurst*", "", false, false).size()).is_equal(0)
	root.free()


func test_projectile_path_looks_cover_every_branch_path() -> void:
	for style: StringName in TowerSpecialization.STYLE_PATHS:
		if style in [TowerSpecialization.SUPPORT, AttackStyle.QUAKE, AttackStyle.ROLL, AttackStyle.MOTH, AttackStyle.TONGUE, AttackStyle.BROOD, AttackStyle.WALL,
				AttackStyle.RAY, AttackStyle.RIFT]:  # none fires a projectile
			continue
		for path: StringName in TowerSpecialization.STYLE_PATHS[style]:
			assert_bool(ProjectileVisual.PATH_LOOKS.has(path)).override_failure_message(str(path)).is_true()


func test_projectile_mortar_shell_is_bigger_and_lobs_higher_than_a_plain_ball() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(300.0, 0.0)
	var plain: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(plain)
	plain.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.CANNON)
	var mortar: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(mortar)
	mortar.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.CANNON, &"mortar")
	assert_float(mortar.head_size()).is_greater(plain.head_size())
	assert_float(mortar.ballistic_point(0.5).y).is_less(plain.ballistic_point(0.5).y)
	assert_vector(mortar.ballistic_point(1.0)).is_equal_approx(Vector2(300.0, 0.0), Vector2(0.01, 0.01))
	plain.free()
	mortar.free()
	target.free()


func test_projectile_mortar_impact_burst_is_scaled_up() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(200.0, 0.0)
	var root := Node2D.new()
	add_child(root)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	root.add_child(p)
	p.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.CANNON, &"mortar")
	p._process(5.0)
	var bursts: Array[Node] = root.find_children("ImpactBurst*", "", false, false)
	assert_int(bursts.size()).is_equal(1)
	assert_float((bursts[0] as Node2D).scale.x).is_equal_approx(1.6, 0.001)
	target.free()
	root.free()


func test_projectile_breacher_hit_cracks_armour_even_on_unarmoured_targets() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(200.0, 0.0)
	var root := Node2D.new()
	add_child(root)
	var breacher: ProjectileVisual = ProjectileVisualScene.instantiate()
	root.add_child(breacher)
	breacher.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.SIEGE, &"breacher")
	breacher._process(5.0)
	var cracks: Array[Node] = root.find_children("BreachCrack*", "", false, false)
	assert_int(cracks.size()).is_equal(1)
	assert_int((cracks[0] as BreachCrackVfx).get_crack_count()).is_equal(BreachCrackVfx.CRACK_COUNT)
	var plain: ProjectileVisual = ProjectileVisualScene.instantiate()
	root.add_child(plain)
	plain.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.SIEGE, &"earthshaker")
	plain._process(5.0)
	assert_int(root.find_children("BreachCrack*", "", false, false).size()).is_equal(1)
	target.free()
	root.free()


func test_projectile_unknown_path_keeps_the_plain_look() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(300.0, 0.0)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(p)
	p.configure("ranged", "HOMING", Vector2.ZERO, target, 0.0, "", false, AttackStyle.ARROW, &"no_such_path")
	assert_float(p.head_size()).is_equal(AttackStyle.params(AttackStyle.ARROW)["head"] as float)
	p.free()
	target.free()


func test_led_cannon_shot_lands_on_the_lead_point_after_the_flight_time() -> void:
	# Leading shots (2026-12-14): the shell aims ahead of the monster and lands
	# when the logical shot deals its damage.
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(300.0, 0.0)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(p)
	p.configure("physical", "BALLISTIC", Vector2.ZERO, target, 0.0, "", false, AttackStyle.CANNON)
	p.set_ballistic_aim(Vector2(364.0, 0.0), ProjectileManager.BASE_FLIGHT_TIME_SEC)
	assert_vector(p.ballistic_point(1.0)).is_equal_approx(Vector2(364.0, 0.0), Vector2(0.01, 0.01))
	assert_float(p._flight_duration).is_equal_approx(ProjectileManager.BASE_FLIGHT_TIME_SEC, 0.0001)
	target.free()


func test_set_ballistic_aim_ignores_homing_shots() -> void:
	var target := Node2D.new()
	add_child(target)
	target.global_position = Vector2(300.0, 0.0)
	var p: ProjectileVisual = ProjectileVisualScene.instantiate()
	add_child(p)
	p.configure("ranged", "HOMING", Vector2.ZERO, target, 0.0, "", false, AttackStyle.ARROW)
	var start_duration: float = p._flight_duration
	p.set_ballistic_aim(Vector2(999.0, 0.0), 2.0)
	assert_float(p._flight_duration).is_equal(start_duration)
	target.free()
