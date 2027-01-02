## Constellations in play (spec constellations-live-2027-01-02): what a tower gains, what a
## tower in hand would form, the links on the map and TowerSystem's use of the bonuses.
extends GdUnitTestSuite

const DAMAGE: String = Constellation.DAMAGE
const CRIT: String = Constellation.CRIT
const HASTE: String = Constellation.HASTE

var _constellation: Constellation
var _grid: GridSpyDouble


func before_test() -> void:
	_constellation = Constellation.new()
	_grid = GridSpyDouble.new()
	_constellation._grid = _grid


func after_test() -> void:
	_constellation.free()


func _place(tower_id: int, cell: Vector2i, tag: String = "fire") -> void:
	_grid.place(tower_id, cell)
	_constellation._on_tower_placed(TowerPlacedEvent.make(tower_id, cell, "BASIC", Vector2i.ONE, true, tag))


func _line(count: int) -> void:
	for i: int in count:
		_place(i + 1, Vector2i(2 + i, 4))


func test_every_shape_has_a_bonus_a_name_and_links_inside_it() -> void:
	for shape_id: String in Constellation.SHAPE_N:
		assert_str(Constellation.name_of(shape_id)).not_contains("CONSTELLATION_")
		assert_str(Constellation.bonus_text(Constellation.SHAPE_BONUS_TYPE[shape_id], 0.1)).contains("10%")
		for link: Array in Constellation.SHAPE_LINKS[shape_id]:
			assert_int(maxi(link[0], link[1])).is_less(Constellation.SHAPE_N[shape_id])


func test_line_of_three_gives_damage_and_four_add_crit() -> void:
	_line(3)
	assert_float(_constellation.bonus_for(1, DAMAGE)).is_equal_approx(0.1, 0.0001)
	assert_float(_constellation.bonus_for(1, CRIT)).is_equal(0.0)
	_place(4, Vector2i(5, 4))
	assert_float(_constellation.bonus_for(1, CRIT)).is_equal_approx(0.135, 0.0001)
	assert_str(_constellation.bonus_lines(1)).is_equal("+10% damage\n+14% crit chance")
	assert_str(_constellation.bonus_lines(99)).is_empty()


func test_only_the_strongest_of_a_kind_counts() -> void:
	# A cross holds two lines of three through its middle: 20 %, not 40 %.
	for cell: Vector2i in [Vector2i(5, 5), Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4), Vector2i(5, 6)]:
		_place(cell.x * 10 + cell.y, cell)
	assert_float(_constellation.bonus_for(55, DAMAGE)).is_equal_approx(0.2, 0.0001)


func test_row_and_column_from_one_corner_both_count() -> void:
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 3), Vector2i(2, 4)]:
		_place(cell.x * 10 + cell.y, cell)
	assert_float(_constellation.bonus_for(42, DAMAGE)).is_greater(0.0)
	assert_float(_constellation.bonus_for(24, DAMAGE)).is_greater(0.0)
	assert_float(_constellation.bonus_for(42, HASTE)).is_greater(0.0)
	assert_float(_constellation.bonus_for(24, HASTE)).is_greater(0.0)


func test_bonus_ends_with_the_shape() -> void:
	_line(3)
	_grid.remove(Vector2i(3, 4))
	_constellation._on_tower_destroyed(2, Vector2i(3, 4), "BASIC", [], "fire")
	assert_float(_constellation.bonus_for(1, DAMAGE)).is_equal(0.0)
	assert_array(_constellation.links()).is_empty()


func test_links_join_neighbours_once() -> void:
	_line(4)
	assert_array(_constellation.links()).contains_exactly_in_any_order([Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 4)])


func test_would_form_answers_without_forming() -> void:
	_line(2)
	var formed: Array[ConstellationInstance] = _constellation.would_form(Vector2i(4, 4), "fire")
	assert_int(formed.size()).is_equal(1)
	assert_str(formed[0].shape_id).is_equal("triad_line")
	assert_array(Constellation.links_of(formed[0])).contains_exactly_in_any_order([Vector2i(1, 2), Vector2i(0, 2)])
	assert_float(_constellation.bonus_for(1, DAMAGE)).is_equal(0.0)
	assert_array(_constellation.would_form(Vector2i(4, 4), "frost")).is_empty()
	assert_array(_constellation.would_form(Vector2i(4, 4), "")).is_empty()
	assert_array(_constellation.would_form(Vector2i(2, 4), "fire")).is_empty()


func test_ghost_text_names_the_strongest_of_each_kind() -> void:
	_line(3)
	var formed: Array[ConstellationInstance] = _constellation.would_form(Vector2i(5, 4), "fire")
	assert_str(ConstellationOverlay.ghost_text(formed)).is_equal("The Hunter  +14% crit chance\nThe Spear  +10% damage")


func test_a_sign_is_the_badge_of_the_build_tile() -> void:
	for data: TowerBlueprintData in GGameDataRegistry.get_all_tower_blueprints().values():
		var badge: String = BuildTileBadge.role_of(data)
		assert_str(TowerSystem.star_sign(data)).is_equal("" if badge == "support" else badge)


func test_a_rainbow_needs_three_different_signs_and_pierces() -> void:
	_place(1, Vector2i(2, 4), "fire")
	_place(2, Vector2i(3, 4), "frost")
	assert_array(_constellation.would_form(Vector2i(4, 4), "fire")).is_empty()
	_place(3, Vector2i(4, 4), "poison")
	assert_float(_constellation.bonus_for(1, Constellation.PIERCE)).is_equal_approx(0.5, 0.0001)
	assert_float(_constellation.bonus_for(1, DAMAGE)).is_equal(0.0)
	var tower_system: TowerSystem = auto_free(TowerSystem.new())
	var state := TowerMissionState.new()
	state.tower_id = 1
	state.foundation = FoundationComponent.new()
	state.weapon = WeaponComponent.new()
	state.weapon.weapon_damage = 10.0
	state.weapon.element = "fire"
	state.weapon.armor_penetration = 0.7
	var plain: float = tower_system._hit_damage(state, {}, false)
	var tough: Dictionary = {"elemental_resistances": {"fire": 0.4}}
	var weak: Dictionary = {"elemental_resistances": {"fire": -0.4}}
	tower_system.constellation = _constellation
	assert_float(tower_system._hit_damage(state, tough, false)).is_equal_approx(plain * 0.8, 0.001)
	assert_float(tower_system._hit_damage(state, weak, false)).is_equal_approx(plain * 1.4, 0.001)
	assert_float(tower_system._armor_pierce(state)).is_equal(1.0)


func test_tower_system_applies_all_three_bonuses() -> void:
	var tower_system: TowerSystem = auto_free(TowerSystem.new())
	var state := TowerMissionState.new()
	state.tower_id = 1
	state.foundation = FoundationComponent.new()
	state.weapon = WeaponComponent.new()
	state.weapon.weapon_damage = 10.0
	state.weapon.crit_chance = 0.0
	var damage: float = tower_system._hit_damage(state, {}, false)
	var haste: float = tower_system._haste_of(state)
	# A corner of fire towers: tower 1 sits in the run of three and in the corner.
	_line(3)
	_place(4, Vector2i(2, 5))
	tower_system.constellation = _constellation
	assert_float(tower_system._hit_damage(state, {}, false)).is_equal_approx(damage * 1.1, 0.001)
	assert_float(tower_system._haste_of(state)).is_equal_approx(haste * 1.155, 0.001)
	_place(5, Vector2i(5, 4))
	state.weapon.crit_chance = 0.87
	var crits: int = 0
	for i: int in 50:
		crits += int(tower_system._rolls_crit(state))
	assert_int(crits).is_equal(50)
