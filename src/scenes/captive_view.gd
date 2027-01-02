class_name CaptiveView
extends Node2D

## Draws the Captives (captives spec 2027-01-03): each villager's rigged 3D model in
## the mission scenery, the rope to the captor with a badge over the captive that shows
## their trade, a ring in the trade's colour at the foot of the tower they man, and the
## notes when they are freed and when they man a tower. Without a scenery (no 3D
## backdrop) a plain figure stands in. Reduce Motion: marker and rope hang still.

## Model size next to ordinary monsters.
const MODEL_SIZE: float = 0.85
const ROPE: Color = Color(0.87, 0.7, 0.42)
const ROPE_EDGE: Color = Color(0.2, 0.12, 0.05, 0.85)
const MARK: Color = Color(1.0, 0.84, 0.3)
const TRADE_COLORS: Dictionary[StringName, Color] = {
	Captives.TRADE_HAND: MARK,
	Captives.TRADE_SMITH: Color(1.0, 0.56, 0.3),
	Captives.TRADE_ELDER: Color(0.5, 0.82, 1.0),
}
const FREE_COLOR: Color = Color(0.75, 1.0, 0.6)
const ROPE_POINTS: int = 10
const ROPE_SAG_PX: float = 9.0
## Height of the hands that hold the rope, and of the marker over the captive.
const HAND_RISE: float = 20.0
const MARK_RISE: float = 66.0
## Villagers man their tower by this much of a warm ring at their feet.
const CREW_RING_RADIUS: float = 15.0

## Width of the rings round the towers a villager can be sent to.
const TARGET_RING_WIDTH: float = 3.0

## While the player picks where a villager goes: the tower they man, and the one pointed at.
## Set by MissionScene, Captives.NO_TOWER otherwise.
var sending_from: int = Captives.NO_TOWER
var send_to: int = Captives.NO_TOWER

var _captives: Captives = null
var _monster_manager: MonsterManager = null
var _scenery: Hd2dScenery = null
var _models: Dictionary[Captives.Captive, UnitModel3D] = {}
var _last: Dictionary[Captives.Captive, Vector2] = {}
var _age: float = 0.0


## Example: view.setup(captives, monster_manager)
func setup(captives: Captives, monster_manager: MonsterManager) -> void:
	_captives = captives
	_monster_manager = monster_manager


func _ready() -> void:
	GEventBus.captive_freed.connect(_on_freed)
	GEventBus.captive_manned_tower.connect(_on_manned_tower)
	GEventBus.wave_completed.connect(_on_wave_completed)


func _exit_tree() -> void:
	GEventBus.captive_freed.disconnect(_on_freed)
	GEventBus.captive_manned_tower.disconnect(_on_manned_tower)
	GEventBus.wave_completed.disconnect(_on_wave_completed)


## The scenery the models stand in; null hides them. Call again when it changes.
## Example: view.set_scenery(scenery)  # after scenery.build()
func set_scenery(scenery: Hd2dScenery) -> void:
	_free_models()
	_scenery = scenery


## The villager's model, or null without a scenery.
func get_model_3d(captive: Captives.Captive) -> UnitModel3D:
	return _models.get(captive)


func _process(delta: float) -> void:
	_age += delta
	var here: Array[Captives.Captive] = _captives.get_captives()
	for captive: Captives.Captive in _last.keys():
		if captive not in here:
			_forget(captive)
	for captive: Captives.Captive in here:
		var moved: Vector2 = captive.position - _last.get(captive, captive.position)
		_last[captive] = captive.position
		if not is_instance_valid(_scenery):
			continue
		if not _models.has(captive):
			_models[captive] = _build_model(captive.villager)
		_models[captive].advance(_scenery.to_world(captive.position, _scenery.ground_height(captive.position)),
				moved, delta, _scenery.get_z_stretch())
	queue_redraw()


func _build_model(villager: StringName) -> UnitModel3D:
	var model := UnitModel3D.new()
	model.name = "CaptiveModel3D"
	_scenery.get_dynamic_root().add_child(model)
	model.build(villager, MODEL_SIZE)
	return model


func _draw() -> void:
	_draw_sending()
	for captive: Captives.Captive in _captives.get_captives():
		var foot: Vector2 = _on_screen(captive.position)
		if not is_instance_valid(_scenery):
			draw_circle(foot - Vector2(0.0, 12.0), 9.0, MARK)
		match captive.state:
			Captives.State.ROPED:
				_draw_rope(captive, foot)
				_draw_mark(foot, captive.trade)
			Captives.State.CREW:
				draw_set_transform(foot, 0.0, Vector2(1.0, 0.5))
				draw_arc(Vector2.ZERO, CREW_RING_RADIUS, 0.0, TAU, 28, Color(TRADE_COLORS[captive.trade], 0.75), 2.5, true)
				draw_set_transform(Vector2.ZERO)


## Picking a tower for a villager: a ring round each one they can go to, a badge over
## everybody who would change places, and a dashed line to the tower pointed at.
func _draw_sending() -> void:
	var targets: Array[int] = _captives.get_send_targets(sending_from)
	if targets.is_empty():
		return
	var sent: Captives.Captive = _captives.crew_at(sending_from)
	var pulse: float = 0.0 if ReduceMotion.enabled() else 3.0 * sin(_age * 5.0)
	for id: int in targets:
		var at: Vector2 = _captives.tower_system.get_tower_position(id)
		var foundation: FoundationComponent = _captives.tower_system.placed_towers[id].foundation
		var radius: float = foundation.footprint.x * MonsterManager.CELL_SIZE * 0.55 + pulse
		draw_set_transform(_on_screen(at), 0.0, Vector2(1.0, 0.6))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, ROPE_EDGE, TARGET_RING_WIDTH * 2.0, true)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, FREE_COLOR, TARGET_RING_WIDTH * (1.6 if id == send_to else 1.0), true)
		draw_set_transform(Vector2.ZERO)
		var there: Captives.Captive = _captives.crew_at(id)
		if there != null:
			_draw_mark(_on_screen(there.position), there.trade)
	var foot: Vector2 = _on_screen(sent.position)
	_draw_mark(foot, sent.trade)
	if send_to in targets:
		var goal: Vector2 = _on_screen(_captives.tower_system.get_crew_spot(send_to))
		draw_line(foot, goal, ROPE_EDGE, 6.0, true)
		draw_dashed_line(foot, goal, FREE_COLOR, 3.0, 12.0)


func _draw_rope(captive: Captives.Captive, foot: Vector2) -> void:
	var captor: Vector2 = _monster_manager.get_monster_world_position(captive.captor_id)
	if captor == Vector2.INF:
		return
	var from: Vector2 = foot - Vector2(0.0, HAND_RISE)
	var to: Vector2 = _on_screen(captor) - Vector2(0.0, HAND_RISE)
	var sway: float = 0.0 if ReduceMotion.enabled() else 2.0 * sin(_age * 7.0)
	var line := PackedVector2Array()
	for i: int in ROPE_POINTS + 1:
		var t: float = float(i) / ROPE_POINTS
		line.append(from.lerp(to, t) + Vector2(0.0, sin(PI * t) * (ROPE_SAG_PX + sway)))
	draw_polyline(line, ROPE_EDGE, 5.5, true)
	draw_polyline(line, ROPE, 3.0, true)


## A badge over the captive with what they can do: arrows up for a farmhand (speed), a
## hammer for the smith, an eye for the elder.
func _draw_mark(foot: Vector2, trade: StringName) -> void:
	var bob: float = 0.0 if ReduceMotion.enabled() else 3.0 * sin(_age * 4.0)
	var at: Vector2 = foot - Vector2(0.0, MARK_RISE + bob)
	var color: Color = TRADE_COLORS[trade]
	draw_circle(at, 15.0, Color(0.12, 0.08, 0.05, 0.88))
	draw_arc(at, 15.0, 0.0, TAU, 32, color, 2.0, true)
	draw_set_transform(at)
	match trade:
		Captives.TRADE_SMITH:
			draw_line(Vector2(-6.0, 8.0), Vector2(2.0, -3.0), color, 3.0, true)
			draw_line(Vector2(-3.5, -7.5), Vector2(7.5, 0.5), color, 6.0, true)
		Captives.TRADE_ELDER:
			draw_polyline(_eye_outline(), color, 2.2, true)
			draw_circle(Vector2.ZERO, 3.2, color)
		_:
			for y: float in [0.0, 7.0]:
				draw_polyline(PackedVector2Array([Vector2(-6.5, y), Vector2(0.0, y - 6.5), Vector2(6.5, y)]), color, 3.0, true)
	draw_set_transform(Vector2.ZERO)


## An almond, its corners 9 px left and right of the middle.
func _eye_outline() -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i: int in 17:
		var angle: float = TAU * i / 16.0
		outline.append(Vector2(9.0 * cos(angle), 5.5 * sin(angle) * absf(sin(angle))))
	return outline


func _on_screen(at: Vector2) -> Vector2:
	var terrain: bool = is_instance_valid(_scenery) and _scenery.get_terrain() != null
	return at - Vector2(0.0, _scenery.screen_lift(at) if terrain else 0.0)


func _on_freed(at: Vector2, _villager: StringName) -> void:
	_note(at, tr("CAPTIVE_FREED"))
	_hop_at(at)


func _on_manned_tower(tower_id: int, at: Vector2, _trade: StringName) -> void:
	_note(at, tr("CAPTIVE_MANS_TOWER") % _captives.tower_system.crew_line(tower_id))
	_hop_at(at)


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	for model: UnitModel3D in _models.values():
		model.play_hop()


func _note(at: Vector2, text: String) -> void:
	TowerOverchargeGlow.spawn_note(self, _on_screen(at) - Vector2(0.0, MARK_RISE), text, FREE_COLOR)


func _hop_at(at: Vector2) -> void:
	for captive: Captives.Captive in _models:
		if captive.position == at:
			_models[captive].play_hop()


func _forget(captive: Captives.Captive) -> void:
	_last.erase(captive)
	if _models.has(captive):
		if is_instance_valid(_models[captive]):
			_models[captive].queue_free()
		_models.erase(captive)


func _free_models() -> void:
	for captive: Captives.Captive in _last.keys():
		_forget(captive)


# The models live in the scenery, outside this subtree: free them with the view.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_models()
