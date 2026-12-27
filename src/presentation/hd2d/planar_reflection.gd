class_name PlanarReflection
extends SubViewport

## Planar mirror for the painted water (ADR-0046): a second orthographic camera, mirrored
## about the water's surface, draws the world into this viewport and the water shaders
## read it back at the same screen position.
##
## The ground mesh is one-sided, so from below it hides nothing and no clip plane is
## needed. The mirror keeps its own shadowless sun on SUN_LAYER, so the shadow map
## is not drawn a second time. Its picture is upside down (a mirrored camera would be
## left-handed); the shaders read it at 1 - y.
##
## Example:
##   var mirror := PlanarReflection.new()
##   scenery.add_child(mirror)
##   mirror.setup(scenery_camera, scenery_sun, water_level)
##   mirror.sync()  # every frame, after the camera moved

## Render layer only the mirror's sun sits on and only the mirror's camera sees.
const SUN_LAYER: int = 1 << 12
## Mirror picture size as a share of the screen.
const RESOLUTION: float = 0.5

var _source: Camera3D = null
var _camera: Camera3D = null
var _level: float = 0.0


func setup(source: Camera3D, sun: DirectionalLight3D, level: float) -> void:
	name = "Reflection"
	_source = source
	_level = level
	transparent_bg = true
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	handle_input_locally = false
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

	# Plain light, no grading or glow: the water is graded with everything else.
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = source.environment.ambient_light_color
	env.ambient_light_energy = source.environment.ambient_light_energy
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = source.keep_aspect
	_camera.near = source.near
	_camera.far = source.far
	_camera.cull_mask = (source.cull_mask & ~sun.layers) | SUN_LAYER
	_camera.environment = env
	add_child(_camera)
	_camera.current = true

	var light := DirectionalLight3D.new()
	light.light_color = sun.light_color
	light.light_energy = sun.light_energy
	light.light_cull_mask = sun.light_cull_mask
	light.layers = SUN_LAYER
	light.rotation = sun.rotation
	add_child(light)
	sync()


## Follows the source camera and the screen size.
func sync() -> void:
	if _source == null or not _source.is_inside_tree():
		return
	var screen: Vector2 = _source.get_viewport().get_visible_rect().size
	var wanted: Vector2i = Vector2i((screen * RESOLUTION).ceil()).max(Vector2i(2, 2))
	if size != wanted:
		size = wanted
	_camera.size = _source.size
	_camera.global_transform = mirrored(_source.global_transform, _level)


## `t` mirrored about the plane y = level, with its up axis turned over so it stays a
## proper (right-handed) camera.
static func mirrored(t: Transform3D, level: float) -> Transform3D:
	var flip := Vector3(1.0, -1.0, 1.0)
	var basis := Basis(t.basis.x * flip, -(t.basis.y * flip), t.basis.z * flip)
	return Transform3D(basis, Vector3(t.origin.x, 2.0 * level - t.origin.y, t.origin.z))
