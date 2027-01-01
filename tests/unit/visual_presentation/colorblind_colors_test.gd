extends GdUnitTestSuite

## ColorblindColors: the palettes stay apart for every kind of colour blindness, cover
## every mark they replace, and change nothing while the mode is off.

## Full-strength simulation matrices on linear RGB (Machado et al. 2009).
const SIMULATIONS: Dictionary[String, Array] = {
	"protanopia": [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
	"deuteranopia": [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
	"tritanopia": [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]],
}
## Smallest OKLab distance allowed between two colours that can be seen together. For
## scale: poison next to lightning was 0.01 in the normal colours, slow next to shred 0.04.
const MIN_GAP: float = 0.1


func after_test() -> void:
	ColorblindColors.set_enabled(false)


func test_colors_seen_together_stay_apart_in_every_simulation() -> void:
	var numbers: Dictionary[StringName, Color] = ColorblindColors.NUMBERS.duplicate()
	numbers.erase(&"frost")  # another name for ice
	numbers[&"normal"] = DamageNumberPop.NORMAL_COLOR
	var marks: Dictionary[StringName, Color] = ColorblindColors.MARKS
	var groups: Dictionary[String, Dictionary] = {
		"status": ColorblindColors.STATUS,
		"numbers": numbers,
		"reach": ColorblindColors.REACH,
		"placing": {&"attack": PlacementRangeOverlay.ATTACK_COLOR, &"aura": marks[&"aura"],
				&"link": marks[&"link"], &"valid": marks[&"valid"], &"invalid": marks[&"invalid"]},
		"health": {&"full": marks[&"hp_full"], &"hurt": marks[&"hp_hurt"], &"low": marks[&"hp_low"]},
		"tower health": {&"fill": TowerHealthBar.FILL_COLOR, &"low": marks[&"hp_low"]},
		"danger on grass": {&"danger": marks[&"danger"], &"grass": Color(0.45, 0.62, 0.3)},
		"danger on road": {&"danger": marks[&"danger"], &"road": Color(0.8, 0.68, 0.45)},
	}
	for group: String in groups:
		var colors: Dictionary = groups[group]
		for simulation: String in SIMULATIONS:
			for a: StringName in colors:
				for b: StringName in colors:
					if a < b:
						assert_float(_gap(colors[a], colors[b], SIMULATIONS[simulation])) \
								.override_failure_message("%s: %s and %s look alike with %s" % [group, a, b, simulation]) \
								.is_greater_equal(MIN_GAP)


func test_palettes_cover_every_color_they_replace() -> void:
	assert_array(ColorblindColors.STATUS.keys()).contains_exactly_in_any_order(MonsterInstance.STATUS_COLORS.keys())
	assert_array(ColorblindColors.NUMBERS.keys()).contains_exactly_in_any_order(DamageNumberPop.TYPE_COLORS.keys())
	assert_array(ColorblindColors.REACH.keys()).contains_exactly_in_any_order(TowerReachOverlay.COLORS.keys())


func test_mode_off_changes_nothing_and_on_swaps_the_color_but_keeps_its_alpha() -> void:
	var normal := Color(0.2, 0.85, 0.3, 0.35)
	assert_that(ColorblindColors.of(ColorblindColors.MARKS, &"valid", normal)).is_equal(normal)
	assert_that(MonsterInstance.status_color(&"burn")).is_equal(MonsterInstance.STATUS_COLORS[&"burn"])

	ColorblindColors.set_enabled(true)
	assert_that(ColorblindColors.of(ColorblindColors.MARKS, &"valid", normal)) \
			.is_equal(Color(ColorblindColors.MARKS[&"valid"], 0.35))
	assert_that(MonsterInstance.status_color(&"burn")).is_equal(ColorblindColors.STATUS[&"burn"])
	assert_that(DamageNumberPop.color_for(&"poison")).is_equal(ColorblindColors.NUMBERS[&"poison"])
	assert_that(DamageNumberPop.color_for(&"physical")).is_equal(DamageNumberPop.NORMAL_COLOR)


func _gap(a: Color, b: Color, simulation: Array) -> float:
	return _oklab(a, simulation).distance_to(_oklab(b, simulation))


## `color` as seen through `simulation`, in OKLab.
func _oklab(color: Color, simulation: Array) -> Vector3:
	var linear: Color = color.srgb_to_linear()
	var seen: Vector3 = _apply(simulation, Vector3(linear.r, linear.g, linear.b)).clampf(0.0, 1.0)
	var lms: Vector3 = _apply([[0.4122215, 0.5363325, 0.0514460], [0.2119035, 0.6806995, 0.1073970],
			[0.0883025, 0.2817188, 0.6299787]], seen)
	return _apply([[0.2104543, 0.7936178, -0.0040720], [1.9779985, -2.4285922, 0.4505937],
			[0.0259040, 0.7827718, -0.8086758]], Vector3(pow(lms.x, 1.0 / 3.0), pow(lms.y, 1.0 / 3.0), pow(lms.z, 1.0 / 3.0)))


func _apply(matrix: Array, v: Vector3) -> Vector3:
	return Vector3(
			matrix[0][0] * v.x + matrix[0][1] * v.y + matrix[0][2] * v.z,
			matrix[1][0] * v.x + matrix[1][1] * v.y + matrix[1][2] * v.z,
			matrix[2][0] * v.x + matrix[2][1] * v.y + matrix[2][2] * v.z)
