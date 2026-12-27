## Integration tests for EquipmentForgeScreen (src/gameplay/ui/
## equipment_forge_screen), Sanctuary UI Story 005's Room Hosting scope.
## Exercises the screen against equipment-forge.md's UI Requirements:
## persistent Craft/Imbue tab toggle, equipment-recipe crafting (single-
## confirm), and rune-imbuing (2-way select-then-confirm + two-step
## confirmation modal) — see the screen's own doc comment for the honestly-
## scoped deviations from the GDD's literal 3-way selection / reused-panel
## wording.
##
## EquipmentForge is deliberately scene-instanced (ADR-0025), not an
## Autoload — this screen discovers its one real instance via the
## "equipment_forge" group at _ready(), which is empty in an isolated
## scene_runner() tree. Matches crafting-resolution-material-cost_test.gd's
## own established pattern: `EquipmentForge.new()` (no add_child(), so
## _ready()/EventBus subscriptions never fire — irrelevant here since tests
## call resolve_*()/is_*() directly), injected onto the screen post-_ready()
## via `.set()`, followed by an explicit rebuild call.
extends GdUnitTestSuite

const RECIPE_IRON_SWORD: StringName = &"recipe_iron_sword"  # ungated, weapon, costs Material, rune_slot_count=2

const UPGRADE_ID: StringName = &"upgrade_watchtower_reinforced"

var _forge: EquipmentForge
var _building_upgrade: BuildingUpgrade
var _runner: GdUnitSceneRunner
var _screen: Control


## Forge actions cost Sanctuary gold (SanctuaryGold); fund the autoload, restore after.
var _saved_sanctuary_gold: int = 0


func before_test() -> void:
	_saved_sanctuary_gold = GSanctuaryGold.get_balance()
	GSanctuaryGold._balance = 100000
	_forge = EquipmentForge.new()
	_building_upgrade = BuildingUpgrade.new()
	add_child(_building_upgrade)
	GInventory.reset_to_defaults()
	GDefenseBuilding.reset_to_defaults()
	GMenagerie.reset_to_defaults()
	GTarot.reset_to_defaults()
	_runner = scene_runner("res://src/gameplay/ui/equipment_forge_screen/EquipmentForgeScreen.tscn")
	_screen = _runner.scene() as Control
	_screen.set("equipment_forge", _forge)
	_screen.set("building_upgrade", _building_upgrade)
	_rebuild_all()


func after_test() -> void:
	GSanctuaryGold._balance = _saved_sanctuary_gold
	if _forge != null and is_instance_valid(_forge):
		_forge.free()
	_forge = null
	if _building_upgrade != null and is_instance_valid(_building_upgrade):
		remove_child(_building_upgrade)
		_building_upgrade.free()
	_building_upgrade = null
	GInventory.reset_to_defaults()
	GDefenseBuilding.reset_to_defaults()
	GMenagerie.reset_to_defaults()
	GTarot.reset_to_defaults()


func _rebuild_all() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_recipe_list")
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_item_list")
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_rune_list")
	@warning_ignore("unsafe_method_access")
	_screen.call("_rebuild_upgrade_list")


func _discover(recipe_id: StringName) -> void:
	@warning_ignore("unsafe_property_access")
	(_forge.get("_equipment_discovery_ledger") as Dictionary)[recipe_id] = true


func _seed_material(quantity: int) -> void:
	var def: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"common_scrap")
	GInventory.add_stackable(def, quantity)


# ---------------------------------------------------------------------------
# Craft / Imbue tab toggle
# ---------------------------------------------------------------------------

func test_defaults_to_craft_view() -> void:
	assert_bool(_screen.call("is_showing_craft")).is_true()
	var craft_view: Control = _screen.get_node("MainLayout/CraftView") as Control
	var imbue_view: Control = _screen.get_node("MainLayout/ImbueView") as Control
	assert_bool(craft_view.visible).is_true()
	assert_bool(imbue_view.visible).is_false()


func test_tab_button_switches_to_imbue_view() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_tab_button_pressed", 1)  # TAB_IMBUE
	assert_bool(_screen.call("is_showing_craft")).is_false()


func test_upgrade_tab_is_reachable() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_tab_button_pressed", 2)  # TAB_UPGRADE
	assert_int(_screen.call("get_active_tab")).is_equal(2)
	var upgrade_view: Control = _screen.get_node("MainLayout/UpgradeView") as Control
	assert_bool(upgrade_view.visible).is_true()


# ---------------------------------------------------------------------------
# Craft tab
# ---------------------------------------------------------------------------

func test_undiscovered_recipe_is_not_listed() -> void:
	_rebuild_all()
	assert_object(_screen.call("get_recipe_button", RECIPE_IRON_SWORD)).is_null()


func test_discovered_recipe_is_listed_with_craftable_state() -> void:
	_discover(RECIPE_IRON_SWORD)
	_seed_material(GGameDataRegistry.get_equipment_recipe(RECIPE_IRON_SWORD).inputs[&"Material"] as int)
	_rebuild_all()

	var button: Button = _screen.call("get_recipe_button", RECIPE_IRON_SWORD)
	assert_object(button).is_not_null()
	assert_str(button.text).contains(tr("FORGE_RECIPE_CRAFTABLE"))


func test_discovered_recipe_without_materials_shows_missing_materials() -> void:
	_discover(RECIPE_IRON_SWORD)
	_rebuild_all()

	var button: Button = _screen.call("get_recipe_button", RECIPE_IRON_SWORD)
	assert_str(button.text).contains(tr("FORGE_RECIPE_MISSING"))


func test_forge_screen_craftable_recipe_row_is_not_dimmed() -> void:
	_discover(RECIPE_IRON_SWORD)
	_seed_material(GGameDataRegistry.get_equipment_recipe(RECIPE_IRON_SWORD).inputs[&"Material"] as int)
	_rebuild_all()

	var button: Button = _screen.call("get_recipe_button", RECIPE_IRON_SWORD)
	assert_bool(_screen.call("can_craft_now", RECIPE_IRON_SWORD)).is_true()
	assert_bool(button.has_theme_color_override(&"font_color")).is_false()


func test_forge_screen_recipe_missing_materials_row_is_dimmed() -> void:
	_discover(RECIPE_IRON_SWORD)
	_rebuild_all()

	var button: Button = _screen.call("get_recipe_button", RECIPE_IRON_SWORD)
	assert_bool(button.has_theme_color_override(&"font_color")).is_true()
	assert_float(button.get_theme_color(&"font_color").a).is_less(0.6)
	assert_float(button.get_theme_color(&"font_focus_color").a).is_less(0.6)


func test_forge_screen_recipe_short_of_gold_row_is_dimmed_until_gold_arrives() -> void:
	_discover(RECIPE_IRON_SWORD)
	_seed_material(GGameDataRegistry.get_equipment_recipe(RECIPE_IRON_SWORD).inputs[&"Material"] as int)
	GSanctuaryGold._balance = 0
	_rebuild_all()
	var button: Button = _screen.call("get_recipe_button", RECIPE_IRON_SWORD)
	assert_str(button.text).contains(tr("FORGE_NOT_ENOUGH_GOLD"))
	assert_bool(button.has_theme_color_override(&"font_color")).is_true()

	GSanctuaryGold._balance = 100000
	_rebuild_all()

	button = _screen.call("get_recipe_button", RECIPE_IRON_SWORD)
	assert_bool(button.has_theme_color_override(&"font_color")).is_false()


func test_pressing_a_craftable_recipe_crafts_it() -> void:
	_discover(RECIPE_IRON_SWORD)
	_seed_material(GGameDataRegistry.get_equipment_recipe(RECIPE_IRON_SWORD).inputs[&"Material"] as int)
	_rebuild_all()

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_recipe_pressed", RECIPE_IRON_SWORD)

	assert_bool(GInventory.has_items({&"Material": 1})).is_false()  # all consumed


# ---------------------------------------------------------------------------
# Imbue tab — item selection, rune selection, two-step confirmation
# ---------------------------------------------------------------------------

func test_item_with_no_free_rune_slot_is_not_listed() -> void:
	var def: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	var instance_id: int = GInventory.add_unique_item(def, {}, 0)  # 0 rune slots
	_rebuild_all()

	assert_object(_screen.call("get_item_button", instance_id)).is_null()


func test_item_with_a_free_rune_slot_is_listed() -> void:
	var def: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	var instance_id: int = GInventory.add_unique_item(def, {}, 2)  # 2 free slots
	_rebuild_all()

	var button: Button = _screen.call("get_item_button", instance_id)
	assert_object(button).is_not_null()
	assert_str(button.text).contains("2/2")


func test_selecting_an_item_shows_the_cancel_button() -> void:
	var def: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	var instance_id: int = GInventory.add_unique_item(def, {}, 2)
	_rebuild_all()

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_item_pressed", instance_id)

	assert_int(_screen.call("get_selected_instance_id")).is_equal(instance_id)
	var cancel_button: Button = _screen.get_node("MainLayout/ImbueView/ItemColumn/CancelSelectionButton") as Button
	assert_bool(cancel_button.visible).is_true()


func test_pressing_a_rune_with_no_item_selected_is_a_no_op() -> void:
	@warning_ignore("unsafe_property_access")
	(_forge.get("_available_runes") as Dictionary)[&"rune_test"] = {"rune_source": "tarot", "stat_delta": {"additive_bonus_total": 0.05}, "is_known": true}
	_rebuild_all()

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_rune_pressed", &"rune_test")

	var dialog: ConfirmationDialog = _screen.get_node("ImbueConfirmDialog") as ConfirmationDialog
	assert_bool(dialog.visible).is_false()


func test_pressing_a_rune_with_an_item_selected_opens_the_confirmation_dialog_without_mutating() -> void:
	var def: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	var instance_id: int = GInventory.add_unique_item(def, {}, 2)
	@warning_ignore("unsafe_property_access")
	(_forge.get("_available_runes") as Dictionary)[&"rune_test"] = {"rune_source": "tarot", "stat_delta": {"additive_bonus_total": 0.05}, "is_known": true}
	_rebuild_all()
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_item_pressed", instance_id)

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_rune_pressed", &"rune_test")

	var dialog: ConfirmationDialog = _screen.get_node("ImbueConfirmDialog") as ConfirmationDialog
	assert_bool(dialog.visible).is_true()
	assert_bool(_forge.get_available_rune(&"rune_test").is_empty()).is_false()  # not yet consumed


func test_confirming_imbue_actually_imbues_the_rune() -> void:
	var def: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	var instance_id: int = GInventory.add_unique_item(def, {}, 2)
	@warning_ignore("unsafe_property_access")
	(_forge.get("_available_runes") as Dictionary)[&"rune_test"] = {"rune_source": "tarot", "stat_delta": {"additive_bonus_total": 0.05}, "is_known": true}
	_rebuild_all()
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_item_pressed", instance_id)
	@warning_ignore("unsafe_method_access")
	_screen.call("_on_rune_pressed", &"rune_test")

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_imbue_confirmed")

	assert_bool(_forge.get_available_rune(&"rune_test").is_empty()).is_true()  # consumed
	var contents: Dictionary = GInventory.get_slot_contents_by_instance_id(instance_id)
	assert_array(contents["imbued_runes"] as Array).contains("rune_test")


func test_orphaned_rune_is_not_listed() -> void:
	@warning_ignore("unsafe_property_access")
	(_forge.get("_available_runes") as Dictionary)[&"rune_orphaned"] = {"rune_source": "tarot", "stat_delta": {}, "is_known": false}
	_rebuild_all()

	assert_object(_screen.call("get_rune_button", &"rune_orphaned")).is_null()


# ---------------------------------------------------------------------------
# Upgrade Buildings tab
# ---------------------------------------------------------------------------

func test_upgrade_not_listed_before_its_target_structure_is_built() -> void:
	assert_object(_screen.call("get_upgrade_button", UPGRADE_ID)).is_null()


func test_upgrade_listed_as_visible_locked_once_target_structure_is_built() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true
	_rebuild_all()

	var button: Button = _screen.call("get_upgrade_button", UPGRADE_ID)
	assert_object(button).is_not_null()
	assert_str(button.text).contains("VISIBLE_LOCKED")


func test_pressing_an_ineligible_upgrade_does_not_open_the_confirmation_dialog() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true
	_rebuild_all()

	@warning_ignore("unsafe_method_access")
	_screen.call("_on_upgrade_pressed", UPGRADE_ID)

	var dialog: ConfirmationDialog = _screen.get_node("UpgradeConfirmDialog") as ConfirmationDialog
	assert_bool(dialog.visible).is_false()


## AC-6 (Story 003, Rule 2a): each requirements entry renders as its own
## chip -- upgrade_watchtower_reinforced's real content requires "building",
## "creature", and "tarot" (assets/data/building_upgrades/
## upgrade_watchtower_reinforced.tres) -- 3 chips, one per entry, not one
## collapsed pass/fail state for the whole row.
func test_visible_locked_upgrade_renders_one_chip_per_requirement() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true
	_rebuild_all()

	var chip_row: Control = _screen.call("get_upgrade_chip_row", UPGRADE_ID)
	assert_object(chip_row).is_not_null()
	assert_int(chip_row.get_child_count()).is_equal(3)


## AC-6: chip text names the specific target, not a raw StringName id --
## upgrade_watchtower_reinforced's own "building" requirement targets
## habitat_expansion_tier_1 (distinct from its own target_structure_id,
## watchtower_tier_1 -- confirmed by reading the real .tres content), so its
## chip must contain a resolved (title-cased) name, never the flat id
## embedded verbatim as the whole label with no humanization.
func test_requirement_chip_shows_resolved_name_not_raw_id() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true
	_rebuild_all()

	var chip_row: Control = _screen.call("get_upgrade_chip_row", UPGRADE_ID)
	var building_chip: Label = chip_row.get_node("Chip_building") as Label
	assert_str(building_chip.text).contains("Habitat Expansion Tier 1")


## AC-6: an unmet requirement's chip shows the unmet glyph; a satisfied
## one shows the satisfied glyph -- independently per entry, confirming
## this isn't one collapsed state for the whole upgrade.
func test_unmet_and_satisfied_requirements_render_distinct_chip_glyphs() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true  # target_structure_id -- visibility only
	GDefenseBuilding._structure_ledger[&"habitat_expansion_tier_1"] = true  # satisfies the "building" requirement itself
	_rebuild_all()

	var chip_row: Control = _screen.call("get_upgrade_chip_row", UPGRADE_ID)
	var building_chip: Label = chip_row.get_node("Chip_building") as Label
	assert_str(building_chip.text).contains("✓")
	var creature_chip: Label = chip_row.get_node("Chip_creature") as Label
	# no creature seeded -- unmet.
	assert_str(creature_chip.text).contains("✗")


## AC-6b: the 4 requirement categories each get a distinct, non-color-only
## tag (this content's 3 present categories, at minimum, must not collide).
func test_requirement_chips_use_distinct_category_tags() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true
	_rebuild_all()

	var chip_row: Control = _screen.call("get_upgrade_chip_row", UPGRADE_ID)
	var building_chip: Label = chip_row.get_node("Chip_building") as Label
	var creature_chip: Label = chip_row.get_node("Chip_creature") as Label
	var tarot_chip: Label = chip_row.get_node("Chip_tarot") as Label
	var seen_tags: Dictionary[String, bool] = {}
	for chip: Label in [building_chip, creature_chip, tarot_chip]:
		for category_tag: String in ["[Bldg]", "[Equip]", "[Tarot]", "[Creature]"]:
			if chip.text.contains(category_tag):
				seen_tags[category_tag] = true
	assert_int(seen_tags.size()).is_equal(3)  # 3 distinct tags for 3 distinct categories -- no collisions


## AC-6: the tarot requirement is also independently unmet (no Tarot node
## in this scene tree, per _requirement_satisfied()'s fail-closed branch --
## see building-upgrade.md's own Open Questions) -- closes a coverage gap
## /code-review found (only building/creature glyphs were previously
## asserted, not tarot).
## ADR-0035 (2026-08-12): Tarot is now a real Autoload (GTarot), reachable
## from Equipment Forge's own Sanctuary UI screen -- this replaces the old
## "unmet with no live Tarot instance" gap test (that premise no longer
## exists). iron_resolve (this upgrade's own "tarot" requirement) is
## Common content, unlocked by default, so the chip now genuinely reads
## satisfied via the real GTarot.is_card_unlocked() call.
func test_tarot_requirement_chip_is_satisfied_via_the_real_gtarot_autoload() -> void:
	GDefenseBuilding._structure_ledger[&"watchtower_tier_1"] = true
	_rebuild_all()

	var chip_row: Control = _screen.call("get_upgrade_chip_row", UPGRADE_ID)
	var tarot_chip: Label = chip_row.get_node("Chip_tarot") as Label
	assert_str(tarot_chip.text).contains("✓")


## AC-6: an unresolvable equipment id falls back to a title-cased id rather
## than crashing or showing the flat raw id -- closes a coverage gap
## /code-review found (the "equipment" branch's null-definition fallback
## had no real content exercising it, since upgrade_watchtower_reinforced
## has no "equipment" requirement).
func test_equipment_display_name_falls_back_to_title_case_for_unknown_item_id() -> void:
	@warning_ignore("unsafe_method_access")
	var resolved: String = _screen.call("_resolve_requirement_display_name", "equipment", &"not_a_real_item_id")
	assert_str(resolved).is_equal("Not A Real Item Id")


# ---------------------------------------------------------------------------
# Room-hosting contract (ADR-0032)
# ---------------------------------------------------------------------------

func test_disconnect_own_subscriptions_is_safe_to_call() -> void:
	@warning_ignore("unsafe_method_access")
	_screen.call("disconnect_own_subscriptions")
	assert_bool(true).is_true()


# ---------------------------------------------------------------------------
# Next recipes (2026-11-02): locked recipes with their cost and progress
# ---------------------------------------------------------------------------

func test_forge_screen_lists_cheapest_locked_recipes_with_progress() -> void:
	# Arrange: nothing discovered, a little Material in the bag
	_seed_material(5)
	# Act
	_rebuild_all()
	# Assert: the cheapest ungated recipe (iron sword) is shown, locked, with have/need
	var row: Control = _screen.call("get_locked_recipe_row", RECIPE_IRON_SWORD)
	assert_object(row).is_not_null()
	var need: int = GGameDataRegistry.get_equipment_recipe(RECIPE_IRON_SWORD).inputs[&"Material"] as int
	var text: String = (row.get_node("Text") as Label).text
	assert_str(text).contains("5/%d" % need)
	assert_object(_screen.call("get_recipe_button", RECIPE_IRON_SWORD)).is_null()


func test_forge_screen_locked_rows_cap_at_three() -> void:
	_rebuild_all()
	var shown: int = 0
	for recipe_id: StringName in GGameDataRegistry.get_all_equipment_recipes():
		if _screen.call("get_locked_recipe_row", recipe_id) != null:
			shown += 1
	assert_int(shown).is_equal(3)


func test_forge_screen_discovered_recipe_leaves_the_locked_list() -> void:
	_discover(RECIPE_IRON_SWORD)
	_rebuild_all()
	assert_object(_screen.call("get_locked_recipe_row", RECIPE_IRON_SWORD)).is_null()
	assert_object(_screen.call("get_recipe_button", RECIPE_IRON_SWORD)).is_not_null()


func test_forge_screen_locked_text_names_missing_tech() -> void:
	# A tech-gated recipe while its tech is not researched names that tech.
	var plate: EquipmentRecipeResource = GGameDataRegistry.get_equipment_recipe(&"recipe_reinforced_plate")
	var text: String = _screen.call("locked_recipe_text", plate)
	var tech_name: String = TechNodeLabel.display_name(GGameDataRegistry.get_tech_node(plate.tech_prerequisite))
	assert_str(text).contains(tech_name)


# ---------------------------------------------------------------------------
# Extra rune slot (Ascension reward, 2026-11-03)
# ---------------------------------------------------------------------------

func _owned_sword_with_runes_full() -> int:
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(&"iron_sword")
	GInventory.add_unique_item(definition, {}, 2)
	var instance_id: int = GInventory.get_slot_contents(0)["instance_id"] as int
	GInventory.apply_rune_to_item(instance_id, "rune_a", {})
	GInventory.apply_rune_to_item(instance_id, "rune_b", {})
	return instance_id


## A full item used to vanish from the list; it stays while a slot can be bought.
func test_forge_full_item_stays_listed_and_offers_a_rune_slot() -> void:
	var sword: int = _owned_sword_with_runes_full()
	_rebuild_all()
	assert_object(_screen.call("get_item_button", sword)).is_not_null()

	_screen.call("_on_item_pressed", sword)
	var button: Button = _screen.call("get_add_rune_slot_button")
	assert_bool(button.visible).is_true()
	assert_str(button.text).is_equal(tr("FORGE_ADD_RUNE_SLOT") % [40, SanctuaryGold.rune_slot_cost(0)])
	assert_bool(button.disabled).is_true()  # no shards yet


func test_forge_add_rune_slot_confirm_spends_shards_and_relists() -> void:
	var sword: int = _owned_sword_with_runes_full()
	GInventory.add_stackable(GGameDataRegistry.get_item_definition(AscensionRewards.SHARD_ITEM_ID), 40)
	_rebuild_all()
	_screen.call("_on_item_pressed", sword)
	var button: Button = _screen.call("get_add_rune_slot_button")
	assert_bool(button.disabled).is_false()

	_screen.call("_on_add_rune_slot_confirmed")

	assert_int(GInventory.get_slot_contents_by_instance_id(sword)["rune_slot_count"] as int).is_equal(3)
	assert_str(button.text).is_equal(tr("FORGE_ADD_RUNE_SLOT") % [120, SanctuaryGold.rune_slot_cost(1)])


func test_forge_add_rune_slot_button_hidden_without_selection() -> void:
	assert_bool((_screen.call("get_add_rune_slot_button") as Button).visible).is_false()


# ---------------------------------------------------------------------------
# The imbuing moment (design/quick-specs/rune-marks-2026-12-28.md, slice 2)
# ---------------------------------------------------------------------------

func _add_rune(rune_id: StringName, source: String) -> void:
	(_forge.get("_available_runes") as Dictionary)[rune_id] = {"rune_source": source, "stat_delta": {"additive_bonus_total": 0.05}, "is_known": true}


## An iron sword with `slots` rune slots, chosen, and one rune in the list.
func _sword_ready_for_a_rune(slots: int) -> int:
	var instance_id: int = GInventory.add_unique_item(GGameDataRegistry.get_item_definition(&"iron_sword"), {}, slots)
	_add_rune(&"rune_triad_line", "constellation")
	_rebuild_all()
	_screen.call("_on_tab_button_pressed", 1)  # TAB_IMBUE: a hidden anvil stands still
	_screen.call("_on_item_pressed", instance_id)
	return instance_id


func _sockets_on_row(instance_id: int) -> RuneSocketRow:
	return (_screen.call("get_item_button", instance_id) as Button).get_node("RuneSockets") as RuneSocketRow


func _anvil() -> ForgeAnvil:
	return _screen.get_node("MainLayout/ImbueView/Anvil") as ForgeAnvil


func test_imbue_spends_the_rune_at_once_and_lights_the_mark_when_it_is_set() -> void:
	var instance_id: int = _sword_ready_for_a_rune(2)
	_screen.call("_on_rune_pressed", &"rune_triad_line")
	_screen.call("_on_imbue_confirmed")

	assert_array(GInventory.get_slot_contents_by_instance_id(instance_id)["imbued_runes"] as Array).has_size(1)
	assert_bool(_anvil().is_striking()).is_true()
	assert_int(_sockets_on_row(instance_id).filled).is_equal(0)

	_anvil()._process(ForgeAnvil.SET_AT + 0.01)
	assert_int(_sockets_on_row(instance_id).filled).is_equal(1)
	assert_int(_screen.call("get_selected_instance_id")).is_equal(instance_id)  # a slot is left

	_anvil()._process(ForgeAnvil.END_AT)
	assert_bool(_anvil().is_striking()).is_false()


func test_choosing_another_item_ends_a_running_strike() -> void:
	var instance_id: int = _sword_ready_for_a_rune(2)
	var other: int = GInventory.add_unique_item(GGameDataRegistry.get_item_definition(&"iron_helm"), {}, 2)
	_screen.call("_on_rune_pressed", &"rune_triad_line")
	_screen.call("_on_imbue_confirmed")
	_screen.call("_on_item_pressed", other)

	assert_bool(_anvil().is_striking()).is_false()
	assert_int(_sockets_on_row(instance_id).filled).is_equal(1)
	assert_int(_screen.call("get_selected_instance_id")).is_equal(other)


func test_canceling_the_dialog_keeps_the_rune_and_clears_the_anvil() -> void:
	_sword_ready_for_a_rune(2)
	_screen.call("_on_rune_pressed", &"rune_triad_line")
	assert_str(_anvil().get("_rune_source") as String).is_equal("constellation")
	(_screen.get_node("ImbueConfirmDialog") as ConfirmationDialog).canceled.emit()

	assert_str(_anvil().get("_rune_source") as String).is_empty()
	assert_bool(_forge.get_available_rune(&"rune_triad_line").is_empty()).is_false()
	_screen.call("_on_imbue_confirmed")  # nothing is pending any more
	assert_bool(_forge.get_available_rune(&"rune_triad_line").is_empty()).is_false()


func test_a_full_item_takes_no_rune_and_the_hint_says_so() -> void:
	var instance_id: int = _sword_ready_for_a_rune(1)
	GInventory.apply_rune_to_item(instance_id, "rune_quad_line", {})
	_rebuild_all()
	_screen.call("_on_item_pressed", instance_id)
	_screen.call("_on_rune_pressed", &"rune_triad_line")

	assert_bool((_screen.get_node("ImbueConfirmDialog") as ConfirmationDialog).visible).is_false()
	assert_str((_anvil().get_node("Hint") as Label).text).is_equal(tr("FORGE_ANVIL_FULL"))


func test_rune_row_shows_source_frame_and_effect() -> void:
	_add_rune(&"rune_triad_line", "constellation")
	_rebuild_all()
	var row: Button = _screen.call("get_rune_button", &"rune_triad_line")
	assert_str((row.find_child("Frame", true, false) as RuneFrame).source).is_equal("constellation")
	assert_str((row.find_child("RuneName", true, false) as Label).text).is_equal("Triad Line")
	assert_str((row.find_child("Effect", true, false) as Label).text).contains("+5")


func test_every_rune_frame_breaks_into_pieces_of_the_whole() -> void:
	for source: String in [RuneFrame.CONSTELLATION, RuneFrame.TAROT, RuneFrame.MENAGERIE]:
		var whole: float = 0.0
		for layer: Dictionary in RuneFrame._layers(source):
			whole += RuneFrame._area(layer["points"])
		var pieces: float = 0.0
		for shard: Dictionary in RuneFrame._shards(source):
			assert_array(shard["layers"] as Array).is_not_empty()
			for piece: Dictionary in shard["layers"]:
				pieces += RuneFrame._area(piece["points"])
		assert_float(pieces).is_between(whole * 0.98, whole * 1.001)


func test_focus_stays_in_the_lists_when_they_are_rebuilt() -> void:
	var instance_id: int = _sword_ready_for_a_rune(2)
	_add_rune(&"rune_quad_line", "constellation")
	_rebuild_all()
	(_screen.call("get_item_button", instance_id) as Button).grab_focus()
	_screen.call("_on_item_pressed", instance_id)
	assert_object(_screen.get_viewport().gui_get_focus_owner()).is_same(_screen.call("get_item_button", instance_id))

	(_screen.call("get_rune_button", &"rune_triad_line") as Button).grab_focus()
	_screen.call("_on_rune_pressed", &"rune_triad_line")
	_screen.call("_on_imbue_confirmed")
	assert_object(_screen.get_viewport().gui_get_focus_owner()).is_same(_screen.call("get_rune_button", &"rune_quad_line"))
