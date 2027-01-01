class_name FirstMissionHints
extends CoachCard

## Coaching for a player's first mission: pick a tower, put it on the marked spot, start
## the wave, use the hero, then what the time between waves is for. Each step is advanced
## by the real event it teaches, so a player who already knows moves past quickly. A
## CoachSpotlight frames what the step talks about.
##
## Shown once per install; the Tips switch in the settings turns it off or starts it over.
## Subscribes to EventBus, owns no gameplay state, never takes input. Mounted by MissionHud.

enum Step { NONE, BUILD, PLACE, READY, HERO, INTERMISSION, DONE }

## Step -> the screen rect to frame (no area for none). Set by MissionHud.
var target_source: Callable = func(_at_step: Step) -> Rect2: return Rect2()

var _step: Step = Step.NONE
var _spotlight: CoachSpotlight
## World-space square of the suggested build spot; no area when there is none.
var _spot: Rect2 = Rect2()


static func is_completed() -> bool:
	return _read(DONE_KEY, false)


static func mark_completed() -> void:
	_write(DONE_KEY, true)


## Clears the flag so the hints play again.
static func reset_completed() -> void:
	_write(DONE_KEY, false)


func _ready() -> void:
	super()
	name = "FirstMissionHints"
	_spotlight = CoachSpotlight.new()
	add_child(_spotlight)
	if is_completed() or not are_tips_enabled():
		_step = Step.DONE
		return
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.tower_blueprint_selected.connect(_on_tower_blueprint_selected)
	GEventBus.trap_selected.connect(_on_trap_selected)
	GEventBus.tower_placed.connect(_on_tower_placed)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)


func _exit_tree() -> void:
	if GEventBus.mission_phase_changed.is_connected(_on_mission_phase_changed):
		GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
		GEventBus.tower_blueprint_selected.disconnect(_on_tower_blueprint_selected)
		GEventBus.trap_selected.disconnect(_on_trap_selected)
		GEventBus.tower_placed.disconnect(_on_tower_placed)
		GEventBus.wave_started.disconnect(_on_wave_started)
		GEventBus.wave_completed.disconnect(_on_wave_completed)


func _process(delta: float) -> void:
	super(delta)
	_aim_spotlight()


func get_step() -> Step:
	return _step


## The grid-aligned spot for a `footprint` tower that sees the most road within
## `range_cells`: its world-space square, without area when nothing fits. Level ground
## only, where a tower costs its plain price. `routes` are cell paths; of equal spots the
## one nearest the middle of the first route wins.
static func best_spot(footprint: Vector2i, range_cells: float, routes: Array) -> Rect2:
	var road: Dictionary[Vector2i, bool] = {}
	for route: Array in routes:
		for cell: Vector2i in route:
			road[cell] = true
	if road.is_empty():
		return Rect2()
	var middle: Vector2 = GGrid.cell_to_world((routes[0] as Array)[(routes[0] as Array).size() / 2])
	var best := Rect2()
	var best_seen: int = 0
	for col: int in GGrid.get_grid_cols():
		for row: int in GGrid.get_grid_rows():
			var cell := Vector2i(col, row)
			if GGrid.get_height_level(cell) != 0 or not GGrid.is_footprint_placeable(cell, footprint):
				continue
			var center: Vector2 = GGrid.footprint_center(cell, footprint)
			var seen: int = 0
			for road_cell: Vector2i in road:
				if WorldRange.within(center, GGrid.cell_to_world(road_cell), range_cells):
					seen += 1
			if seen > best_seen or (seen == best_seen and seen > 0 \
					and center.distance_squared_to(middle) < best.get_center().distance_squared_to(middle)):
				best_seen = seen
				best = GGrid.square_rect(center, footprint)
	return best


static func keys_for(step: Step) -> Array[StringName]:
	match step:
		Step.BUILD:
			return [&"HINT_BUILD_TITLE", &"HINT_BUILD_BODY"]
		Step.PLACE:
			return [&"HINT_PLACE_TITLE", &"HINT_PLACE_BODY"]
		Step.READY:
			return [&"HINT_READY_TITLE", &"HINT_READY_BODY"]
		Step.HERO:
			return [&"HINT_HERO_TITLE", &"HINT_HERO_BODY"]
		Step.INTERMISSION:
			return [&"HINT_INTERMISSION_TITLE", &"HINT_INTERMISSION_BODY"]
	return [&"", &""]


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	match new_phase:
		"SCOUT":
			if _step == Step.NONE:
				_show(Step.BUILD)
		"MISSION_COMPLETE", "DEFEAT":
			_finish()


func _on_tower_blueprint_selected(blueprint_id: StringName) -> void:
	if _step != Step.BUILD and _step != Step.PLACE:
		return
	var data: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(blueprint_id) as TowerBlueprintData
	if data == null:
		return
	_spot = best_spot(data.foundation.footprint, data.focus.attack_range_cells, GPathfindingSystem.get_all_routes())
	if _step == Step.BUILD:
		_show(Step.PLACE)


## Traps go on the road, so the marked spot would mislead.
func _on_trap_selected(kind: StringName) -> void:
	if kind != &"" and _step == Step.PLACE:
		_show(Step.BUILD)


func _on_tower_placed(_payload: TowerPlacedEvent) -> void:
	if _step == Step.BUILD or _step == Step.PLACE:
		_show(Step.READY)


func _on_wave_started(wave_number: int, _total_waves: int, _difficulty: float) -> void:
	if wave_number == 1 and _step < Step.HERO:
		_show(Step.HERO, INFO_HOLD_SECONDS)


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	if _step == Step.HERO:
		_show(Step.INTERMISSION, INFO_HOLD_SECONDS)


func _show(step: Step, hold: float = INF) -> void:
	_step = step
	var keys: Array[StringName] = keys_for(step)
	show_card(keys[0], keys[1], hold)


func _on_hold_over() -> void:
	if _step == Step.INTERMISSION:
		_finish()
	else:
		hide_card()


func _finish() -> void:
	if _step == Step.DONE:
		return
	if _step != Step.NONE:
		mark_completed()
	_step = Step.DONE
	hide_card()


func _aim_spotlight() -> void:
	if _step == Step.PLACE and _spot.has_area():
		_spotlight.point_at(get_viewport().get_canvas_transform() * _spot, true)
		return
	_spotlight.point_at(target_source.call(_step) if visible else Rect2())
