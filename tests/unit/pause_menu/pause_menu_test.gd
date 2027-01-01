## Unit tests for PauseMenu (ADR-0014). Covers the mechanism's core contract:
## SceneTree.paused as source of truth, game_paused/game_unpaused emission,
## Resume/Quit-to-Sanctuary button wiring, and PROCESS_MODE_ALWAYS.
##
## Injects the real GSceneManager with stub scene paths before exercising the
## Quit button, same pattern as tests/unit/scene_manager/scene_manager_test.gd —
## GSceneManager is a singleton Autoload and SanctuaryScene.tscn does not exist
## yet (confirmed Not Started), so an uninjected call would push_error.
extends GdUnitTestSuite

const PAUSE_MENU_SCENE: PackedScene = preload("res://src/gameplay/ui/pause_menu/pause_menu.tscn")

var _pause_menu: CanvasLayer
var _spy: EventBusSpy


var _guard: SceneTransitionGuard


func before_test() -> void:
	# Quit to Sanctuary really changes scene: the guard stubs it and frees the
	# loaded stub afterwards (it leaked as orphans before, 2026-11-03).
	_guard = SceneTransitionGuard.new(get_tree())

	_pause_menu = PAUSE_MENU_SCENE.instantiate()
	add_child(_pause_menu)

	_spy = EventBusSpy.new()
	_spy.watch(GEventBus.game_paused)
	_spy.watch(GEventBus.game_unpaused)


func after_test() -> void:
	get_tree().paused = false
	_spy.disconnect_all()
	_spy = null
	_pause_menu.queue_free()
	_pause_menu = null
	await _guard.release()

# ---------------------------------------------------------------------------
# Initial state
# ---------------------------------------------------------------------------

func test_pause_menu_starts_hidden_and_tree_unpaused() -> void:
	assert_bool(_pause_menu.visible).is_false()
	assert_bool(get_tree().paused).is_false()


func test_pause_menu_process_mode_is_always() -> void:
	assert_int(_pause_menu.process_mode).is_equal(Node.PROCESS_MODE_ALWAYS)

# ---------------------------------------------------------------------------
# Toggle contract — SceneTree.paused is the source of truth
# ---------------------------------------------------------------------------

func test_toggle_pause_pauses_tree_and_shows_menu() -> void:
	_pause_menu._toggle_pause()
	assert_bool(get_tree().paused).is_true()
	assert_bool(_pause_menu.visible).is_true()


func test_toggle_pause_twice_resumes_tree_and_hides_menu() -> void:
	_pause_menu._toggle_pause()
	_pause_menu._toggle_pause()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_pause_menu.visible).is_false()


func test_toggle_pause_emits_game_paused_exactly_once() -> void:
	_pause_menu._toggle_pause()
	assert_int(_spy.count("game_paused")).is_equal(1)
	assert_int(_spy.count("game_unpaused")).is_equal(0)


func test_toggle_pause_twice_emits_game_unpaused_exactly_once() -> void:
	_pause_menu._toggle_pause()
	_pause_menu._toggle_pause()
	assert_int(_spy.count("game_paused")).is_equal(1)
	assert_int(_spy.count("game_unpaused")).is_equal(1)

# ---------------------------------------------------------------------------
# Resume button
# ---------------------------------------------------------------------------

func test_resume_button_pressed_unpauses_when_currently_paused() -> void:
	_pause_menu._toggle_pause()
	_pause_menu._on_resume_pressed()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_pause_menu.visible).is_false()
	assert_int(_spy.count("game_unpaused")).is_equal(1)

# ---------------------------------------------------------------------------
# Quit to Sanctuary
# ---------------------------------------------------------------------------

func test_quit_to_sanctuary_unpauses_tree_and_hides_menu_before_transition() -> void:
	_pause_menu._toggle_pause()
	_pause_menu._on_quit_to_sanctuary_pressed()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_pause_menu.visible).is_false()


func test_quit_to_sanctuary_triggers_exactly_one_scene_transition() -> void:
	var transition_spy := EventBusSpy.new()
	transition_spy.watch(GEventBus.scene_transition_started)

	_pause_menu._toggle_pause()
	_pause_menu._on_quit_to_sanctuary_pressed()

	assert_int(transition_spy.count("scene_transition_started")).is_equal(1)
	transition_spy.disconnect_all()

# ---------------------------------------------------------------------------
# Input action wiring (static/structural check — no instance needed)
# ---------------------------------------------------------------------------

func test_pause_input_action_defined_in_project_settings() -> void:
	assert_bool(InputMap.has_action("pause")).is_true()

# ---------------------------------------------------------------------------
# Sub-panel cards (2026-12-05): each sub-panel sits on its own card, and the
# Paused card hides while one is open, so nothing shows through behind it.
# ---------------------------------------------------------------------------

func test_pause_menu_each_sub_panel_has_a_card_around_its_content() -> void:
	for path: String in ["SettingsPanel/SettingsContent", "ObjectivePanel/ObjectiveContent", "ControlsPanel/ControlsContent",
			"QuitToMainMenuConfirmPanel/ConfirmContent"]:
		var content: Control = _pause_menu.get_node(path)
		var card: Control = content.get_node_or_null("SubPanelCard")
		assert_object(card).override_failure_message("%s has no card" % path).is_not_null()
		# Drawn first (behind), and wraps every other child.
		assert_int(card.get_index()).is_equal(0)
		var card_rect := Rect2(card.position, card.size)
		for child: Node in content.get_children():
			if child == card:
				continue
			var rect := Rect2((child as Control).position, (child as Control).size)
			assert_bool(card_rect.encloses(rect)) \
				.override_failure_message("%s: %s sticks out of the card" % [path, child.name]).is_true()


func test_pause_menu_opening_objective_hides_paused_card_and_back_restores_it() -> void:
	_pause_menu._toggle_pause()
	var stack: Control = _pause_menu.get_node("ButtonStack")
	var card: Control = _pause_menu.get_node("PauseCard")

	_pause_menu._on_objective_pressed()
	assert_bool(stack.visible).is_false()
	assert_bool(card.visible).is_false()

	_pause_menu._on_objective_back_pressed()
	assert_bool(stack.visible).is_true()
	assert_bool(card.visible).is_true()


func test_pause_menu_unpausing_with_settings_open_restores_paused_card() -> void:
	_pause_menu._toggle_pause()
	_pause_menu._on_settings_pressed()
	_pause_menu._toggle_pause()
	_pause_menu._toggle_pause()
	assert_bool((_pause_menu.get_node("SettingsPanel") as Control).visible).is_false()
	assert_bool((_pause_menu.get_node("ButtonStack") as Control).visible).is_true()
	assert_bool((_pause_menu.get_node("PauseCard") as Control).visible).is_true()


func test_pause_menu_controls_page_lists_the_real_bindings() -> void:
	_pause_menu._toggle_pause()
	_pause_menu._on_controls_pressed()
	var grid: GridContainer = _pause_menu.get_node("ControlsPanel/ControlsContent/ControlsGrid")
	assert_bool(grid.is_visible_in_tree()).is_true()
	assert_int(grid.get_child_count()).is_equal((grid.ROWS.size() + 1) * 3)
	assert_str(grid.keys_text([&"taunt"])).is_equal("T")
	assert_str(grid.keys_text([&"dodge"])).is_equal("C / " + tr("CONTROLS_RIGHT_CLICK"))
	assert_str(grid.keys_text(PlanningCluster.BUILD_ACTIONS)).is_equal("F1 - F9")
	assert_str(grid.pad_text([&"ultimate"])).is_equal("Y")
	_pause_menu._on_controls_back_pressed()
	assert_bool(grid.is_visible_in_tree()).is_false()

# ---------------------------------------------------------------------------
# Keyboard / gamepad reach
# ---------------------------------------------------------------------------

func test_opening_focuses_resume_and_closing_gives_the_focus_back() -> void:
	# Arrange
	var before: Button = auto_free(Button.new())
	add_child(before)
	before.grab_focus()
	# Act / Assert
	_pause_menu._toggle_pause()
	assert_object(get_viewport().gui_get_focus_owner()).is_same(_pause_menu._resume_button)
	_pause_menu._toggle_pause()
	assert_object(get_viewport().gui_get_focus_owner()).is_same(before)


func test_closing_leaves_nothing_focused_when_nothing_was() -> void:
	get_viewport().gui_release_focus()
	_pause_menu._toggle_pause()
	_pause_menu._toggle_pause()
	assert_object(get_viewport().gui_get_focus_owner()).is_null()
