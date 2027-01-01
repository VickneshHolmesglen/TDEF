class_name ContextTips
extends CoachCard

## One-time tips that come up the first time something happens: the first flyer, the first
## hidden monster, the first boon choice. One at a time and never over the first-mission
## hints. A tip that waited too long is dropped unseen and gets another chance next time.
##
## Seen tips are remembered per install; the Tips switch in the settings turns them off or
## starts them over. Subscribes to EventBus and owns no gameplay state. Mounted by MissionHud.

const WAVE: String = "WAVE_ACTIVE"
const PLANNING: String = "INTERMISSION"
## Tip id -> the mission phase it makes sense in. Texts: TIP_<ID>_TITLE and TIP_<ID>_BODY.
const TIPS: Dictionary[StringName, String] = {
	&"flyer": WAVE, &"stealth": WAVE, &"thief": WAVE, &"captain": WAVE, &"boss": WAVE,
	&"repair": WAVE, &"gate": WAVE, &"cache": WAVE, &"overcharge": WAVE, &"ultimate": WAVE,
	&"boon": PLANNING, &"traps": PLANNING, &"clock": PLANNING,
	&"constellation": PLANNING,
}
## Real seconds a tip may wait for its turn, and the pause between two tips.
const MAX_WAIT: float = 15.0
const PAUSE: float = 2.0
const BOSS_TIER: int = 2

## Tips wait while this card is up.
var hints: FirstMissionHints = null

## Waiting tips, oldest first: [id, seconds waited].
var _queue: Array[Array] = []
var _current: StringName = &""
var _phase: String = ""
var _pause_left: float = 0.0
var _intermissions: int = 0
var _has_ultimate: bool = false
## Read once: some of the events below fire many times a second.
var _seen: PackedStringArray = []


static func get_seen() -> PackedStringArray:
	return _read(SEEN_KEY, PackedStringArray())


func _ready() -> void:
	super()
	name = "ContextTips"
	if not are_tips_enabled():
		set_process(false)
		return
	_seen = get_seen()
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.captain_spawned.connect(_on_captain_spawned)
	GEventBus.tower_damaged.connect(_on_tower_damaged)
	GEventBus.endless_gate_changed.connect(_on_endless_gate_changed)
	GEventBus.gate_strength_changed.connect(_on_gate_strength_changed)
	GEventBus.supply_cache_dropped.connect(_on_supply_cache_dropped)
	GEventBus.boon_offer_changed.connect(_on_boon_offer_changed)
	GEventBus.ultimate_skill_changed.connect(_on_ultimate_skill_changed)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.tower_placed.connect(_on_tower_placed)


func _exit_tree() -> void:
	if not GEventBus.mission_phase_changed.is_connected(_on_mission_phase_changed):
		return
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	GEventBus.captain_spawned.disconnect(_on_captain_spawned)
	GEventBus.tower_damaged.disconnect(_on_tower_damaged)
	GEventBus.endless_gate_changed.disconnect(_on_endless_gate_changed)
	GEventBus.gate_strength_changed.disconnect(_on_gate_strength_changed)
	GEventBus.supply_cache_dropped.disconnect(_on_supply_cache_dropped)
	GEventBus.boon_offer_changed.disconnect(_on_boon_offer_changed)
	GEventBus.ultimate_skill_changed.disconnect(_on_ultimate_skill_changed)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.tower_placed.disconnect(_on_tower_placed)


func _process(delta: float) -> void:
	super(delta)
	var seconds: float = real_seconds(delta)
	for waiting: Array in _queue:
		waiting[1] += seconds
	_pause_left = maxf(_pause_left - seconds, 0.0)
	if visible or _pause_left > 0.0 or (hints != null and hints.visible):
		return
	while not _queue.is_empty():
		var next: Array = _queue.pop_front()
		var id: StringName = next[0]
		if next[1] <= MAX_WAIT and TIPS[id] == _phase:
			_show_tip(id)
			return


## The tip on screen, &"" for none.
func get_current() -> StringName:
	return _current


## Queues tip `id` unless the player has seen it or it is already waiting.
## Example: request(&"flyer")
func request(id: StringName) -> void:
	if _seen.has(id) or _queue.any(func(waiting: Array) -> bool: return waiting[0] == id):
		return
	_queue.append([id, 0.0])


static func keys_for(id: StringName) -> Array[StringName]:
	var stem: String = "TIP_" + String(id).to_upper()
	return [StringName(stem + "_TITLE"), StringName(stem + "_BODY")]


func _show_tip(id: StringName) -> void:
	_current = id
	_seen.append(id)
	_write(SEEN_KEY, _seen)
	var keys: Array[StringName] = keys_for(id)
	show_card(keys[0], keys[1], INFO_HOLD_SECONDS)


func hide_card() -> void:
	super()
	_current = &""
	_pause_left = PAUSE


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_phase = new_phase
	if _current != &"" and TIPS[_current] != new_phase:
		hide_card()
	match new_phase:
		"SCOUT":
			_intermissions = 0
			_queue.clear()
		"INTERMISSION":
			_intermissions += 1
			if _intermissions == 2:
				request(&"traps")
			elif _intermissions == 3:
				request(&"clock")


func _on_tower_placed(_payload: TowerPlacedEvent) -> void:
	if _phase == PLANNING:
		request(&"constellation")


func _on_wave_started(wave_number: int, _total_waves: int, _difficulty: float) -> void:
	if wave_number < 2:
		return  # the first wave belongs to the first-mission hints
	request(&"overcharge")
	if _has_ultimate:
		request(&"ultimate")


func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	if resource == null:
		return
	if resource.tier == BOSS_TIER:
		request(&"boss")
	if resource.is_flying():
		request(&"flyer")
	if resource.stealthed:
		request(&"stealth")
	if resource.steal_gold > 0:
		request(&"thief")


func _on_captain_spawned(_entity_id: int, _name_key: StringName, _affix: StringName, _hp_max: float) -> void:
	request(&"captain")


func _on_tower_damaged(_tower_id: int, _damage_dealt: float, _current_hp: float, _max_hp: float) -> void:
	request(&"repair")


func _on_endless_gate_changed(strength: int, max_strength: int) -> void:
	if strength > 0 and strength < max_strength:
		request(&"gate")


func _on_gate_strength_changed(_gate: Vector2i, strength: int, _max_strength: int, change: int) -> void:
	if strength > 0 and change < 0:
		request(&"gate")


func _on_supply_cache_dropped(_cache_id: int, _world_position: Vector2, _lifetime: float) -> void:
	request(&"cache")


func _on_boon_offer_changed(offer: Array[StringName], _pending: int) -> void:
	if not offer.is_empty():
		request(&"boon")
		return
	_queue = _queue.filter(func(waiting: Array) -> bool: return waiting[0] != &"boon")
	if _current == &"boon":
		hide_card()


func _on_ultimate_skill_changed(ultimate_id: String) -> void:
	_has_ultimate = ultimate_id != "" and ultimate_id != "EMPTY"
