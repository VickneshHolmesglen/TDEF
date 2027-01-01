class_name ShotMarks
extends MultiMeshInstance3D

## What tower shots do to the ground (2026-12-30): a shadow runs along under every
## arrow, ball and axe, a pool of light under every glowing orb, and where a shot
## lands it leaves a mark that fades after a few seconds. Cannon and siege shot dig
## holes, fire, lightning and arcane burn the road, ice leaves a frost star and
## poison a puddle. Arrows, axes, spirits and spores leave none.
## Looks only. No marks in water, nor under a monster hit in the air. A shot that lands on a
## mark of its own kind renews it, so a busy lane does not turn black.
## All of it lies in Hd2dScenery as one MultiMesh, so towers, hills and bodies hide
## it. A map without scenery has none. Reduce Motion keeps it: nothing here flashes.
## Example:
##   var marks := ShotMarks.new()
##   marks.setup(scenery)
##   marks.follow(projectile, tower_foot)

## Order used by shot_mark.gdshader.
enum Kind { SHADOW, GLOW, HOLE, BURN, FROST, SPLAT, NONE = -1 }

const SHADER: Shader = preload("res://src/shaders/shot_mark.gdshader")
const MAX_MARKS: int = 96
const MAX_SHADOWS: int = 96
const MARK_SECONDS: float = 7.0
const MARK_STRENGTH: float = 0.78
## Mark radius per px of the shot's impact burst.
const RADIUS_PER_BURST: float = 0.95
## A mark this close to a new one (in radii) is renewed instead.
const RENEW_WITHIN: float = 0.7
const SHADOW_STRENGTH: float = 0.6
## A shadow is this much wider and fainter HIGH_PX up in the air.
const HIGH_PX: float = 120.0
const SHADOW_PER_HEAD: float = 1.25
const HIGH_SPREAD: float = 0.5
const GLOW_PER_HEAD: float = 3.4
const GLOW_STRENGTH: float = 0.5
const HEIGHT_PX: float = 0.4
const SLOPE_STEP_PX: float = 6.0

const BURNING: PackedStringArray = ["fire", "lightning", "arcane"]
const GLOWING: Array[StringName] = [AttackStyle.MAGIC, AttackStyle.SPIRIT, AttackStyle.SPORE]

var _scenery: Hd2dScenery = null
var _shots: Array[ProjectileVisual] = []
## {at: Vector2, kind: Kind, radius, age, own: float, color: Color, pose: Transform3D}, oldest first.
var _marks: Array[Dictionary] = []


## Adds itself to the scenery's dynamic root.
func setup(scenery: Hd2dScenery) -> void:
	_scenery = scenery
	layers = Hd2dScenery.RENDER_LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Shadows move every frame; a fixed box saves working out the bounds each time.
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 1
	plane.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = MAX_MARKS + MAX_SHADOWS
	reset()
	_scenery.get_dynamic_root().add_child(self)


## Clears every mark and forgets the shots. Call after the scenery is built.
func reset() -> void:
	_shots.clear()
	_marks.clear()
	multimesh.visible_instance_count = 0


## Gives a shot its shadow and, where it lands, its mark. Call after configure().
## `foot`: the firing tower's spot on the map, which the shadow starts from.
func follow(shot: ProjectileVisual, foot: Vector2) -> void:
	shot.ground_from = foot
	shot.landed.connect(_on_shot_landed.bind(shot))
	if _shots.size() < MAX_SHADOWS and shot.head_size() > 0.0 and not shot.is_beam():
		_shots.append(shot)


## Marks still showing.
func get_mark_count() -> int:
	return _marks.size()


## Shots that have a shadow or a pool of light now.
func get_shadow_count() -> int:
	return _shots.size()


## The mark a shot of this look leaves, Kind.NONE for none.
## Example: ShotMarks.kind_of(AttackStyle.MAGIC, "frost") -> Kind.FROST
static func kind_of(style: StringName, element: String) -> Kind:
	if style == AttackStyle.CANNON or style == AttackStyle.SIEGE:
		return Kind.HOLE
	if style != AttackStyle.MAGIC:
		return Kind.NONE
	if BURNING.has(element):
		return Kind.BURN
	match element:
		"frost":
			return Kind.FROST
		"poison":
			return Kind.SPLAT
	return Kind.NONE


## What runs along under a shot of this look: a pool of light if it glows, else a shadow.
static func shadow_kind_of(style: StringName) -> Kind:
	return Kind.GLOW if GLOWING.has(style) else Kind.SHADOW


func _on_shot_landed(at: Vector2, shot: ProjectileVisual) -> void:
	var kind: Kind = kind_of(shot.get_style(), shot.get_element())
	if kind != Kind.NONE and not shot.hits_in_the_air():
		add_mark(at, kind, shot.impact_size() * RADIUS_PER_BURST, shot.get_color())


## Leaves a mark at a point on the map, or renews one of its kind close by.
## Example: marks.add_mark(at, ShotMarks.Kind.BURN, 24.0, Color.ORANGE)
func add_mark(at: Vector2, kind: Kind, radius: float, color: Color) -> void:
	if GGrid.is_wading(GGrid.world_to_cell(at)):
		return
	for i: int in _marks.size():
		var old: Dictionary = _marks[i]
		if old["kind"] == kind and at.distance_to(old["at"]) < maxf(radius, old["radius"]) * RENEW_WITHIN:
			if radius <= old["radius"]:
				at = old["at"]
				radius = old["radius"]
			_marks.remove_at(i)
			break
	if _marks.size() >= MAX_MARKS:
		_marks.pop_front()
	var own: float = fposmod(at.x * 0.137 + at.y * 0.071, 1.0)  # a renewed mark keeps its shape
	_marks.append({"at": at, "kind": kind, "radius": radius, "age": 0.0, "color": color, "own": own,
			"pose": _lying(at, Basis(Vector3.UP, own * TAU).scaled(Vector3.ONE * radius))})


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_age_marks(delta)
	_shots = _shots.filter(func(shot: Variant) -> bool:
		return is_instance_valid(shot) and not (shot as Node).is_queued_for_deletion())
	_draw_all()


func _age_marks(delta: float) -> void:
	for mark: Dictionary in _marks:
		mark["age"] += delta / MARK_SECONDS
	# Gone when they have faded, or when a flood rises over them.
	_marks = _marks.filter(func(mark: Dictionary) -> bool:
		return mark["age"] < 1.0 and not GGrid.is_wading(GGrid.world_to_cell(mark["at"])))


func _draw_all() -> void:
	var n: int = 0
	for mark: Dictionary in _marks:
		multimesh.set_instance_transform(n, mark["pose"])
		multimesh.set_instance_color(n, mark["color"])
		multimesh.set_instance_custom_data(n, Color(mark["age"], mark["kind"], MARK_STRENGTH, mark["own"]))
		n += 1
	for shot: ProjectileVisual in _shots:
		_draw_shadow(n, shot)
		n += 1
	multimesh.visible_instance_count = n


func _draw_shadow(n: int, shot: ProjectileVisual) -> void:
	var at: Vector2 = shot.ground_point()
	var high: float = clampf((at.y - _scenery.screen_lift(at) - shot.global_position.y) / HIGH_PX, 0.0, 1.0)
	var size: float = shot.head_size()
	var kind: Kind = shadow_kind_of(shot.get_style())
	var glows: bool = kind == Kind.GLOW
	var shape := Vector3.ONE * size * (GLOW_PER_HEAD if glows else SHADOW_PER_HEAD + HIGH_SPREAD * high)
	var turn := Basis.IDENTITY
	if shot.get_style() == AttackStyle.ARROW:
		var way: Vector2 = shot.ground_direction()
		turn = Basis(Vector3.UP, -way.angle())
		shape = Vector3(size * 0.75, 1.0, 3.5 + 1.5 * high)
	multimesh.set_instance_transform(n, _lying(at, turn * Basis.from_scale(shape)))
	multimesh.set_instance_color(n, shot.get_color())
	multimesh.set_instance_custom_data(n, Color(0.0, kind,
			(GLOW_STRENGTH if glows else SHADOW_STRENGTH) * (1.0 - 0.4 * high), 0.0))


## `shape` laid on the ground (or the river) at `at`, leaning with its slope.
func _lying(at: Vector2, shape: Basis) -> Transform3D:
	var middle: Vector3 = _surface(at)
	var right: Vector3 = _surface(at + Vector2(SLOPE_STEP_PX, 0.0)) - middle
	var down: Vector3 = _surface(at + Vector2(0.0, SLOPE_STEP_PX)) - middle
	var lean := Basis(Quaternion(Vector3.UP, down.cross(right).normalized()))
	return Transform3D(lean * shape, middle)


func _surface(at: Vector2) -> Vector3:
	var height: float = _scenery.ground_height(at)
	var terrain: TerrainSurface = _scenery.get_terrain()
	if terrain != null and GGrid.is_wading(GGrid.world_to_cell(at)):
		height = maxf(height, terrain.water_level())
	return _scenery.to_world(at, height + HEIGHT_PX)
