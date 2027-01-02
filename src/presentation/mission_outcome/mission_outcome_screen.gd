class_name MissionOutcomeScreen
extends CanvasLayer

## Victory / defeat overlay for a mission. Owns a MissionOutcomeStats fed by EventBus
## signals, shows after a short delay on the first terminal event of an attempt, and
## offers Retry (defeat only) and Return to Sanctuary. ADR-0001 Rule 6: every EventBus
## connection is removed in _exit_tree.
##
## The panel tells its story in order: banner, stars, the loot tile by tile, then
## the news line by line. The buttons work from the first moment, so nobody has to
## wait for it. Reduce Motion shows everything at once.

enum Mode { NONE, DEFEAT, VICTORY }

const OUTCOME_LAYER: int = 20
const DEFEAT_SHOW_DELAY_SECONDS: float = 1.5
const VICTORY_SHOW_DELAY_SECONDS: float = 0.5
const FADE_SECONDS: float = 0.25
const STAR_SIZE_PX: float = 50.0
## After the banner, the stars take this long before the loot starts.
const STARS_SECONDS: float = 0.75
const LINE_SECONDS: float = 0.3
## Long news comes faster, so all of it is there after this long.
const LONGEST_NEWS_SECONDS: float = 2.4
## More news than this is set smaller, so the buttons stay on a 720 px screen.
const ROOMY_LINES: int = 9
const SMALL_NEWS_FONT_PX: int = 14
const GROUP_NAME: StringName = &"mission_outcome_screen"
const PHASE_DEFEAT: String = "DEFEAT"
const PHASE_MISSION_COMPLETE: String = "MISSION_COMPLETE"

var _defeat_delay: float = DEFEAT_SHOW_DELAY_SECONDS
var _victory_delay: float = VICTORY_SHOW_DELAY_SECONDS
var _retry_action: Callable
var _sanctuary_action: Callable
## Whether Retry can actually relaunch (default: MissionSelect holds an armed retry).
var _retry_available: Callable

var _stats: MissionOutcomeStats = MissionOutcomeStats.new()
## Whatever had keyboard/gamepad focus right before the panel showed, so _hide() can hand it
## back — otherwise a hidden Retry/Sanctuary button simply drops focus and a keyboard/gamepad
## player is left with no focused control once the underlying scene (e.g. after a Retry) resumes.
var _focus_before_show: Control = null
var _mode: Mode = Mode.NONE
## True once a mission is running. The screen is a child of the mission scene and is freed
## with it, so it never ticks through non-mission scenes.
var _live: bool = false
var _terminal_seen: bool = false
## True after Retry is pressed until the relaunch resets state; ignores double presses.
var _retry_requested: bool = false
var _show_timer: SceneTreeTimer = null
var _show_callback: Callable
var _fade_tween: Tween = null
## Runs _pose_reveal() from 0 to the end of the story.
var _reveal_tween: Tween = null
var _loot_from: float = 0.0
var _lines_from: float = 0.0
var _line_seconds: float = LINE_SECONDS
var _banner: OutcomeBanner
var _backdrop: OutcomeBackdrop
var _loot_tray: LootTray
## Items that went into the bag this attempt: item id -> quantity.
var _loot: Dictionary[StringName, int] = {}

@onready var _root: Control = $Root
@onready var _title_label: Label = %TitleLabel
@onready var _waves_value: Label = %WavesValue
@onready var _slain_value: Label = %SlainValue
@onready var _breaches_value: Label = %BreachesValue
@onready var _time_value: Label = %TimeValue
@onready var _waves_name: Label = %WavesName
@onready var _slain_name: Label = %SlainName
@onready var _breaches_name: Label = %BreachesName
@onready var _time_name: Label = %TimeName
@onready var _retry_button: Button = %RetryButton
@onready var _sanctuary_button: Button = %SanctuaryButton

## Campaign unlocks (2026-11-03): "New map unlocked: X" / "Hard unlocked on X"
## lines for a victory, built in code above the buttons. Empty = hidden.
var _unlock_label: Label
var _unlock_lines: PackedStringArray = PackedStringArray()
## Star rating under the title (mission-stars spec 2026-12-26). 0 = this attempt
## has not been won and rated, and the row stays hidden.
var _star_row: StarRow
var _stars_earned: int = 0
## Sanctuary gold banked from this attempt's held mission gold (SanctuaryGold), shown on
## both victory and defeat.
var _gold_banked: int = 0
var _stars_before: int = 0
var _rating_improved: bool = false
var _statue_before: int = 0
## Items the full bag had no room for.
var _left_behind: int = 0
## The daily challenge's twists, empty in any other run.
var _twists: Array[StringName] = []
var _reveal_length: float = 0.0
## Sanctuary gold paid for the bonus objective (mission-objectives spec 2026-12-26).
var _objective_gold: int = 0
var _bounties_done: Array[StringName] = []
var _merchant_arrived: bool = false
## More medals than this are only counted, or the line outgrows the panel.
const MAX_NAMED_MEDALS: int = 2
## Achievement medals won this attempt, as shown.
var _medals_won: PackedStringArray = PackedStringArray()
## Towers whose blueprint a boss gave up this attempt, by name.
var _blueprints_won: PackedStringArray = PackedStringArray()
## Looks towers earned here, each as "<tower>: <look>".
var _skins_earned: PackedStringArray = PackedStringArray()
## Titles of the map stories this win found.
var _lore_found: PackedStringArray = PackedStringArray()
## Snapshot at mission_launched of what was open, so a recorded win can be
## diffed into what it newly opened.
var _open_maps_at_launch: PackedStringArray = PackedStringArray()
var _open_tier_at_launch: int = 0
## Ascension rewards (2026-11-03): best rank before this run, and the shards
## this win paid (AscensionRewards via ascension_shards_awarded).
var _ascension_rank_at_launch: int = 0
var _shards_awarded: int = 0
var _shards_first_clear: bool = false
var _launched_mission_id: String = ""
## Endless mode: whether this attempt is endless, and the best before
## it started.
var _endless: bool = false
var _caravan_lost: bool = false
## The gate that fell in a two-gate mission, or TwoGates.NO_GATE.
var _lost_gate: Vector2i = TwoGates.NO_GATE
var _endless_best_before: int = 0


## Title translation key for a mode ("" for NONE).
static func title_key(mode: Mode) -> String:
	match mode:
		Mode.DEFEAT:
			return "OUTCOME_TITLE_DEFEAT"
		Mode.VICTORY:
			return "OUTCOME_TITLE_VICTORY"
	return ""


## Button ids visible in a mode.
static func buttons_for(mode: Mode) -> Array[StringName]:
	match mode:
		Mode.DEFEAT:
			return [&"retry", &"sanctuary"]
		Mode.VICTORY:
			return [&"sanctuary"]
	return []


func _ready() -> void:
	add_to_group(GROUP_NAME)
	layer = OUTCOME_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if not _retry_action.is_valid():
		_retry_action = GMissionSelect.retry_current_mission
	if not _sanctuary_action.is_valid():
		_sanctuary_action = GSceneManager.transition_to_sanctuary
	if not _retry_available.is_valid():
		_retry_available = _default_retry_available
	_retry_button.pressed.connect(_on_retry_pressed)
	_retry_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	_sanctuary_button.pressed.connect(_on_sanctuary_pressed)
	_retry_button.focus_neighbor_right = _retry_button.get_path_to(_sanctuary_button)
	_sanctuary_button.focus_neighbor_left = _sanctuary_button.get_path_to(_retry_button)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_stats.on_wave_completed)
	GEventBus.monster_died.connect(_stats.on_monster_died)
	GEventBus.monster_breached.connect(_stats.on_monster_breached)
	GEventBus.mission_phase_changed.connect(_on_phase_changed)
	GEventBus.hero_died.connect(_on_hero_died)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_completion_recorded.connect(_on_mission_completion_recorded)
	GEventBus.ascension_shards_awarded.connect(_on_ascension_shards_awarded)
	GEventBus.sanctuary_gold_changed.connect(_on_sanctuary_gold_changed)
	GEventBus.item_added.connect(_on_item_added)
	GEventBus.caravan_lost.connect(_on_caravan_lost)
	GEventBus.gate_lost.connect(_on_gate_lost)
	GEventBus.mission_objective_paid.connect(_on_mission_objective_paid)
	GEventBus.item_pickup_rejected.connect(_on_item_pickup_rejected)
	GEventBus.bounty_completed.connect(_on_bounty_completed)
	GEventBus.merchant_arrived.connect(_on_merchant_arrived)
	GEventBus.achievement_medal_won.connect(_on_achievement_medal_won)
	GEventBus.boss_blueprint_won.connect(_on_boss_blueprint_won)
	GEventBus.tower_skin_earned.connect(_on_tower_skin_earned)
	GEventBus.encyclopedia_entry_added.connect(_on_encyclopedia_entry_added)
	_build_unlock_label()
	_star_row = StarRow.create(STAR_SIZE_PX)
	_star_row.star_landed.connect(GEventBus.mission_star_landed.emit)
	_title_label.add_sibling(_star_row)
	_banner = OutcomeBanner.attach_to(_title_label)
	_loot_tray = LootTray.new()
	_loot_tray.tile_landed.connect(GEventBus.loot_picked_up.emit)
	_unlock_label.get_parent().add_child(_loot_tray)
	_loot_tray.get_parent().move_child(_loot_tray, _unlock_label.get_index())
	_backdrop = OutcomeBackdrop.new()
	_root.add_child(_backdrop)
	_root.move_child(_backdrop, 1)  # over the dimmed scene, under the panel
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_unlock_label() -> void:
	_unlock_label = Label.new()
	_unlock_label.name = "UnlockLabel"
	_unlock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlock_label.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	_unlock_label.visible = false
	# Hidden lines keep their room, so the panel does not grow as they appear.
	_unlock_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	var buttons: Node = _sanctuary_button.get_parent()
	buttons.get_parent().add_child(_unlock_label)
	buttons.get_parent().move_child(_unlock_label, buttons.get_index())


## Maps and tiers open for `mission_id` right now, per GMissionSelect.
static func open_maps() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for mission_id: String in GGameDataRegistry.get_all_mission_entries():
		if GMissionSelect.is_mission_unlocked(mission_id):
			ids.append(mission_id)
	return ids


## Player-facing lines for what a win opened, diffing the launch snapshot
## against the current state. Example: ["New map unlocked: The Foothills",
## "Hard unlocked on The Gap"].
static func unlock_lines_since(maps_before: PackedStringArray, tier_before: int, mission_id: String) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for map_id: String in open_maps():
		if not maps_before.has(map_id):
			var entry: MissionEntry = GGameDataRegistry.get_mission_entry(map_id)
			lines.append(TranslationServer.translate("OUTCOME_UNLOCKED_MAP") % (entry.display_name if entry != null else map_id))
	var tier_now: int = GMissionSelect.get_highest_unlocked_tier(mission_id)
	if tier_now > tier_before and tier_before > 0:
		var mission_entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
		lines.append(TranslationServer.translate("OUTCOME_UNLOCKED_TIER") % [
				tier_name(tier_now), mission_entry.display_name if mission_entry != null else mission_id])
	return lines


## Same names as the Mission Select tier buttons.
static func tier_name(tier: int) -> String:
	match tier:
		1: return TranslationServer.translate("MISSION_SELECT_TIER_NORMAL")
		2: return TranslationServer.translate("MISSION_SELECT_TIER_HARD")
		3: return TranslationServer.translate("MISSION_SELECT_TIER_BRUTAL")
	return TranslationServer.translate("MISSION_SELECT_TIER_ASCENSION") % DifficultyRewards.ascension_rank(tier)


func _on_mission_completion_recorded(mission_id: String, _tier: int) -> void:
	if mission_id != _launched_mission_id:
		return
	_stars_earned = GMissionSelect.get_last_stars()
	_rating_improved = _stars_before > 0 and _stars_earned > _stars_before
	_unlock_lines = unlock_lines_since(_open_maps_at_launch, _open_tier_at_launch, mission_id)
	_unlock_lines.append_array(tarot_unlock_lines_since(_ascension_rank_at_launch))
	if _shards_awarded > 0 and _shards_first_clear:
		_unlock_lines.append(tr("OUTCOME_SHARDS_FIRST_CLEAR") % _shards_awarded)
	elif _shards_awarded > 0:
		_unlock_lines.append(tr("OUTCOME_SHARDS") % _shards_awarded)
	if _shards_awarded > 0 and GMissionSelect.get_held_shards() > 0:
		_unlock_lines.append(tr("OUTCOME_SHARDS_HELD") % GMissionSelect.get_held_shards())


func _on_sanctuary_gold_changed(_balance: int, delta: int, source: StringName) -> void:
	if source == SanctuaryGold.SOURCE_MISSION_BANK and delta > 0:
		_gold_banked += delta


## item_added, not materials_earned: only what found room in the bag is loot.
func _on_item_added(item_id: String, _item_type: String, quantity: int) -> void:
	_loot[StringName(item_id)] = _loot.get(StringName(item_id), 0) + quantity


func _on_item_pickup_rejected(_item_id: String, _item_type: String, quantity: int, _reason: String) -> void:
	_left_behind += quantity


func _on_mission_objective_paid(gold: int) -> void:
	_objective_gold = gold


func _on_bounty_completed(bounty_id: StringName) -> void:
	_bounties_done.append(bounty_id)


func _on_merchant_arrived() -> void:
	_merchant_arrived = true


func _on_achievement_medal_won(achievement_id: StringName, medal: int) -> void:
	_medals_won.append(GAchievements.medal_line(achievement_id, medal))


func _on_boss_blueprint_won(tower_id: StringName) -> void:
	_blueprints_won.append(GGameDataRegistry.get_tower_blueprint(tower_id).display_name)


func _on_tower_skin_earned(blueprint_id: StringName, skin_id: StringName) -> void:
	_skins_earned.append(GTowerSkins.earned_line(blueprint_id, skin_id))


func _on_encyclopedia_entry_added(category: String, entry_id: String) -> void:
	if category == MapLore.CATEGORY:
		_lore_found.append(MapLore.title(entry_id))


## The news under the loot: victory unlocks and shards, then the rest.
func outcome_lines(mode: Mode) -> PackedStringArray:
	var lines: PackedStringArray = _unlock_lines.duplicate() if mode == Mode.VICTORY else PackedStringArray()
	if _endless and mode == Mode.DEFEAT:
		lines.append_array(_endless_lines())
	if _caravan_lost and mode == Mode.DEFEAT:
		lines.append(tr("OUTCOME_CARAVAN_LOST"))
	if _lost_gate != TwoGates.NO_GATE and mode == Mode.DEFEAT:
		lines.append(tr("OUTCOME_GATE_LOST") % tr(TwoGates.name_key(_lost_gate, GGrid)))
	if _rating_improved and mode == Mode.VICTORY:
		lines.append(tr("OUTCOME_BEST_RATING") % [_stars_earned, _stars_before])
	if not _twists.is_empty():
		lines.append(tr("OUTCOME_TWISTS") % ", ".join(_twists.map(func(id: StringName) -> String: return tr(RunTwists.name_key(id)))))
		if mode == Mode.VICTORY and GMissionSelect.get_daily_streak() > 1:
			lines.append(tr("OUTCOME_DAILY_STREAK") % GMissionSelect.get_daily_streak())
	if _left_behind > 0:
		lines.append(tr("OUTCOME_LEFT_BEHIND") % _left_behind)
	if _objective_gold > 0 and mode == Mode.VICTORY:
		lines.append(tr("OUTCOME_OBJECTIVE") % _objective_gold)
	if not _blueprints_won.is_empty():
		lines.append(tr("OUTCOME_BLUEPRINT") % ", ".join(_blueprints_won))
	if mode == Mode.VICTORY and _statue_waits():
		lines.append(tr("OUTCOME_STATUE"))
	if not _skins_earned.is_empty():
		lines.append(tr("OUTCOME_TOWER_SKIN") % ", ".join(_skins_earned))
	if not _lore_found.is_empty():
		lines.append(tr("OUTCOME_LORE") % ", ".join(_lore_found))
	for bounty_id: StringName in _bounties_done:
		lines.append(tr("OUTCOME_BOUNTY") % GBountyBoard.title_of(bounty_id))
	if _medals_won.size() > MAX_NAMED_MEDALS:
		lines.append(tr("OUTCOME_ACHIEVEMENTS") % _medals_won.size())
	elif not _medals_won.is_empty():
		lines.append(tr("OUTCOME_ACHIEVEMENT") % ", ".join(_medals_won))
	if _merchant_arrived:
		lines.append(tr("OUTCOME_MERCHANT"))
	return lines


## True when this attempt earned the map's boss a new or better statue.
func _statue_waits() -> bool:
	return statue_metal(_launched_mission_id) > _statue_before


## Metal of the statue of a map's boss, 0 without one (see BossTrophies).
static func statue_metal(mission_id: String) -> int:
	var trophies := BossTrophies.new(GAchievements, GMissionSelect)
	var boss: StringName = trophies.boss_of(mission_id)
	return trophies.metal(boss) if boss != &"" else 0


## Escort missions: a defeat by the caravan says so.
func _on_caravan_lost(_at: Vector2) -> void:
	_caravan_lost = true


## Two-gate missions: a defeat names the gate that fell.
func _on_gate_lost(gate: Vector2i) -> void:
	_lost_gate = gate


## How the endless run compares with the best, and the milestone shards it paid.
func _endless_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if _stats.waves_cleared > _endless_best_before:
		lines.append(tr("OUTCOME_ENDLESS_NEW_BEST") % _stats.waves_cleared)
	else:
		lines.append(tr("OUTCOME_ENDLESS_BEST") % _endless_best_before)
	if _shards_awarded > 0:
		lines.append(tr("OUTCOME_SHARDS") % _shards_awarded)
		if GMissionSelect.get_held_shards() > 0:
			lines.append(tr("OUTCOME_SHARDS_HELD") % GMissionSelect.get_held_shards())
	return lines


func _on_ascension_shards_awarded(amount: int, first_clear: bool) -> void:
	_shards_awarded += amount
	_shards_first_clear = first_clear


## "Tarot card unlocked: X" for every Ascension card whose rank this win
## reached (best rank was `rank_before` at launch).
static func tarot_unlock_lines_since(rank_before: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var rank_now: int = GMissionSelect.get_highest_ascension_rank()
	if rank_now <= rank_before:
		return lines
	var unlocked: Array[TarotCardResource] = []
	for card: TarotCardResource in GGameDataRegistry.get_all_tarot_cards().values():
		if card.unlock_ascension_rank > rank_before and card.unlock_ascension_rank <= rank_now:
			unlocked.append(card)
	# Lowest unlock rank first (StringName order is not alphabetical).
	unlocked.sort_custom(func(a: TarotCardResource, b: TarotCardResource) -> bool:
		return a.unlock_ascension_rank < b.unlock_ascension_rank)
	for card: TarotCardResource in unlocked:
		lines.append(TranslationServer.translate("OUTCOME_UNLOCKED_TAROT") % TarotCardResource.display_name(card.card_id))
	return lines


## Test/live-check accessors.
func get_star_row() -> StarRow:
	return _star_row


func get_loot_tray() -> LootTray:
	return _loot_tray


func get_banner() -> OutcomeBanner:
	return _banner


func get_unlock_lines() -> PackedStringArray:
	return _unlock_lines


func _exit_tree() -> void:
	if GEventBus.item_pickup_rejected.is_connected(_on_item_pickup_rejected):
		GEventBus.item_pickup_rejected.disconnect(_on_item_pickup_rejected)
	if GEventBus.mission_completion_recorded.is_connected(_on_mission_completion_recorded):
		GEventBus.mission_completion_recorded.disconnect(_on_mission_completion_recorded)
	if GEventBus.ascension_shards_awarded.is_connected(_on_ascension_shards_awarded):
		GEventBus.ascension_shards_awarded.disconnect(_on_ascension_shards_awarded)
	if GEventBus.sanctuary_gold_changed.is_connected(_on_sanctuary_gold_changed):
		GEventBus.sanctuary_gold_changed.disconnect(_on_sanctuary_gold_changed)
	if GEventBus.item_added.is_connected(_on_item_added):
		GEventBus.item_added.disconnect(_on_item_added)
	if GEventBus.caravan_lost.is_connected(_on_caravan_lost):
		GEventBus.caravan_lost.disconnect(_on_caravan_lost)
	if GEventBus.mission_objective_paid.is_connected(_on_mission_objective_paid):
		GEventBus.mission_objective_paid.disconnect(_on_mission_objective_paid)
	if GEventBus.merchant_arrived.is_connected(_on_merchant_arrived):
		GEventBus.merchant_arrived.disconnect(_on_merchant_arrived)
	if GEventBus.bounty_completed.is_connected(_on_bounty_completed):
		GEventBus.bounty_completed.disconnect(_on_bounty_completed)
	if GEventBus.achievement_medal_won.is_connected(_on_achievement_medal_won):
		GEventBus.achievement_medal_won.disconnect(_on_achievement_medal_won)
	if GEventBus.boss_blueprint_won.is_connected(_on_boss_blueprint_won):
		GEventBus.boss_blueprint_won.disconnect(_on_boss_blueprint_won)
	if GEventBus.encyclopedia_entry_added.is_connected(_on_encyclopedia_entry_added):
		GEventBus.encyclopedia_entry_added.disconnect(_on_encyclopedia_entry_added)
	if GEventBus.tower_skin_earned.is_connected(_on_tower_skin_earned):
		GEventBus.tower_skin_earned.disconnect(_on_tower_skin_earned)
	if GEventBus.gate_lost.is_connected(_on_gate_lost):
		GEventBus.gate_lost.disconnect(_on_gate_lost)
	_cancel_pending_show()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
	_stop_reveal()
	if GEventBus.wave_started.is_connected(_on_wave_started):
		GEventBus.wave_started.disconnect(_on_wave_started)
	if GEventBus.wave_completed.is_connected(_stats.on_wave_completed):
		GEventBus.wave_completed.disconnect(_stats.on_wave_completed)
	if GEventBus.monster_died.is_connected(_stats.on_monster_died):
		GEventBus.monster_died.disconnect(_stats.on_monster_died)
	if GEventBus.monster_breached.is_connected(_stats.on_monster_breached):
		GEventBus.monster_breached.disconnect(_stats.on_monster_breached)
	if GEventBus.mission_phase_changed.is_connected(_on_phase_changed):
		GEventBus.mission_phase_changed.disconnect(_on_phase_changed)
	if GEventBus.hero_died.is_connected(_on_hero_died):
		GEventBus.hero_died.disconnect(_on_hero_died)
	if GEventBus.mission_launched.is_connected(_on_mission_launched):
		GEventBus.mission_launched.disconnect(_on_mission_launched)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _live and not _terminal_seen:
		_stats.tick(delta)


## A click beside the buttons shows the whole panel at once.
func _input(event: InputEvent) -> void:
	if not is_showing() or _reveal_tween == null or not _reveal_tween.is_running():
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT \
			and not get_viewport().gui_get_hovered_control() is BaseButton:
		skip_reveal()


## Ends the unrolling, star and loot show at its last picture.
func skip_reveal() -> void:
	_stop_reveal()
	_star_row.finish()
	_pose_reveal(_reveal_length)


func _unhandled_input(event: InputEvent) -> void:
	if not is_showing():
		return
	# Escape is bound to both ui_cancel and pause: a finished mission has nothing to
	# pause, so consume pause; ui_cancel is Return only in VICTORY, where it is the sole
	# non-destructive action (in DEFEAT it stays unconsumed).
	if event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
	elif _mode == Mode.VICTORY and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_sanctuary_pressed()


## Currently shown mode (NONE while hidden).
func get_mode() -> Mode:
	return _mode


## True while the overlay is visible.
func is_showing() -> bool:
	return _mode != Mode.NONE


## True while a delayed show is scheduled but has not fired.
func is_show_pending() -> bool:
	return _show_timer != null


## The run statistics owned by this screen.
func get_stats() -> MissionOutcomeStats:
	return _stats


## Entry for a terminal event; the first one of an attempt wins.
func _on_terminal_event(mode: Mode) -> void:
	if _terminal_seen or mode == Mode.NONE:
		return
	_terminal_seen = true
	var delay: float = _defeat_delay if mode == Mode.DEFEAT else _victory_delay
	if delay <= 0.0:
		_show(mode)
		return
	_schedule_show(mode, delay)


func _schedule_show(mode: Mode, delay: float) -> void:
	_show_callback = _show_when_ready.bind(mode)
	_show_timer = get_tree().create_timer(delay, true)
	_show_timer.timeout.connect(_show_callback)


## A victory waits for the slow motion of the winning kill, for a boss chest that
## is still opening and for the blueprint that came out of it. Checked when the
## delay ends, not when it starts: the final kill may finish the mission
## before its chest appears.
func _show_when_ready(mode: Mode) -> void:
	var wait_seconds: float = 0.0
	if mode == Mode.VICTORY:
		wait_seconds = maxf(BossLootChest.seconds_left(get_tree()), BlueprintReveal.seconds_left(get_tree()))
		wait_seconds = maxf(wait_seconds, FinalKillMoment.seconds_left(get_tree()))
	if wait_seconds > 0.0:
		_schedule_show(mode, wait_seconds)
	else:
		_show(mode)


func _on_phase_changed(_previous: String, new_phase: String, _timestamp: float) -> void:
	if new_phase == PHASE_DEFEAT:
		_on_terminal_event(Mode.DEFEAT)
	elif new_phase == PHASE_MISSION_COMPLETE:
		_on_terminal_event(Mode.VICTORY)
	else:
		_reset_attempt_state()


func _on_hero_died() -> void:
	_on_terminal_event(Mode.DEFEAT)


func _on_mission_launched(id: String, modifiers: PackedStringArray, tier: int) -> void:
	_launched_mission_id = id
	_endless = modifiers.has(EndlessWaves.MODIFIER_ID)
	_caravan_lost = false
	_lost_gate = TwoGates.NO_GATE
	_endless_best_before = GMissionSelect.get_endless_best(id, tier)
	_open_maps_at_launch = open_maps()
	_open_tier_at_launch = GMissionSelect.get_highest_unlocked_tier(id)
	_ascension_rank_at_launch = GMissionSelect.get_highest_ascension_rank()
	_stars_earned = 0
	_stars_before = GMissionSelect.get_best_stars(id, tier)
	_rating_improved = false
	_statue_before = statue_metal(id)
	_left_behind = 0
	_twists.clear()
	if GMissionSelect.is_daily_selected():
		_twists.append_array(GMissionSelect.get_twists())
	_shards_awarded = 0
	_shards_first_clear = false
	_unlock_lines = PackedStringArray()
	_gold_banked = 0
	_loot.clear()
	_objective_gold = 0
	_bounties_done.clear()
	_merchant_arrived = false
	_medals_won.clear()
	_blueprints_won.clear()
	_skins_earned.clear()
	_lore_found.clear()
	_stats.reset()
	_reset_attempt_state()
	_live = true


func _on_wave_started(wave_number: int, total_waves: int, difficulty: float) -> void:
	_live = true
	_stats.on_wave_started(wave_number, total_waves, difficulty)


func _on_retry_pressed() -> void:
	if _retry_requested:
		return
	_leave_paused_state()
	# The panel stays up: a successful retry always delivers mission_launched (or a
	# non-terminal phase change), which hides it, resets stats and _live, and clears
	# the terminal flag. If the retry seam does nothing, Return still works.
	_retry_requested = true
	if _retry_action.is_valid():
		_retry_action.call()


func _on_sanctuary_pressed() -> void:
	_leave_paused_state()
	if _sanctuary_action.is_valid():
		_sanctuary_action.call()


## Never hand control to a seam while the tree is paused (mirrors PauseMenu's unpause).
func _leave_paused_state() -> void:
	if get_tree().paused:
		get_tree().paused = false
		GEventBus.game_unpaused.emit()


func _default_retry_available() -> bool:
	return GMissionSelect.state == GMissionSelect.State.DORMANT_RETRY_ARMED


func _reset_attempt_state() -> void:
	_retry_requested = false
	_cancel_pending_show()
	_terminal_seen = false
	_hide()


func _cancel_pending_show() -> void:
	if _show_timer != null and _show_callback.is_valid() and _show_timer.timeout.is_connected(_show_callback):
		_show_timer.timeout.disconnect(_show_callback)
	_show_timer = null
	_show_callback = Callable()


func _hide() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null
	_stop_reveal()
	_backdrop.stop()
	_mode = Mode.NONE
	visible = false
	if _focus_before_show != null and is_instance_valid(_focus_before_show) and _focus_before_show.is_visible_in_tree():
		_focus_before_show.grab_focus()
	_focus_before_show = null


func _show(mode: Mode) -> void:
	_show_timer = null
	_show_callback = Callable()
	_focus_before_show = get_viewport().gui_get_focus_owner()
	_mode = mode
	_title_label.text = tr("OUTCOME_TITLE_ENDLESS" if _endless and mode == Mode.DEFEAT else title_key(mode))
	_waves_name.text = tr("OUTCOME_STAT_WAVES")
	_slain_name.text = tr("OUTCOME_STAT_SLAIN")
	_breaches_name.text = tr("OUTCOME_STAT_BREACHES")
	_time_name.text = tr("OUTCOME_STAT_TIME")
	_retry_button.text = tr("OUTCOME_BUTTON_RETRY")
	_sanctuary_button.text = tr("OUTCOME_BUTTON_SANCTUARY")
	_waves_value.text = str(_stats.waves_cleared) if _endless else "%d / %d" % [_stats.waves_cleared, _stats.total_waves]
	_slain_value.text = str(_stats.monsters_slain)
	_breaches_value.text = str(_stats.breaches)
	_time_value.text = MissionOutcomeStats.format_time(_stats.elapsed_seconds)
	_star_row.stars = _stars_earned
	_star_row.visible = mode == Mode.VICTORY and _stars_earned > 0
	var lines: PackedStringArray = outcome_lines(mode)
	_unlock_label.text = "\n".join(lines)
	if lines.size() > ROOMY_LINES:
		_unlock_label.add_theme_font_size_override("font_size", SMALL_NEWS_FONT_PX)
		_unlock_label.add_theme_constant_override("line_spacing", 0)
	else:
		_unlock_label.remove_theme_font_size_override("font_size")
		_unlock_label.remove_theme_constant_override("line_spacing")
	_unlock_label.visible = not _unlock_label.text.is_empty()
	var buttons: Array[StringName] = buttons_for(mode)
	_retry_button.visible = buttons.has(&"retry") and (not _retry_available.is_valid() or _retry_available.call())
	_sanctuary_button.visible = buttons.has(&"sanctuary")
	visible = true
	_start_reveal(mode)
	if _retry_button.visible:
		_retry_button.grab_focus()
	else:
		_sanctuary_button.grab_focus()
	if ReduceMotion.enabled():
		_root.modulate.a = 1.0
	else:
		_root.modulate.a = 0.0
		_fade_tween = create_tween()
		_fade_tween.tween_property(_root, "modulate:a", 1.0, FADE_SECONDS)


## A win, or an endless run that beat the best: gold cloth and confetti.
func _is_celebrated(mode: Mode) -> bool:
	return mode == Mode.VICTORY or (_endless and _stats.waves_cleared > _endless_best_before)


func _start_reveal(mode: Mode) -> void:
	_stop_reveal()
	var bright: bool = _is_celebrated(mode)
	_banner.bright = bright
	_title_label.add_theme_color_override("font_color", _banner.ink())
	_title_label.add_theme_color_override("font_shadow_color",
			Color(1.0, 0.95, 0.7, 0.6) if bright else Color(0, 0, 0, 0.7))
	_backdrop.play(bright)
	_loot_tray.fill(_loot, _gold_banked)
	_star_row.pop_in(OutcomeBanner.UNROLL_SECONDS)
	_loot_from = OutcomeBanner.UNROLL_SECONDS + (STARS_SECONDS if _star_row.visible else 0.0)
	_lines_from = _loot_from + _loot_tray.length()
	var line_count: int = _unlock_label.text.count("\n") + 1
	_line_seconds = minf(LINE_SECONDS, LONGEST_NEWS_SECONDS / line_count)
	var length: float = maxf(_lines_from + _line_seconds * line_count,
			OutcomeBanner.UNROLL_SECONDS + OutcomeBanner.GLINT_SECONDS)
	_reveal_length = length
	if ReduceMotion.enabled():
		_pose_reveal(length)
		return
	_pose_reveal(0.0)
	_reveal_tween = create_tween().set_ignore_time_scale(true)
	_reveal_tween.tween_method(_pose_reveal, 0.0, length, length)


func _stop_reveal() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_reveal_tween = null


## The panel `seconds` into its story.
func _pose_reveal(seconds: float) -> void:
	_banner.time = seconds
	_title_label.self_modulate.a = clampf(seconds / OutcomeBanner.UNROLL_SECONDS * 2.0 - 1.0, 0.0, 1.0)
	_loot_tray.time = seconds - _loot_from
	_unlock_label.visible_characters = characters_in_lines(_unlock_label.text,
			floori((seconds - _lines_from) / _line_seconds + 0.001))


## Characters in the first `count` lines of `text`; -1 (all of it) once every line is in.
## Example: characters_in_lines("ab\ncd", 1) == 3
static func characters_in_lines(text: String, count: int) -> int:
	var lines: PackedStringArray = text.split("\n")
	if count >= lines.size():
		return -1
	var total: int = 0
	for i: int in maxi(count, 0):
		total += lines[i].length() + 1
	return total
