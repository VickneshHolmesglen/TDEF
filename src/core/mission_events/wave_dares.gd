class_name WaveDares
extends Node

## Wave dares (design/quick-specs/wave-dares-2027-01-02.md): before every other
## wave the player may accept a dare, a rule that toughens that one wave. Let
## nothing through and an extra boon offer follows, Rare or better; one leak and
## the dare is lost, though its rule lasts until the wave ends. Refusing is free.
## Every third one is a great dare: two rules at once, for an Epic boon and a reroll.
##
## The rules are the `dare` and `great_dare` groups of RunTwists. MonsterManager applies them on
## wave_dare_changed. Mission-scoped: MissionScene creates one after MissionBoons,
## so the usual boon offer of a wave comes before the prize. Nothing is saved.
##
## Usage:
## [codeblock]
## var dares := WaveDares.find(get_tree())
## dares.get_dare()   # &"iron_hides", &"" when there is none
## GEventBus.wave_dare_toggle_requested.emit()  # accept, or take it back
## [/codeblock]

const GROUP_NAME: StringName = &"wave_dares"
## The first dared wave; then every second one, never the last.
const FIRST_WAVE: int = 3
## The first great dare, and the waves from one to the next. Early enough that its
## prize still serves a few waves of a short mission.
const FIRST_GREAT_WAVE: int = 5
const GREAT_WAVE_STEP: int = 6
## Each dare's colour: its name on the HUD, the portals and the edge of its monsters.
const COLORS: Dictionary[StringName, Color] = {
	&"iron_hides": Color(0.66, 0.8, 1.0),
	&"hard_gallop": Color(1.0, 0.9, 0.3),
	&"wildblood": Color(0.45, 1.0, 0.3),
	&"second_breath": Color(0.25, 0.95, 0.95),
	&"rune_shells": Color(1.0, 0.6, 0.2),
	&"death_frenzy": Color(1.0, 0.33, 0.27),
}
## All great dares share one colour, so the biggest stakes are known at a glance.
const GREAT_COLOR: Color = Color(1.0, 0.3, 0.8)
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]

## OFFERED and TAKEN: before the wave. RUNNING and LOST: during it.
enum State { NONE, OFFERED, TAKEN, RUNNING, LOST, WON }

## Pays the prize. Injected by MissionScene.
var boons: MissionBoons = null

var _dare: StringName = &""
var _state: State = State.NONE
var _total_waves: int = 0
var _launch_modifiers: PackedStringArray = []
## Dares not offered yet; refilled when empty, so none repeats too soon.
var _bag: Array[StringName] = []
var _great_bag: Array[StringName] = []
var _rng := RandomNumberGenerator.new()


## The mission's WaveDares, or null outside a mission.
static func find(tree: SceneTree) -> WaveDares:
	return tree.get_first_node_in_group(GROUP_NAME) as WaveDares


## True when a dare may come before [param wave]. [param total_waves] is 0 in Endless.
## Example: is_dare_wave(3, 8) == true; is_dare_wave(4, 8) == false
static func is_dare_wave(wave: int, total_waves: int) -> bool:
	return wave >= FIRST_WAVE and (wave - FIRST_WAVE) % 2 == 0 and (total_waves <= 0 or wave < total_waves)


## True when the dare before [param wave] is a great one (if a dare comes at all).
## Example: is_great_wave(5) == true; is_great_wave(7) == false; is_great_wave(11) == true
static func is_great_wave(wave: int) -> bool:
	return wave >= FIRST_GREAT_WAVE and (wave - FIRST_GREAT_WAVE) % GREAT_WAVE_STEP == 0


## True for a dare with two rules and the bigger prize.
static func is_great(dare_id: StringName) -> bool:
	return RunTwists.load_default().great_dare.has(dare_id)


## The dare's translated name as the HUD shows it.
## Example: title(&"iron_tide") == "Great dare: Iron Tide"
static func title(dare_id: StringName) -> String:
	var key: String = "HUD_GREAT_DARE_TITLE" if is_great(dare_id) else "HUD_DARE_TITLE"
	return str(TranslationServer.translate(key)) % TranslationServer.translate(RunTwists.name_key(dare_id))


## True while the dare's rule holds for the monsters.
static func is_rule_on(state: State) -> bool:
	return state == State.TAKEN or state == State.RUNNING or state == State.LOST


## The dare's colour; white for an id without one.
## Example: color_of(&"wildblood") is green
static func color_of(dare_id: StringName) -> Color:
	return GREAT_COLOR if is_great(dare_id) else COLORS.get(dare_id, Color.WHITE)


## The dares (the great ones if [param great]) that fit a launch with [param modifiers]: one that only repeats what its
## rules already do is left out, because effects add up. Health may stack.
static func open_dares(modifiers: PackedStringArray, great: bool = false) -> Array[StringName]:
	var twists: RunTwists = RunTwists.load_default()
	var running: Dictionary[StringName, float] = twists.totals(modifiers)
	var out: Array[StringName] = []
	var group: Dictionary[StringName, Dictionary] = twists.great_dare if great else twists.dare
	for id: StringName in group:
		if not group[id].keys().any(func(effect: StringName) -> bool: return effect != &"monster_hp" and running.has(effect)):
			out.append(id)
	return out


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_rng.randomize()
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.gate_reached.connect(_on_gate_reached)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.wave_dare_toggle_requested.connect(_on_toggle_requested)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.gate_reached.disconnect(_on_gate_reached)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.wave_dare_toggle_requested.disconnect(_on_toggle_requested)


func get_dare() -> StringName:
	return _dare


func get_state() -> State:
	return _state


func _set_state(dare: StringName, state: State) -> void:
	if dare == _dare and state == _state:
		return
	_dare = dare
	_state = state
	GEventBus.wave_dare_changed.emit(_dare, _state)


## A great dare when one is due, unless the launch's own rules leave none of them.
func _draw_dare(great: bool) -> StringName:
	if great:
		if _great_bag.is_empty():
			_great_bag = open_dares(_launch_modifiers, true)
		if not _great_bag.is_empty():
			return _great_bag.pop_at(_rng.randi_range(0, _great_bag.size() - 1))
	if _bag.is_empty():
		_bag = open_dares(_launch_modifiers)
	return _bag.pop_at(_rng.randi_range(0, _bag.size() - 1))


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_launch_modifiers = modifiers
	_bag.clear()
	_great_bag.clear()
	_total_waves = 0
	_set_state(&"", State.NONE)


func _on_toggle_requested() -> void:
	if _state == State.OFFERED:
		_set_state(_dare, State.TAKEN)
	elif _state == State.TAKEN:
		_set_state(_dare, State.OFFERED)


func _on_wave_started(_wave_number: int, total_waves: int, _wave_difficulty: float) -> void:
	_total_waves = total_waves
	if _state == State.TAKEN:
		_set_state(_dare, State.RUNNING)
	else:
		_set_state(&"", State.NONE)


## Not monster_breached: WaveManager hears that first and may end the wave on it.
func _on_gate_reached(_gate: Vector2i, _tier: int, _swarmling: bool) -> void:
	if _state == State.RUNNING:
		_set_state(_dare, State.LOST)


func _on_wave_completed(wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	if _state == State.RUNNING:
		_set_state(_dare, State.WON)
		if boons != null:
			boons.queue_offer(BoonCatalog.EPIC if is_great(_dare) else BoonCatalog.RARE)
	if is_dare_wave(wave_number + 1, _total_waves):
		_set_state(_draw_dare(is_great_wave(wave_number + 1)), State.OFFERED)
	else:
		_set_state(&"", State.NONE)


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES:
		_set_state(&"", State.NONE)
