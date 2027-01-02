class_name CampaignMap
extends Control

## The country Mission Select plays in: a painted map with a road from the
## Sanctuary through every mission in campaign order
## (design/quick-specs/campaign-map-2026-12-26.md). The road is solid as far as
## the player may go and dashed beyond; mist lies over what is still locked.
## A pennant marks the next map to clear.
##
## Example:
##   map.add_stop(stop, entry.map_position, true, false)  # open, not cleared
##   map.arrive()  # the road grows to the newest open map

const ART: Texture2D = preload("res://assets/art/campaign_map/campaign_map.png")
const MIST_SHADER: Shader = preload("res://src/shaders/campaign_mist.gdshader")
## The Sanctuary's gate on ART, as a share of its size (campaign_map.py paints it there).
const SANCTUARY_POSITION: Vector2 = Vector2(0.062, 0.825)
const STEPS_PER_LEG: int = 8
## Size of the opening the mist leaves around an open map, in px.
const CLEAR_RADIUS_PX: float = 118.0
## Matches the array size in campaign_mist.gdshader.
const MAX_OPENINGS: int = 24
const ARRIVE_SECONDS: float = 1.1
const ROAD_COLOR: Color = Color(0.96, 0.85, 0.6)
const ROAD_EDGE_COLOR: Color = Color(0.3, 0.19, 0.12, 0.9)
const ROAD_AHEAD_COLOR: Color = Color(0.9, 0.88, 0.84, 0.75)
const ROAD_PX: float = 6.0
## The road ahead is a row of short dashes, one gap as long as a dash.
## How far the road swings to one side between two stops, as a share of the leg.
const BEND: float = 0.13
const PENNANT_BOB_PX: float = 3.0

## Maps the road had reached when it was last shown; kept while the game runs, so the
## road grows on the first look and after a new map opens.
static var _seen_open_count: int = -1

var _stops: Array[CampaignStop] = []
var _positions: PackedVector2Array = []
## Stops the road reaches, counted from the Sanctuary.
var _open_count: int = 0
## Index of the first open map not cleared yet, -1 when there is none.
var _next: int = -1
## 0 to 1: how far the last open leg is drawn.
var _arrival: float = 1.0
var _mist: ColorRect
var _road: Control
var _pennant: Control
var _arrive_tween: Tween = null


func _init() -> void:
	clip_contents = true
	var art := TextureRect.new()
	art.texture = ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	_add_layer(art)
	_mist = ColorRect.new()
	var material_mist := ShaderMaterial.new()
	material_mist.shader = MIST_SHADER
	_mist.material = material_mist
	_add_layer(_mist)
	_road = Control.new()
	_road.draw.connect(_draw_road)
	_add_layer(_road)
	_pennant = Control.new()
	_pennant.z_index = 1  # over the stops, which are added later
	_pennant.draw.connect(_draw_pennant)
	_add_layer(_pennant)
	resized.connect(_layout)


func _ready() -> void:
	set_process(not ReduceMotion.enabled())
	_layout()


func _process(_delta: float) -> void:
	_pennant.position.y = sin(Time.get_ticks_msec() * 0.004) * PENNANT_BOB_PX


## Adds the campaign's next map at `at` (a share of the map's size). Call in
## campaign order.
func add_stop(stop: CampaignStop, at: Vector2, open: bool, cleared: bool) -> void:
	if open and _open_count == _stops.size():
		_open_count += 1
	if open and not cleared and _next < 0:
		_next = _stops.size()
	_stops.append(stop)
	_positions.append(at)
	add_child(stop)
	_layout()


## The road runs on to the newest open map and the mist draws back from it; at
## once with Reduce Motion, or when the player has seen it get that far before.
func arrive() -> void:
	if _arrive_tween != null:
		_arrive_tween.kill()
	var news: bool = _open_count != _seen_open_count
	_seen_open_count = _open_count
	if not news or ReduceMotion.enabled() or not is_inside_tree():
		_set_arrival(1.0)
		return
	_set_arrival(0.0)
	GEventBus.cue_requested.emit(&"campaign_road_laid")
	_arrive_tween = create_tween()
	_arrive_tween.tween_method(_set_arrival, 0.0, 1.0, ARRIVE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## How many maps the solid road reaches.
func get_open_count() -> int:
	return _open_count


## The stop under the pennant, or null once every open map is cleared.
func get_next_stop() -> CampaignStop:
	return _stops[_next] if _next >= 0 else null


## `points` with one more between each two, off to alternate sides, so the road
## winds. campaign_map.py keeps the same line clear of trees.
static func with_bends(points: PackedVector2Array) -> PackedVector2Array:
	var bent := PackedVector2Array()
	for i: int in points.size() - 1:
		var leg: Vector2 = points[i + 1] - points[i]
		var side: float = BEND if i % 2 == 0 else -BEND
		bent.append_array([points[i], points[i] + leg * 0.5 + leg.orthogonal() * side])
	if not points.is_empty():
		bent.append(points[points.size() - 1])
	return bent


## A smooth road through `points`, `STEPS_PER_LEG` pieces between each two; it
## passes through every one of them (Catmull-Rom).
static func road_through(points: PackedVector2Array) -> PackedVector2Array:
	var road := PackedVector2Array()
	for i: int in points.size() - 1:
		var before: Vector2 = points[maxi(i - 1, 0)]
		var after: Vector2 = points[mini(i + 2, points.size() - 1)]
		for step: int in STEPS_PER_LEG:
			road.append(points[i].cubic_interpolate(points[i + 1], before, after, float(step) / STEPS_PER_LEG))
	if not points.is_empty():
		road.append(points[points.size() - 1])
	return road


func _add_layer(layer: Control) -> void:
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _layout() -> void:
	for i: int in _stops.size():
		var corner: Vector2 = _positions[i] * size - CampaignStop.MEDALLION_CENTER
		_stops[i].position = corner.clamp(Vector2.ZERO, (size - CampaignStop.STOP_SIZE).max(Vector2.ZERO)).round()
	_link_focus()
	_refresh_mist()
	_road.queue_redraw()
	_pennant.queue_redraw()


## Arrow keys and the gamepad step to the stop that lies most directly that
## way; the engine's own guess skips over stops that don't sit in a grid. At
## the edge of the map its guess stands, so the rest of the screen is reached.
func _link_focus() -> void:
	if not is_inside_tree():
		return
	var points := PackedVector2Array()
	for i: int in _stops.size():
		points.append(_stop_point(i))
	var sides: Dictionary[Side, Vector2] = {
		SIDE_LEFT: Vector2.LEFT, SIDE_RIGHT: Vector2.RIGHT, SIDE_TOP: Vector2.UP, SIDE_BOTTOM: Vector2.DOWN,
	}
	for i: int in _stops.size():
		for side: Side in sides:
			var target: int = nearest_toward(points, i, sides[side])
			_stops[i].set_focus_neighbor(side, _stops[i].get_path_to(_stops[target]) if target >= 0 else NodePath())


## Index of the point most directly `toward` a side of `points[from]`, -1 when
## none lies within 45 degrees of it.
## Example: nearest_toward([Vector2(0, 0), Vector2(9, 1)], 0, Vector2.RIGHT) == 1
static func nearest_toward(points: PackedVector2Array, from: int, toward: Vector2) -> int:
	var best: int = -1
	var best_cost: float = INF
	for i: int in points.size():
		var offset: Vector2 = points[i] - points[from]
		var ahead: float = offset.dot(toward)
		var aside: float = absf(offset.dot(toward.orthogonal()))
		if ahead <= 0.0 or aside > ahead:
			continue
		if ahead + aside < best_cost:
			best_cost = ahead + aside
			best = i
	return best


## Where stop `index` stands now, in px; the edge of the map can push it inward.
func _stop_point(index: int) -> Vector2:
	return _stops[index].position + CampaignStop.MEDALLION_CENTER


func _set_arrival(value: float) -> void:
	_arrival = value
	_refresh_mist()
	_road.queue_redraw()


func _refresh_mist() -> void:
	var openings := PackedVector3Array()
	var gate: Vector2 = SANCTUARY_POSITION * size
	openings.append(Vector3(gate.x, gate.y, CLEAR_RADIUS_PX))
	for i: int in mini(_open_count, MAX_OPENINGS - 1):
		var point: Vector2 = _stop_point(i)
		openings.append(Vector3(point.x, point.y, CLEAR_RADIUS_PX * (_arrival if i == _open_count - 1 else 1.0)))
	var shader: ShaderMaterial = _mist.material as ShaderMaterial
	shader.set_shader_parameter("opening_count", openings.size())
	openings.resize(MAX_OPENINGS)
	shader.set_shader_parameter("openings", openings)
	shader.set_shader_parameter("motion", 0.0 if ReduceMotion.enabled() else 1.0)
	_mist.visible = _open_count < _stops.size() or _arrival < 1.0


func _draw_road() -> void:
	var points := PackedVector2Array([SANCTUARY_POSITION * size])
	for i: int in _stops.size():
		points.append(_stop_point(i))
	var road: PackedVector2Array = road_through(with_bends(points))
	# Two pieces of road per leg: stop to bend, bend to stop.
	var open_end: int = roundi((_open_count - 1 + _arrival) * 2.0 * STEPS_PER_LEG) if _open_count > 0 else 0
	var travelled: PackedVector2Array = road.slice(0, open_end + 1)
	if travelled.size() >= 2:
		_road.draw_polyline(travelled, ROAD_EDGE_COLOR, ROAD_PX + 4.0, true)
		_road.draw_polyline(travelled, ROAD_COLOR, ROAD_PX, true)
	var dashes := PackedVector2Array()
	for i: int in range(open_end + 1, road.size() - 1, 2):
		dashes.append_array([road[i], road[i + 1]])
	if not dashes.is_empty():
		_road.draw_multiline(dashes, ROAD_EDGE_COLOR, ROAD_PX)
		_road.draw_multiline(dashes, ROAD_AHEAD_COLOR, ROAD_PX - 2.5)


## A small banner planted beside the next map's medallion.
func _draw_pennant() -> void:
	if _next < 0:
		return
	var foot: Vector2 = _stop_point(_next) + Vector2(-CampaignStop.MEDALLION_PX * 0.5 - 3.0, 4.0)
	var top: Vector2 = foot + Vector2(0.0, -40.0)
	_pennant.draw_line(foot, top, ROAD_EDGE_COLOR, 5.0, true)
	_pennant.draw_line(foot, top, ROAD_COLOR, 2.0, true)
	var cloth := PackedVector2Array([top, top + Vector2(-24.0, 3.0), top + Vector2(-17.0, 9.0), top + Vector2(-24.0, 16.0), top + Vector2(0.0, 18.0)])
	_pennant.draw_colored_polygon(cloth, Color(0.8, 0.2, 0.18))
	cloth.append(top)
	_pennant.draw_polyline(cloth, ROAD_EDGE_COLOR, 1.5, true)
