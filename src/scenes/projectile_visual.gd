class_name ProjectileVisual
extends Node2D

## The shot arrived at `at` on the map (not when its target died on the way).
signal landed(at: Vector2)

## Purely cosmetic flight-path visual for `tower_attacked` events (visual-only
## first pass per design/gdd/tower.md's "Projectile Types" section). Damage
## still resolves the way it always has via damage_status.gd's one-frame
## deferral — this node does NOT gate or delay damage delivery, matching
## Rule 20's "visual attack animations are cosmetic" framing.
##
## Deferred to a later, fully-scoped pass (not attempted here): HOMING
## re-acquisition when the original target dies before impact (this pass
## just dissipates), and instance pooling (spawned/freed per-shot like
## TowerInstance/MonsterInstance already are — acceptable at this project's
## current concurrent-tower scale, revisit if the GDD's 80 shots/sec peak
## becomes a real profiled cost). AoE detonation rings and per-element
## (fire/frost/poison/lightning/arcane) color ARE covered — see
## _spawn_aoe_ring() and ELEMENT_COLORS. Per-element flight-trail particles
## ARE covered — see ELEMENT_TRAIL_CONFIGS and _tail_points() for why
## lightning is deliberately excluded from the particle trail.

const FLIGHT_SPEED: float = 900.0   ## world units/sec — BALLISTIC/HOMING travel time
const BEAM_DURATION: float = 0.15   ## seconds a BEAM stays visible
const HOMING_ARC_HEIGHT: float = 24.0  ## world units, curve bulge at flight midpoint
const TAIL_FRACTION: float = 0.08   ## fraction of flight behind the head for the trailing tail
const JAGGED_SEGMENTS: int = 3      ## midpoints along lightning's tail, jittered every frame
const JAGGED_JITTER: float = 6.0    ## world units, max perpendicular offset per jagged midpoint

## design/gdd/tower.md "Archetype projectile color language" table.
## Support/AURA towers never fire a projectile (Rule 5a), so "support" was
## absent here until 2026-09-01, when hero-skill-build.md's UI Requirements
## ("Archetype identity per slot" — Support warm gold) needed a canonical
## color for a non-projectile consumer (hero_skill_build_screen.gd) — added
## here rather than a second, competing table, matching this constant's own
## established "the same visual vocabulary, every consumer" role (see its
## callers' doc comments across tower_instance.gd/aoe_ring_visual.gd/
## mission_scene.gd/tower_destroy_vfx.gd).
const ARCHETYPE_COLORS: Dictionary[String, Color] = {
	"physical": Color(0.494, 0.522, 0.565),   ## Fieldstone Grey — matches project palette
	"ranged": Color(0.42, 0.28, 0.16),        ## brown / wood / metal
	"elemental": Color(0.65, 0.85, 1.0),      ## ice blue — generic fallback for an unset/unrecognized element
	"support": Color(0.85, 0.7, 0.25),        ## warm gold — non-projectile archetype, added 2026-09-01
}

## design/gdd/tower.md "Elemental sub-type color language" table — Fire,
## Frost (MVP scope), Poison, Lightning (Vertical Slice scope), and Arcane
## (Alpha scope) all have real colors now. WeaponComponent.element for any
## unrecognized value falls through to ARCHETYPE_COLORS["elemental"] above.
const ELEMENT_COLORS: Dictionary[String, Color] = {
	"fire": Color(0.85, 0.35, 0.1),      ## red-orange
	"frost": Color(0.65, 0.85, 1.0),     ## ice blue / white
	"poison": Color(0.42, 0.8, 0.15),    ## acid green
	"lightning": Color(0.95, 0.9, 0.35), ## electric yellow / white
	"arcane": Color(0.55, 0.25, 0.75),   ## purple / violet
}

## design/gdd/tower.md "Elemental sub-type color language" table's own Visual
## signature column: fire=ember/heat, frost=crystalline/snowflake, poison=drip,
## arcane=geometric fragments/no physical material. Lightning ("jagged arc, no
## smooth trail") is deliberately absent — a smooth continuous particle trail
## would contradict its own defined signature; see _tail_points() for how
## lightning is differentiated instead.
## "orbit_min"/"orbit_max" (optional, default 0 via .get() in
## _start_trail_particles) drive CPUParticles2D.orbit_velocity — arcane's own
## "no physical material" signature: fragments circle the flight path instead
## of moving directly outward like the other 3 elements' straightforward drift.
const ELEMENT_TRAIL_CONFIGS: Dictionary[String, Dictionary] = {
	"fire": {
		"amount": 8, "lifetime": 0.3,
		"velocity_min": 5.0, "velocity_max": 20.0,
		"gravity": Vector2(0.0, -30.0),  ## embers drift upward
		"scale_min": 2.0, "scale_max": 4.0,
	},
	"frost": {
		"amount": 6, "lifetime": 0.35,
		"velocity_min": 5.0, "velocity_max": 15.0,
		"gravity": Vector2.ZERO,  ## crystalline fragments hang, don't drift
		"scale_min": 1.5, "scale_max": 3.0,
	},
	"poison": {
		"amount": 6, "lifetime": 0.4,
		"velocity_min": 5.0, "velocity_max": 10.0,
		"gravity": Vector2(0.0, 40.0),  ## drip particles fall
		"scale_min": 2.0, "scale_max": 3.5,
	},
	"arcane": {
		"amount": 7, "lifetime": 0.4,
		"velocity_min": 2.0, "velocity_max": 8.0,
		"gravity": Vector2.ZERO,  ## no physical material -- nothing pulls on it
		"scale_min": 2.0, "scale_max": 3.5,
		"orbit_min": 1.5, "orbit_max": 3.5,
	},
}

const AoeRingVisualScene: PackedScene = preload("res://src/scenes/AoeRingVisual.tscn")
const ArmoredHitSparkVFXScene: PackedScene = preload("res://src/scenes/ArmoredHitSparkVFX.tscn")

## Attack effects per weapon type (2026-12-08): head colours drawn in _draw().
const ARROW_SHAFT_COLOR: Color = Color(0.55, 0.4, 0.24)
const ARROW_TIP_COLOR: Color = Color(0.88, 0.9, 0.95)
const SHOT_COLOR: Color = Color(0.16, 0.15, 0.17)
const SHOT_SHINE_COLOR: Color = Color(0.62, 0.6, 0.62)

## Tower upgrade branches, slice 3: each TowerSpecialization path gives its
## shots a look of their own, so a glance at the fight tells a Mortar from a
## Rapid Shot. Visual only: damage, range and splash come from the path's
## component edits. Keys (all optional): "head" and "lob" multiply the style's
## AttackStyle params, "burst" scales the impact burst, "extra_arrows" draws
## that many extra arrows fanned beside the head, "motes" orbits small sparks
## round a magic orb, "crack" adds a BreachCrackVfx in the path colour on
## every hit.
const PATH_LOOKS: Dictionary[StringName, Dictionary] = {
	&"longbow": {"head": 1.4},
	&"volley": {"extra_arrows": 2},
	&"mortar": {"head": 1.5, "lob": 1.8, "burst": 1.6},
	&"rapid_shot": {"head": 0.75, "lob": 0.5},
	&"arcane_focus": {"head": 1.4, "burst": 1.3},
	&"spellweaver": {"motes": 3},
	&"earthshaker": {"head": 1.25, "lob": 1.3, "burst": 1.5},
	&"breacher": {"head": 1.1, "crack": true},
	&"keen_edge": {"head": 1.3, "burst": 1.3},
	&"twin_axes": {"head": 0.85, "extra_axes": 1},
	&"deep_hollow": {"head": 1.25, "burst": 1.25},
	&"restless_dead": {"head": 0.85, "motes": 2},
	&"long_shadows": {"burst": 1.1},
	&"deep_dusk": {"burst": 1.4},
	&"swollen_caps": {"head": 1.35, "burst": 1.2},
	&"drifting_spores": {"head": 0.85, "motes": 3},
}
const AXE_SPIN: float = 24.0      ## radians per second of a thrown axe
const VOLLEY_SPREAD: float = 6.0   ## px between fanned volley arrows, sideways
const MOTE_ORBIT: float = 9.0      ## px radius of the spellweaver motes' orbit


var _projectile_type: String = "BALLISTIC"
var _target_entity: Node2D = null   ## weak by convention — validity checked every frame, never assumed
var _target_last_known: Vector2 = Vector2.ZERO
var _start_position: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _flight_duration: float = 0.2
var _color: Color = Color.WHITE
var _aoe_radius: float = 0.0   ## world units; 0 = no detonation ring (BALLISTIC single-target or non-BALLISTIC)
var _element: String = ""      ## forwarded to the AoE ring for its own per-element particle burst
var _is_armored: bool = false  ## design/gdd/monster.md "Armored Hit Effect" — spawns a spark on arrival
var _style: StringName = AttackStyle.CANNON  ## AttackStyle look: head, arc, trail and impact burst
var _lob: float = 0.0          ## world px the BALLISTIC arc rises at mid-flight (screen-up)
var _heading: Vector2 = Vector2.RIGHT  ## current travel direction, for the arrow head and impact burst
var _dissipated: bool = false  ## HOMING target died mid-flight: fade out, no impact burst
var _path: StringName = &""    ## TowerSpecialization path of the firing tower ("" = none)
var _look: Dictionary = {}     ## PATH_LOOKS entry for _path (empty = the plain style look)
## Where on the map the shot started from: the foot of its tower. Its shadow runs
## from here to the target (ShotMarks sets it); the shot itself leaves the crown.
var ground_from: Vector2 = Vector2.ZERO

@onready var _line: Line2D = $Line2D
@onready var _trail_particles: CPUParticles2D = $TrailParticles2D


## archetype: FoundationComponent.archetype ("physical"/"ranged"/"elemental").
## projectile_type: WeaponComponent.projectile_type ("HOMING"/"BALLISTIC"/"BEAM").
## target: the live MonsterEntity being fired at — may already be null/freed
## by the time this is called (same-frame death race); handled gracefully.
## aoe_radius: world units (already cell-size-scaled by the caller). Only
## meaningful for BALLISTIC — WeaponComponent.aoe_radius_cells is BALLISTIC-only
## per its own doc comment, but this is re-checked at arrival time regardless.
## element: WeaponComponent.element — only consulted when archetype is
## "elemental"; ignored (and harmless if non-empty) for every other archetype.
## is_armored: tower_attacked's own is_armored flag (pre-resolved by Tower
## System — this node never reads monster state directly, matching D&S's
## own "never reads monster state directly" convention). Hero hits never
## set this — see ArmoredHitSparkVFX's own doc comment for why.
## style: AttackStyle look (arrow/cannon/magic/siege); empty resolves it from
## the archetype as a tier-1 weapon.
## path: the firing tower's TowerSpecialization path; picks a PATH_LOOKS
## variant of the style's look ("" or an unknown path = the plain look).
## Example: p.configure("physical", "BALLISTIC", from, monster, 0.0, "", false, AttackStyle.CANNON, &"mortar")
func configure(archetype: String, projectile_type: String, start_pos: Vector2, target: Node2D,
		aoe_radius: float = 0.0, element: String = "", is_armored: bool = false,
		style: StringName = &"", path: StringName = &"") -> void:
	_style = style if style != &"" else AttackStyle.resolve(archetype, 1)
	_path = path
	_look = PATH_LOOKS.get(path, {}) as Dictionary
	var look: Dictionary = AttackStyle.params(_style)
	_projectile_type = projectile_type
	_start_position = start_pos
	ground_from = start_pos
	global_position = start_pos
	_target_entity = target
	_target_last_known = target.global_position if is_instance_valid(target) else start_pos
	_aoe_radius = aoe_radius
	_element = element
	_is_armored = is_armored

	if archetype == "elemental" and ELEMENT_COLORS.has(element):
		_color = ELEMENT_COLORS[element]
	else:
		_color = ARCHETYPE_COLORS.get(archetype, Color.WHITE)
	_line.default_color = _color if _style == AttackStyle.MAGIC else look["trail_color"] as Color
	if is_instance_valid(target) and target.global_position != start_pos:
		_heading = (target.global_position - start_pos).normalized()
	z_index = 4

	if projectile_type == "BEAM":
		_flight_duration = BEAM_DURATION
		_line.width = 5.0
	else:
		_flight_duration = maxf(_start_position.distance_to(_target_last_known) / FLIGHT_SPEED, 0.05)
		_line.width = look["trail_width"] as float
		if projectile_type == "BALLISTIC":
			_lob = look["lob"] as float * (_look.get("lob", 1.0) as float)
		if ELEMENT_TRAIL_CONFIGS.has(element):
			_start_trail_particles(ELEMENT_TRAIL_CONFIGS[element] as Dictionary)
	PixelVfx.style_line(_line)


## Continuous emission (not one-shot like the AoE ring's burst) — particles
## stream from the projectile's current position every frame it's in flight.
## local_coords=false is required for a real trailing look: emitted particles
## must stay fixed in world space, not glued to the fast-moving emitter.
func _start_trail_particles(config: Dictionary) -> void:
	_trail_particles.amount = config["amount"] as int
	_trail_particles.lifetime = config["lifetime"] as float
	_trail_particles.one_shot = false
	_trail_particles.local_coords = false
	_trail_particles.direction = Vector2.RIGHT
	_trail_particles.spread = 180.0
	_trail_particles.initial_velocity_min = config["velocity_min"] as float
	_trail_particles.initial_velocity_max = config["velocity_max"] as float
	_trail_particles.gravity = config["gravity"] as Vector2
	_trail_particles.scale_amount_min = config["scale_min"] as float
	_trail_particles.scale_amount_max = config["scale_max"] as float
	_trail_particles.orbit_velocity_min = config.get("orbit_min", 0.0) as float
	_trail_particles.orbit_velocity_max = config.get("orbit_max", 0.0) as float
	_trail_particles.color = _color

	var ramp := Gradient.new()
	ramp.set_color(0, Color(_color, 1.0))
	ramp.set_color(1, Color(_color, 0.0))
	_trail_particles.color_ramp = ramp
	PixelVfx.style_particles(_trail_particles)

	_trail_particles.emitting = true


func _process(delta: float) -> void:
	_elapsed += delta
	var before: Vector2 = global_position
	match _projectile_type:
		"BEAM":
			_update_beam()
		"HOMING":
			_update_homing()
		_:
			_update_ballistic()
	var moved: Vector2 = global_position - before
	if moved.length_squared() > 0.01:
		_heading = moved.normalized()
	queue_redraw()
	if _elapsed >= _flight_duration:
		if not _dissipated:
			_spawn_impact_burst()
			landed.emit(_target_entity.global_position if is_beam() and is_instance_valid(_target_entity)
					else _target_last_known)
		if _projectile_type == "BALLISTIC" and _aoe_radius > 0.0:
			_spawn_aoe_ring()
		if _is_armored:
			_spawn_armored_spark()
		if _look.get("crack", false) and not _dissipated:
			_spawn_breach_crack()
		queue_free()


## Projectile head per AttackStyle: an arrow shaft with a steel tip, a dark
## iron ball (bigger for siege), or a glowing orb in the element colour.
## Beams have no head.
func _draw() -> void:
	if _projectile_type == "BEAM" or _dissipated:
		return
	var size: float = head_size()
	var batch := ShapeBatch.new()
	match _style:
		AttackStyle.ARROW:
			_draw_arrow(batch, Vector2.ZERO, size)
			var fan: Vector2 = _heading.orthogonal() * VOLLEY_SPREAD
			for i in range(_look.get("extra_arrows", 0) as int):
				var row: int = (i >> 1) + 1
				var offset: Vector2 = fan * float(row) * (1.0 if i % 2 == 0 else -1.0)
				_draw_arrow(batch, offset - _heading * 4.0 * float(row), size * 0.85)
		AttackStyle.MAGIC:
			batch.circle(Vector2.ZERO, size * 1.6, Color(_color, 0.3))
			batch.circle(Vector2.ZERO, size, Color(_color, 0.85))
			batch.circle(Vector2.ZERO, size * 0.45, Color(1.0, 1.0, 1.0, 0.95))
			var motes: int = _look.get("motes", 0) as int
			for i in range(motes):
				var angle: float = _elapsed * 14.0 + TAU * float(i) / float(motes)
				var at: Vector2 = Vector2.from_angle(angle) * MOTE_ORBIT
				batch.circle(at, 2.2, Color(1.0, 1.0, 1.0, 0.9))
				batch.circle(at, 3.6, Color(_color, 0.45))
		AttackStyle.SPIRIT:
			TowerSpirits.draw_wisp(self, Vector2.ZERO, size, -_heading, 1.0)
			for i: int in range(_look.get("motes", 0) as int):
				batch.circle(Vector2.from_angle(_elapsed * 14.0 + PI * i) * MOTE_ORBIT, 2.2, TowerSpirits.CORE)
		AttackStyle.SPORE:
			var glow: Color = AttackStyle.params(AttackStyle.SPORE)["flash"]
			batch.circle(Vector2.ZERO, size * 1.7, Color(glow, 0.28))
			batch.circle(Vector2.ZERO, size, ToadstoolVisual.SPORE_DARK)
			batch.circle(Vector2.ZERO, size * 0.72, glow)
			for i: int in range(2 + (_look.get("motes", 0) as int)):
				batch.circle(Vector2.from_angle(_elapsed * 9.0 + i * 2.4) * (MOTE_ORBIT + 2.0 * (i % 2)), 2.2, glow)
		AttackStyle.AXE:
			_draw_axe(batch, Vector2.ZERO, size, _elapsed * AXE_SPIN)
			for i: int in range(_look.get("extra_axes", 0) as int):
				_draw_axe(batch, _heading.orthogonal() * size * 1.1 - _heading * size, size, -_elapsed * AXE_SPIN)
		_:
			batch.circle(Vector2.ZERO, size, SHOT_COLOR)
			batch.circle(Vector2(-size, -size) * 0.35, size * 0.35, SHOT_SHINE_COLOR)
	batch.flush(self)


## The point on the map right under the shot.
func ground_point() -> Vector2:
	var t: float = clampf(_elapsed / _flight_duration, 0.0, 1.0)
	var under: Vector2 = ground_from.lerp(_target_last_known, t)
	if _projectile_type == "HOMING":
		var way: Vector2 = _target_last_known - _start_position
		under += way.orthogonal().normalized() * sin(t * PI) * HOMING_ARC_HEIGHT
	return under


## Which way the shot moves over the map.
func ground_direction() -> Vector2:
	return (_target_last_known - ground_from).normalized()


## True for a BEAM: it connects at once and has no head that flies.
func is_beam() -> bool:
	return _projectile_type == "BEAM"


## True when the shot hits a flyer, too high up to touch the ground.
func hits_in_the_air() -> bool:
	return is_instance_valid(_target_entity) and _target_entity is MonsterEntity \
			and not (_target_entity as MonsterEntity).has_feet_on_ground()


## Radius of the burst where the shot lands (world px).
func impact_size() -> float:
	return AttackStyle.params(_style)["impact"] as float * (_look.get("burst", 1.0) as float)


## AttackStyle look of the shot.
func get_style() -> StringName:
	return _style


## Element of the shot, "" for none.
func get_element() -> String:
	return _element


## Colour of the shot's element or archetype.
func get_color() -> Color:
	return _color


## On-screen head size: the style's AttackStyle "head" times the path look's
## "head" multiplier (1 with no branch).
## Example: a Mortar shell is 1.5x a plain cannon ball.
func head_size() -> float:
	return AttackStyle.params(_style)["head"] as float * (_look.get("head", 1.0) as float)


## One arrow: shaft, steel tip and fletching, `size` long, centred so its tip
## sits just ahead of `at` along the heading.
func _draw_arrow(batch: ShapeBatch, at: Vector2, size: float) -> void:
	var tail: Vector2 = at - _heading * size
	batch.line(tail, at, ARROW_SHAFT_COLOR, 2.0)
	var side: Vector2 = _heading.orthogonal() * 2.5
	batch.polygon(PackedVector2Array([at + _heading * 4.0, at + side, at - side]), ARROW_TIP_COLOR)
	batch.line(tail, tail - _heading * 3.0 + side, ARROW_TIP_COLOR, 1.5)
	batch.line(tail, tail - _heading * 3.0 - side, ARROW_TIP_COLOR, 1.5)


## A thrown axe `size` from its middle to the end of the haft, turned by `angle`.
func _draw_axe(batch: ShapeBatch, at: Vector2, size: float, angle: float) -> void:
	batch.pose = Transform2D(angle, Vector2.ONE * size, 0.0, at)
	batch.line(Vector2(0.0, 1.0), Vector2(0.0, -0.85), ARROW_SHAFT_COLOR, 0.2)
	for side: float in [-1.0, 1.0]:
		var blade := PackedVector2Array([Vector2(0.0, -0.72), Vector2(0.55 * side, -1.0), Vector2(0.72 * side, -0.5),
				Vector2(0.55 * side, 0.02), Vector2(0.0, -0.32)])
		batch.polygon(blade, SHOT_COLOR)
		batch.polyline(blade.slice(1, 4), ARROW_TIP_COLOR, 0.16)
	batch.pose = Transform2D.IDENTITY


## Attack effects per weapon type: the style's impact burst where the shot
## lands (the target's live position for HOMING, the aim point for BALLISTIC).
func _spawn_impact_burst() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var burst := AttackBurstVfx.new()
	burst.name = "ImpactBurst"
	parent.add_child(burst)
	burst.global_position = global_position
	burst.scale = Vector2.ONE * (_look.get("burst", 1.0) as float)
	burst.setup(_style, AttackBurstVfx.Kind.IMPACT, _color, _heading, _element)


## design/gdd/tower.md "AoE Detonation": plays on every BALLISTIC AoE arrival,
## including zero-damage detonations — this node has no knowledge of whether
## damage was actually dealt, it fires purely off the projectile's own visual
## arrival, which is exactly the always-play behavior the GDD requires.
func _spawn_aoe_ring() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var ring: Node2D = AoeRingVisualScene.instantiate()
	parent.add_child(ring)
	ring.global_position = global_position
	ring.configure(_aoe_radius, _color, _element)


## design/gdd/monster.md "Armored Hit Effect" — plays at the hit point on
## arrival, for every projectile_type (BALLISTIC/HOMING/BEAM alike), not
## just AoE hits. Uses the target's live position if it's still around,
## falling back to the last-known position if it died mid-flight (same
## fallback convention as _update_ballistic/_update_homing use already).
func _spawn_armored_spark() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var spark: Node2D = ArmoredHitSparkVFXScene.instantiate()
	parent.add_child(spark)
	spark.global_position = _target_entity.global_position if is_instance_valid(_target_entity) else _target_last_known


## Breacher path: every hit cracks armour open (BreachCrackVfx in the path
## colour, on top of the silver armoured-hit spark, if any), so its
## armour-piercing shows on unarmoured targets too.
func _spawn_breach_crack() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var crack := BreachCrackVfx.new()
	crack.name = "BreachCrack"
	parent.add_child(crack)
	crack.global_position = _target_entity.global_position if is_instance_valid(_target_entity) else _target_last_known
	crack.setup(TowerSpecialization.color_of(_path))


## Returns the Line2D points for the trailing tail: a plain straight segment
## for every element except lightning, which gets a jittered multi-point
## zigzag instead — "Jagged arc, no smooth trail" (tower.md's own Visual
## signature for lightning) means it must NOT look like the other elements'
## smooth line, so this is a real visual differentiator, not decoration.
## Jitter is recomputed fresh every frame (not cached), producing a flickering
## look distinct from every other projectile_type's stable line.
func _tail_points(tail_local: Vector2, head_local: Vector2) -> PackedVector2Array:
	if _element != "lightning":
		return PackedVector2Array([tail_local, head_local])
	var points := PackedVector2Array()
	points.append(tail_local)
	var segment: Vector2 = head_local - tail_local
	var perp: Vector2 = segment.orthogonal().normalized() if segment.length_squared() > 0.0 else Vector2.ZERO
	for i in range(1, JAGGED_SEGMENTS + 1):
		var along: float = float(i) / float(JAGGED_SEGMENTS + 1)
		var base: Vector2 = tail_local.lerp(head_local, along)
		var jitter: float = randf_range(-JAGGED_JITTER, JAGGED_JITTER)
		points.append(base + perp * jitter)
	points.append(head_local)
	return points


## Instant connection, persists for BEAM_DURATION, then cuts — no travel.
func _update_beam() -> void:
	var target_pos: Vector2 = _target_entity.global_position if is_instance_valid(_target_entity) else _target_last_known
	_line.points = _tail_points(to_local(_start_position), to_local(target_pos))


## Leads a BALLISTIC shot (2026-12-14): the shell flies to `aim` (where the
## monster will be) and lands after `flight_time` seconds, the same moment the
## logical shot deals its damage. Call after configure(); no-op for other types.
## Example: p.set_ballistic_aim(predicted_point, ProjectileManager.BASE_FLIGHT_TIME_SEC)
func set_ballistic_aim(aim: Vector2, flight_time: float) -> void:
	if _projectile_type != "BALLISTIC":
		return
	_target_last_known = aim
	_flight_duration = maxf(flight_time, 0.05)
	if aim != _start_position:
		_heading = (aim - _start_position).normalized()


## Straight flight path to the target's fire-time position (Rule 19: BALLISTIC
## continues to the last-known position, it does not re-track a moving target).
func _update_ballistic() -> void:
	var t: float = clampf(_elapsed / _flight_duration, 0.0, 1.0)
	global_position = ballistic_point(t)
	var tail_t: float = maxf(t - TAIL_FRACTION * (2.0 if _lob > 0.0 else 1.0), 0.0)
	var tail_pos: Vector2 = to_local(ballistic_point(tail_t))
	_line.points = _tail_points(tail_pos, Vector2.ZERO)


## Point along the BALLISTIC flight at progress t (0..1): a straight line to
## the aim point, raised screen-up by the style's lob so cannon and siege shot
## visibly arcs. Lands exactly on the aim point at t = 1.
## Example: ballistic_point(0.5) is the top of the arc.
func ballistic_point(t: float) -> Vector2:
	return _start_position.lerp(_target_last_known, t) + Vector2.UP * sin(t * PI) * _lob


## Curved flight path that tracks the live target each frame. If the target
## is freed mid-flight (died), dissipates on the spot — trail fades over the
## remaining short window, no detonation. Full re-acquisition-on-death
## (GDD Rule 19) is out of scope for this visual-only pass.
func _update_homing() -> void:
	if not is_instance_valid(_target_entity):
		_flight_duration = minf(_flight_duration, _elapsed + 0.2)
		_dissipated = true
		return
	_target_last_known = _target_entity.global_position

	var t: float = clampf(_elapsed / _flight_duration, 0.0, 1.0)
	var to_target: Vector2 = _target_last_known - _start_position
	var perp: Vector2 = to_target.orthogonal().normalized() if to_target.length_squared() > 0.0 else Vector2.ZERO

	var head_bulge: float = sin(t * PI) * HOMING_ARC_HEIGHT
	global_position = _start_position.lerp(_target_last_known, t) + perp * head_bulge

	var tail_t: float = maxf(t - TAIL_FRACTION, 0.0)
	var tail_bulge: float = sin(tail_t * PI) * HOMING_ARC_HEIGHT
	var tail_pos: Vector2 = to_local(_start_position.lerp(_target_last_known, tail_t) + perp * tail_bulge)
	_line.points = _tail_points(tail_pos, Vector2.ZERO)


