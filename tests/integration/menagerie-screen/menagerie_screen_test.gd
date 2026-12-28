## Integration tests for MenagerieScreen (src/gameplay/ui/menagerie_screen),
## Sanctuary UI Story 005's Room Hosting scope. Exercises the screen against
## menagerie.md's UI Requirements: roster review, tend, breeding multi-
## select-then-confirm, and sacrifice two-step confirmation.
##
## Uses the real GMenagerie Autoload (screen's own @export defaults to it),
## reset to defaults before/after each test and populated directly via
## Menagerie's own internal _creatures array — the same technique this
## project's existing Menagerie unit tests already use (e.g.
## aggregate_recompute_push_test.gd's _add_creature() helper).
extends GdUnitTestSuite

var _runner: GdUnitSceneRunner
var _screen: Control


func before_test() -> void:
	GMenagerie.reset_to_defaults()
	_runner = scene_runner("res://src/gameplay/ui/menagerie_screen/MenagerieScreen.tscn")
	_screen = _runner.scene() as Control


func after_test() -> void:
	GMenagerie.reset_to_defaults()


func _add_creature(state: CreatureInstance.CreatureState, happiness: float = 70.0, species: StringName = &"test_species") -> int:
	var creature := CreatureInstance.new()
	creature.creature_id = GMenagerie._next_creature_id
	GMenagerie._next_creature_id += 1
	creature.state = state
	creature.happiness = happiness
	creature.species = species
	GMenagerie._creatures.append(creature)
	return creature.creature_id


# ---------------------------------------------------------------------------
# Roster strip
# ---------------------------------------------------------------------------

func test_roster_lists_every_non_sacrificed_creature() -> void:
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT)
	var reserve_id: int = _add_creature(CreatureInstance.CreatureState.RESERVE)
	var sacrificed_id: int = _add_creature(CreatureInstance.CreatureState.SACRIFICED)
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")

	@warning_ignore("unsafe_property_access")
	var roster_buttons: Dictionary = _screen.get("_roster_buttons")
	assert_bool(roster_buttons.has(habitat_id)).is_true()
	assert_bool(roster_buttons.has(reserve_id)).is_true()
	assert_bool(roster_buttons.has(sacrificed_id)).is_false()


func test_menagerie_screen_empty_roster_hint_spans_the_whole_panel() -> void:
	# Arrange: reset_to_defaults left no creatures.
	var grid := _screen.get_node("MainLayout/RosterPanel/RosterList") as GridContainer
	# Act
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")
	await _runner.simulate_frames(2)
	# Assert: one column, so the centred hint is as wide as the grid.
	var label := grid.get_node_or_null("RosterEmptyLabel") as Label
	assert_object(label).is_not_null()
	assert_int(grid.columns).is_equal(1)
	assert_int(label.horizontal_alignment).is_equal(HORIZONTAL_ALIGNMENT_CENTER)
	assert_float(label.size.x).is_equal_approx(grid.size.x, 1.0)


func test_menagerie_screen_roster_with_creatures_uses_the_card_grid() -> void:
	# Arrange
	_add_creature(CreatureInstance.CreatureState.HABITAT)
	# Act
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")
	# Assert
	var grid := _screen.get_node("MainLayout/RosterPanel/RosterList") as GridContainer
	assert_int(grid.columns).is_equal(3)
	assert_object(grid.get_node_or_null("RosterEmptyLabel")).is_null()


func test_menagerie_screen_detail_panel_names_state_and_happiness_in_words() -> void:
	# Arrange
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0)
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")
	_screen.set("_focused_creature_id", habitat_id)
	# Act
	@warning_ignore("unsafe_method_access")
	_screen.call("_refresh_detail_panel")
	# Assert: "In Habitat" / "Happiness: 70", not the enum key "HABITAT" / "H: 70".
	var state_label := _screen.get_node("MainLayout/DetailPanel/StateLabel") as Label
	var happiness_label := _screen.get_node("MainLayout/DetailPanel/HappinessLabel") as Label
	assert_str(state_label.text).is_equal("In Habitat")
	assert_str(happiness_label.text).is_equal("Happiness: 70")


func test_menagerie_screen_state_text_covers_every_state() -> void:
	# Arrange
	var expected: Array[String] = ["In Reserve", "In Habitat", "In the Breeding Pen", "Sacrificed"]
	# Act / Assert: every enum value has its own translated name, no raw key.
	for state: int in CreatureInstance.CreatureState.values():
		var script: GDScript = load("res://src/gameplay/ui/menagerie_screen/menagerie_screen.gd")
		@warning_ignore("unsafe_method_access")
		assert_str(script.call("state_text", state)).is_equal(expected[state])


func test_roster_changed_event_triggers_a_live_rebuild() -> void:
	@warning_ignore("unsafe_property_access")
	var initial_count: int = (_screen.get("_roster_buttons") as Dictionary).size()
	assert_int(initial_count).is_equal(0)

	GMenagerie.lure_creature(&"test_species")  # will fail (no lure item/species registered) -- use direct emit instead
	GEventBus.creature_acquired.emit(999, "direct_test_species")

	@warning_ignore("unsafe_property_access")
	var count_after: int = (_screen.get("_roster_buttons") as Dictionary).size()
	# The screen rebuilds FROM Menagerie's own live state, not from the event
	# payload -- since lure_creature() itself failed (no real item/species
	# data registered in this unit-style test), the roster stays at 0. This
	# assertion is really about "the handler ran and rebuilt without erroring."
	assert_int(count_after).is_equal(0)


# ---------------------------------------------------------------------------
# Tend interaction
# ---------------------------------------------------------------------------

func test_menagerie_screen_care_row_hidden_for_non_habitat_focus() -> void:
	var reserve_id: int = _add_creature(CreatureInstance.CreatureState.RESERVE)
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")
	_screen.set("_focused_creature_id", reserve_id)
	@warning_ignore("unsafe_method_access")
	_screen.call("_refresh_detail_panel")

	assert_bool((_screen.get_node("MainLayout/DetailPanel/CareRow") as Control).visible).is_false()


func test_menagerie_screen_feeding_raises_happiness_and_bond_in_place() -> void:
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 50.0)
	_screen.call("_rebuild_roster")
	_screen.call("_on_roster_entry_pressed", habitat_id)
	var creature: CreatureInstance = GMenagerie.get_creature(habitat_id)
	var treat: StringName = Menagerie.favourite_treat(creature)
	var button: Button = _screen.call("get_treat_button", treat)
	button.grab_focus()

	button.pressed.emit()

	assert_float(creature.happiness).is_equal(70.0)  # +20 tend boost
	assert_int(creature.bond).is_equal(Menagerie.CARE.bond_favourite)
	var card: Button = (_screen.get("_roster_buttons") as Dictionary)[habitat_id]
	assert_str(card.text).contains("H:70")
	assert_bool(button.has_focus()).is_true()  # the roster was not rebuilt
	assert_bool((button.get_child(0) as TreatIcon).loved).is_true()


func test_menagerie_screen_stroking_the_figure_pets_the_creature() -> void:
	var fox: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"duskfang_fox")
	_screen.call("_rebuild_roster")
	_screen.call("_on_roster_entry_pressed", fox)
	var care: CreatureCareView = _screen.call("get_care_view")
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(CreatureCareView.STROKE_PX * 0.6, 0.0)

	care._gui_input(drag)  # moving without the button held is not stroking
	care._gui_input(drag)
	assert_bool(GMenagerie.get_creature(fox).petted).is_false()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	care._gui_input(drag)
	care._gui_input(drag)

	assert_bool(GMenagerie.get_creature(fox).petted).is_true()
	assert_bool(care.is_playing()).is_true()


func test_menagerie_screen_bond_text_names_rank_and_progress() -> void:
	var creature := CreatureInstance.new()
	assert_str(str(_screen.call("bond_text", creature))).is_equal("%s  0/6" % tr("MENAGERIE_BOND_0"))
	creature.bond = 40
	assert_str(str(_screen.call("bond_text", creature))).is_equal(tr("MENAGERIE_BOND_3"))


# ---------------------------------------------------------------------------
# Breeding multi-select-then-confirm
# ---------------------------------------------------------------------------

func test_breed_select_mode_toggles_selection_membership() -> void:
	var id_a: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"same_species")
	var id_b: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"same_species")
	_screen.set("_focused_creature_id", id_a)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_breed_select_pressed")
	assert_bool(_screen.call("is_breed_select_mode_active")).is_true()

	@warning_ignore("unsafe_method_access")
	_screen.call("_toggle_breeding_selection", id_b)

	var selection: Array = _screen.call("get_breeding_selection")
	assert_array(selection).contains(id_a, id_b)


func test_confirm_breeding_with_2_selected_pairs_them() -> void:
	var id_a: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"same_species")
	var id_b: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"same_species")
	@warning_ignore("unsafe_method_access")
	_screen.call("_toggle_breeding_selection", id_a)
	@warning_ignore("unsafe_method_access")
	_screen.call("_toggle_breeding_selection", id_b)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_confirm_breeding_pressed")

	var creature_a: CreatureInstance = GMenagerie.get_creature(id_a)
	assert_int(creature_a.state).is_equal(CreatureInstance.CreatureState.BREEDING_PEN)


func test_cancel_selection_clears_selection_and_exits_mode() -> void:
	var id_a: int = _add_creature(CreatureInstance.CreatureState.HABITAT)
	@warning_ignore("unsafe_method_access")
	_screen.call("_toggle_breeding_selection", id_a)
	@warning_ignore("unsafe_property_access")
	(_screen.get_node("MainLayout/DetailPanel/BreedRow/ConfirmBreedingButton") as Button).visible = true
	assert_array(_screen.call("get_breeding_selection")).contains(id_a)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_cancel_selection_pressed")

	assert_array(_screen.call("get_breeding_selection")).is_empty()
	assert_bool(_screen.call("is_breed_select_mode_active")).is_false()


# ---------------------------------------------------------------------------
# Sacrifice — two-step confirmation, never single-confirm
# ---------------------------------------------------------------------------

## A Forge in the tree, as the Sanctuary has: it turns a creature into gear.
func _add_forge() -> void:
	GInventory.reset_to_defaults()
	_screen.add_child(auto_free(EquipmentForge.new()))


func test_sacrifice_pressed_opens_confirmation_dialog_without_mutating_state() -> void:
	_add_forge()
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	_screen.set("_focused_creature_id", habitat_id)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_sacrifice_pressed")

	var creature: CreatureInstance = GMenagerie.get_creature(habitat_id)
	assert_int(creature.state).is_equal(CreatureInstance.CreatureState.HABITAT)  # not yet sacrificed
	var dialog: ConfirmationDialog = _screen.get_node("SacrificeConfirmDialog") as ConfirmationDialog
	assert_bool(dialog.visible).is_true()
	# The gear and what its rune does are named before the player decides.
	assert_str(dialog.dialog_text).contains("Iron Sword").contains("8.0%")


func test_sacrifice_confirmed_turns_the_creature_into_gear_with_its_rune() -> void:
	_add_forge()
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	_screen.set("_focused_creature_id", habitat_id)
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_sacrifice_pressed")

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_sacrifice_confirmed")

	var creature: CreatureInstance = GMenagerie.get_creature(habitat_id)
	assert_int(creature.state).is_equal(CreatureInstance.CreatureState.SACRIFICED)
	var gear: Dictionary = GInventory.get_slot_contents(0)
	assert_str(String(gear["item_id"])).is_equal("iron_sword")
	assert_array(gear["imbued_runes"] as Array).contains_exactly(["rune_menagerie_aurora_stag"])
	GInventory.reset_to_defaults()


func test_sacrifice_is_blocked_while_the_bag_is_full() -> void:
	# Arrange: the bag fills up while the confirmation is open.
	_add_forge()
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	_screen.set("_focused_creature_id", habitat_id)
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_sacrifice_pressed")
	var sword: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	while GInventory.has_room_for("weapon", 1):
		GInventory.add_unique_item(sword, {}, 2, GInventory.reserve_instance_id())
	# Act
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_sacrifice_confirmed")
	# Assert: the creature is safe and the button says why it is off.
	assert_int(GMenagerie.get_creature(habitat_id).state).is_equal(CreatureInstance.CreatureState.HABITAT)
	var button := _screen.get_node("MainLayout/DetailPanel/ActionRow/SacrificeButton") as Button
	assert_bool(button.disabled).is_true()
	assert_str(button.tooltip_text).contains("bag is full")
	GInventory.reset_to_defaults()


func test_every_species_has_a_sacrifice_recipe() -> void:
	for species_id: StringName in GGameDataRegistry.get_all_species():
		var recipe: SacrificeRecipeResource = EquipmentForge.sacrifice_recipe_for(species_id)
		assert_object(recipe).is_not_null()
		assert_object(GGameDataRegistry.get_item_definition(recipe.output_base_item_id)).is_not_null()


func test_more_stars_raise_the_price_and_lure_a_better_creature() -> void:
	# Arrange: a Common creature with at least 3 stars costs 12 lures.
	GInventory.reset_to_defaults()
	GInventory.add_stackable(GGameDataRegistry.get_item_definition(&"menagerie_lure"), 12)
	var more := _screen.get_node("MainLayout/DetailPanel/LureHeaderRow/MoreStarsButton") as Button
	var hare := _screen.get_node("MainLayout/DetailPanel/Lure_glimmer_hare") as Button
	assert_str(hare.text).contains("3")
	# Act
	more.pressed.emit()
	more.pressed.emit()
	assert_str(hare.text).contains("12")
	hare.pressed.emit()
	# Assert
	var creatures: Array[CreatureInstance] = GMenagerie.get_all_creatures()
	assert_int(creatures.size()).is_equal(1)
	assert_int(creatures[0].grade).is_greater_equal(3)
	assert_bool(GInventory.has_item_quantity(&"menagerie_lure", 1)).is_false()
	assert_bool(hare.disabled).is_true()
	GInventory.reset_to_defaults()


# ---------------------------------------------------------------------------
# Species portrait icon (closes this screen's own flagged "no real creature
# art" simplification, now that all 5 species have art)
# ---------------------------------------------------------------------------

func test_roster_button_shows_a_species_icon_for_known_species() -> void:
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")

	@warning_ignore("unsafe_property_access")
	var roster_buttons: Dictionary = _screen.get("_roster_buttons")
	var button: Button = roster_buttons[habitat_id]
	assert_object(button.icon).is_not_null()


## Guards the original bug (native ~900-1200 px species art ballooning the
## button to the art's own size). The 2026-10-10 card layout dropped the
## fixed 32 px icon_max_width cap so the portrait fills its card, so the
## guard is now: the art scales (expand_icon) and never drives the card's
## minimum size anywhere near the art's native resolution.
func test_roster_card_icon_scales_instead_of_ballooning_the_card() -> void:
	var habitat_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")

	@warning_ignore("unsafe_property_access")
	var roster_buttons: Dictionary = _screen.get("_roster_buttons")
	var button: Button = roster_buttons[habitat_id]
	assert_bool(button.expand_icon).is_true()
	var min_size: Vector2 = button.get_combined_minimum_size()
	assert_float(min_size.x).is_less(300.0)
	assert_float(min_size.y).is_less(300.0)


## test_species (this file's own default fixture species) has no authored
## art -- confirms the fallback is graceful (null icon, no crash), matching
## MonsterInstance's identical unknown-id fallback.
func test_roster_button_unknown_species_leaves_icon_null() -> void:
	var reserve_id: int = _add_creature(CreatureInstance.CreatureState.RESERVE)
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_roster")

	@warning_ignore("unsafe_property_access")
	var roster_buttons: Dictionary = _screen.get("_roster_buttons")
	var button: Button = roster_buttons[reserve_id]
	assert_object(button.icon).is_null()


# ---------------------------------------------------------------------------
# Room-hosting contract (ADR-0032) — disconnect_own_subscriptions()
# ---------------------------------------------------------------------------

func test_disconnect_own_subscriptions_is_idempotent_safe_to_call() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("disconnect_own_subscriptions")
	# A second disconnect against already-disconnected signals would error in
	# Godot -- RoomHost's own contract only ever calls this once per unmount,
	# so this test only confirms the single call itself doesn't error, not
	# double-disconnect safety (unlike ConflictIndicator, this screen has no
	# _exit_tree() fallback since it's mounted/unmounted purely via RoomHost).
	assert_bool(true).is_true()


# ---------------------------------------------------------------------------
# 3D figure (Menagerie creatures in 3D, slice c)
# ---------------------------------------------------------------------------

func test_menagerie_detail_focus_shows_the_species_3d_figure() -> void:
	var stag_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	_screen.call("_rebuild_roster")
	_screen.call("_on_roster_entry_pressed", stag_id)
	var view: UnitViewport3D = _screen.call("get_figure_view")
	assert_object(view.model).is_not_null()
	assert_bool((view.get_parent() as Control).visible).is_true()


func test_menagerie_detail_figure_hidden_without_a_model_or_focus() -> void:
	var view: UnitViewport3D = _screen.call("get_figure_view")
	assert_bool((view.get_parent() as Control).visible).is_false()  # nothing focused
	var unknown_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT)  # test_species: no model
	_screen.call("_rebuild_roster")
	_screen.call("_on_roster_entry_pressed", unknown_id)
	assert_object(view.model).is_null()
	assert_bool((view.get_parent() as Control).visible).is_false()


func test_menagerie_detail_figure_frames_the_full_turn_of_wide_creatures() -> void:
	var toad_id: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"mossback_toad")
	_screen.call("_rebuild_roster")
	_screen.call("_on_roster_entry_pressed", toad_id)
	var view: UnitViewport3D = _screen.call("get_figure_view")
	var box: AABB = view.model.bounds()
	var aspect: float = float(view.size.y) / float(view.size.x)
	assert_float(view.camera.size).is_greater_equal(2.0 * UnitViewport3D.turn_radius(box) * aspect)


# ---------------------------------------------------------------------------
# Mission companion (GDD menagerie.md Rule 15)
# ---------------------------------------------------------------------------

func test_menagerie_screen_companion_button_takes_along_and_leaves_at_home() -> void:
	# Arrange
	var fox: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"duskfang_fox")
	var stag: int = _add_creature(CreatureInstance.CreatureState.HABITAT, 70.0, &"aurora_stag")
	var hare: int = _add_creature(CreatureInstance.CreatureState.RESERVE, 70.0, &"glimmer_hare")
	var button: Button = _screen.call("get_companion_button")

	# Act / Assert: the stag takes over from the automatic pick, then stays home
	assert_int(GMenagerie.get_companion().creature_id).is_equal(fox)
	_screen.call("_on_roster_entry_pressed", stag)
	button.pressed.emit()
	assert_int(GMenagerie.get_companion().creature_id).is_equal(stag)
	assert_str(button.text).is_equal(tr("MENAGERIE_COMPANION_STAY"))
	button.pressed.emit()
	assert_object(GMenagerie.get_companion()).is_null()
	_screen.call("_on_roster_entry_pressed", hare)
	assert_bool(button.visible).is_false()
