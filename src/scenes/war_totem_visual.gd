class_name WarTotemVisual
extends Node2D

## One war totem on the map (war-totems spec 2027-01-03). MissionScene places it on
## GEventBus.war_totem_rose and drives it from the struck / ended / in-reach events.
##   1. setup(): it breaks out of the ground in dust while its ring opens to show
##      exactly how far its power reaches.
##   2. Standing: the ring breathes, waves of light run out to it and motes rise.
##   3. strike(): it jolts, splinters fly and the bar drops.
##   4. finish(): broken, it bursts; with the wave over, it sinks back. Then it frees itself.
## A bound pair: bind_to() hangs a chain of light between the two. topple() leaves one
## askew in the ground, its power out, under a ring that runs down; stand_up() raises it again.
## Ember and Frost hold towers: grip() runs a line of fire or cold to each one and sets
## flames or ice on its foot until the next pulse.
## The model lies in Hd2dScenery; all else is drawn here. Without scenery it is a flat
## post. Reduce Motion: a still ring and chain, no motes or jolt, few splinters.
##
## Example:
##   totem.setup(WarTotems.FURY, at, 176.0, 2.5, _terrain_lift, scenery)
##   totem.strike(3, 7)
##   totem.finish(true)

const MODEL_PATH: String = "res://assets/art/props3d/war_totem_%s.gltf"
## The models are one unit wide and about 1.6 high; world px per unit.
const MODEL_PX: float = 74.0
const MODEL_HEIGHT: float = 1.75
const JOLT_SECONDS: float = 0.2
const DUST_EVERY: float = 0.4
const SINK_SECONDS: float = 1.1
const WAVE_SECONDS: float = 1.6
const MOTES: int = 12
const MOTE_RISE: float = 46.0
const BAR_SIZE: Vector2 = Vector2(54.0, 8.0)
const BAR_RISE: float = 122.0
const HINT_DROP: float = 30.0
## A toppled one: how far it still stands out, how it leans, and its countdown ring.
const TOPPLED_SHARE: float = 0.85
const TOPPLED_LEAN: float = 1.05
const TOPPLE_SECONDS: float = 0.25
const COUNTDOWN_RADIUS: float = 46.0
const COUNTDOWN_COLOR: Color = Color(1.0, 0.95, 0.8)
const CHAIN_LIFT: float = 44.0
const CHAIN_SAG: float = 16.0
## Links on each totem's half of the chain.
const CHAIN_LINKS: int = 5
## How long a hold shows after a pulse, and the flames or ice spikes round a tower's foot.
const GRIP_SECONDS: float = 0.8
const GRIP_SPIKES: int = 7
const GRIP_RADIUS: Vector2 = Vector2(27.0, 13.0)
const GRIP_BEADS: int = 5
const WOOD_DARK: Color = Color(0.25, 0.14, 0.08)

enum State { RISING, STANDING, SINKING, BROKEN, TOPPLED }

var _state: State = State.RISING
var _kind: StringName = &""
var _color: Color = Color.WHITE
## The feet of the towers it holds, from this node, and the seconds that still shows.
var _held: Array = []
var _held_left: float = 0.0
var _reach: float = 176.0
var _rise_seconds: float = 1.0
## How far it stood out of the ground when its state began.
var _from_share: float = 0.0
var _toppled_seconds: float = 1.0
## The other totem of a bound pair, or null.
var _twin: WarTotemVisual = null
var _scenery: Hd2dScenery = null
var _ground: Vector3 = Vector3.ZERO
var _model: Node3D = null
var _hint: Label = null
var _splinters: Splinters = null
var _share: float = 1.0
var _still: bool = false
var _time: float = 0.0
var _state_time: float = 0.0
var _jolt: float = 0.0
var _dust_left: float = 0.0


## Raises a totem of `kind` at `center` (world units) whose power reaches `reach`.
## `lift_source` tells how far the terrain raises a point on screen.
func setup(kind: StringName, center: Vector2, reach: float, rise_seconds: float, lift_source: Callable,
		scenery: Hd2dScenery = null) -> void:
	_kind = kind
	_color = WarTotems.COLORS[kind]
	_reach = reach
	_rise_seconds = maxf(rise_seconds, 0.1)
	_scenery = scenery
	_still = ReduceMotion.enabled()
	position = center - Vector2(0.0, lift_source.call(center) if lift_source.is_valid() else 0.0)
	z_index = 1
	_splinters = Splinters.new()
	_splinters.stone_share = 0.3
	_splinters.z_index = 1
	add_child(_splinters)
	if scenery != null:
		_ground = scenery.to_world(center, scenery.ground_height(center))
		_model = (load(MODEL_PATH % kind) as PackedScene).instantiate() as Node3D
		scenery.get_dynamic_root().add_child(_model)
		for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
			(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
		if scenery.profile != null and scenery.profile.art_style == "painted":
			TowerModel3D.repaint(_model)
	_pose()


## Shows or hides the key hint.
func show_hint(shown: bool) -> void:
	shown = shown and (_state == State.RISING or _state == State.STANDING)
	if _hint == null and shown:
		_hint = _build_hint()
	if _hint != null:
		_hint.visible = shown


## True while the key hint is up.
func is_hint_shown() -> bool:
	return _hint != null and _hint.visible


## A blow landed; `blows_left` of `blows_total` remain.
func strike(blows_left: int, blows_total: int) -> void:
	_share = clampf(float(blows_left) / maxi(blows_total, 1), 0.0, 1.0)
	_jolt = 0.0 if _still else JOLT_SECONDS
	_splinters.scatter(2 if _still else 7, 0.75)


## Ember and Frost have hold of the towers whose feet are at `towers` (Vector2s from this node).
func grip(towers: Array) -> void:
	_held = towers
	_held_left = GRIP_SECONDS


## How many towers it is shown to hold.
func get_held_count() -> int:
	return _held.size() if _held_left > 0.0 and _state == State.STANDING else 0


## Hangs this totem's half of the chain towards its `twin`.
func bind_to(twin: WarTotemVisual) -> void:
	_twin = twin


## It fell alone and lies there for `seconds`, until its twin falls or it stands up.
func topple(seconds: float) -> void:
	_enter(State.TOPPLED)
	_toppled_seconds = maxf(seconds, 0.1)
	show_hint(false)
	_splinters.scatter(5 if _still else 18, 1.0)
	_add_dust(1.2)


## Its time ran out: it rises again, whole, over `rise_seconds`.
func stand_up(rise_seconds: float) -> void:
	_enter(State.RISING)
	_rise_seconds = maxf(rise_seconds, 0.1)
	_share = 1.0


## It is gone: `broken` by the player, or crumbled with the wave.
func finish(broken: bool) -> void:
	_enter(State.BROKEN if broken else State.SINKING)
	show_hint(false)
	if broken:
		if is_instance_valid(_model):
			_model.queue_free()
		_model = null
		_splinters.scatter(8 if _still else 30, 1.15)
		_add_dust(1.3)


## The 3D model, or null without scenery and once it is broken.
func get_model() -> Node3D:
	return _model


func get_state() -> State:
	return _state


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()


func _enter(state: State) -> void:
	_from_share = get_height_share()
	_state = state
	_state_time = 0.0


func _add_dust(strength: float) -> void:
	if _still:
		return
	var dust := TowerBuildDust.new()
	add_child(dust)
	dust.setup(strength, randi())


func _build_hint() -> Label:
	var label := Label.new()
	label.name = "TotemHint"
	label.text = tr("WAR_TOTEM_HINT")
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", TowerHealthBar.HINT_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 5
	add_child(label)
	label.size = label.get_minimum_size()
	label.position = Vector2(-label.size.x * 0.5, HINT_DROP)
	return label


func _process(delta: float) -> void:
	_time += delta
	_state_time += delta
	_jolt = maxf(0.0, _jolt - delta)
	_held_left = maxf(0.0, _held_left - delta)
	match _state:
		State.RISING:
			_dust_left -= delta
			if _dust_left <= 0.0:
				_dust_left = DUST_EVERY
				_add_dust(0.8)
			if _state_time >= _rise_seconds:
				_enter(State.STANDING)
				_add_dust(1.2)
		State.SINKING:
			if _state_time >= SINK_SECONDS:
				queue_free()
		State.BROKEN:
			if _state_time >= Splinters.CHIP_SECONDS:
				queue_free()
	_pose()
	queue_redraw()


## How far it stands out of the ground, 0 to 1.
func get_height_share() -> float:
	match _state:
		State.RISING:
			return lerpf(_from_share, 1.0, ease(clampf(_state_time / _rise_seconds, 0.0, 1.0), 0.6))
		State.SINKING:
			return _from_share * (1.0 - ease(clampf(_state_time / SINK_SECONDS, 0.0, 1.0), 2.0))
		State.TOPPLED:
			return lerpf(_from_share, TOPPLED_SHARE, clampf(_state_time / TOPPLE_SECONDS, 0.0, 1.0))
	return 1.0


func _pose() -> void:
	if not is_instance_valid(_model):
		return
	var shake: float = 0.0
	if not _still and (_state == State.RISING or _state == State.SINKING):
		shake = 1.5 * sin(_time * 47.0)
	var knock: float = sin(PI * _jolt / JOLT_SECONDS)
	# Leaning over its foot, it is pushed the other way to lie across its own spot.
	var aside: float = sin(_lean()) * 0.4 * MODEL_HEIGHT * MODEL_PX
	_model.position = _ground + Vector3(shake + aside, (get_height_share() - 1.0) * MODEL_HEIGHT * MODEL_PX, 0.0)
	_model.rotation.z = 0.12 * knock + _lean()
	_model.scale = Vector3(1.0 + 0.06 * knock, 1.0 - 0.1 * knock, 1.0 + 0.06 * knock) * MODEL_PX


## A toppled totem leans over, and straightens as it rises again.
func _lean() -> float:
	if _state == State.TOPPLED:
		return TOPPLED_LEAN * clampf(_state_time / TOPPLE_SECONDS, 0.0, 1.0)
	if _state == State.RISING and _from_share > 0.0:
		return TOPPLED_LEAN * (1.0 - clampf(_state_time / _rise_seconds, 0.0, 1.0))
	return 0.0


## This totem's half of the chain: a sagging line whose links run towards the twin.
## It hangs dark while either of the two is down.
func _draw_chain() -> void:
	if not is_instance_valid(_twin) or _state == State.SINKING:
		return
	var lit: bool = _state != State.TOPPLED and _twin.get_state() != State.TOPPLED
	var from := Vector2(0.0, -_chain_height())
	var to: Vector2 = _twin.position - position - Vector2(0.0, _twin._chain_height())
	var sag: float = CHAIN_SAG * (1.0 if lit else 2.2)
	var line := PackedVector2Array()
	for i: int in 13:
		line.append(_chain_point(from, to, sag, i / 24.0))
	var tint: Color = _color if lit else _color.darkened(0.55)
	draw_polyline(line, Color(_color.darkened(0.75), 0.6), 7.0, true)
	draw_polyline(line, Color(tint, 0.9), 2.5, true)
	var run: float = 0.5 if _still or not lit else fposmod(_time * 0.9, 1.0)
	for i: int in CHAIN_LINKS:
		draw_circle(_chain_point(from, to, sag, 0.5 * (i + run) / CHAIN_LINKS), 4.5, tint.lightened(0.3 if lit else 0.0), true, -1.0, true)


## The chain hangs at mid pole, and goes down with it.
func _chain_height() -> float:
	return CHAIN_LIFT * get_height_share() * cos(_lean())


func _chain_point(from: Vector2, to: Vector2, sag: float, t: float) -> Vector2:
	return from.lerp(to, t) + Vector2(0.0, sag * 4.0 * t * (1.0 - t))


## Beads run from the totem to each tower it holds, and its foot burns or freezes.
func _draw_grip() -> void:
	var from := Vector2(0.0, -CHAIN_LIFT)
	for foot: Vector2 in _held:
		var to: Vector2 = foot - Vector2(0.0, 12.0)
		draw_line(from, to, Color(_color.darkened(0.6), 0.45), 6.0, true)
		draw_line(from, to, Color(_color, 0.55), 2.0, true)
		for i: int in GRIP_BEADS:
			var t: float = (i + (0.5 if _still else fposmod(_time * 1.6, 1.0))) / GRIP_BEADS
			draw_circle(from.lerp(to, t), 3.5, _color.lightened(0.3), true, -1.0, true)
		draw_set_transform(foot, 0.0, Vector2(1.0, GRIP_RADIUS.y / GRIP_RADIUS.x))
		draw_circle(Vector2.ZERO, GRIP_RADIUS.x, Color(_color, 0.28), true, -1.0, true)
		draw_arc(Vector2.ZERO, GRIP_RADIUS.x, 0.0, TAU, 32, Color(_color, 0.9), 3.0, true)
		draw_set_transform(Vector2.ZERO)
		for i: int in GRIP_SPIKES:
			var root: Vector2 = foot + Vector2.from_angle(PI * (i + 0.5) / GRIP_SPIKES) * GRIP_RADIUS
			if _kind == WarTotems.EMBER:
				var lick: float = 0.0 if _still else sin(_time * 11.0 + i * 2.1)
				_draw_spike(root, 6.0, 21.0 + 5.0 * lick, 3.0 * lick, Color(0.95, 0.32, 0.06, 0.9))
				_draw_spike(root, 3.5, 12.0 + 3.5 * lick, 2.0 * lick, Color(1.0, 0.85, 0.35, 0.95))
			else:
				var lean: float = (root.x - foot.x) * 0.25
				_draw_spike(root, 5.0, 9.0 + 4.0 * (i % 3), lean, Color(0.36, 0.62, 0.86, 0.95))
				_draw_spike(root, 3.0, 7.0 + 3.5 * (i % 3), lean, Color(0.92, 0.98, 1.0, 0.95))


func _draw_spike(root: Vector2, half_width: float, height: float, lean: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([root - Vector2(half_width, 0.0), root + Vector2(lean, -height),
			root + Vector2(half_width, 0.0)]), color)


func _draw_toppled() -> void:
	draw_arc(Vector2.ZERO, _reach, 0.0, TAU, 72, Color(_color, 0.3), 2.0, true)
	if _scenery == null:
		draw_rect(Rect2(-12.0, -84.0 * get_height_share(), 24.0, 84.0 * get_height_share()), WOOD_DARK)
	var left: float = clampf(1.0 - _state_time / _toppled_seconds, 0.0, 1.0)
	draw_arc(Vector2.ZERO, COUNTDOWN_RADIUS, 0.0, TAU, 48, Color(0.1, 0.06, 0.02, 0.75), 11.0, true)
	if left > 0.0:
		draw_arc(Vector2.ZERO, COUNTDOWN_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * left, 48, COUNTDOWN_COLOR, 6.0, true)


func _draw() -> void:
	if _state != State.BROKEN:
		_draw_chain()
	if _state == State.TOPPLED:
		_draw_toppled()
		return
	var shown: float = get_height_share() if _state != State.BROKEN else 1.0 - clampf(_state_time / 0.45, 0.0, 1.0)
	if _state == State.BROKEN:
		if shown > 0.0 and not _still:  # its power blows outward
			draw_arc(Vector2.ZERO, _reach * (1.0 - 0.75 * shown), 0.0, TAU, 64, Color(_color, 0.9 * shown), 10.0 * shown, true)
		return
	var reach: float = _reach * (shown if _state == State.RISING else 1.0)
	draw_circle(Vector2.ZERO, reach, Color(_color, 0.09 * shown))
	var breath: float = 0.0 if _still else 0.15 * sin(_time * 3.0)
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 72, Color(_color.darkened(0.65), 0.45 * shown), 6.0, true)
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 72, Color(_color, (0.75 + breath) * shown), 3.0, true)
	if get_held_count() > 0:
		_draw_grip()
	if _state == State.STANDING and not _still:
		var wave: float = fposmod(_state_time, WAVE_SECONDS) / WAVE_SECONDS
		draw_arc(Vector2.ZERO, reach * wave, 0.0, TAU, 64, Color(_color, 0.55 * (1.0 - wave)), 4.0, true)
		for i: int in MOTES:
			var life: float = fposmod(_time * 0.45 + i * 0.618, 1.0)
			var at: Vector2 = Vector2.from_angle(i * 2.4) * reach * sqrt((i + 0.7) / MOTES) - Vector2(0.0, MOTE_RISE * life)
			var s: float = 4.5 * sin(PI * life)
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -1.6 * s), at + Vector2(s, 0.0), at + Vector2(0.0, 1.6 * s),
				at + Vector2(-s, 0.0)]) if s > 0.3 else PackedVector2Array([at, at + Vector2(1.0, 0.0), at + Vector2(0.0, 1.0)]),
				Color(_color.lightened(0.25), 0.8 * sin(PI * life)))
	if _scenery == null:
		draw_rect(Rect2(-12.0, -84.0 * shown, 24.0, 84.0 * shown), WOOD_DARK)
		draw_rect(Rect2(-9.0, -81.0 * shown, 18.0, 78.0 * shown), _color)
	if (is_hint_shown() or _share < 1.0) and _state != State.SINKING:
		var at := Vector2(-BAR_SIZE.x * 0.5, -BAR_RISE)
		draw_rect(Rect2(at - Vector2(2.0, 2.0), BAR_SIZE + Vector2(4.0, 4.0)), TowerHealthBar.BACK_COLOR)
		draw_rect(Rect2(at, Vector2(BAR_SIZE.x * _share, BAR_SIZE.y)), _color)
