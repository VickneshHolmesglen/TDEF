class_name PathTrapVisual
extends Node2D

## A laid path trap on the lane (2026-12-13). Spike Trap: a dark wooden
## plate bound with iron, with a 3x3 grid of spike holes. It drops in with a
## small bounce when laid; on each trigger the spikes shoot up, hold, then
## sink back; when charges run low the plate dims and a crack shows; the last
## charge crumbles it away.
##
## Presentation only: MissionScene spawns one per trap_placed and drives it
## from trap_triggered / trap_removed. Drawn with _draw() as a squashed plate
## so it lies on the tilted ground like SpawnPortal.
## Reduce Motion: no drop bounce; spikes still rise and sink (the gameplay cue).
##
## Example:
##   var vis := PathTrapVisual.new()
##   root.add_child(vis)
##   vis.position = trap_center
##   vis.configure(&"spike_trap", 15)
##   vis.trigger(14)

## Half-width of the plate in world units (a cell is 64).
const HALF_SIZE: float = 24.0
## Vertical squash of the plate (matches the tilted ground plane).
const Y_SQUASH: float = 0.55
## Spike height at full extension (world units, straight up the screen).
const SPIKE_HEIGHT: float = 20.0
const SPIKE_HALF_WIDTH: float = 3.6
const SPIKE_GRID: int = 3
## Spikes rise in this many seconds, hold, then sink.
const RISE_SECONDS: float = 0.06
const HOLD_SECONDS: float = 0.22
const SINK_SECONDS: float = 0.3
const DROP_SECONDS: float = 0.28
const BREAK_SECONDS: float = 0.45
## At or under this many charges the plate dims and shows a crack.
const LOW_CHARGES: int = 3
const COLOR_WOOD: Color = Color(0.38, 0.26, 0.16)
const COLOR_WOOD_LIGHT: Color = Color(0.5, 0.36, 0.22)
const COLOR_IRON: Color = Color(0.3, 0.31, 0.34)
const COLOR_OUTLINE: Color = Color(0.1, 0.07, 0.05, 0.95)
const COLOR_HOLE: Color = Color(0.06, 0.04, 0.03, 0.9)
const COLOR_STEEL: Color = Color(0.78, 0.8, 0.84)
const COLOR_STEEL_DARK: Color = Color(0.45, 0.47, 0.52)
const COLOR_BLOOD: Color = Color(0.62, 0.1, 0.08)

var kind: StringName = &""
var _charges: int = 0
var _max_charges: int = 1
## 0 = spikes down, 1 = fully up.
var _extend: float = 0.0
## 1 while the last hit drew blood (tip tint fades with the spikes).
var _bloodied: bool = false
var _spike_tween: Tween = null
var _broken: bool = false


## Sets the trap kind and its starting charges, and plays the drop-in.
func configure(trap_kind: StringName, charges: int) -> void:
	kind = trap_kind
	_charges = charges
	_max_charges = maxi(charges, 1)
	if ReduceMotion.enabled():
		scale = Vector2.ONE
	else:
		scale = Vector2(1.25, 1.25)
		modulate.a = 0.0
		var tw: Tween = create_tween().set_parallel(true)
		tw.tween_property(self, "scale", Vector2.ONE, DROP_SECONDS).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "modulate:a", 1.0, DROP_SECONDS * 0.5)
	queue_redraw()


## Charges left as last shown.
func get_charges() -> int:
	return _charges


## 0..1 spike extension (tests).
func get_extension() -> float:
	return _extend


## The trap fired on `hit_count` monsters and has `charges_left` left:
## spikes shoot up, hold and sink.
func trigger(charges_left: int, hit_count: int = 1) -> void:
	_charges = charges_left
	_bloodied = hit_count > 0
	if _spike_tween != null and _spike_tween.is_valid():
		_spike_tween.kill()
	_spike_tween = create_tween()
	_spike_tween.tween_method(_set_extend, _extend, 1.0, RISE_SECONDS)
	_spike_tween.tween_interval(HOLD_SECONDS)
	_spike_tween.tween_method(_set_extend, 1.0, 0.0, SINK_SECONDS).set_ease(Tween.EASE_IN)
	queue_redraw()


## Removes the trap: `broken` crumbles it (shrink, sink and fade), otherwise it frees at once.
func remove(broken: bool) -> void:
	if not broken:
		queue_free()
		return
	_broken = true
	_charges = 0
	queue_redraw()
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(0.6, 0.35), BREAK_SECONDS).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, BREAK_SECONDS)
	tw.chain().tween_callback(queue_free)


func _set_extend(value: float) -> void:
	_extend = value
	queue_redraw()


func _iso(x: float, y: float) -> Vector2:
	return Vector2(x, y * Y_SQUASH)


func _draw() -> void:
	var low: bool = _broken or _charges <= LOW_CHARGES
	var wood: Color = COLOR_WOOD.darkened(0.25) if low else COLOR_WOOD
	var h: float = HALF_SIZE
	var c: float = 5.0  # cut corners
	var plate := PackedVector2Array([
		_iso(-h + c, -h), _iso(h - c, -h), _iso(h, -h + c), _iso(h, h - c),
		_iso(h - c, h), _iso(-h + c, h), _iso(-h, h - c), _iso(-h, -h + c)])
	# Plate thickness: a dark lip below the top face.
	var lip := PackedVector2Array()
	for p: Vector2 in plate:
		lip.append(p + Vector2(0.0, 4.0))
	draw_colored_polygon(lip, COLOR_OUTLINE)
	draw_colored_polygon(plate, wood)
	# Planks: two lighter seams across the plate.
	for i: int in [-1, 1]:
		var y: float = float(i) * h / 3.0
		draw_line(_iso(-h + 2.0, y), _iso(h - 2.0, y), COLOR_WOOD_LIGHT.darkened(0.2 if low else 0.0), 1.5)
	# Iron bands at the left and right edges.
	for x: float in [-h + 6.0, h - 6.0]:
		draw_line(_iso(x, -h + 1.0), _iso(x, h - 1.0), COLOR_IRON, 3.0)
	var outline := plate.duplicate()
	outline.append(plate[0])
	draw_polyline(outline, COLOR_OUTLINE, 2.0)
	if low:
		# Crack running across the worn plate.
		draw_polyline(PackedVector2Array([_iso(-h * 0.7, -h * 0.5), _iso(-h * 0.2, -h * 0.1),
				_iso(0.05 * h, -h * 0.3), _iso(h * 0.5, h * 0.35)]), COLOR_OUTLINE, 1.6)
	_draw_spikes()


func _draw_spikes() -> void:
	var step: float = HALF_SIZE * 2.0 / float(SPIKE_GRID + 1)
	# Back rows first so front spikes overlap them.
	for row: int in range(SPIKE_GRID):
		for col: int in range(SPIKE_GRID):
			var base: Vector2 = _iso(-HALF_SIZE + step * float(col + 1), -HALF_SIZE + step * float(row + 1))
			draw_set_transform(base, 0.0, Vector2(1.0, Y_SQUASH))
			draw_circle(Vector2.ZERO, SPIKE_HALF_WIDTH + 0.8, COLOR_HOLE)
			draw_set_transform(Vector2.ZERO)
			var height: float = maxf(2.2, SPIKE_HEIGHT * _extend)
			var tip: Vector2 = base - Vector2(0.0, height)
			var left: Vector2 = base + Vector2(-SPIKE_HALF_WIDTH, 0.0)
			var right: Vector2 = base + Vector2(SPIKE_HALF_WIDTH, 0.0)
			draw_colored_polygon(PackedVector2Array([left, tip, base]), COLOR_STEEL)
			draw_colored_polygon(PackedVector2Array([base, tip, right]), COLOR_STEEL_DARK)
			if _bloodied and _extend > 0.3:
				var t: float = 0.35
				draw_colored_polygon(PackedVector2Array([tip.lerp(left, t), tip, tip.lerp(right, t)]), COLOR_BLOOD)
			draw_polyline(PackedVector2Array([left, tip, right]), COLOR_OUTLINE, 1.0)
