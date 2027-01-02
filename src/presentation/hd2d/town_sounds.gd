class_name TownSounds
extends Node

## What the Sanctuary town sounds like (2026-12-30): a loop for its time of day that
## fades into the next one along with the light, and the buildings at work, each heard
## from where it stands. The higher a building's tier, the more often it is heard. At
## night the workshops are shut. The castle bell strikes when the time moves on. While a
## room covers the town, all of it is muffled.
##
## Owned by the diorama, which passes the light on (set_time) and says when a room opens
## (set_indoors). Example:
##   var sounds := TownSounds.new()
##   add_child(sounds)
##   sounds.setup(town_views)
##   sounds.set_time(day.time_for(wins))

const BUS: StringName = &"Ambient"
## One time's loop turns into the next as long as the light takes.
const TURN_S: float = TownDaylight.TRAVEL_S
## Opening the town, or a room over it.
const MUFFLE_S: float = 0.8
## The town's loop after the town is left.
const LEAVE_S: float = 1.2
## What is left of the town's sound inside a room.
const INDOORS: float = 0.3
## The work recordings are mastered hotter than the loops they lie over.
const WORK_GAIN_DB: float = -7.0
## Average wait between two sounds of one building, at its first and its last tier.
const WORK_WAIT_FIRST_S: float = 45.0
const WORK_WAIT_LAST_S: float = 22.0
## A wait is this much shorter or longer than the average, at random.
const WORK_WAIT_SPREAD: float = 0.35
const WORK_REACH_PX: float = 2600.0

var _time_id: StringName = &""
var _workshops_open: bool = true
var _indoors: bool = false
var _loop: AudioStreamPlayer = null
## The time before this one, on its way out.
var _old_loop: AudioStreamPlayer = null
## Gain the old loop had when its time ended; it may not have been at full.
var _old_gain: float = 0.0
var _turned: float = 1.0
var _heard: float = 0.0
var _views: Dictionary[StringName, TownBuildingView] = {}
var _work: Dictionary[StringName, AudioStreamPlayer2D] = {}
var _waits: Dictionary[StringName, float] = {}
var _rng := RandomNumberGenerator.new()


## Gives each of these buildings that has work sounds its voice.
func setup(views: Dictionary[StringName, TownBuildingView]) -> void:
	_loop = _add_loop_player("TownLoop")
	_old_loop = _add_loop_player("TownLoopBefore")
	for id: StringName in views:
		if views[id].building.work_sounds.is_empty():
			continue
		var player := AudioStreamPlayer2D.new()
		player.name = "Work_%s" % id
		player.bus = BUS
		player.max_distance = WORK_REACH_PX
		add_child(player)
		_views[id] = views[id]
		_work[id] = player
		_waits[id] = _rng.randf() * wait_for(views[id].tier)


## The light is at `time`, or on its way there. Cheap to call every frame.
func set_time(time: TownTimeResource) -> void:
	if time == null or time.id == _time_id:
		return
	var arriving: bool = _time_id == &""
	_time_id = time.id
	_workshops_open = time.workshops_open
	var leaving: AudioStreamPlayer = _loop
	_old_gain = _loop_gain()
	_loop = _old_loop
	_old_loop = leaving
	_turned = 1.0 if arriving else 0.0
	_loop.stream = time.ambience
	if time.ambience != null:
		time.ambience.loop = true
		# Not the same cockcrow at every visit.
		_loop.play(_rng.randf() * time.ambience.get_length())
	if not arriving:
		strike(Hd2dTownBackdrop.CASTLE_ID)
	_mix()


## A room covers the town, or the player is back outside.
func set_indoors(indoors: bool) -> void:
	_indoors = indoors


## Lets this building be heard now. Does nothing for one without sounds of its own, or
## while its last one still rings.
func strike(id: StringName) -> void:
	var player: AudioStreamPlayer2D = _work.get(id)
	if player == null or player.playing:
		return
	_waits[id] = wait_for(_views[id].tier) * (1.0 + _rng.randf_range(-WORK_WAIT_SPREAD, WORK_WAIT_SPREAD))
	player.global_position = _views[id].get_global_rect().get_center()
	player.stream = _views[id].building.work_sounds[_rng.randi() % _views[id].building.work_sounds.size()]
	player.pitch_scale = _rng.randf_range(0.97, 1.03)
	player.play()


## Average seconds between two sounds of a building of this tier.
static func wait_for(tier: int) -> float:
	return remap(tier, 1.0, SanctuaryProgress.TIER_COUNT, WORK_WAIT_FIRST_S, WORK_WAIT_LAST_S)


## The loop of the time the town is at (for tests and live checks).
func get_loop() -> AudioStreamPlayer:
	return _loop


## Leaving for a mission frees the town at once: its loop fades out on the window instead
## of being cut off.
func _exit_tree() -> void:
	if _loop == null or not _loop.playing or _loop.volume_linear <= 0.01:
		return
	var tree: SceneTree = get_tree()
	var tail := AudioStreamPlayer.new()
	tail.name = "TownLoopTail"
	tail.bus = BUS
	tail.stream = _loop.stream
	tail.volume_linear = _loop.volume_linear
	_play_out.call_deferred(tree, tail, _loop.get_playback_position())


static func _play_out(tree: SceneTree, tail: AudioStreamPlayer, from: float) -> void:
	tree.root.add_child(tail)
	tail.play(from)
	var fade: Tween = tail.create_tween().set_ignore_time_scale(true)
	fade.tween_property(tail, "volume_linear", 0.0, LEAVE_S)
	fade.tween_callback(tail.queue_free)


func _process(delta: float) -> void:
	_turned = move_toward(_turned, 1.0, delta / TURN_S)
	_heard = move_toward(_heard, INDOORS if _indoors else 1.0, delta / MUFFLE_S)
	_mix()
	if _indoors:
		return
	for id: StringName in _work:
		if not _workshops_open and not _views[id].building.works_at_night:
			continue
		_waits[id] -= delta
		if _waits[id] <= 0.0:
			strike(id)


func _loop_gain() -> float:
	return sin(_turned * PI * 0.5)


## Equal-power fade between the two loops, all of it under the walls of a room.
func _mix() -> void:
	var full: float = db_to_linear(Hd2dScenery.AMBIENCE_GAIN_DB) * _heard
	_loop.volume_linear = full * _loop_gain()
	_old_loop.volume_linear = full * _old_gain * cos(_turned * PI * 0.5)
	if _turned >= 1.0 and _old_loop.playing:
		_old_loop.stop()
	for id: StringName in _work:
		_work[id].volume_linear = db_to_linear(WORK_GAIN_DB) * _heard


## Keeps playing in a paused game, where PauseDuckController turns its bus down.
func _add_loop_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = BUS
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player
