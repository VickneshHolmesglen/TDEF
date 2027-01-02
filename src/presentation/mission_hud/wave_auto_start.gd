class_name WaveAutoStart
extends Timer

## The player's switch "start the next wave by itself": a few seconds after a wave
## it presses Ready for them. Waits while a boon is on offer or the countdown is
## held. Never starts the first wave, there is nothing built yet. The choice is
## kept between missions.
##
## Example:
##   var auto := WaveAutoStart.new()
##   hud.add_child(auto)
##   auto.toggle()

signal changed(enabled: bool)

const WAIT_SECONDS: float = 3.0
const SECTION: String = "waves"
const KEY: String = "auto_start"

var _enabled: bool = false
var _in_break: bool = false
var _boon_open: bool = false
var _held: bool = false


## Rooted at UserDataPaths.root() so test runs never touch real settings.
static func settings_path() -> String:
	return UserDataPaths.root() + "gameplay_settings.cfg"


func _init() -> void:
	name = "WaveAutoStart"
	one_shot = true
	wait_time = WAIT_SECONDS
	ignore_time_scale = true
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path()) == OK:
		_enabled = bool(config.get_value(SECTION, KEY, false))
	timeout.connect(func() -> void: GEventBus.player_ready.emit())
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.boon_offer_changed.connect(_on_boon_offer_changed)
	GEventBus.countdown_hold_changed.connect(_on_countdown_hold_changed)


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.boon_offer_changed.disconnect(_on_boon_offer_changed)
	GEventBus.countdown_hold_changed.disconnect(_on_countdown_hold_changed)


func is_enabled() -> bool:
	return _enabled


func toggle() -> void:
	set_enabled(not _enabled)


func set_enabled(on: bool) -> void:
	_enabled = on
	var config := ConfigFile.new()
	config.load(settings_path())  # keeps other settings; a missing file is fine
	config.set_value(SECTION, KEY, on)
	config.save(settings_path())
	_refresh()
	changed.emit(on)


func _on_mission_phase_changed(_previous: String, new_phase: String, _timestamp: float) -> void:
	_in_break = new_phase == "INTERMISSION"
	_refresh()


func _on_boon_offer_changed(offer: Array[StringName], _pending: int) -> void:
	_boon_open = not offer.is_empty()
	_refresh()


func _on_countdown_hold_changed(held: bool) -> void:
	_held = held
	_refresh()


func _refresh() -> void:
	if not _enabled or not _in_break or _boon_open or _held:
		stop()
	elif is_stopped():
		start()
