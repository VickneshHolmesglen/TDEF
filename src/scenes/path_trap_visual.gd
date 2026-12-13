class_name PathTrapVisual
extends Node2D

## A laid path trap on the lane (2026-12-13). Spike Trap: a dark wooden
## plate bound with iron, with a 3x3 grid of spike holes. It drops in with a
## small bounce when laid; on each trigger the spikes shoot up, hold, then
## sink back; when charges run low the plate dims and a crack shows; the last
## charge crumbles it away.
## Every kind shows a small charges-left badge at its front-right (slice 3).
## Tar Pit (slice 2): a glossy black pool with an amber rim; each pulse sends
## a ripple ring out and pops a bubble. Bear Trap: a pair of toothed iron
## jaws lying open on a chain plate; a catch snaps them shut, holds for the
## root time, then they spring open again.
## Barricade (2026-12-14): a palisade of sharpened stakes lashed to a cross
## beam, standing across the lane (set_lane_horizontal picks the axis). Each
## strike shakes it; stakes fall away as its toughness drops (5 at full,
## at least 2 until it breaks); breaking it crumbles it like the others.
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
const COLOR_TAR: Color = Color(0.07, 0.06, 0.07)
const COLOR_TAR_SHEEN: Color = Color(0.32, 0.3, 0.36, 0.85)
const COLOR_TAR_RIM: Color = Color(0.42, 0.27, 0.1)
const COLOR_PAN: Color = Color(0.72, 0.56, 0.24)
## Bear Trap jaw radius (world units) and tooth count per jaw.
const JAW_RADIUS: float = 21.0
const JAW_TEETH: int = 6
## Tar ripple and jaw snap timings.
const TAR_RISE_SECONDS: float = 0.08
const TAR_SINK_SECONDS: float = 0.4
const SNAP_SECONDS: float = 0.05
const REOPEN_SECONDS: float = 0.25
## Charges-left badge (slice 3): a small dark disc with the count, at the plate's front-right.
const BADGE_RADIUS: float = 8.0
const BADGE_FONT_SIZE: int = 11
const COLOR_BADGE: Color = Color(0.08, 0.06, 0.05, 0.85)
const COLOR_BADGE_TEXT: Color = Color(0.98, 0.93, 0.78)
const COLOR_BADGE_LOW: Color = Color(1.0, 0.45, 0.35)
## Barricade stakes: count at full toughness, height and half-width (world units).
const STAKE_COUNT: int = 5
const STAKE_MIN: int = 2
const STAKE_HEIGHT: float = 42.0
const STAKE_HALF_WIDTH: float = 5.0
## Across a left-right lane the stakes stagger this far sideways (world
## units) so the ones behind still show between the ones in front.
const STAKE_STAGGER: float = 5.0
## Across a left-right lane the wall also slants (x per unit of y) so it shows
## its width instead of lining up end-on into a single pole.
const STAKE_SLANT: float = 0.55
const COLOR_ROPE: Color = Color(0.72, 0.62, 0.4)
## Barricade shake on a strike: side sway in world units and its timing.
const SHAKE_PIXELS: float = 3.0
const SHAKE_SECONDS: float = 0.3

var kind: StringName = &""
## The kind's TrapResource.effect ("spikes", "tar", "snare"); picks the look.
var effect: String = "spikes"
## Seconds the jaws stay shut after a catch (the root time).
var _hold_seconds: float = HOLD_SECONDS
var _charges: int = 0
var _max_charges: int = 1
## 0 = spikes down, 1 = fully up.
var _extend: float = 0.0
## 1 while the last hit drew blood (tip tint fades with the spikes).
var _bloodied: bool = false
var _spike_tween: Tween = null
var _broken: bool = false
## Barricade: true when the lane runs left-right on screen (the palisade then
## stands front-to-back across it).
var _lane_horizontal: bool = true


## Sets the trap kind and its starting charges, and plays the drop-in.
func configure(trap_kind: StringName, charges: int) -> void:
	kind = trap_kind
	var res: TrapResource = PathTraps.catalog().get(trap_kind) as TrapResource
	effect = res.effect if res != null else "spikes"
	_hold_seconds = HOLD_SECONDS
	if effect == "snare" and res != null:
		_hold_seconds = maxf(HOLD_SECONDS, minf(res.effect_seconds, res.rearm_seconds - REOPEN_SECONDS))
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
## spikes shoot up, hold and sink (tar ripples, jaws snap shut and reopen).
func trigger(charges_left: int, hit_count: int = 1) -> void:
	_charges = charges_left
	_bloodied = hit_count > 0
	if _spike_tween != null and _spike_tween.is_valid():
		_spike_tween.kill()
	_spike_tween = create_tween()
	match effect:
		"tar":
			_spike_tween.tween_method(_set_extend, 0.0, 1.0, TAR_RISE_SECONDS)
			_spike_tween.tween_method(_set_extend, 1.0, 0.0, TAR_SINK_SECONDS).set_ease(Tween.EASE_OUT)
		"snare":
			_spike_tween.tween_method(_set_extend, _extend, 1.0, SNAP_SECONDS)
			_spike_tween.tween_interval(_hold_seconds)
			_spike_tween.tween_method(_set_extend, 1.0, 0.0, REOPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		"barricade":
			_extend = 1.0
			_spike_tween.tween_method(_set_extend, 1.0, 0.0, SHAKE_SECONDS)
		_:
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


## Barricade: which way the lane runs through this cell, so the palisade
## stands across it. Call after configure(); other kinds ignore it.
func set_lane_horizontal(horizontal: bool) -> void:
	_lane_horizontal = horizontal
	queue_redraw()


## Barricade stakes still standing for the shown toughness (tests).
func stakes_standing() -> int:
	if _broken:
		return 0
	return clampi(ceili(float(STAKE_COUNT) * float(_charges) / float(_max_charges)), STAKE_MIN, STAKE_COUNT)


func _set_extend(value: float) -> void:
	_extend = value
	queue_redraw()


func _iso(x: float, y: float) -> Vector2:
	return Vector2(x, y * Y_SQUASH)


func _draw() -> void:
	match effect:
		"tar":
			_draw_tar()
		"snare":
			_draw_snare()
		"barricade":
			_draw_barricade()
		_:
			_draw_plate()
	_draw_charges_badge()


## Badge centre in local space (tests and the driver).
func get_badge_center() -> Vector2:
	return _iso(HALF_SIZE * 0.9, HALF_SIZE * 0.75)


## The count of charges left on a small disc at the plate's front-right; the
## number turns red at LOW_CHARGES or fewer. Hidden once the trap crumbles.
func _draw_charges_badge() -> void:
	if _broken:
		return
	var center: Vector2 = get_badge_center()
	draw_circle(center, BADGE_RADIUS, COLOR_BADGE)
	draw_arc(center, BADGE_RADIUS, 0.0, TAU, 16, COLOR_OUTLINE, 1.2, true)
	var font: Font = ThemeDB.fallback_font
	var text: String = str(_charges)
	var size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, BADGE_FONT_SIZE)
	var color: Color = COLOR_BADGE_LOW if _charges <= LOW_CHARGES else COLOR_BADGE_TEXT
	var baseline := Vector2(center.x - size.x * 0.5, center.y + font.get_ascent(BADGE_FONT_SIZE) * 0.5 - 1.0)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE, color)


func _draw_plate() -> void:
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


## Squashed ellipse outline points around `center` (world units).
func _ellipse(center: Vector2, rx: float, ry: float, points: int = 20) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in points:
		var a: float = TAU * float(i) / float(points)
		out.append(center + Vector2(cos(a) * rx, sin(a) * ry * Y_SQUASH))
	return out


func _draw_tar() -> void:
	var low: bool = _broken or _charges <= LOW_CHARGES
	var h: float = HALF_SIZE
	# Lumpy pool: an amber-brown rim of spilled pitch, then the black pool.
	var rim := _ellipse(Vector2.ZERO, h + 2.0, h + 1.0, 24)
	for i: int in rim.size():
		rim[i] *= 1.0 + 0.06 * sin(float(i) * 2.3)
	draw_colored_polygon(rim, COLOR_TAR_RIM.darkened(0.3 if low else 0.0))
	var pool := _ellipse(Vector2.ZERO, h - 2.0, h - 3.0, 24)
	draw_colored_polygon(pool, COLOR_TAR)
	var outline := rim.duplicate()
	outline.append(rim[0])
	draw_polyline(outline, COLOR_OUTLINE, 2.0)
	# Glossy sheen highlights (fewer as it dries out).
	draw_colored_polygon(_ellipse(Vector2(-h * 0.35, -h * 0.3 * Y_SQUASH), h * 0.32, h * 0.12, 12), COLOR_TAR_SHEEN)
	if not low:
		draw_colored_polygon(_ellipse(Vector2(h * 0.3, h * 0.25 * Y_SQUASH), h * 0.16, h * 0.07, 10), COLOR_TAR_SHEEN)
	# Resting bubbles.
	for b: Vector3 in [Vector3(0.25, -0.2, 3.0), Vector3(-0.15, 0.3, 2.2), Vector3(0.5, 0.1, 1.8)]:
		var bp: Vector2 = Vector2(b.x * h, b.y * h * Y_SQUASH)
		draw_arc(bp, b.z, PI, TAU, 8, COLOR_TAR_SHEEN, 1.2)
	if _extend > 0.0:
		# Pulse: a ripple ring spreading out and a bubble swelling and popping.
		var r: float = lerpf(h * 0.3, h * 1.05, 1.0 - _extend)
		var ring := _ellipse(Vector2.ZERO, r, r, 20)
		ring.append(ring[0])
		draw_polyline(ring, Color(COLOR_TAR_SHEEN, 0.9 * _extend), 2.0)
		draw_circle(Vector2(h * 0.1, -2.0), 2.0 + 5.0 * _extend, Color(0.16, 0.14, 0.18, _extend))
		draw_arc(Vector2(h * 0.1, -2.0), 2.0 + 5.0 * _extend, PI * 1.1, PI * 1.6, 6, Color(0.55, 0.52, 0.6, _extend), 1.4)


func _draw_snare() -> void:
	var low: bool = _broken or _charges <= LOW_CHARGES
	var iron: Color = COLOR_IRON.darkened(0.25) if low else COLOR_IRON
	var steel: Color = COLOR_STEEL.darkened(0.3) if low else COLOR_STEEL
	# Chain anchor plate and spring bar under the jaws.
	var plate := _ellipse(Vector2.ZERO, 9.0, 9.0, 12)
	draw_colored_polygon(plate, iron)
	var bar_w: float = JAW_RADIUS + 5.0
	draw_line(Vector2(-bar_w, 0.0), Vector2(bar_w, 0.0), COLOR_OUTLINE, 5.0)
	draw_line(Vector2(-bar_w, 0.0), Vector2(bar_w, 0.0), iron, 3.0)
	for x: float in [-bar_w, bar_w]:
		draw_circle(Vector2(x, 0.0), 3.4, COLOR_OUTLINE)
		draw_circle(Vector2(x, 0.0), 2.4, steel)
	# Brass trigger pan in the middle (pressed flat while shut).
	var pan := _ellipse(Vector2(0.0, 1.0 * _extend), 7.0, 7.0, 12)
	draw_colored_polygon(pan, COLOR_PAN.darkened(0.3 if low else 0.0))
	pan.append(pan[0])
	draw_polyline(pan, COLOR_OUTLINE, 1.4)
	# Two half-ring jaws hinged on the bar. Open (0) they lie flat, one
	# towards the camera and one away; shut (1) both stand up and meet, the
	# front one a little lower so the interlocking teeth of both show.
	for side: float in [-1.0, 1.0]:
		var stand: float = 0.92 if side < 0.0 else 0.78
		var drop: float = 0.0 if side < 0.0 else 3.0
		var shade: Color = steel if side > 0.0 else steel.darkened(0.2)
		var points := PackedVector2Array()
		for i: int in range(JAW_TEETH * 2 + 1):
			var a: float = PI * float(i) / float(JAW_TEETH * 2)
			var x: float = -cos(a) * JAW_RADIUS
			var depth: float = sin(a) * JAW_RADIUS
			# Flat: depth goes along the ground (squashed); shut: straight up.
			points.append(Vector2(x, side * depth * Y_SQUASH).lerp(Vector2(x, drop - depth * stand), _extend))
		# Teeth: triangles pointing into the jaw, offset by one slot between
		# the two jaws so they interlock.
		var first: int = 1 if side > 0.0 else 2
		for i: int in range(first, points.size() - 1, 2):
			var p: Vector2 = points[i]
			var along: Vector2 = (points[i + 1] - points[i - 1]) * 0.28
			var inward: Vector2 = (Vector2(0.0, drop) - p).normalized() * 6.0
			var tooth := PackedVector2Array([p - along, p + inward, p + along])
			draw_colored_polygon(tooth, shade.lightened(0.15))
			tooth.append(tooth[0])
			draw_polyline(tooth, COLOR_OUTLINE, 1.2)
		draw_polyline(points, COLOR_OUTLINE, 7.0)
		draw_polyline(points, shade, 4.0)
	if _extend > 0.5 and not _broken:
		# Snap flash at the meeting point.
		draw_circle(Vector2(0.0, -JAW_RADIUS * 0.85), 4.0 * _extend, Color(1.0, 0.95, 0.8, 0.5 * _extend))
	if low:
		draw_line(Vector2(-6.0, 4.0), Vector2(5.0, -2.0), COLOR_OUTLINE, 1.4)


## The palisade: STAKE_COUNT slots across the lane, back to front; slots
## whose stake has fallen show a splintered stump. A cross beam and rope
## lashings tie the standing stakes; a strike sways the whole wall.
func _draw_barricade() -> void:
	var low: bool = _broken or _charges <= LOW_CHARGES
	var wood: Color = COLOR_WOOD.darkened(0.2) if low else COLOR_WOOD
	var light: Color = COLOR_WOOD_LIGHT.darkened(0.2) if low else COLOR_WOOD_LIGHT
	var sway: float = sin(_extend * PI * 5.0) * SHAKE_PIXELS * _extend
	var standing: int = stakes_standing()
	# Which slots keep their stake: drop them from the ends inwards, alternating.
	var fallen: Array[int] = []
	var order: Array[int] = [0, STAKE_COUNT - 1, 1, STAKE_COUNT - 2, 2]
	for i: int in STAKE_COUNT - standing:
		fallen.append(order[i])
	# The lane is drawn unsquashed, so the wall spans most of its width:
	# up the screen across a left-right lane, sideways across an up-down one.
	var span: float = HALF_SIZE * 1.1
	var bases: Array[Vector2] = []
	for i: int in STAKE_COUNT:
		var t: float = lerpf(-span, span, float(i) / float(STAKE_COUNT - 1))
		var stagger: float = STAKE_STAGGER * (1.0 if i % 2 == 0 else -1.0)
		bases.append(Vector2(t * STAKE_SLANT + stagger, t) if _lane_horizontal else Vector2(t, stagger * 0.4))
	# Shadow strip on the ground under the wall.
	draw_line(bases[0] + Vector2(3.0, 3.0), bases[STAKE_COUNT - 1] + Vector2(3.0, 3.0), Color(0.0, 0.0, 0.0, 0.3), 12.0)
	var beam_y: float = -STAKE_HEIGHT * 0.45
	var tops: Array[Vector2] = []
	for i: int in STAKE_COUNT:
		var base: Vector2 = bases[i]
		if fallen.has(i):
			# Splintered stump.
			var stump := PackedVector2Array([base + Vector2(-STAKE_HALF_WIDTH, 0.0), base + Vector2(-STAKE_HALF_WIDTH, -6.0),
					base + Vector2(-1.0, -9.0), base + Vector2(1.5, -5.0), base + Vector2(STAKE_HALF_WIDTH, -7.5),
					base + Vector2(STAKE_HALF_WIDTH, 0.0)])
			draw_colored_polygon(stump, wood.darkened(0.15))
			stump.append(stump[0])
			draw_polyline(stump, COLOR_OUTLINE, 1.2)
			continue
		# Stakes lean a little more the lower the toughness.
		var lean: float = sway + (0.0 if not low else (2.5 if i % 2 == 0 else -2.0))
		var height: float = STAKE_HEIGHT - float(i % 2) * 4.0
		var tip: Vector2 = base + Vector2(lean, -height)
		var shoulder: float = height - 7.0
		var poly := PackedVector2Array([
			base + Vector2(-STAKE_HALF_WIDTH, 0.0),
			base + Vector2(-STAKE_HALF_WIDTH + lean * shoulder / height, -shoulder),
			tip,
			base + Vector2(STAKE_HALF_WIDTH + lean * shoulder / height, -shoulder),
			base + Vector2(STAKE_HALF_WIDTH, 0.0)])
		draw_colored_polygon(poly, wood)
		# Lit left face.
		draw_colored_polygon(PackedVector2Array([poly[0], poly[1], tip, base + Vector2(lean * 0.5, -shoulder * 0.5)]), light)
		poly.append(poly[0])
		draw_polyline(poly, COLOR_OUTLINE, 1.4)
		tops.append(base + Vector2(lean * 0.45, beam_y))
	# Cross beam and rope lashings over the standing stakes.
	if tops.size() >= 2:
		draw_line(tops[0], tops[tops.size() - 1], COLOR_OUTLINE, 6.0)
		draw_line(tops[0], tops[tops.size() - 1], light.darkened(0.1), 3.5)
		for p: Vector2 in tops:
			draw_line(p + Vector2(-STAKE_HALF_WIDTH, -2.0), p + Vector2(STAKE_HALF_WIDTH, 2.0), COLOR_ROPE, 1.6)
	if low and tops.size() >= 1:
		# Crack down the middle stake.
		var mid: Vector2 = tops[tops.size() / 2]
		draw_polyline(PackedVector2Array([mid + Vector2(-1.0, -8.0), mid + Vector2(1.5, -2.0), mid + Vector2(-1.0, 4.0)]), COLOR_OUTLINE, 1.3)
