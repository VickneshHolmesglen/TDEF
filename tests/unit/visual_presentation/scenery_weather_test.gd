extends GdUnitTestSuite

## Weather and mood per map, slice 1 (2026-12-11): Hd2dScenery builds the
## profile's weather layers (Ashfields: rising embers + falling ash) in
## every art style, scaled by weather_density.

const GAP_PROFILE := "res://assets/data/hd2d/the_gap_scenery.tres"
const ASHFIELDS_PROFILE := "res://assets/data/hd2d/the_ashfields_scenery.tres"
const MIREFEN_PROFILE := "res://assets/data/hd2d/the_mirefen_scenery.tres"
const DUSKWOOD_PROFILE := "res://assets/data/hd2d/the_duskwood_scenery.tres"
const SURFACE_TEST := "res://tests/unit/visual_presentation/terrain_surface_test.gd"

var _scenery: Hd2dScenery


func _make(profile_path: String, weather: String = "", density: float = -1.0) -> void:
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	_scenery = auto_free(Hd2dScenery.new())
	var profile: Hd2dSceneryProfile = (load(profile_path) as Hd2dSceneryProfile).duplicate()
	if weather != "":
		profile.weather = weather
	if density >= 0.0:
		profile.weather_density = density
	_scenery.profile = profile
	add_child(_scenery)
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)


func _layer(node_name: String) -> GPUParticles3D:
	return _scenery.find_child(node_name, false, false) as GPUParticles3D


func test_weather_ashfields_profile_ships_embers() -> void:
	# Arrange / Act
	var profile := load(ASHFIELDS_PROFILE) as Hd2dSceneryProfile
	# Assert
	assert_str(profile.weather).is_equal("embers")
	assert_str(profile.art_style).is_equal("painted")


func test_weather_embers_builds_ember_and_ash_layers_in_painted_style() -> void:
	# Arrange / Act
	_make(ASHFIELDS_PROFILE)
	# Assert
	var embers := _layer("WeatherEmbers")
	var ash := _layer("WeatherAsh")
	assert_object(embers).is_not_null()
	assert_object(ash).is_not_null()
	assert_int(embers.amount).is_equal(Hd2dScenery.WEATHER_EMBERS)
	assert_int(ash.amount).is_equal(Hd2dScenery.WEATHER_ASH)
	assert_int(embers.layers).is_equal(Hd2dScenery.RENDER_LAYER)
	# Embers rise, ash falls.
	var up: Vector3 = (embers.process_material as ParticleProcessMaterial).direction
	var down: Vector3 = (ash.process_material as ParticleProcessMaterial).direction
	assert_float(up.y).is_greater(0.0)
	assert_float(down.y).is_less(0.0)


func test_weather_density_scales_particle_counts() -> void:
	# Arrange / Act
	_make(ASHFIELDS_PROFILE, "", 0.5)
	# Assert
	assert_int(_layer("WeatherEmbers").amount).is_equal(roundi(Hd2dScenery.WEATHER_EMBERS * 0.5))
	assert_int(_layer("WeatherAsh").amount).is_equal(roundi(Hd2dScenery.WEATHER_ASH * 0.5))


func test_weather_zero_density_builds_nothing() -> void:
	# Arrange / Act
	_make(ASHFIELDS_PROFILE, "", 0.0)
	# Assert
	assert_object(_layer("WeatherEmbers")).is_null()
	assert_object(_layer("WeatherAsh")).is_null()


func test_weather_none_on_the_gap_builds_no_layers() -> void:
	# Arrange / Act
	_make(GAP_PROFILE)
	# Assert
	assert_str(_scenery.profile.weather).is_equal("none")
	assert_object(_layer("WeatherEmbers")).is_null()
	assert_object(_layer("WeatherAsh")).is_null()


func test_weather_rebuild_does_not_duplicate_layers() -> void:
	# Arrange
	_make(GAP_PROFILE, "embers")
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	# Act
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)
	# Assert
	var count := 0
	for child: Node in _scenery.get_children():
		if String(child.name).begins_with("WeatherEmbers"):
			count += 1
	assert_int(count).is_equal(1)


func test_weather_mirefen_profile_ships_fog() -> void:
	# Arrange / Act
	var profile := load(MIREFEN_PROFILE) as Hd2dSceneryProfile
	# Assert
	assert_str(profile.weather).is_equal("fog")


func test_weather_fog_builds_low_drifting_banks_and_wisps() -> void:
	# Arrange / Act
	_make(MIREFEN_PROFILE)
	# Assert
	var banks := _layer("WeatherFog")
	var wisps := _layer("WeatherFogWisps")
	assert_object(banks).is_not_null()
	assert_object(wisps).is_not_null()
	assert_int(banks.amount).is_equal(Hd2dScenery.WEATHER_FOG_BANKS)
	assert_int(wisps.amount).is_equal(Hd2dScenery.WEATHER_FOG_WISPS)
	assert_int(banks.layers).is_equal(Hd2dScenery.RENDER_LAYER)
	# Fog creeps sideways, neither rising nor falling.
	var drift: Vector3 = (banks.process_material as ParticleProcessMaterial).direction
	assert_float(drift.y).is_equal(0.0)
	assert_float(drift.x).is_greater(0.0)
	# Banks are wide and flat, and lie lower than the wisps.
	var size: Vector2 = (banks.draw_pass_1 as QuadMesh).size
	assert_float(size.x).is_greater(size.y * 2.0)
	assert_float(banks.position.y).is_less(wisps.position.y)
	# Thin enough to see monsters through: peak alpha stays low.
	var ramp := ((banks.process_material as ParticleProcessMaterial).color_ramp as GradientTexture1D).gradient
	for i: int in ramp.get_point_count():
		assert_float(ramp.get_color(i).a).is_less_equal(0.25)
	# Fog never builds the ember layers.
	assert_object(_layer("WeatherEmbers")).is_null()


func test_weather_duskwood_profile_ships_leaves() -> void:
	# Arrange / Act
	var profile := load(DUSKWOOD_PROFILE) as Hd2dSceneryProfile
	# Assert
	assert_str(profile.weather).is_equal("leaves")


func test_weather_leaves_fall_spin_and_vary_in_colour() -> void:
	# Arrange / Act
	_make(DUSKWOOD_PROFILE)
	# Assert
	var leaves := _layer("WeatherLeaves")
	assert_object(leaves).is_not_null()
	assert_int(leaves.amount).is_equal(Hd2dScenery.WEATHER_LEAVES)
	assert_int(leaves.layers).is_equal(Hd2dScenery.RENDER_LAYER)
	var pm := leaves.process_material as ParticleProcessMaterial
	assert_float(pm.direction.y).is_less(0.0)
	assert_float(pm.angular_velocity_max).is_greater(0.0)
	assert_object(pm.color_initial_ramp).is_not_null()
	# A leaf-shaped texture: opaque at the centre, clear at the tips.
	var tex := ((leaves.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_texture
	assert_object(tex).is_instanceof(ImageTexture)
	var img := tex.get_image()
	assert_float(img.get_pixel(16, 4).a).is_greater(0.5)
	assert_float(img.get_pixel(0, 0).a).is_equal(0.0)
	# Leaves never build the fog or ember layers.
	assert_object(_layer("WeatherFog")).is_null()
	assert_object(_layer("WeatherEmbers")).is_null()


# Slice 4 (2026-12-12): each weather kind plays its own ambient loop.

func _ambience() -> AudioStreamPlayer:
	return _scenery.find_child("WeatherAmbience", false, false) as AudioStreamPlayer


func test_weather_each_kind_plays_a_looping_ambience_on_the_ambient_bus() -> void:
	for kind: String in ["embers", "fog", "leaves"]:
		# Arrange / Act
		_make(GAP_PROFILE, kind, 1.0)
		# Assert
		var player := _ambience()
		assert_object(player).is_not_null()
		assert_str(player.bus).is_equal(String(Hd2dScenery.WEATHER_AMBIENCE_BUS))
		assert_bool(player.autoplay).is_true()
		var stream := player.stream as AudioStreamOggVorbis
		assert_object(stream).is_not_null()
		assert_str(stream.resource_path).is_equal(Hd2dScenery.WEATHER_AMBIENCE[kind])
		assert_bool(stream.loop).is_true()
		assert_float(stream.get_length()).is_greater(10.0)


func test_weather_none_or_zero_density_plays_no_ambience() -> void:
	# Arrange / Act
	_make(GAP_PROFILE)
	# Assert
	assert_object(_ambience()).is_null()
	_make(ASHFIELDS_PROFILE, "", 0.0)
	assert_object(_ambience()).is_null()


func test_weather_rebuild_keeps_a_single_ambience_player() -> void:
	# Arrange
	_make(MIREFEN_PROFILE)
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	# Act
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)
	# Assert
	var players := _scenery.find_children("WeatherAmbience*", "AudioStreamPlayer", false, false)
	assert_int(players.size()).is_equal(1)
