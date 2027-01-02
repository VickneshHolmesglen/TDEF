class_name FinalKillMoment
extends Node

## The kill that wins a mission plays in slow motion while the camera closes in
## on it (2026-12-29); the victory panel waits for seconds_left().
##
## The kill is recognised by order: WaveManager hears monster_died first and
## announces MISSION_COMPLETE from inside it, so the winning kill reaches this
## node right after that phase change, in the same frame. A mission that ends
## without a kill (the last monster gets through the gate, or the wave is cut
## short) has no moment.
## Time belongs to ImpactFeedback and the camera to BossEntranceCamera; this node
## only decides when. Reduce Motion keeps the slow motion and skips the camera.
##
## Usage:
##   var moment := FinalKillMoment.new()
##   moment.setup(impact, boss_entrance)
##   add_child(moment)

const WON_PHASE: String = "MISSION_COMPLETE"
const WAVE_END_SOURCE: String = "wave_end"
const GROUP_NAME: StringName = &"final_kill_moment"

var _impact: ImpactFeedback = null
var _kill_camera: BossEntranceCamera = null
var _won_frame: int = -1


## Real seconds until the victory panel may cover the kill (0 with none playing).
## Example: FinalKillMoment.seconds_left(get_tree()) -> 1.4
static func seconds_left(tree: SceneTree) -> float:
	var moment := tree.get_first_node_in_group(GROUP_NAME) as FinalKillMoment
	if moment == null or moment._impact == null:
		return 0.0
	return moment._impact.slow_motion_left()


## impact: slows time. kill_camera: closes in on the kill and returns.
func setup(impact: ImpactFeedback, kill_camera: BossEntranceCamera) -> void:
	_impact = impact
	_kill_camera = kill_camera


func _ready() -> void:
	add_to_group(GROUP_NAME)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_won_frame = Engine.get_process_frames() if new_phase == WON_PHASE else -1


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	if payload.kill_source == WAVE_END_SOURCE or _won_frame != Engine.get_process_frames():
		return
	_won_frame = -1
	_impact.slow_motion()
	GEventBus.final_kill_slowed.emit()
	_kill_camera.play(payload.world_position, GGrid.get_world_rect())


func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	if not payloads.is_empty():
		_on_monster_died(payloads.back())
