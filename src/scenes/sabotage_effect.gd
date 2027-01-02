class_name SabotageEffect
extends Node2D

## Saboteurs (2026-12-07, monster roles slice 2): what the player sees when a
## Goblin Saboteur jams a tower. Placed by MissionScene at the tower's position
## on GEventBus.tower_sabotaged; frees itself when the jam ends.
##   1. Flight (FLIGHT_SECONDS): a black jinx bomb with a fizzing fuse arcs
##      from the saboteur to the tower's crown.
##   2. Burst: a sickly green flash ring where it lands.
##   3. Jammed (the rest of the duration): grey-violet smoke wraps the crown,
##      green sparks crackle through it, a badge with a slashed cog and a red
##      countdown arc floats above the tower, a green ring pulses at its foot
##      and the tower itself takes a violet tint (TowerInstance.set_jammed),
##      so a silent tower reads as "jammed", not "idle", at the default zoom.
##   4. The last FADE_SECONDS fade everything out.
## A boss's Wrath throws nothing and leaves no jinx: the tower is dazed instead, amber
## stars circle its crown and the ring is amber (2027-01-02).
## Reduce Motion: the smoke holds still and the sparks stop flickering.

const FLIGHT_SECONDS: float = 0.4
const ARC_HEIGHT_PX: float = 60.0
const BURST_SECONDS: float = 0.25
const FADE_SECONDS: float = 0.3
## Default height of the crown above the tower's ground point, in screen px.
## A 3D tower replaces it with its own on-screen height (see setup()).
const CROWN_Y: float = -40.0
## The jam icon floats this far above the crown.
const ICON_RISE: float = 34.0
## Radius of the jam cog's backing badge (the cog and slash scale with it).
const ICON_RADIUS: float = 19.0
## The icon's centre stays at least this far below the top of the screen.
const ICON_SCREEN_MARGIN: float = 26.0
## The pulsing ring on the ground around a jammed tower's foot.
const GROUND_RING_RADIUS: float = 30.0
const GROUND_RING_SQUASH: float = 0.5
const GROUND_PULSE_SECONDS: float = 0.9
const BOMB_COLOR: Color = Color(0.12, 0.08, 0.16)
const FUSE_COLOR: Color = Color(1.0, 0.8, 0.3)
const JINX_COLOR: Color = Color(0.62, 1.0, 0.35)
const SMOKE_COLOR: Color = Color(0.3, 0.26, 0.38, 0.82)
const SLASH_COLOR: Color = Color(0.92, 0.2, 0.18)
const PUFF_COUNT: int = 9
const DAZE_COLOR: Color = Color(1.0, 0.76, 0.3)
const DAZE_STARS: int = 5
const DAZE_ORBIT: Vector2 = Vector2(26.0, 9.0)
const SPARK_COUNT: int = 5

var _time: float = 0.0
var _duration: float = 3.0
var _start: Vector2 = Vector2.ZERO
var _still: bool = false
var _painted: bool = false
var _dazed: bool = false
var _spark_seed: int = 0
var _rng := RandomNumberGenerator.new()
var _crown_y: float = CROWN_Y
var _held_tower: TowerInstance = null


## Starts the effect. start_local is the saboteur's position relative to this
## node (the tower); duration is how long the tower stays jammed.
## Example: fx.setup(monster_pos - tower_vis.position, 3.5)
func setup(start_local: Vector2, duration: float) -> void:
	_start = start_local
	_duration = maxf(duration, FLIGHT_SECONDS + FADE_SECONDS)
	_still = ReduceMotion.enabled()
	z_index = 5
	_crown_y = crown_y_for(get_parent())
	queue_redraw()


## Starts at the burst with no bomb thrown (a boss's Wrath shook the tower).
## Example: fx.setup_unthrown(4.0)
func setup_unthrown(duration: float) -> void:
	_dazed = true
	setup(Vector2.ZERO, duration + FLIGHT_SECONDS)
	_time = FLIGHT_SECONDS


## Screen-px height of the crown above the tower's ground point: 85% of a 3D
## tower's on-screen height (clamped 30-90 px), else CROWN_Y.
## Example: SabotageEffect.crown_y_for(tower_vis) -> -56.0
static func crown_y_for(tower: Node) -> float:
	var t: TowerInstance = tower as TowerInstance
	if t == null or t.get_model_3d() == null:
		return CROWN_Y
	return -clampf(t.get_layered_visual_bounds().size.y * 0.85, 30.0, 90.0)


## Seconds since the throw.
func get_elapsed() -> float:
	return _time


## True once the bomb has landed and the tower shows as jammed.
func is_jammed_phase() -> bool:
	return _time >= FLIGHT_SECONDS


## Brings the end forward: the tower works again in `seconds_left` s.
## Example: fx.shorten_to(1.2)
func shorten_to(seconds_left: float) -> void:
	_duration = minf(_duration, _time + maxf(seconds_left, 0.01))


## Ends the effect at once (the tower was sold or destroyed).
func stop() -> void:
	_release_tower()
	queue_free()


func _exit_tree() -> void:
	_release_tower()


## Tints the parent tower once the bomb lands (TowerInstance.set_jammed).
func _hold_tower() -> void:
	if _held_tower != null:
		return
	_held_tower = get_parent() as TowerInstance
	_painted = _dazed or PaintedVfx.play(self, &"Poison_Impact", Vector2(0.0, _crown_y), 46.0) != null
	if _held_tower != null:
		_held_tower.set_jammed(true)


func _release_tower() -> void:
	if _held_tower != null and is_instance_valid(_held_tower):
		_held_tower.set_jammed(false)
	_held_tower = null


func _process(delta: float) -> void:
	_time += delta
	if _time >= _duration:
		_release_tower()
		queue_free()
		return
	if is_jammed_phase():
		_hold_tower()
	if not _still:
		_spark_seed = int(_time / 0.08)
	queue_redraw()


func _draw() -> void:
	var crown := Vector2(0.0, _crown_y)
	if _time < FLIGHT_SECONDS:
		var t: float = _time / FLIGHT_SECONDS
		var p: Vector2 = _start.lerp(crown, t) + Vector2(0.0, -ARC_HEIGHT_PX * 4.0 * t * (1.0 - t))
		draw_circle(p, 8.0, BOMB_COLOR)
		draw_circle(p + Vector2(-2.5, -2.5), 2.6, Color(0.5, 0.45, 0.6))
		draw_line(p + Vector2(4.0, -5.0), p + Vector2(8.0, -11.0), Color(0.55, 0.4, 0.25), 2.0)
		draw_circle(p + Vector2(8.0, -11.0), 3.0 + sin(_time * 60.0), FUSE_COLOR)
		return
	var alpha: float = clampf((_duration - _time) / FADE_SECONDS, 0.0, 1.0)
	var since: float = _time - FLIGHT_SECONDS
	var grow: float = clampf(since / BURST_SECONDS, 0.0, 1.0)
	_draw_ground_ring(since, alpha * grow)
	if since < BURST_SECONDS and not _painted:
		var b: float = since / BURST_SECONDS
		draw_arc(crown, 14.0 + 40.0 * b, 0.0, TAU, 32, Color(JINX_COLOR, (1.0 - b) * 0.9), 4.0, true)
		draw_circle(crown, 20.0 * (1.0 - b), Color(1.0, 1.0, 0.85, 1.0 - b))
	if _dazed:
		_draw_daze(crown, since, alpha * grow)
	else:
		_draw_smoke(crown, since, alpha, grow)
	var icon_bob: float = 0.0 if _still else sin(since * 3.0) * 2.5
	var left: float = clampf((_duration - _time) / maxf(_duration - FLIGHT_SECONDS, 0.001), 0.0, 1.0)
	_draw_jam_icon(Vector2(0.0, icon_height(get_global_transform_with_canvas(), _crown_y - ICON_RISE) + icon_bob),
			alpha * grow, left)


## Five-pointed stars going round the crown.
func _draw_daze(crown: Vector2, since: float, alpha: float) -> void:
	for i: int in DAZE_STARS:
		var a: float = TAU * float(i) / float(DAZE_STARS) + (0.0 if _still else since * 3.2)
		var at: Vector2 = crown + Vector2(cos(a), sin(a)) * DAZE_ORBIT
		var size: float = 7.0 + 1.5 * sin(a)
		var star := PackedVector2Array()
		for k: int in 10:
			star.append(at + Vector2.from_angle(TAU * float(k) / 10.0 - PI * 0.5) * (size if k % 2 == 0 else size * 0.45))
		draw_colored_polygon(star, Color(DAZE_COLOR, alpha))
		star.append(star[0])
		draw_polyline(star, Color(0.3, 0.16, 0.05, alpha), 1.5, true)


func _draw_smoke(crown: Vector2, since: float, alpha: float, grow: float) -> void:
	for i: int in PUFF_COUNT:
		var a: float = TAU * float(i) / float(PUFF_COUNT) + (0.0 if _still else since * 0.9)
		var r: float = 22.0 * grow
		var bob: float = 0.0 if _still else sin(since * 2.3 + float(i) * 1.3) * 4.0
		var c := crown + Vector2(cos(a) * r, sin(a) * r * 0.55 + bob)
		draw_circle(c, (11.0 + float(i % 3) * 3.0) * grow, Color(SMOKE_COLOR, SMOKE_COLOR.a * alpha))
	var rng: RandomNumberGenerator = _rng
	rng.seed = _spark_seed
	for s: int in SPARK_COUNT:
		var p0 := crown + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-14.0, 10.0))
		var pts := PackedVector2Array([p0])
		for k: int in 3:
			pts.append(pts[pts.size() - 1] + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0)))
		draw_polyline(pts, Color(JINX_COLOR, alpha), 2.2, true)


## Height of the jam icon over the tower's foot: `wanted`, or lower where that would
## leave the top of the screen.
## Example: icon_height(Transform2D(0.0, Vector2(300, 60)), -90.0) == -34.0
static func icon_height(on_screen: Transform2D, wanted: float) -> float:
	var top: float = (on_screen * Vector2(0.0, wanted)).y
	return wanted + maxf(0.0, ICON_SCREEN_MARGIN - top) / on_screen.get_scale().y


## A pulsing jinx-green ring at the tower's foot: readable even when the
## crown smoke overlaps other towers or monsters.
func _draw_ground_ring(since: float, alpha: float) -> void:
	var pulse: float = 0.0 if _still else fposmod(since, GROUND_PULSE_SECONDS) / GROUND_PULSE_SECONDS
	var scale_y := Vector2(1.0, GROUND_RING_SQUASH)
	var color: Color = DAZE_COLOR if _dazed else JINX_COLOR
	draw_set_transform(Vector2.ZERO, 0.0, scale_y)
	draw_arc(Vector2.ZERO, GROUND_RING_RADIUS, 0.0, TAU, 40, Color(color, 0.75 * alpha), 3.0, true)
	if not _still:
		draw_arc(Vector2.ZERO, GROUND_RING_RADIUS * (1.0 + 0.45 * pulse), 0.0, TAU, 40,
				Color(color, 0.6 * (1.0 - pulse) * alpha), 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A dark badge with a cog and a red slash ("this tower is jammed"), ringed by
## a red arc that runs down with the jam (left = 1 at the start, 0 at the end).
func _draw_jam_icon(at: Vector2, alpha: float, left: float) -> void:
	var k: float = ICON_RADIUS / 11.5
	var pts := PackedVector2Array()
	var teeth: int = 8
	for i: int in teeth * 2:
		var a: float = TAU * float(i) / float(teeth * 2)
		var r: float = (9.0 if i % 2 == 0 else 6.5) * k
		pts.append(at + Vector2(cos(a), sin(a)) * r)
	draw_circle(at, ICON_RADIUS + 1.5, Color(0.0, 0.0, 0.0, 0.35 * alpha))
	draw_circle(at, ICON_RADIUS, Color(0.08, 0.06, 0.1, 0.85 * alpha))
	draw_arc(at, ICON_RADIUS + 3.0, -PI * 0.5, -PI * 0.5 + TAU * left, 32, Color(SLASH_COLOR, 0.95 * alpha), 3.0, true)
	draw_colored_polygon(pts, Color(0.82, 0.8, 0.76, alpha))
	draw_circle(at, 2.6 * k, Color(0.08, 0.06, 0.1, alpha))
	var d: float = 8.0 * k
	draw_line(at + Vector2(-d, d), at + Vector2(d, -d), Color(0.08, 0.06, 0.1, alpha), 7.0, true)
	draw_line(at + Vector2(-d, d), at + Vector2(d, -d), Color(SLASH_COLOR, alpha), 4.5, true)
