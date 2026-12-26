## The blueprint card a boss's chest reveals (boss-blueprints spec 2026-12-27).
## Stepped by hand (_process).
extends GdUnitTestSuite

var _reveal: BlueprintReveal


func before_test() -> void:
	_reveal = auto_free(BlueprintReveal.new())
	add_child(_reveal)
	_reveal.set_process(false)


func test_reveal_waits_for_the_chest_then_shows_the_tower_and_goes() -> void:
	assert_float(BlueprintReveal.seconds_left(get_tree())).is_equal(0.0)
	GEventBus.boss_blueprint_won.emit(&"headsmans_axe")
	_reveal._process(1.0)
	assert_object(_reveal.get_card()).is_null()
	assert_float(BlueprintReveal.seconds_left(get_tree())).is_equal_approx(BlueprintReveal._total() - 1.0, 0.01)
	_reveal._process(BlueprintReveal.SHOW_AT)
	var texts: PackedStringArray = []
	for label: Node in _reveal.get_card().find_children("*", "Label", true, false):
		texts.append((label as Label).text)
	assert_str(" | ".join(texts)).contains("Headsman's Axe").contains("20%")
	assert_object(_reveal.get_card().find_child("Picture", true, false)).is_not_null()
	_reveal._process(BlueprintReveal._total())
	assert_object(_reveal.get_card()).is_null()
	assert_float(BlueprintReveal.seconds_left(get_tree())).is_equal(0.0)


func test_reveal_shows_two_one_after_the_other() -> void:
	GEventBus.boss_blueprint_won.emit(&"headsmans_axe")
	GEventBus.boss_blueprint_won.emit(&"ogres_maul")
	_reveal._process(BlueprintReveal._total())
	assert_float(BlueprintReveal.seconds_left(get_tree())).is_equal_approx(BlueprintReveal._total(), 0.01)
	_reveal._process(BlueprintReveal.SHOW_AT)
	assert_object(_reveal.get_card()).is_not_null()


func test_reveal_a_new_launch_clears_it() -> void:
	GEventBus.boss_blueprint_won.emit(&"headsmans_axe")
	_reveal._clear()
	assert_float(BlueprintReveal.seconds_left(get_tree())).is_equal(0.0)
