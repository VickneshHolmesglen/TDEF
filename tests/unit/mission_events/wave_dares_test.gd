extends GdUnitTestSuite
## Wave dares (design/quick-specs/wave-dares-2027-01-02.md): when one is offered,
## what accepting it does to the wave, and what winning it pays.

const State := WaveDares.State

var _dares: WaveDares
var _boons: MissionBoons
var _mm: MonsterManager


func before_test() -> void:
	_boons = auto_free(MissionBoons.new())
	_mm = auto_free(MonsterManager.new())
	_dares = auto_free(WaveDares.new())
	_dares.boons = _boons
	for node: Node in [_boons, _mm, _dares]:
		add_child(node)
	_mm.set_physics_process(false)
	_launch([])


func after_test() -> void:
	GMissionEconomy._on_grid_initialized(0, 0, 0.0)


## Straight to the nodes under test, so no autoload starts a mission.
func _launch(modifiers: Array[String]) -> void:
	for node: Node in [_boons, _mm, _dares]:
		node.call(&"_on_mission_launched", "the_gap", PackedStringArray(modifiers), 1)


func _start(wave: int) -> void:
	_boons._on_wave_started(wave, 8, 1.0)
	_dares._on_wave_started(wave, 8, 1.0)


func _complete(wave: int) -> void:
	_boons._on_wave_completed(wave, 0, false)
	_dares._on_wave_completed(wave, 0, false)


## Wave 2 cleared with `dare` on offer for wave 3, and that wave's boon picked.
func _offer(dare: StringName) -> void:
	_dares._bag = [dare]
	_start(2)
	_complete(2)
	_boons.pick(0)


func test_wave_dares_come_every_other_wave_from_the_third_but_not_the_last() -> void:
	var dared: Array[int] = []
	for wave: int in range(1, 10):
		if WaveDares.is_dare_wave(wave, 9):
			dared.append(wave)
	assert_array(dared).contains_exactly([3, 5, 7])
	assert_bool(WaveDares.is_dare_wave(31, 0)).is_true()  # Endless


func test_wave_dares_rule_holds_while_accepted_and_ends_with_the_wave() -> void:
	_offer(&"iron_hides")
	assert_float(_mm._twist_hp_mult).is_equal(1.0)
	_dares._on_toggle_requested()
	assert_float(_mm._twist_hp_mult).is_equal_approx(1.5, 0.001)
	_dares._on_toggle_requested()  # taken back
	assert_float(_mm._twist_hp_mult).is_equal(1.0)
	_dares._on_toggle_requested()
	_start(3)
	assert_int(_dares.get_state()).is_equal(State.RUNNING)
	_dares._on_toggle_requested()  # too late to take back
	_dares._on_gate_reached(Vector2i.ZERO, 0, false)
	assert_float(_mm._twist_hp_mult).is_equal_approx(1.5, 0.001)  # lost, but not over
	_complete(3)
	assert_float(_mm._twist_hp_mult).is_equal(1.0)


func test_wave_dares_win_pays_a_rare_offer_after_the_usual_one() -> void:
	_offer(&"wildblood")
	_dares._on_toggle_requested()
	_start(3)
	_complete(3)
	assert_int(_boons.get_pending()).is_equal(2)
	assert_bool(_boons.is_prize_offer()).is_false()
	_boons.pick(0)
	assert_bool(_boons.is_prize_offer()).is_true()
	assert_int(_boons.get_offer_rarities().min()).is_greater_equal(BoonCatalog.RARE)
	assert_bool(_boons.reroll()).is_true()
	assert_int(_boons.get_offer_rarities().min()).is_greater_equal(BoonCatalog.RARE)
	_boons.pick(0)
	assert_int(_boons.get_pending()).is_equal(0)
	_boons.queue_offer()
	assert_bool(_boons.is_prize_offer()).is_false()


func test_wave_dares_great_ones_come_at_the_fifth_wave_and_every_sixth_after() -> void:
	var great: Array[int] = []
	for wave: int in range(1, 20):
		if WaveDares.is_great_wave(wave):
			assert_bool(WaveDares.is_dare_wave(wave, 0)).is_true()
			great.append(wave)
	assert_array(great).contains_exactly([5, 11, 17])
	_offer(&"iron_hides")
	assert_bool(WaveDares.is_great(_dares.get_dare())).is_false()
	_start(3)
	_complete(3)
	_start(4)
	_complete(4)
	assert_bool(WaveDares.is_great(_dares.get_dare())).is_true()


func test_wave_dares_great_win_pays_an_epic_offer_and_a_reroll() -> void:
	_offer(&"iron_tide")
	_dares._on_toggle_requested()
	assert_float(_mm._twist_hp_mult).is_equal_approx(1.5, 0.001)
	assert_float(_mm._twist_speed_mult).is_equal_approx(1.25, 0.001)
	_start(3)
	_complete(3)
	assert_int(_boons.get_rerolls_left()).is_equal(MissionBoons.FREE_REROLLS + 1)
	assert_bool(_boons.is_prize_offer()).is_false()
	_boons.pick(0)
	for _roll: int in 2:
		assert_bool(_boons.is_prize_offer()).is_true()
		assert_int(_boons.get_offer_rarities().min()).is_equal(BoonCatalog.EPIC)
		assert_bool(_boons.reroll()).is_true()
	assert_bool(_boons.reroll()).is_false()


func test_wave_dares_waiting_prizes_keep_their_own_rarity() -> void:
	for lowest: int in [BoonCatalog.EPIC, BoonCatalog.RARE]:
		_boons.queue_offer(lowest)
	assert_int(_boons.get_offer_rarities().min()).is_equal(BoonCatalog.EPIC)
	_boons.pick(0)
	assert_int(_boons._offer_lowest).is_equal(BoonCatalog.RARE)


func test_wave_dares_ordinary_dare_when_the_launch_leaves_no_great_one() -> void:
	# Speed, regrowth and wards already run: every great dare repeats one of them.
	_launch(["stampede", "trollblood", "rune_wards"])
	assert_array(WaveDares.open_dares(_dares._launch_modifiers, true)).is_empty()
	assert_bool(_dares._draw_dare(true) in RunTwists.load_default().dare).is_true()


func test_wave_dares_leak_or_refusal_pays_nothing() -> void:
	_offer(&"hard_gallop")
	_dares._on_toggle_requested()
	_start(3)
	_dares._on_gate_reached(Vector2i.ZERO, 0, true)
	assert_int(_dares.get_state()).is_equal(State.LOST)
	_complete(3)
	assert_int(_boons.get_pending()).is_equal(1)
	_boons.pick(0)
	_start(4)
	_complete(4)
	_boons.pick(0)
	assert_int(_dares.get_state()).is_equal(State.OFFERED)
	_start(5)
	assert_int(_dares.get_state()).is_equal(State.NONE)
	_complete(5)
	assert_int(_boons.get_pending()).is_equal(1)


func test_wave_dares_lost_when_the_last_monster_leaks_and_ends_the_wave() -> void:
	# WaveManager hears monster_breached first and may complete the wave on it.
	_offer(&"iron_hides")
	_dares._on_toggle_requested()
	_start(3)
	GEventBus.gate_reached.emit(Vector2i.ZERO, 0, false)
	_complete(3)
	GEventBus.monster_breached.emit(1, &"goblin_runner", 0)
	assert_int(_boons.get_pending()).is_equal(1)


func test_wave_dares_leave_out_what_the_launch_already_does() -> void:
	assert_array(WaveDares.open_dares(PackedStringArray())).has_size(6)
	var hard: Array[StringName] = WaveDares.open_dares(PackedStringArray(["blood_rush"]))
	assert_array(hard).has_size(5)
	assert_bool(hard.has(&"death_frenzy")).is_false()


func test_dare_card_button_accepts_and_the_card_goes_with_the_wave() -> void:
	# Arrange: a card mounted after the offer, as the planning HUD is
	_offer(&"iron_hides")
	var card: DareCard = auto_free(DareCard.new())
	var line: DareLine = auto_free(DareLine.new())
	add_child(card)
	add_child(line)
	assert_bool(card.visible).is_true()
	# Act
	card.get_button().pressed.emit()
	# Assert
	assert_int(_dares.get_state()).is_equal(State.TAKEN)
	assert_str(card.get_button().text).is_equal(tr("HUD_DARE_TAKEN") % "J")
	_start(3)
	assert_bool(card.visible).is_false()
	assert_bool(line.visible).is_true()
	_complete(3)
	assert_bool(line.visible).is_false()


## One spawn cell and a straight lane, for the portal.
class _StubGrid extends RefCounted:
	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 64.0

	func world_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(pos / 64.0)

	func get_spawn_cells() -> Array[Vector2i]:
		return [Vector2i(0, 2)]


func test_wave_dares_portal_burns_in_the_dare_colour_from_acceptance_to_wave_end() -> void:
	_mm._grid = _StubGrid.new()
	_offer(&"wildblood")
	_dares._on_toggle_requested()
	var portal: SpawnPortal = _mm.get_spawn_portal(Vector2i(0, 2))
	assert_bool(portal.is_open()).is_true()
	assert_object(portal.get_dare_color()).is_equal(WaveDares.color_of(&"wildblood"))
	_dares._on_toggle_requested()  # taken back
	assert_bool(portal.is_open()).is_false()
	# Refused: MonsterManager opens the wave's portal before WaveDares drops the offer.
	_mm._on_wave_started(3, 8, 1.0)
	_start(3)
	assert_bool(portal.is_open()).is_true()
	assert_object(portal.get_dare_color()).is_equal(SpawnPortal.NO_DARE)


func test_wave_dares_every_dare_has_a_colour_of_its_own() -> void:
	var seen: Array[Color] = []
	for dare: StringName in WaveDares.open_dares(PackedStringArray()) + ([&"iron_tide"] as Array[StringName]):
		assert_object(WaveDares.color_of(dare)).override_failure_message("no colour: %s" % dare).is_not_equal(Color.WHITE)
		for other: Color in seen:
			var c: Color = WaveDares.color_of(dare)
			assert_float(Vector3(c.r, c.g, c.b).distance_to(Vector3(other.r, other.g, other.b))).is_greater(0.25)
		seen.append(WaveDares.color_of(dare))


func test_wave_dares_every_monster_model_can_wear_the_glowing_edge() -> void:
	for id: StringName in MonsterInstance.MONSTER_TEXTURES:
		if not UnitModel3D.has_model(id):
			continue
		var model: UnitModel3D = auto_free(UnitModel3D.new())
		add_child(model)
		model.build(id)
		model.set_edge_glow(Color.RED)
		var glowing: int = 0
		for mesh: GeometryInstance3D in model._meshes:
			for surface: int in (mesh as MeshInstance3D).mesh.get_surface_count():
				if (mesh as MeshInstance3D).get_active_material(surface) is ShaderMaterial:
					glowing += 1
		assert_int(glowing).override_failure_message("no glowing surface: %s" % id).is_greater(0)
