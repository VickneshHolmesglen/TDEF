extends GdUnitTestSuite

## Petting creatures in the Sanctuary town (TownCreatureTouch,
## design/quick-specs/creature-care-2026-12-28.md, slice 2): a button follows
## each creature, pressing it pets by the Menagerie's rule.

const SanctuaryUiScene: PackedScene = preload("res://src/presentation/sanctuary_ui/SanctuaryUI.tscn")

var _shell: SanctuaryUI
var _touch: TownCreatureTouch
var _roamer: TownCreatureRoamer


func before_test() -> void:
	GMenagerie.reset_to_defaults()
	_add_creature(0, &"duskfang_fox")
	_add_creature(1, &"glimmer_hare")
	_shell = SanctuaryUiScene.instantiate()
	add_child(_shell)
	_shell.size = Vector2(1280, 720)
	await await_idle_frame()
	await await_idle_frame()
	var diorama: Control = _shell.get_diorama()
	_touch = diorama.call("get_creature_touch")
	_roamer = (diorama.get("_town_backdrop") as Hd2dTownBackdrop).get_creature_roamer()


func after_test() -> void:
	_shell.free()
	GMenagerie.reset_to_defaults()


func _add_creature(id: int, species: StringName) -> void:
	var creature := CreatureInstance.new()
	creature.creature_id = id
	creature.species = species
	creature.state = CreatureInstance.CreatureState.HABITAT
	GMenagerie._creatures.append(creature)


func _info() -> String:
	return (_shell.get_diorama().get("_town_info_label") as Label).text


func test_a_button_follows_each_creature() -> void:
	for id: int in [0, 1]:
		var button: Button = _touch.get_button(id)
		assert_object(button).is_not_null()
		assert_bool(button.size.x >= TownCreatureTouch.MIN_SIZE.x and button.size.y >= TownCreatureTouch.MIN_SIZE.y).is_true()
		assert_bool(Rect2(button.position, button.size).has_point(_roamer.figure_point(id, Vector2(0.5, 0.5)))).is_true()
	assert_object(_touch.get_button(5)).is_null()


func test_pressing_a_creature_pets_it_once_per_mission() -> void:
	var fox: CreatureInstance = GMenagerie.get_creature(0)
	_touch.get_button(0).pressed.emit()
	assert_bool(fox.petted).is_true()
	assert_int(fox.bond).is_equal(Menagerie.CARE.bond_petted)
	assert_bool(_touch.get_care_view(0).is_playing()).is_true()
	assert_float(_roamer._roamers[0].hold).is_greater(0.0)
	_touch.get_button(0).pressed.emit()
	assert_int(fox.bond).is_equal(Menagerie.CARE.bond_petted)
	assert_bool(GMenagerie.get_creature(1).petted).is_false()


func test_the_info_line_says_whether_it_is_waiting() -> void:
	_touch.get_button(0).focus_entered.emit()
	assert_str(_info()).is_equal(tr("TOWN_CREATURE_WAITING") % ["Duskfang Fox", tr("MENAGERIE_BOND_0")])
	_touch.get_button(0).pressed.emit()
	assert_str(_info()).is_equal(tr("TOWN_CREATURE_PETTED") % ["Duskfang Fox", tr("MENAGERIE_BOND_0")])
	_touch.get_button(0).focus_exited.emit()
	assert_str(_info()).is_equal(_shell.get_diorama().call("get_town_prompt"))


func test_a_creature_that_moves_out_loses_its_button() -> void:
	GMenagerie.get_creature(1).state = CreatureInstance.CreatureState.RESERVE
	_shell.get_diorama().call("refresh_town")
	_touch._process(0.0)
	assert_object(_touch.get_button(1)).is_null()
	assert_object(_touch.get_button(0)).is_not_null()


func test_a_new_rank_is_announced_over_the_creature() -> void:
	GMenagerie.get_creature(0).bond = Menagerie.CARE.rank_marks[0] - 1
	_touch.get_button(0).pressed.emit()
	assert_str(_touch.get_care_view(0)._rank_text).is_equal(tr("MENAGERIE_BOND_1"))


func test_creatures_take_no_focus_while_a_panel_is_open() -> void:
	_touch.set_focusable(false)
	assert_int(_touch.get_button(0).focus_mode).is_equal(Control.FOCUS_NONE)
	_touch.set_focusable(true)
	assert_int(_touch.get_button(0).focus_mode).is_equal(Control.FOCUS_ALL)
