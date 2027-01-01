class_name RainSplashes
extends MultiMeshInstance3D

## Raindrops bursting on the ground and the rivers of a rainy map (2026-12-29).
## A fixed set of spots, each hit again and again by its own clock; the shader
## (rain_splash.gdshader) does all the moving, so the rain costs no script time
## and one draw call. The rings on the river belong to painted_water.gdshader.
## Example:
##   var splashes := RainSplashes.new()
##   scenery.add_child(splashes)
##   splashes.setup(scenery, Rect2(Vector2.ZERO, map_size), 600)

const SHADER: Shader = preload("res://src/shaders/rain_splash.gdshader")
## Half the width of one splash (px).
const RADIUS_PX: float = 10.0
## Seconds between two drops on the same spot.
const PERIOD: Vector2 = Vector2(0.9, 2.1)


## Strews `count` spots over `area` (2D map px) on `scenery`'s built terrain.
func setup(scenery: Hd2dScenery, area: Rect2, count: int) -> void:
	name = "WeatherRainSplashes"
	layers = Hd2dScenery.SUN_LAYER  # the river's mirror leaves them out
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	quad.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = count
	# The camera only pans, so facing it is one fixed tilt.
	var facing := Basis(Vector3.RIGHT, -deg_to_rad(scenery.profile.camera_pitch_deg)).scaled_local(Vector3.ONE * RADIUS_PX)
	var terrain: TerrainSurface = scenery.get_terrain()
	var rng := RandomNumberGenerator.new()
	rng.seed = scenery.profile.rng_seed
	for i: int in count:
		var at := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var wet: bool = terrain != null and terrain.is_water(at)
		var height: float = terrain.water_level() if wet else scenery.ground_height(at)
		multimesh.set_instance_transform(i, Transform3D(facing, scenery.to_world(at, height + RADIUS_PX * 0.6)))
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(PERIOD.x, PERIOD.y), 1.0 if wet else 0.0))
