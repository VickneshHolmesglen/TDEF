extends Control

## Mission Select Screen — the browsing/configuring content of MissionScene's
## shell (src/scenes/mission_scene.gd), shown while GMissionSelect.state is
## BROWSING or CONFIGURING.
##
## GDD source: design/gdd/mission-select.md — UI Requirements section (one
## continuous screen: mission list + difficulty/modifiers panel + persistent
## launch bar with a lightweight "arm, then confirm" two-step on Launch
## itself, not a modal).
## Governing ADR: docs/architecture/adr-0028-mission-select-runtime-state.md
##
## Scope, honestly bounded:
## - Missions are stops on a painted campaign map, joined by a road in campaign
##   order (campaign-map spec 2026-12-26; card grid before that). A stop shows
##   the medallion, name, one status line and its stars; no per-tier mini-table.
## - Shoulder-button mission-category cycling is not implemented — the GDD
##   itself notes this only applies "if the catalogue is large enough to
##   warrant grouping" (Open Questions), and the Alpha-scope catalogue (2
##   missions) does not.
##
## Root is a plain Control. No class_name — matches the other room/screen
## scripts' TD-workflow-001 precedent.

## Rule 5's fixed 3-position stepper values, keyed by modifier_id.
const RUN_MODIFIER_STEPS: Dictionary[StringName, Array] = {
	&"extend_waves": [0.0, 1.0, 2.0],
	&"difficulty_growth_boost": [0.0, 0.03, 0.05],
}

## Injectable for tests; defaults to the real GMissionSelect Autoload.
@export var mission_select: MissionSelect

## Player-reported 2026-08-16 (see sanctuary_ui.gd's _content_background for
## the matching Sanctuary-side fix): this screen had no background fill at
## all, rendering on Godot's raw default clear color instead of anything
## intentional -- reuses the same UI Chrome Dark token every other screen-
## space chrome in this project already uses (ShellChromeStyle.UI_CHROME).
@onready var _background: ColorRect = $Background
@onready var _input_mode_tracker: InputModeTracker = $InputModeTracker
@onready var _header_label: Label = $MainLayout/HeaderLabel
@onready var _mission_list_panel: PanelContainer = $MainLayout/TopRow/MissionListPanel
@onready var _mission_list: VBoxContainer = $MainLayout/TopRow/MissionListPanel/MissionList
@onready var _right_panel: PanelContainer = $MainLayout/TopRow/RightPanel
@onready var _browse_hint: Label = $MainLayout/TopRow/RightPanel/BrowseHint
@onready var _config_panel: Control = $MainLayout/TopRow/RightPanel/ConfigPanel
## Scrolls the mission details when they outgrow the panel (long objective,
## big enemy roster), so the screen never grows past the window. Back stays
## pinned below it.
@onready var _config_scroll: ScrollContainer = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll
@onready var _config_body: VBoxContainer = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody
@onready var _mission_title_label: Label = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody/MissionTitleLabel
@onready var _objective_label: Label = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody/ObjectiveLabel
@onready var _difficulty_header: Label = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody/DifficultyHeader
@onready var _tier_row: HBoxContainer = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody/TierRow
@onready var _modifier_header: Label = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody/ModifierHeader
@onready var _modifier_row: VBoxContainer = $MainLayout/TopRow/RightPanel/ConfigPanel/ConfigScroll/ConfigBody/ModifierRow
@onready var _back_button: Button = $MainLayout/TopRow/RightPanel/ConfigPanel/BackButton
@onready var _launch_button: Button = $MainLayout/LaunchBar/LaunchButton
@onready var _launch_recap_label: Label = $MainLayout/LaunchBar/RecapLabel

## Panels sit one shade darker than the UI_CHROME background so the two
## regions read as distinct surfaces (2026-10-10 relayout, docs/images/UX
## fix.PNG -- the old list panel used Godot's default panel, the config
## column had no surface at all).
const PANEL_SHADE: float = 0.25
const DAILY_FONT_SIZE: int = 16
## Star ratings (mission-stars spec 2026-12-26).
const CARD_STAR_SIZE_PX: float = 15.0
const CONFIG_STAR_SIZE_PX: float = 24.0
const SECTION_HEADER_ALPHA: float = 0.7

var _mission_buttons: Dictionary[String, CampaignStop] = {}
var _campaign_map: CampaignMap
var _progress_label: Label
## Daily Challenge card, first in the mission grid (rebuilt with the list).
var _daily_button: Button = null
## The daily's two rules in the config panel; hidden for a normal run.
var _twists_label: Label = null
var _hazard_label: Label = null
var _tier_buttons: Dictionary[int, Button] = {}
var _modifier_buttons: Dictionary[StringName, Button] = {}
var _launch_armed: bool = false
## Cycles through the selected map's open Ascension ranks (tiers 4+); hidden
## until Brutal is cleared there.
var _ascension_button: Button
var _best_time_label: Label
## Stars on the selected difficulty, with the rule that earns them.
var _star_row: StarRow
var _star_rule_label: Label
## The bonus objective the map offers now (mission-objectives spec 2026-12-26).
var _bonus_label: Label
## Endless mode toggle, under the run modifiers.
var _endless_button: Button
## Night mission toggle, under Endless.
var _night_button: Button
## Escort mission toggle, under Night.
var _escort_button: Button
## Two-gate mission toggle, under Escort.
var _two_gates_button: Button


func _ready() -> void:
	if mission_select == null:
		mission_select = GMissionSelect

	_background.color = ShellChromeStyle.UI_CHROME
	_build_world_backdrop()
	_apply_chrome_styles()
	_build_twists_label()
	_build_hazard_label()
	_build_intel_section()

	_input_mode_tracker.input_mode_changed.connect(_on_input_mode_changed)
	_back_button.pressed.connect(_on_back_pressed)
	_back_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_launch_button.pressed.connect(_on_launch_pressed)
	_launch_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	for tier: int in [1, 2, 3]:
		_tier_buttons[tier] = _create_tier_button(tier)
	_ascension_button = _create_ascension_button()
	_build_best_time_label()
	_build_star_line()
	_build_bonus_label()
	for modifier_id: StringName in RUN_MODIFIER_STEPS.keys():
		_modifier_buttons[modifier_id] = _create_modifier_button(modifier_id)

	_endless_button = _create_launch_toggle("EndlessButton", tr("MISSION_SELECT_ENDLESS_TOOLTIP"), _on_endless_pressed)
	_night_button = _create_launch_toggle("NightButton", tr("MISSION_SELECT_NIGHT_TOOLTIP"), _on_night_pressed)
	_escort_button = _create_launch_toggle("EscortButton", tr("MISSION_SELECT_ESCORT_TOOLTIP"), _on_escort_pressed)
	_two_gates_button = _create_launch_toggle("TwoGatesButton", tr("MISSION_SELECT_TWO_GATES_TOOLTIP"), _on_two_gates_pressed)

	GEventBus.mission_selected.connect(_on_mission_selected)
	GEventBus.run_modifier_selected.connect(_on_run_modifier_selected)

	_build_dev_unlock_tag()
	_build_progress_label()
	_rebuild_mission_list()
	_refresh_config_panel()


## Developer unlock-all switch on (MissionSelect.dev_unlock_active): a tag in
## the header so open maps are never mistaken for real campaign progress.
func _build_dev_unlock_tag() -> void:
	var tag := Label.new()
	tag.name = "DevUnlockTag"
	tag.text = tr("MISSION_SELECT_DEV_UNLOCK")
	tag.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	tag.visible = mission_select.dev_unlock_active
	_header_label.add_child(tag)
	# Just right of the title text (the title is left-aligned, so its minimum
	# width is the text width).
	tag.position = Vector2(_header_label.get_minimum_size().x + 24.0, 8.0)


## Test/live-check accessor.
func get_dev_unlock_tag() -> Label:
	return _header_label.get_node(^"DevUnlockTag") as Label


func _apply_chrome_styles() -> void:
	# HD-2D UI skin (2026-10-12): studded gold-rule panels, Cinzel headings.
	for panel: PanelContainer in [_mission_list_panel, _right_panel]:
		var box: StyleBoxTexture = ShellChromeStyle.skin_panel()
		box.set_content_margin_all(16.0)
		panel.add_theme_stylebox_override("panel", box)

	_header_label.theme_type_variation = &"TitleLabel"
	_mission_title_label.theme_type_variation = &"HeaderLabel"
	for label: Label in [_browse_hint, _objective_label, _launch_recap_label]:
		label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	for header: Label in [_difficulty_header, _modifier_header]:
		header.theme_type_variation = &"HeaderLabel"

	# The details sit straight on the panel; the theme's inset scroll frame
	# would draw a second border inside it.
	_config_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	_back_button.custom_minimum_size = Vector2(0, 40)
	_back_button.add_theme_stylebox_override("normal", _padded_outline_stylebox())

	# Primary action: the same Sanctum Amber launch styling the Sanctuary's
	# own Launch Mission button uses; disabled (dimmed) until a mission is
	# chosen so it never reads as live-but-inert while browsing.
	var launch_box: StyleBoxTexture = ShellChromeStyle.skin_button(&"active")
	launch_box.content_margin_left = 24
	launch_box.content_margin_right = 24
	_launch_button.add_theme_stylebox_override("normal", launch_box)
	_launch_button.add_theme_stylebox_override("hover", launch_box)
	_launch_button.add_theme_stylebox_override("pressed", ShellChromeStyle.skin_button(&"pressed"))
	_launch_button.add_theme_stylebox_override("disabled", ShellChromeStyle.skin_button(&"disabled"))
	_launch_button.add_theme_stylebox_override("focus", ShellChromeStyle.skin_focus())


func _exit_tree() -> void:
	# Idempotent against mission_scene.gd's own _on_mission_launched() already
	# having called disconnect_own_subscriptions() this instance's lifetime
	# (Godot errors on disconnecting an already-disconnected signal) --
	# mirrors sanctuary_ui.gd's own _departing-guarded _exit_tree() pattern.
	if not GEventBus.mission_selected.is_connected(_on_mission_selected):
		return
	disconnect_own_subscriptions()


## Idempotent: mission_scene.gd calls this from every mission_launched, and a Retry re-emits
## mission_launched, so the second call must not error on already-disconnected signals.
func disconnect_own_subscriptions() -> void:
	if GEventBus.mission_selected.is_connected(_on_mission_selected):
		GEventBus.mission_selected.disconnect(_on_mission_selected)
	if GEventBus.run_modifier_selected.is_connected(_on_run_modifier_selected):
		GEventBus.run_modifier_selected.disconnect(_on_run_modifier_selected)


func _on_mission_selected(_mission_id: String) -> void:
	_disarm_launch()
	_refresh_config_panel()


func _on_run_modifier_selected(_modifier_id: String, _modifier_value: float) -> void:
	_disarm_launch()
	_refresh_modifier_button_labels()
	# A manual modifier change ends the daily selection (MissionSelect clears
	# it); refresh so the daily card and title stop claiming it.
	if mission_select.state == MissionSelect.State.CONFIGURING:
		_refresh_config_panel()


# ---------------------------------------------------------------------------
# Mission list (primary/left region, always visible)
# ---------------------------------------------------------------------------

## The daily strip, then the campaign map with one stop per mission in campaign
## order. entry.icon == null gives a stop without art, not an error -- matches
## MissionEntry.icon's own doc comment.
func _rebuild_mission_list() -> void:
	for child: Node in _mission_list.get_children():
		child.queue_free()
	_mission_buttons.clear()
	_daily_button = _create_daily_button()
	_mission_list.add_child(_daily_button)
	_campaign_map = CampaignMap.new()
	_campaign_map.name = "CampaignMap"
	_campaign_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mission_list.add_child(_campaign_map)

	var entries: Dictionary[String, MissionEntry] = GGameDataRegistry.get_all_mission_entries()
	var mission_ids: Array = entries.keys()
	# Campaign order first (MissionEntry.campaign_order, 0 = unordered sorts last), then id.
	mission_ids.sort_custom(func(a: String, b: String) -> bool:
		var oa: int = entries[a].campaign_order if entries[a].campaign_order > 0 else 1 << 30
		var ob: int = entries[b].campaign_order if entries[b].campaign_order > 0 else 1 << 30
		return oa < ob if oa != ob else a < b)

	var cleared: int = 0
	var stars: int = 0
	for mission_id: String in mission_ids:
		var entry: MissionEntry = entries[mission_id]
		var stop: CampaignStop = _create_mission_stop(entry)
		var highest: int = mission_select.get_highest_completed_tier(mission_id)
		_campaign_map.add_stop(stop, entry.map_position, not stop.disabled, highest > 0)
		_mission_buttons[mission_id] = stop
		cleared += 1 if highest > 0 else 0
		var best: int = 0
		for tier: int in range(1, highest + 1):
			best = maxi(best, mission_select.get_best_stars(mission_id, tier))
		stars += best
	_progress_label.text = tr("MISSION_SELECT_PROGRESS") % [cleared, mission_ids.size(), stars, mission_ids.size() * MissionRating.MAX_STARS]
	_campaign_map.arrive()


## How far the campaign has come, at the right end of the title line.
func _build_progress_label() -> void:
	_progress_label = Label.new()
	_progress_label.name = "ProgressLabel"
	_progress_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	_progress_label.add_theme_font_size_override("font_size", 18)
	_progress_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_header_label.add_child(_progress_label)
	_progress_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)


## Test/live-check accessor.
func get_progress_label() -> Label:
	return _progress_label


## Test/live-check accessor.
func get_campaign_map() -> CampaignMap:
	return _campaign_map


## Daily Challenge card (design/quick-specs/daily-challenge-2026-11-04.md):
## a strip above the campaign map.
## Shows today's rolled map and tier, the first-clear reward (or that today
## is already cleared) and the streak. Pressing it selects the daily setup.
func _create_daily_button() -> Button:
	var button := Button.new()
	button.name = "DailyChallenge"
	button.focus_mode = Control.FOCUS_ALL
	button.toggle_mode = true
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", DAILY_FONT_SIZE)
	button.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	button.add_theme_color_override("font_pressed_color", ShellChromeStyle.UI_PARCHMENT)
	button.add_theme_color_override("font_hover_pressed_color", ShellChromeStyle.UI_PARCHMENT)
	var selected_box: StyleBox = _daily_stylebox(true)
	button.add_theme_stylebox_override("normal", _daily_stylebox(false))
	button.add_theme_stylebox_override("hover", ShellChromeStyle.skin_button(&"hover"))
	button.add_theme_stylebox_override("pressed", selected_box)
	button.add_theme_stylebox_override("hover_pressed", selected_box)
	button.add_theme_stylebox_override("focus", ShellChromeStyle.skin_focus())
	button.pressed.connect(_on_daily_pressed)
	_wire_focus_ring(button)
	var setup: Dictionary = mission_select.get_daily_setup()
	var mission_id: String = setup["mission_id"]
	button.disabled = mission_id.is_empty()
	button.text = _daily_card_text(setup)
	return button


func _daily_card_text(setup: Dictionary) -> String:
	var mission_id: String = setup["mission_id"]
	if mission_id.is_empty():
		return tr("MISSION_SELECT_DAILY_TITLE")
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	var map_name: String = entry.display_name if entry != null else mission_id
	var title: String = "%s:  %s" % [tr("MISSION_SELECT_DAILY_TITLE"),
			tr("MISSION_SELECT_DAILY_INFO") % [map_name, _tier_display_name(setup["tier"])]]
	var parts := PackedStringArray()
	var names := PackedStringArray()
	for twist: StringName in setup["twists"]:
		names.append(tr(RunTwists.name_key(twist)))
	parts.append(" + ".join(names))
	var streak: int = mission_select.get_daily_streak()
	if mission_select.has_cleared_daily(setup["date"]):
		parts.append(tr("MISSION_SELECT_DAILY_CLEARED"))
	else:
		var next: int = DailyChallenge.next_streak(setup["date"], mission_select.get_daily_last_cleared(), streak)
		parts.append(tr("MISSION_SELECT_DAILY_REWARD") % DailyChallenge.clear_shards(next))
	if streak > 0:
		parts.append(tr("MISSION_SELECT_DAILY_STREAK") % streak)
	return "%s\n%s" % [title, "  ·  ".join(parts)]


func _on_daily_pressed() -> void:
	mission_select.select_daily()
	_refresh_config_panel()


## The run's rules under the objective: what the tier adds, then the daily's twists, or the map's own
## rules on Hard and above (design/quick-specs/difficulty-rules-2026-12-26.md).
func _build_twists_label() -> void:
	_twists_label = Label.new()
	_twists_label.name = "DailyTwists"
	_twists_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_twists_label.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	_config_body.add_child(_twists_label)
	_config_body.move_child(_twists_label, _difficulty_header.get_index())


## What a difficulty does: its health and reward factors, and its rules.
func _tier_lines(tier: int, rules: Array[StringName]) -> PackedStringArray:
	var lines := PackedStringArray()
	if tier > 1:
		lines.append(tr("MISSION_SELECT_TIER_EFFECT") % [
				String.num(MonsterManager.tier_hp_multiplier(tier), 2),
				String.num(DifficultyRewards.multiplier_for_tier(tier), 2)])
	for twist: StringName in rules:
		lines.append(tr("RUN_TWIST_LINE") % [tr(RunTwists.name_key(twist)), tr(RunTwists.desc_key(twist))])
	return lines


func _refresh_twists_label() -> void:
	var lines: PackedStringArray = _tier_lines(mission_select.difficulty_tier, mission_select.get_run_rules())
	_twists_label.text = "\n".join(lines)
	_twists_label.visible = not lines.is_empty()


## The map's own danger or rubble under the objective (map-hazards and
## rubble-piles specs 2026-12-25).
func _build_hazard_label() -> void:
	_hazard_label = Label.new()
	_hazard_label.name = "MapHazard"
	_hazard_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hazard_label.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	_config_body.add_child(_hazard_label)
	_config_body.move_child(_hazard_label, _difficulty_header.get_index())


func _refresh_hazard_label(entry: MissionEntry) -> void:
	var lines: PackedStringArray = []
	if entry != null and entry.hazard != &"":
		lines.append(tr(MissionEntry.hazard_key(entry.hazard)))
	if entry != null and entry.rubble_piles > 0:
		lines.append(tr("MISSION_RUBBLE_PILES"))
	if entry != null and entry.lane_fork and not mission_select.is_two_gates_selected():
		lines.append(tr("MISSION_LANE_FORK"))
	_hazard_label.visible = not lines.is_empty()
	_hazard_label.text = "\n".join(lines)


## Test/live-check accessor.
func get_hazard_label() -> Label:
	return _hazard_label


## Test/live-check accessor.
func get_twists_label() -> Label:
	return _twists_label


## Test/live-check accessor.
func get_daily_button() -> Button:
	return _daily_button


func _create_mission_stop(entry: MissionEntry) -> CampaignStop:
	var stop := CampaignStop.new()
	stop.name = "Mission_%s" % entry.mission_id
	stop.text = _mission_entry_text(entry)
	# Ascension reward (2026-11-03): bronze/silver/gold rim at best rank 5/10/15.
	var rim: int = AscensionRewards.rim_level(DifficultyRewards.ascension_rank(mission_select.get_highest_completed_tier(entry.mission_id)))
	stop.set_medallion(MedallionRim.apply(entry.icon, rim))
	stop.set_meta(&"rim_level", rim)
	stop.pressed.connect(_on_mission_pressed.bind(entry.mission_id))
	_wire_focus_ring(stop)
	# Campaign lock (2026-11-03): a locked map stays visible (so the road ahead
	# reads) but cannot be picked; its tooltip says which map opens it.
	var prerequisite: String = mission_select.get_unlock_prerequisite(entry.mission_id)
	if prerequisite.is_empty():
		if mission_select.get_highest_completed_tier(entry.mission_id) > 0:
			stop.add_child(_create_card_stars(entry.mission_id))
		return stop
	var prerequisite_entry: MissionEntry = GGameDataRegistry.get_mission_entry(prerequisite)
	stop.disabled = true
	stop.tooltip_text = tr("MISSION_SELECT_LOCKED") % (prerequisite_entry.display_name if prerequisite_entry != null else prerequisite)
	stop.add_lock()
	return stop


## Stars stacked beside the medallion, for the difficulty the stop's status line
## names (the highest one cleared).
func _create_card_stars(mission_id: String) -> StarRow:
	var row: StarRow = StarRow.create(CARD_STAR_SIZE_PX, true)
	row.stars = mission_select.get_best_stars(mission_id, mission_select.get_highest_completed_tier(mission_id))
	row.position = CampaignStop.MEDALLION_CENTER + Vector2(CampaignStop.MEDALLION_PX * 0.5 + 5.0, -row.get_combined_minimum_size().y * 0.5)
	return row


## Selected stop lit and ringed; the rest step back so the choice reads at a
## glance. Nothing dims while just browsing.
func _refresh_selection_visuals(current_id: String) -> void:
	for mission_id: String in _mission_buttons:
		var stop: CampaignStop = _mission_buttons[mission_id]
		stop.selected = mission_id == current_id
		var target: Color = Color.WHITE if (stop.selected or current_id.is_empty()) else UNSELECTED_CARD_TINT
		if ReduceMotion.enabled() or not stop.is_inside_tree():
			stop.modulate = target
		else:
			stop.create_tween().tween_property(stop, "modulate", target, ShellChromeStyle.MOTION_SETTLE_SEC)


## Outlined chrome button with side padding so left-aligned text doesn't sit
## on the border.
static func _padded_outline_stylebox() -> StyleBox:
	return ShellChromeStyle.skin_button(&"normal")


## Selected = warm amber fill with a lit gold rule, idle = navy with a bronze
## rule -- a fill change, not colour of a line alone (filled-vs-outline
## convention). HD-2D skin frames since 2026-10-12.
static func _daily_stylebox(selected: bool) -> StyleBox:
	var box: StyleBoxTexture = ShellChromeStyle.skin_button(&"hover" if selected else &"normal")
	box.set_content_margin_all(10.0)
	return box


## Card text: the map name, then one status line -- "Not yet cleared",
## "Cleared: <highest tier>" (e.g. "Cleared: Ascension 2") or "Locked". Amended 2026-11-03: per-tier best times used to sit here and
## wrapped a fully cleared card to five lines under the medallion; they now
## show in the config panel for the selected difficulty (_best_time_label).
func _mission_entry_text(entry: MissionEntry) -> String:
	if not mission_select.is_mission_unlocked(entry.mission_id):
		var before: MissionEntry = GGameDataRegistry.get_mission_entry(mission_select.get_unlock_prerequisite(entry.mission_id))
		# Only the next closed map says what opens it; further ones would repeat the road.
		if before != null and mission_select.is_mission_unlocked(before.mission_id):
			return "%s\n%s" % [entry.display_name, tr("MISSION_SELECT_LOCKED_WIN") % before.display_name]
		return "%s\n%s" % [entry.display_name, tr("MISSION_SELECT_LOCKED_SHORT")]
	var highest: int = mission_select.get_highest_completed_tier(entry.mission_id)
	# Non-breaking spaces inside the tier name: the narrow card wrapped
	# "Cleared: Ascension 2" with the "2" alone on its own line (live check).
	var tier_name: String = _tier_display_name(highest).replace(" ", " ")
	var status: String = tr("MISSION_SELECT_CLEARED") % tier_name if highest > 0 else tr("MISSION_SELECT_NOT_CLEARED")
	return "%s\n%s" % [entry.display_name, status]


## Seconds as m:ss (200.0 -> "3:20"); best times are minutes long, so tenths
## of a second were noise.
static func format_best_time(seconds: float) -> String:
	var total: int = maxi(0, roundi(seconds))
	return "%d:%02d" % [total / 60, total % 60]


## Under the difficulty row: the selected map's best time on the selected
## difficulty, or that it has not been cleared there yet.
func _refresh_best_time_label() -> void:
	var tier: int = mission_select.difficulty_tier
	var record: MissionCompletionRecord = mission_select.get_completion_record(mission_select.get_current_mission_id(), tier)
	if record != null and record.completed:
		_best_time_label.text = tr("MISSION_SELECT_BEST_TIME") % [_tier_display_name(tier), format_best_time(record.best_time_seconds)]
	else:
		_best_time_label.text = tr("MISSION_SELECT_BEST_TIME_NONE") % _tier_display_name(tier)


## Built in code beside the tier row (same pattern as the intel section).
func _build_best_time_label() -> void:
	_best_time_label = Label.new()
	_best_time_label.name = "BestTimeLabel"
	_best_time_label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.8))
	_config_body.add_child(_best_time_label)
	_config_body.move_child(_best_time_label, _tier_row.get_index() + 1)


## Under the best time: the selected difficulty's stars and how to earn them.
func _build_star_line() -> void:
	var line := HBoxContainer.new()
	line.name = "StarLine"
	line.add_theme_constant_override("separation", 12)
	_star_row = StarRow.create(CONFIG_STAR_SIZE_PX)
	line.add_child(_star_row)
	_star_rule_label = Label.new()
	_star_rule_label.name = "StarRuleLabel"
	_star_rule_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_star_rule_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_star_rule_label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.8))
	_star_rule_label.text = tr("MISSION_SELECT_STARS_RULE") % mission_select.get_rating().two_star_max_leaks
	line.add_child(_star_rule_label)
	_config_body.add_child(line)
	_config_body.move_child(line, _best_time_label.get_index() + 1)


func _build_bonus_label() -> void:
	_bonus_label = Label.new()
	_bonus_label.name = "BonusObjectiveLabel"
	_bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bonus_label.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	_config_body.add_child(_bonus_label)
	_config_body.move_child(_bonus_label, _star_row.get_parent().get_index() + 1)


## Endless has no victory, so it has no bonus objective either.
func _refresh_bonus_label() -> void:
	var mission_id: String = mission_select.get_current_mission_id()
	var numbers: MissionObjectivesResource = mission_select.get_objective_numbers()
	var kind: StringName = mission_select.get_objective(mission_id)
	_bonus_label.visible = not mission_select.is_endless_selected() and not kind.is_empty()
	_bonus_label.text = tr("MISSION_SELECT_OBJECTIVE") % [
			MissionObjectives.describe(kind, numbers.target_for(kind)), numbers.reward_for(mission_select.difficulty_tier)]
	if mission_select.get_objectives_met(mission_id) > 0:
		_bonus_label.text += "\n" + tr("MISSION_SELECT_OBJECTIVE_COUNT") % mission_select.get_objectives_met(mission_id)


## Test/live-check accessor.
func get_bonus_label() -> Label:
	return _bonus_label


## Endless has no victory, so it can't be rated.
func _refresh_star_line() -> void:
	(_star_row.get_parent() as Control).visible = not mission_select.is_endless_selected()
	_star_row.stars = mission_select.get_best_stars(mission_select.get_current_mission_id(), mission_select.difficulty_tier)


## Test/live-check accessor.
func get_star_row() -> StarRow:
	return _star_row


## Test/live-check accessor.
func get_best_time_label() -> Label:
	return _best_time_label


func _on_mission_pressed(mission_id: String) -> void:
	mission_select.select_mission(mission_id)
	_config_scroll.scroll_vertical = 0  # each mission's details start at the top


# ---------------------------------------------------------------------------
# Difficulty + modifiers panel (right region) — empty until a mission is
# selected, per the GDD's own progressive-disclosure requirement
# ---------------------------------------------------------------------------

func _refresh_config_panel() -> void:
	var configuring: bool = mission_select.state == MissionSelect.State.CONFIGURING
	_config_panel.visible = configuring
	_browse_hint.visible = not configuring
	_launch_button.disabled = not configuring
	var current_id: String = mission_select.get_current_mission_id() if configuring else ""
	var daily: bool = configuring and mission_select.is_daily_selected()
	for mission_id: String in _mission_buttons:
		_mission_buttons[mission_id].set_pressed_no_signal(mission_id == current_id and not daily)
	if _daily_button != null:
		_daily_button.set_pressed_no_signal(daily)
	_refresh_selection_visuals("" if daily else current_id)
	if not configuring:
		return
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(current_id)
	_mission_title_label.text = entry.display_name if entry != null else current_id
	if daily:
		_mission_title_label.text = tr("MISSION_SELECT_DAILY_TAG") % _mission_title_label.text
	_refresh_objective_label()
	_refresh_twists_label()
	_refresh_hazard_label(entry)
	_refresh_finds_label(entry)
	_refresh_intel(entry)
	_refresh_tier_button_labels()
	_refresh_modifier_button_labels()
	_refresh_endless_button()
	_refresh_night_button()
	_refresh_escort_button()
	_refresh_two_gates_button()


## TD-mission-001: MissionResource.objective_text had no display path
## anywhere in the project despite the loader/schema being fully built and
## tested — this closes that gap. Falls back to an empty string (label
## renders blank, not an error) for a mission_id with no authored
## MissionResource, matching get_mission_resource()'s own documented
## does-not-abort-at-boot policy for missing/invalid content.
func _refresh_objective_label() -> void:
	var mission_id: StringName = StringName(mission_select.get_current_mission_id())
	var resource: MissionResource = GGameDataRegistry.get_mission_resource(mission_id)
	_objective_label.text = resource.objective_text if resource != null else ""


# ---------------------------------------------------------------------------
# World backdrop + mission intel (2026-10-25 AAA UI pass)
# ---------------------------------------------------------------------------

const UNSELECTED_CARD_TINT: Color = Color(0.68, 0.68, 0.74)
const WORLD_BACKDROP_TINT: Color = Color(0.32, 0.34, 0.42)
const INTEL_ICON_SIZE: Vector2 = Vector2(36, 36)
## A 3D roster figure (UnitViewport3D) needs more room than a sprite to read.
const INTEL_FIGURE_SIZE: Vector2 = Vector2(60, 60)
## Walk-in-place speed of the roster figures, in mission px per second.
const INTEL_MARCH_SPEED_PX: float = 30.0
const WORLD_BACKDROP_TEXTURE: Texture2D = preload("res://assets/art/main_menu/background.png")
const BOSS_TIER: int = 2  ## MonsterResource.tier: 0=STANDARD 1=ELITE 2=BOSS

var _intel_waves_label: Label
var _finds_label: Label
var _intel_roster: HFlowContainer


## The world painting, dimmed, behind the panels: the screen reads as a war
## table over the land the missions take place in, not a form on flat navy.
## Sits just above _background, whose UI_CHROME color stays as the fallback.
func _build_world_backdrop() -> void:
	var art := TextureRect.new()
	art.name = "WorldBackdrop"
	art.texture = WORLD_BACKDROP_TEXTURE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = WORLD_BACKDROP_TINT
	add_child(art)
	move_child(art, _background.get_index() + 1)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## "Enemy Forces" section under the objective: wave count, then one sprite per
## monster type the mission's waves field (bosses framed in warning orange).
func _build_intel_section() -> void:
	_finds_label = Label.new()
	_finds_label.name = "MapFinds"
	_finds_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_finds_label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.8))
	_config_body.add_child(_finds_label)
	_config_body.move_child(_finds_label, _difficulty_header.get_index())
	var header := Label.new()
	header.name = "IntelHeader"
	header.text = tr("MISSION_SELECT_INTEL_HEADER")
	header.theme_type_variation = &"HeaderLabel"
	_config_body.add_child(header)
	_config_body.move_child(header, _difficulty_header.get_index())

	_intel_waves_label = Label.new()
	_intel_waves_label.name = "IntelWaves"
	_intel_waves_label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.8))
	_config_body.add_child(_intel_waves_label)
	_config_body.move_child(_intel_waves_label, _difficulty_header.get_index())

	_intel_roster = HFlowContainer.new()  # wraps a long roster instead of widening the column
	_intel_roster.name = "IntelRoster"
	_intel_roster.add_theme_constant_override("h_separation", 6)
	_intel_roster.add_theme_constant_override("v_separation", 6)
	_config_body.add_child(_intel_roster)
	_config_body.move_child(_intel_roster, _difficulty_header.get_index())


## What the map still holds or asks for: story pages, its boss's notice and blueprint, the
## creature coming along, and the rules harder runs add.
func _refresh_finds_label(entry: MissionEntry) -> void:
	_finds_label.text = "\n".join(map_finds(entry)) if entry != null else ""
	_finds_label.visible = not _finds_label.text.is_empty()


func map_finds(entry: MissionEntry) -> PackedStringArray:
	var lines: PackedStringArray = []
	var boss: StringName = BossTrophies.new(GAchievements, mission_select).boss_of(entry.mission_id)
	for slot: int in BountyBoard.SLOT_COUNT:
		var bounty: BountyResource = GBountyBoard.get_bounty(slot)
		if bounty != null and bounty.group == BountyResource.Group.WANTED and bounty.monster_ids.has(boss) and not GBountyBoard.is_done(slot):
			lines.append(tr("MISSION_SELECT_WANTED") % GGameDataRegistry.get_monster_resource(boss).display_name)
	var blueprint: TowerBlueprintData = BossBlueprints.held_by(boss)
	if blueprint != null and not BossBlueprints.is_owned(blueprint, GAchievements, mission_select):
		lines.append(tr("MISSION_SELECT_BLUEPRINT"))
	var found: int = 0
	var missing: PackedStringArray = []
	for page: MapLore.Page in [MapLore.Page.PLACE, MapLore.Page.BOSS, MapLore.Page.LOG]:
		if GEncyclopedia.is_discovered(MapLore.CATEGORY, MapLore.page_id(entry.mission_id, page)):
			found += 1
		else:
			missing.append(MapLore.how(entry, page))
	if entry.campaign_order > 0 and not missing.is_empty():
		lines.append(tr("MISSION_SELECT_STORIES") % [found, found + missing.size(), missing[0]])
	var companion: CreatureInstance = GMenagerie.get_companion()
	if companion != null:
		lines.append(tr("MISSION_SELECT_COMPANION") % String(companion.species).capitalize())
	return lines


func _refresh_intel(entry: MissionEntry) -> void:
	for child: Node in _intel_roster.get_children():
		child.free()
	if entry == null:
		_intel_waves_label.text = ""
		return
	_intel_waves_label.text = tr("MISSION_SELECT_INTEL_ENDLESS") if mission_select.is_endless_selected() \
			else tr("MISSION_SELECT_INTEL_WAVES") % (entry.base_wave_count
			+ int(mission_select.get_run_modifier_value(RunModifiers.EXTEND_WAVES)))
	for monster_id: StringName in mission_monster_ids(entry):
		var resource: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
		if resource == null:
			continue
		_intel_roster.add_child(_intel_icon(monster_id, resource))
	if mission_select.is_endless_selected():
		var visitors := Label.new()
		visitors.name = "Visitors"
		visitors.text = tr("MISSION_SELECT_VISITORS")
		visitors.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_intel_roster.add_child(visitors)


## Monster ids across every wave of `entry`, in first-appearance order. Empty
## when the wave config is missing (the section then shows just the count).
static func mission_monster_ids(entry: MissionEntry) -> Array[StringName]:
	var ids: Array[StringName] = []
	if entry.wave_config_path.is_empty() or not ResourceLoader.exists(entry.wave_config_path):
		return ids
	var config: WaveConfig = load(entry.wave_config_path) as WaveConfig
	if config == null:
		return ids
	for wave: WaveScript in config.wave_scripts:
		if wave == null:
			continue
		for spawn: WaveSpawnEntry in wave.entries:
			if spawn != null and spawn.monster_id != &"" and not ids.has(spawn.monster_id):
				ids.append(spawn.monster_id)
	return ids


func _intel_icon(monster_id: StringName, resource: MonsterResource) -> Control:
	var slot := PanelContainer.new()
	slot.tooltip_text = resource.display_name
	var box: StyleBoxTexture = ShellChromeStyle.skin_inset()
	box.set_content_margin_all(3)
	if resource.tier == BOSS_TIER:
		box.modulate_color = ShellChromeStyle.UI_WARNING_ORANGE
	slot.add_theme_stylebox_override("panel", box)
	var texture: Texture2D = MonsterInstance.MONSTER_TEXTURES.get(monster_id)
	if UnitModel3D.has_model(monster_id):
		slot.add_child(_intel_figure(monster_id, resource.is_flying()))
	elif texture != null:
		var icon := TextureRect.new()
		icon.texture = texture
		icon.custom_minimum_size = INTEL_ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
	else:
		var label := Label.new()
		label.text = resource.display_name
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(label)
	return slot


## The monster's rigged 3D model marching in place (ADR-0045 creatures
## amendment), as in the mission itself. Flyers are seen from higher up so
## their spread wings read instead of showing edge-on.
func _intel_figure(monster_id: StringName, flying: bool = false) -> SubViewportContainer:
	return UnitViewport3D.make_marching_figure(monster_id, INTEL_FIGURE_SIZE, INTEL_MARCH_SPEED_PX, flying)


func _create_tier_button(tier: int) -> Button:
	var button := Button.new()
	button.name = "Tier_%d" % tier
	button.focus_mode = Control.FOCUS_ALL
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # 3 equal-width buttons, never clipped
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_stylebox_override("focus", ShellChromeStyle.skin_focus())
	button.pressed.connect(_on_tier_pressed.bind(tier))
	_wire_focus_ring(button)
	_tier_row.add_child(button)
	return button


## Selected tier = filled the accent colour, others outlined (filled-vs-outline,
## never color-only). Replaces the old "Normal (selected)" text tag, which
## pushed the tier row wider than the column and clipped it.
func _refresh_tier_button_labels() -> void:
	var highest_open: int = mission_select.get_highest_unlocked_tier(mission_select.get_current_mission_id())
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_select.get_current_mission_id())
	for tier: int in _tier_buttons.keys():
		var button: Button = _tier_buttons[tier]
		var selected: bool = mission_select.difficulty_tier == tier
		var unlocked: bool = tier <= highest_open
		button.disabled = not unlocked
		button.tooltip_text = "\n".join(_tier_lines(tier, entry.difficulty_rules(tier))) if entry != null else ""
		button.text = _tier_display_name(tier) if unlocked else tr("MISSION_SELECT_TIER_LOCKED") % _tier_display_name(tier)
		var box: StyleBox = ShellChromeStyle.skin_button_for(selected)
		button.add_theme_stylebox_override("normal", box)
		button.add_theme_stylebox_override("hover", box)
	_refresh_ascension_button(highest_open)
	_refresh_best_time_label()
	_refresh_star_line()
	_refresh_bonus_label()


func _create_ascension_button() -> Button:
	var button := Button.new()
	button.name = "Tier_Ascension"
	button.focus_mode = Control.FOCUS_ALL
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_stylebox_override("focus", ShellChromeStyle.skin_focus())
	button.pressed.connect(_on_ascension_pressed)
	button.visible = false
	_wire_focus_ring(button)
	_tier_row.add_child(button)
	return button


## Shown once Brutal is cleared on the selected map. Reads the selected rank,
## or the highest open one while a lower tier is selected.
func _refresh_ascension_button(highest_open: int) -> void:
	_ascension_button.visible = DifficultyRewards.ascension_rank(highest_open) > 0
	if not _ascension_button.visible:
		return
	var selected: bool = mission_select.difficulty_tier > DifficultyRewards.BRUTAL_TIER
	_ascension_button.text = _tier_display_name(mission_select.difficulty_tier if selected else highest_open)
	var box: StyleBox = ShellChromeStyle.skin_button_for(selected)
	_ascension_button.add_theme_stylebox_override("normal", box)
	_ascension_button.add_theme_stylebox_override("hover", box)


## First press picks the highest open rank (the usual goal); further presses
## step up through the open ranks and wrap to rank 1.
func _on_ascension_pressed() -> void:
	var highest_open: int = mission_select.get_highest_unlocked_tier(mission_select.get_current_mission_id())
	var first_rank_tier: int = DifficultyRewards.BRUTAL_TIER + 1
	if highest_open < first_rank_tier:
		return
	var current: int = mission_select.difficulty_tier
	var next: int = highest_open
	if current >= first_rank_tier:
		next = current + 1 if current < highest_open else first_rank_tier
	_on_tier_pressed(next)


func _tier_display_name(tier: int) -> String:
	match tier:
		1: return tr("MISSION_SELECT_TIER_NORMAL")
		2: return tr("MISSION_SELECT_TIER_HARD")
		3: return tr("MISSION_SELECT_TIER_BRUTAL")
	if tier > DifficultyRewards.BRUTAL_TIER:
		return tr("MISSION_SELECT_TIER_ASCENSION") % DifficultyRewards.ascension_rank(tier)
	return tr("MISSION_SELECT_TIER_GENERIC") % tier


func _on_tier_pressed(tier: int) -> void:
	if not mission_select.is_tier_unlocked(mission_select.get_current_mission_id(), tier):
		return
	mission_select.set_difficulty_tier(tier)
	_disarm_launch()
	_refresh_config_panel()  # the tier also decides whether Endless is open


## Rule 5: a 3-position stepper (off/low/high), not a slider — implemented
## as one button that cycles through RUN_MODIFIER_STEPS on each press.
func _create_modifier_button(modifier_id: StringName) -> Button:
	var button := Button.new()
	button.name = "Modifier_%s" % String(modifier_id)
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_stylebox_override("normal", _padded_outline_stylebox())
	button.add_theme_stylebox_override("focus", ShellChromeStyle.skin_focus())
	button.pressed.connect(_on_modifier_pressed.bind(modifier_id))
	_wire_focus_ring(button)
	_modifier_row.add_child(button)
	return button


func _refresh_modifier_button_labels() -> void:
	for modifier_id: StringName in _modifier_buttons.keys():
		var button: Button = _modifier_buttons[modifier_id]
		var current_value: float = mission_select.get_run_modifier_value(modifier_id)
		var steps: Array = RUN_MODIFIER_STEPS[modifier_id]
		var step_index: int = steps.find(current_value)
		if step_index == -1:
			step_index = 0
		button.text = "%s: %s" % [_modifier_display_name(modifier_id), _modifier_effect(modifier_id, current_value)]


## What a stepper position does, in the player's words.
func _modifier_effect(modifier_id: StringName, value: float) -> String:
	if value == 0.0:
		return tr("MISSION_SELECT_STEP_OFF")
	if modifier_id == RunModifiers.EXTEND_WAVES:
		return "+%d" % int(value)
	return tr("RUN_MODIFIER_GROWTH_EFFECT") % roundi(value * 100.0)


func _modifier_display_name(modifier_id: StringName) -> String:
	if modifier_id == RunModifiers.EXTEND_WAVES:
		return tr("RUN_MODIFIER_EXTEND_WAVES")
	return tr("RUN_MODIFIER_DIFFICULTY_GROWTH_BOOST")


func _on_modifier_pressed(modifier_id: StringName) -> void:
	var steps: Array = RUN_MODIFIER_STEPS[modifier_id]
	var current_value: float = mission_select.get_run_modifier_value(modifier_id)
	var step_index: int = steps.find(current_value)
	if step_index == -1:
		step_index = 0
	var next_index: int = (step_index + 1) % steps.size()
	mission_select.set_run_modifier(modifier_id, steps[next_index])


## An on/off launch option under the run modifiers (Endless, Night, Escort).
func _create_launch_toggle(node_name: String, tooltip: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_stylebox_override("focus", ShellChromeStyle.skin_focus())
	button.tooltip_text = tooltip
	button.pressed.connect(on_pressed)
	_wire_focus_ring(button)
	_modifier_row.add_child(button)
	return button


## "Endless: Off / On", with the best run on this map and difficulty once there
## is one; locked until that difficulty is cleared.
func _refresh_endless_button() -> void:
	var mission_id: String = mission_select.get_current_mission_id()
	var tier: int = mission_select.difficulty_tier
	var on: bool = mission_select.is_endless_selected()
	_endless_button.disabled = not mission_select.is_endless_unlocked(mission_id, tier)
	if _endless_button.disabled:
		_endless_button.text = tr("MISSION_SELECT_ENDLESS_LOCKED") % _tier_display_name(tier)
	else:
		_endless_button.text = tr("MISSION_SELECT_ENDLESS_ON") if on else tr("MISSION_SELECT_ENDLESS_OFF")
		var best: int = mission_select.get_endless_best(mission_id, tier)
		if best > 0:
			_endless_button.text += tr("MISSION_SELECT_ENDLESS_BEST") % best
	_style_launch_toggle(_endless_button, on)


## " (won)" behind a mode already won on this map and difficulty.
func _won_mark(mode: StringName) -> String:
	var record: MissionCompletionRecord = mission_select.get_completion_record(mission_select.get_current_mission_id(), mission_select.difficulty_tier)
	return tr("MISSION_SELECT_MODE_WON") if record.won_modes.has(mode) else ""


## "Night: Off / On"; locked until that difficulty is cleared.
func _refresh_night_button() -> void:
	var tier: int = mission_select.difficulty_tier
	var on: bool = mission_select.is_night_selected()
	_night_button.disabled = not mission_select.is_night_unlocked(mission_select.get_current_mission_id(), tier)
	if _night_button.disabled:
		_night_button.text = tr("MISSION_SELECT_NIGHT_LOCKED") % _tier_display_name(tier)
	else:
		_night_button.text = (tr("MISSION_SELECT_NIGHT_ON") if on else tr("MISSION_SELECT_NIGHT_OFF")) + _won_mark(NightLights.MODIFIER_ID)
	_style_launch_toggle(_night_button, on)


## "Escort: Off / On"; locked until that difficulty is cleared.
func _refresh_escort_button() -> void:
	var tier: int = mission_select.difficulty_tier
	var on: bool = mission_select.is_escort_selected()
	_escort_button.disabled = not mission_select.is_escort_unlocked(mission_select.get_current_mission_id(), tier)
	if _escort_button.disabled:
		_escort_button.text = tr("MISSION_SELECT_ESCORT_LOCKED") % _tier_display_name(tier)
	else:
		_escort_button.text = (tr("MISSION_SELECT_ESCORT_ON") if on else tr("MISSION_SELECT_ESCORT_OFF")) + _won_mark(EscortCaravan.MODIFIER_ID)
	_style_launch_toggle(_escort_button, on)


## "Two Gates: Off / On"; locked until that difficulty is cleared.
func _refresh_two_gates_button() -> void:
	var tier: int = mission_select.difficulty_tier
	var on: bool = mission_select.is_two_gates_selected()
	_two_gates_button.disabled = not mission_select.is_two_gates_unlocked(mission_select.get_current_mission_id(), tier)
	if _two_gates_button.disabled:
		_two_gates_button.text = tr("MISSION_SELECT_TWO_GATES_LOCKED") % _tier_display_name(tier)
	else:
		_two_gates_button.text = (tr("MISSION_SELECT_TWO_GATES_ON") if on else tr("MISSION_SELECT_TWO_GATES_OFF")) + _won_mark(TwoGates.MODIFIER_ID)
	_style_launch_toggle(_two_gates_button, on)


func _style_launch_toggle(button: Button, on: bool) -> void:
	var box: StyleBox = ShellChromeStyle.skin_button_for(true) if on else _padded_outline_stylebox()
	box.content_margin_left = 12.0
	button.add_theme_stylebox_override("normal", box)
	button.add_theme_stylebox_override("hover", box)


func _on_night_pressed() -> void:
	mission_select.set_night(not mission_select.is_night_selected())
	_disarm_launch()
	_refresh_config_panel()


## Test/live-check accessor.
func get_night_button() -> Button:
	return _night_button


func _on_escort_pressed() -> void:
	mission_select.set_escort(not mission_select.is_escort_selected())
	_disarm_launch()
	_refresh_config_panel()


## Test/live-check accessor.
func get_escort_button() -> Button:
	return _escort_button


func _on_two_gates_pressed() -> void:
	mission_select.set_two_gates(not mission_select.is_two_gates_selected())
	_disarm_launch()
	_refresh_config_panel()


## Test/live-check accessor.
func get_two_gates_button() -> Button:
	return _two_gates_button


func _on_endless_pressed() -> void:
	mission_select.set_endless(not mission_select.is_endless_selected())
	_disarm_launch()
	_refresh_config_panel()


## Test/live-check accessor.
func get_endless_button() -> Button:
	return _endless_button


func _on_back_pressed() -> void:
	mission_select.back_out_to_browsing()
	_disarm_launch()
	_refresh_config_panel()


# ---------------------------------------------------------------------------
# Persistent launch bar — lightweight arm/confirm two-step (GDD: NOT a modal)
# ---------------------------------------------------------------------------

## GDD: pressing any other control while armed silently disarms it. All the
## handlers above (mission press, tier press, modifier press, back) already
## call this.
func _disarm_launch() -> void:
	_launch_armed = false
	_launch_recap_label.text = ""
	_launch_button.text = tr("MISSION_SELECT_LAUNCH")


func _on_launch_pressed() -> void:
	if not _launch_armed:
		if mission_select.state != MissionSelect.State.CONFIGURING:
			return  # disabled/no-op until both a mission and tier are selected
		_launch_armed = true
		_launch_recap_label.text = _build_recap_text()
		_launch_button.text = tr("MISSION_SELECT_CONFIRM_LAUNCH")
		return

	# Second press: commit.
	_launch_armed = false
	mission_select.confirm_launch()


func _build_recap_text() -> String:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_select.get_current_mission_id())
	var mission_name: String = entry.display_name if entry != null else mission_select.get_current_mission_id()
	var modifier_parts: Array[String] = []
	for modifier_id: StringName in RUN_MODIFIER_STEPS.keys():
		var value: float = mission_select.get_run_modifier_value(modifier_id)
		if value != 0.0:
			modifier_parts.append("%s: %s" % [_modifier_display_name(modifier_id), _modifier_effect(modifier_id, value)])
	if mission_select.is_endless_selected():
		modifier_parts.append(tr("MISSION_SELECT_ENDLESS"))
	if mission_select.is_night_selected():
		modifier_parts.append(tr("MISSION_SELECT_NIGHT"))
	if mission_select.is_escort_selected():
		modifier_parts.append(tr("MISSION_SELECT_ESCORT"))
	if mission_select.is_two_gates_selected():
		modifier_parts.append(tr("MISSION_SELECT_TWO_GATES"))
	var modifier_text: String = ", ".join(modifier_parts) if not modifier_parts.is_empty() else tr("MISSION_SELECT_MODIFIERS_NONE")
	return tr("MISSION_SELECT_RECAP") % [mission_name, _tier_display_name(mission_select.difficulty_tier), modifier_text]


func is_launch_armed() -> bool:
	return _launch_armed


# ---------------------------------------------------------------------------
# Focus ring (ADR-0011)
# ---------------------------------------------------------------------------

func _wire_focus_ring(button: Button) -> void:
	button.focus_entered.connect(_on_button_focus_changed.bind(button))
	button.focus_exited.connect(_on_button_focus_changed.bind(button))


func _on_button_focus_changed(_button: Button) -> void:
	pass  # focus-ring visual overlay omitted here -- no per-button ring node wired (see class doc comment on art scope); has_focus() itself still drives real keyboard/gamepad navigation correctly.


func _on_input_mode_changed(_mode: InputModeTracker.InputMode) -> void:
	pass


# ---------------------------------------------------------------------------
# Test/inspection accessors
# ---------------------------------------------------------------------------

func get_mission_button(mission_id: String) -> Button:
	return _mission_buttons.get(mission_id)


func get_tier_button(tier: int) -> Button:
	return _tier_buttons.get(tier)


func get_ascension_button() -> Button:
	return _ascension_button


func get_modifier_button(modifier_id: StringName) -> Button:
	return _modifier_buttons.get(modifier_id)


func get_background_color() -> Color:
	return _background.color


func get_launch_button() -> Button:
	return _launch_button


## Test/live-check accessor: the scroll holding the selected mission's details.
func get_config_scroll() -> ScrollContainer:
	return _config_scroll
