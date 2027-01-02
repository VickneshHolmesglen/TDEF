class_name FirstMissionHints
extends PanelContainer
## Short coaching card for a player's first mission: build, start the wave, use
## the hero, then what intermission is for. Each step is advanced by the real
## gameplay event it teaches, so a player who already knows moves past quickly.
## After that the same card gives each of TIPS once, the first time it matters, in
## whatever mission that is. The text names gamepad buttons while one is in use.
##
## Shown once per install: what has been shown is stored in UserDataPaths.root() +
## "tutorial.cfg" (a device preference like the audio and display settings, not
## save data). Pure presentation: subscribes to EventBus, owns no gameplay
## state, never takes input.
##
## Mounted by MissionHud._ready(). Honors ReduceMotion (fade only, no slide).
## Forget everything shown, from anywhere (the pause menu does):
##   FirstMissionHints.show_again(get_tree())

const SETTINGS_SECTION: String = "tutorial"
const SETTINGS_KEY: String = "first_mission_hints_done"
const TIPS_SECTION: String = "tips_shown"
const GROUP_NAME: StringName = &"first_mission_hints"
const CARD_WIDTH: float = 560.0
const BOTTOM_MARGIN: float = 40.0
## Gap to the boon cards or gamepad hints when they take the card's place.
const STACK_GAP: float = 8.0
## Horizontal room taken by the skin panel's content margins (both sides).
const CARD_PADDING: float = 40.0
const FADE_SECONDS: float = 0.25
const SLIDE_PX: float = 16.0
## Informational steps (nothing to do) retire after this many real seconds.
const INFO_HOLD_SECONDS: float = 9.0

## Tip -> the phase in which it is useful, most urgent first. Texts: TIP_<id>_TITLE
## and TIP_<id>_BODY, with TIP_<id>_BODY_PAD where the gamepad differs.
const TIPS: Dictionary[StringName, String] = {
	&"HERO_LOW": WAVE,
	&"GATE": WAVE,
	&"BOULDER": WAVE,
	&"GOLDEN": WAVE,
	&"REPAIR": WAVE,
	&"CAPTIVE": WAVE,
	&"TOTEM": WAVE,
	&"BOSS": WAVE,
	&"CAPTAIN": WAVE,
	&"CACHE": WAVE,
	&"LAVA": WAVE,
	&"STANCE": WAVE,
	&"ULTIMATE": WAVE,
	&"OVERCHARGE": WAVE,
	&"BOON": "INTERMISSION",
	&"DARE": "INTERMISSION",
	&"CONSTELLATION": "INTERMISSION",
	&"TRAPS": "INTERMISSION",
	&"PACE": "INTERMISSION",
}
const WAVE: String = "WAVE_ACTIVE"
## The first time each monster with a trick walks in, its MonsterResource.hint() shows:
## tip MONSTER:<id>, at most one waiting at a time, after HERO_LOW and the gate.
const MONSTER_PREFIX: String = "MONSTER:"
## Quiet real seconds between two tips.
const TIP_GAP_SECONDS: float = 3.0
const BOSS_TIER: int = 2
const HERO_LOW_SHARE: float = 0.5
## First wave of a mission with these tips, so the basics come first.
const TIP_WAVE: int = 2

enum Step { NONE, BUILD, READY, HERO, INTERMISSION, DONE }

static var SETTINGS_PATH: String = UserDataPaths.root() + "tutorial.cfg"

## Neighbours at the bottom centre; the card steps above whichever is showing.
var neighbours: Array[Control] = []
## Stands to the right; the card moves left of it while it shows.
var right_neighbour: Control = null

var _step: Step = Step.NONE
## The tip on the card, &"" for none.
var _tip: StringName = &""
var _waiting: Array[StringName] = []
var _shown_tips: Dictionary[StringName, bool] = {}
var _monster_tip: StringName = &""
var _has_ultimate: bool = false
var _phase: String = ""
var _has_tower: bool = false
var _pad: bool = false
var _showing: bool = false
## The pause between two tips, ended by its timer alone.
var _quiet: bool = false
## Counts the cards shown, so an old card's timer cannot retire a newer one.
var _serial: int = 0
var _body_key: StringName = &""
var _slide: float = 0.0
var _title: Label
var _body: Label
var _tween: Tween


static func is_completed() -> bool:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return false
	return config.get_value(SETTINGS_SECTION, SETTINGS_KEY, false)


static func mark_completed() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # a missing file is fine: start empty
	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, true)
	config.save(SETTINGS_PATH)


static func is_tip_shown(tip: StringName) -> bool:
	var config := ConfigFile.new()
	return config.load(SETTINGS_PATH) == OK and bool(config.get_value(TIPS_SECTION, String(tip), false))


static func _load_shown_tips() -> Dictionary:
	var shown: Dictionary[StringName, bool] = {}
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK and config.has_section(TIPS_SECTION):
		for tip: String in config.get_section_keys(TIPS_SECTION):
			shown[StringName(tip)] = bool(config.get_value(TIPS_SECTION, tip, false))
	return shown


static func mark_tip_shown(tip: StringName) -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(TIPS_SECTION, String(tip), true)
	config.save(SETTINGS_PATH)


## Forgets what was shown, so the basics and every tip play again.
static func reset_completed() -> void:
	ConfigFile.new().save(SETTINGS_PATH)


## The same, also for a mission already running: its tips come back at once, the
## basics with the next mission.
static func show_again(tree: SceneTree) -> void:
	reset_completed()
	tree.call_group(GROUP_NAME, &"forget_shown_tips")


func _ready() -> void:
	name = "FirstMissionHints"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_theme_stylebox_override("panel", ShellChromeStyle.skin_panel(true))
	custom_minimum_size.x = CARD_WIDTH
	add_to_group(GROUP_NAME)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_title = Label.new()
	_title.uppercase = true
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	box.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A wrapping Label measures its minimum height at its minimum width; without
	# a fixed width that is 0, every word wraps onto its own line and the card
	# grew to fill the screen (live-caught 2026-11-02).
	_body.custom_minimum_size = Vector2(CARD_WIDTH - CARD_PADDING, 0)
	_body.add_theme_font_size_override("font_size", 17)
	_body.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	box.add_child(_body)

	if is_completed():
		_step = Step.DONE
	_shown_tips.assign(_load_shown_tips())
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.tower_placed.connect(_on_tower_placed)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.boon_offer_changed.connect(_on_boon_offer_changed)
	GEventBus.tower_damaged.connect(_on_tower_damaged)
	GEventBus.hero_health_changed.connect(_on_hero_health_changed)
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.captain_spawned.connect(_on_captain_spawned)
	GEventBus.golden_monster_spawned.connect(_on_golden_monster_spawned)
	GEventBus.endless_gate_changed.connect(_on_gate_changed)
	GEventBus.gate_strength_changed.connect(_on_one_gate_changed)
	GEventBus.supply_cache_dropped.connect(_on_supply_cache_dropped)
	GEventBus.boulder_announced.connect(_on_boulder_announced)
	GEventBus.war_totem_rose.connect(_on_war_totem_rose)
	GEventBus.captive_taken.connect(_on_captive_taken)
	GEventBus.lava_vents_warned.connect(_on_lava_vents_warned)
	GEventBus.hero_stance_changed.connect(_on_hero_stance_changed)
	GEventBus.ultimate_skill_changed.connect(_on_ultimate_skill_changed)
	GEventBus.wave_dare_changed.connect(_on_wave_dare_changed)


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.tower_placed.disconnect(_on_tower_placed)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.boon_offer_changed.disconnect(_on_boon_offer_changed)
	GEventBus.tower_damaged.disconnect(_on_tower_damaged)
	GEventBus.hero_health_changed.disconnect(_on_hero_health_changed)
	GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	GEventBus.captain_spawned.disconnect(_on_captain_spawned)
	GEventBus.golden_monster_spawned.disconnect(_on_golden_monster_spawned)
	GEventBus.endless_gate_changed.disconnect(_on_gate_changed)
	GEventBus.gate_strength_changed.disconnect(_on_one_gate_changed)
	GEventBus.supply_cache_dropped.disconnect(_on_supply_cache_dropped)
	GEventBus.boulder_announced.disconnect(_on_boulder_announced)
	GEventBus.war_totem_rose.disconnect(_on_war_totem_rose)
	GEventBus.captive_taken.disconnect(_on_captive_taken)
	GEventBus.lava_vents_warned.disconnect(_on_lava_vents_warned)
	GEventBus.hero_stance_changed.disconnect(_on_hero_stance_changed)
	GEventBus.ultimate_skill_changed.disconnect(_on_ultimate_skill_changed)
	GEventBus.wave_dare_changed.disconnect(_on_wave_dare_changed)


## The card follows the device in use.
func _input(event: InputEvent) -> void:
	var pad: bool = _pad
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != _pad:
		_pad = pad
		_write_body()


func _process(_delta: float) -> void:
	if visible:
		_place()


func _place() -> void:
	var view: Vector2 = get_viewport_rect().size
	var bottom: float = view.y - BOTTOM_MARGIN
	for neighbour: Control in neighbours:
		if neighbour.is_visible_in_tree():
			bottom = minf(bottom, neighbour.get_global_rect().position.y - STACK_GAP)
	size = Vector2(CARD_WIDTH, 0.0)  # grows to what the text needs
	var left: float = (view.x - size.x) * 0.5
	if right_neighbour != null and right_neighbour.is_visible_in_tree():
		left = minf(left, right_neighbour.get_global_rect().position.x - STACK_GAP - size.x)
	position = Vector2(left, bottom - size.y + _slide)


func forget_shown_tips() -> void:
	_shown_tips.clear()
	if _step == Step.DONE:
		_step = Step.NONE


## The tip on the card, or &"" (tests, live checks).
func get_tip() -> StringName:
	return _tip if _showing else &""


func get_step() -> Step:
	return _step


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_phase = new_phase
	_waiting.assign(_waiting.filter(func(tip: StringName) -> bool: return _phase_of(tip) == new_phase))
	match new_phase:
		"SCOUT":
			_has_tower = false
			if _step == Step.NONE:
				_show(Step.BUILD)
		"MISSION_COMPLETE", "DEFEAT":
			_finish()
	if _tip != &"" and _phase_of(_tip) != new_phase:
		_animate_out()
	_show_next_tip()


func _on_tower_placed(_payload: TowerPlacedEvent) -> void:
	_has_tower = true
	if _phase == "INTERMISSION":
		_request_tip(&"CONSTELLATION")
	if _step == Step.BUILD:
		_show(Step.READY)


func _on_wave_started(wave_number: int, _total_waves: int, _difficulty: float) -> void:
	if wave_number == 1 and _step in [Step.NONE, Step.BUILD, Step.READY]:
		_show(Step.HERO)
		_retire_after_hold()
	if wave_number >= TIP_WAVE and _has_tower:
		_request_tip(&"OVERCHARGE")
	if wave_number >= TIP_WAVE and _has_ultimate:
		_request_tip(&"ULTIMATE")


func _on_wave_completed(wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	if _step == Step.HERO:
		_show(Step.INTERMISSION)
		_retire_after_hold()
	if wave_number >= TIP_WAVE:
		_request_tip(&"PACE")
		_request_tip(&"TRAPS")


## Picked already: no need to say it.
func _on_boon_offer_changed(offer: Array[StringName], _pending: int) -> void:
	if not offer.is_empty():
		_request_tip(&"BOON")
		return
	_waiting.erase(&"BOON")
	if _tip == &"BOON":
		_animate_out()


func _on_tower_damaged(_tower_id: int, _damage_dealt: float, _current_hp: float, _max_hp: float) -> void:
	if _phase == "WAVE_ACTIVE":
		_request_tip(&"REPAIR")


func _on_hero_health_changed(current_health: float, max_health: float) -> void:
	if _phase == "WAVE_ACTIVE" and current_health > 0.0 and current_health < max_health * HERO_LOW_SHARE:
		_request_tip(&"HERO_LOW")


## The boss's own trick first, then the blow every boss has.
func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	if resource == null:
		return
	var tip := StringName(MONSTER_PREFIX + String(payload.monster_id))
	if resource.tier == BOSS_TIER:
		_request_tip(&"BOSS")
	if _shown_tips.get(tip, false) or _tip == tip or (_waiting.has(_monster_tip) and resource.tier != BOSS_TIER) or resource.hint() == "":
		return
	_waiting.erase(_monster_tip)
	_monster_tip = tip
	_request_tip(tip)


func _on_captain_spawned(_entity_id: int, _name_key: StringName, _affix: StringName, _hp_max: float) -> void:
	_request_tip(&"CAPTAIN")


func _on_golden_monster_spawned(_entity_id: int, _monster_id: StringName, _world_position: Vector2) -> void:
	_request_tip(&"GOLDEN")


func _on_gate_changed(strength: int, max_strength: int) -> void:
	if _phase == WAVE and strength > 0 and strength < max_strength:
		_request_tip(&"GATE")


func _on_one_gate_changed(_gate: Vector2i, strength: int, max_strength: int, _change: int) -> void:
	_on_gate_changed(strength, max_strength)


func _on_supply_cache_dropped(_cache_id: int, _world_position: Vector2, _lifetime: float) -> void:
	_request_tip(&"CACHE")


func _on_boulder_announced(_from: Vector2, _to: Vector2, _warning_seconds: float) -> void:
	_request_tip(&"BOULDER")


func _on_war_totem_rose(_kind: StringName, _at: Vector2, _reach: float, _rise_seconds: float) -> void:
	_request_tip(&"TOTEM")


func _on_captive_taken(_captor_id: int, _trade: StringName) -> void:
	_request_tip(&"CAPTIVE")


func _on_lava_vents_warned(_indices: PackedInt32Array, _warning_seconds: float) -> void:
	_request_tip(&"LAVA")


func _on_hero_stance_changed(longshot: bool, _reach: float, switched: bool) -> void:
	if longshot and switched:
		_request_tip(&"STANCE")


func _on_ultimate_skill_changed(ultimate_id: String) -> void:
	_has_ultimate = ultimate_id != "" and ultimate_id != "EMPTY"


func _on_wave_dare_changed(_dare_id: StringName, state: WaveDares.State) -> void:
	if state == WaveDares.State.OFFERED:
		_request_tip(&"DARE")


func _request_tip(tip: StringName) -> void:
	if _shown_tips.get(tip, false) or _waiting.has(tip) or _tip == tip:
		return
	_waiting.append(tip)
	_show_next_tip()


## The most urgent waiting tip that fits the phase, once the card is free.
func _show_next_tip() -> void:
	if _showing or _quiet:
		return
	var tip: StringName = &""
	for waiting: StringName in _waiting:
		if _phase_of(waiting) == _phase and (tip == &"" or _rank(waiting) < _rank(tip)):
			tip = waiting
	if tip == &"":
		return
	_waiting.erase(tip)
	_tip = tip
	_shown_tips[tip] = true
	mark_tip_shown(tip)
	_write(tip_keys(tip))
	_retire_after_hold()


static func _is_monster(tip: StringName) -> bool:
	return String(tip).begins_with(MONSTER_PREFIX)


static func _phase_of(tip: StringName) -> String:
	return WAVE if _is_monster(tip) else TIPS.get(tip, "")


static func _rank(tip: StringName) -> float:
	return 1.5 if _is_monster(tip) else float(TIPS.keys().find(tip))


func _show(step: Step) -> void:
	_step = step
	_tip = &""
	_write(keys_for(step))


func _write(keys: Array[StringName]) -> void:
	_serial += 1
	_title.text = tr(keys[0])
	_body_key = keys[1]
	_write_body()
	_animate_in()


func _write_body() -> void:
	_body.text = tr(body_key(_body_key, _pad))


## The gamepad wording of a text when there is one.
## Example: body_key(&"TIP_REPAIR_BODY", true) -> &"TIP_REPAIR_BODY_PAD"
static func body_key(key: StringName, pad: bool) -> StringName:
	var pad_key := StringName("%s_PAD" % key)
	return pad_key if pad and TranslationServer.translate(pad_key) != pad_key else key


## Title and body. A monster's title is its name, which needs no key.
static func tip_keys(tip: StringName) -> Array[StringName]:
	if _is_monster(tip):
		var id: String = String(tip).trim_prefix(MONSTER_PREFIX)
		var resource: MonsterResource = GGameDataRegistry.get_monster_resource(StringName(id))
		return [StringName(resource.display_name), StringName("MONSTER_HINT_%s" % id.to_upper())]
	return [StringName("TIP_%s_TITLE" % tip), StringName("TIP_%s_BODY" % tip)]


static func keys_for(step: Step) -> Array[StringName]:
	match step:
		Step.BUILD:
			return [&"HINT_BUILD_TITLE", &"HINT_BUILD_BODY"]
		Step.READY:
			return [&"HINT_READY_TITLE", &"HINT_READY_BODY"]
		Step.HERO:
			return [&"HINT_HERO_TITLE", &"HINT_HERO_BODY"]
		Step.INTERMISSION:
			return [&"HINT_INTERMISSION_TITLE", &"HINT_INTERMISSION_BODY"]
	return [&"", &""]


## Real-time hold (ignore_time_scale), so 3x speed does not rush the reading time.
## A paused game holds it too.
func _retire_after_hold() -> void:
	var serial: int = _serial
	var timer: SceneTreeTimer = get_tree().create_timer(INFO_HOLD_SECONDS, false, false, true)
	timer.timeout.connect(func() -> void:
		if serial != _serial:
			return
		if _step == Step.INTERMISSION:
			_finish()
		else:
			_animate_out())


func _finish() -> void:
	if _step == Step.DONE:
		return
	var was_shown: bool = _step != Step.NONE
	_step = Step.DONE
	if was_shown:
		mark_completed()
	_animate_out()


func _animate_in() -> void:
	_kill_tween()
	_showing = true
	visible = true
	modulate.a = 0.0
	_slide = 0.0 if ReduceMotion.enabled() else SLIDE_PX
	_place()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)
	_tween.tween_property(self, "_slide", 0.0, FADE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Fades the card, then gives the next waiting tip its turn.
func _animate_out() -> void:
	if not _showing:
		return
	if _tip != &"":
		_quiet = true
		get_tree().create_timer(FADE_SECONDS + TIP_GAP_SECONDS, true, false, true).timeout.connect(_end_quiet)
	_tip = &""
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	_tween.tween_callback(func() -> void:
		visible = false
		_showing = false
		_show_next_tip())


func _end_quiet() -> void:
	_quiet = false
	_show_next_tip()


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
