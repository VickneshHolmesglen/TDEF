## Colourblind colours (2027-01-02): every set stays apart for red-, green- and
## blue-blind players, and the HUD and overlays use it only while it is on.
extends GdUnitTestSuite

## Machado et al. 2009, full severity, on linear RGB (rows).
const SIMULATIONS: Dictionary[String, Array] = {
	"red-blind": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
	"green-blind": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.01182, 0.04294, 0.968881)],
	"blue-blind": [Vector3(1.255528, -0.076749, -0.178779), Vector3(-0.078411, 0.930809, 0.147602), Vector3(0.004733, 0.691367, 0.3039)],
}


func after_test() -> void:
	Colourblind.set_enabled(false)


## Oklab position of `color` as that player sees it; 0.02 is barely visible side by side.
func _seen(color: Color, rows: Array) -> Vector3:
	var linear: Color = color.srgb_to_linear()
	var rgb := Vector3(linear.r, linear.g, linear.b)
	var c := Vector3(clampf(rgb.dot(rows[0]), 0, 1), clampf(rgb.dot(rows[1]), 0, 1), clampf(rgb.dot(rows[2]), 0, 1))
	var l: float = pow(c.dot(Vector3(0.4122, 0.5363, 0.0815)), 1.0 / 3.0)
	var m: float = pow(c.dot(Vector3(0.2119, 0.6807, 0.1074)), 1.0 / 3.0)
	var s: float = pow(c.dot(Vector3(0.0883, 0.2817, 0.63)), 1.0 / 3.0)
	return Vector3(0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s)


func _closest(colors: Array) -> float:
	var closest: float = INF
	for rows: Array in SIMULATIONS.values():
		for i: int in colors.size():
			for j: int in i:
				closest = minf(closest, _seen(colors[i], rows).distance_to(_seen(colors[j], rows)))
	return closest


func test_states_and_circles_stay_far_apart() -> void:
	assert_float(_closest([Colourblind.GOOD, Colourblind.CAREFUL, Colourblind.BAD])).is_greater(0.2)
	assert_float(_closest(Colourblind.REACH.values())).is_greater(0.2)


func test_damage_numbers_stay_apart() -> void:
	var colors: Dictionary = Colourblind.DAMAGE.duplicate()
	colors.erase(&"frost")  # the towers' name for ice
	colors.erase(&"burn")  # fire over time
	assert_float(_closest(colors.values() + [DamageNumberPop.NORMAL_COLOR])).is_greater(0.12)


func test_the_safe_sets_cover_every_kind() -> void:
	assert_array(Colourblind.DAMAGE.keys()).contains_exactly_in_any_order(DamageNumberPop.TYPE_COLORS.keys())
	assert_array(Colourblind.REACH.keys()).contains_exactly_in_any_order(TowerReachOverlay.COLORS.keys())


func test_colours_change_only_while_on() -> void:
	var half := Color(0.2, 0.85, 0.3, 0.35)
	assert_that(Colourblind.pick(half, Colourblind.GOOD)).is_equal(half)
	assert_that(DamageNumberPop.color_for(&"poison")).is_equal(DamageNumberPop.TYPE_COLORS[&"poison"])
	Colourblind.set_enabled(true)
	assert_that(Colourblind.pick(half, Colourblind.GOOD)).is_equal(Color(Colourblind.GOOD, 0.35))
	assert_that(DamageNumberPop.color_for(&"poison")).is_equal(Colourblind.DAMAGE[&"poison"])
	assert_that(DamageNumberPop.color_for(&"physical")).is_equal(DamageNumberPop.NORMAL_COLOR)
