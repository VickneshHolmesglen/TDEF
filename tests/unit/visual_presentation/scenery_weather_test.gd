extends GdUnitTestSuite

## Weather and mood per map, slice 1 (2026-12-11): Hd2dScenery builds the
## profile's weather layers (Ashfields: rising embers + falling ash) in
## every art style, scaled by weather_density.

const GAP_PROFILE := "res://assets/data/hd2d/the_gap_scenery.tres"
const ASHFIELDS_PROFILE := "res://assets/data/hd2d/the_ashfields_scenery.tres"
const MIREFEN_PROFILE := "res://assets/data/hd2d/the_mirefen_scenery.tres"
const DUSKWOOD_PROFILE := "res://assets/data/hd2d/the_duskwood_scenery.tres"
const COILMARSH_PROFILE := "res://assets/data/hd2d/the_coilmarsh_scenery.tres"
const SURFACE_TEST := "res://tests/unit/visual_presentation/terrain_surface_test.gd"

var _scenery: Hd2dScenery


func after_test() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)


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
	for kind: String in ["embers", "fog", "leaves", "rain"]:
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


# Every map has its own background sound (2026-12-30).

func _map_ambience() -> AudioStreamPlayer:
	return _scenery.find_child("MapAmbience", false, false) as AudioStreamPlayer


func test_ambience_every_map_has_a_sound_no_other_map_has() -> void:
	var heard: Dictionary[String, String] = {}
	for file: String in DirAccess.get_files_at("res://assets/data/missions/"):
		var map_id: String = file.get_basename()
		var profile := load("res://assets/data/hd2d/%s_scenery.tres" % map_id) as Hd2dSceneryProfile
		var path: String = profile.ambience.resource_path if profile.ambience != null \
				else Hd2dScenery.WEATHER_AMBIENCE.get(profile.weather, "")
		assert_str(path).override_failure_message(map_id + " is silent").is_not_empty()
		assert_bool(heard.has(path)).override_failure_message(
				"%s sounds like %s" % [map_id, heard.get(path, "")]).is_false()
		heard[path] = map_id
	assert_int(heard.size()).is_equal(12)


func test_ambience_map_loop_plays_on_the_ambient_bus_once_even_after_a_rebuild() -> void:
	# Arrange
	_make(GAP_PROFILE)
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	# Act
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)
	# Assert
	assert_int(_scenery.find_children("MapAmbience*", "AudioStreamPlayer", false, false).size()).is_equal(1)
	var player := _map_ambience()
	assert_bool(player.playing).is_true()
	assert_str(player.bus).is_equal("Ambient")
	assert_float(player.volume_db).is_equal(Hd2dScenery.AMBIENCE_GAIN_DB)
	assert_bool((player.stream as AudioStreamOggVorbis).loop).is_true()


func test_ambience_at_night_replaces_the_birds() -> void:
	# Arrange
	_make(GAP_PROFILE)
	# Act
	_scenery.play_night_ambience()
	# Assert
	var player := _map_ambience()
	assert_object(player.stream).is_same(_scenery.profile.ambience_night)
	assert_bool((player.stream as AudioStreamOggVorbis).loop).is_true()
	assert_bool(player.playing).is_true()


func test_ambience_at_night_stays_on_a_map_without_a_night_sound() -> void:
	# Arrange
	_make("res://assets/data/hd2d/the_narrows_scenery.tres")
	# Act
	_scenery.play_night_ambience()
	# Assert
	assert_object(_map_ambience().stream).is_same(_scenery.profile.ambience)


# Rain (2026-12-29): the Coilmarsh.

func _make_rain(density: float = -1.0) -> void:
	_make(COILMARSH_PROFILE, "", density)
	var cfg: GridConfig = load(SURFACE_TEST)._config()
	_scenery.set_terrain(TerrainSurface.from_config(cfg, TerrainTuning.load_default()))
	_scenery.build(cfg.cols, cfg.rows, cfg.cell_size, cfg.cells)


func _river_rain() -> float:
	var water := _scenery.find_child("Water", false, false) as MeshInstance3D
	var rain: Variant = (water.material_override as ShaderMaterial).get_shader_parameter(&"rain")
	return 0.0 if rain == null else rain


func test_weather_coilmarsh_rains_on_ground_and_river() -> void:
	_make_rain()
	var rain := _layer("WeatherRain")
	assert_int(rain.amount).is_equal(Hd2dScenery.WEATHER_RAIN)
	assert_float((rain.process_material as ParticleProcessMaterial).direction.y).is_less(0.0)
	assert_float(_river_rain()).is_equal(1.0)

	var splashes := _scenery.find_child("WeatherRainSplashes", false, false) as RainSplashes
	assert_int(splashes.multimesh.instance_count).is_equal(roundi(Hd2dScenery.RAIN_SPLASHES_PER_CELL * 14 * 12))
	# The river's mirror would draw them a second time.
	assert_int(splashes.layers | rain.layers).is_equal(Hd2dScenery.SUN_LAYER)


func test_weather_reduce_motion_keeps_only_the_rings_of_the_rain() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_make_rain()
	assert_object(_layer("WeatherRain")).is_null()
	assert_object(_scenery.find_child("WeatherRainSplashes", false, false)).is_null()
	assert_float(_river_rain()).is_equal(1.0)


func test_weather_no_rings_on_a_dry_river() -> void:
	_make_rain(0.0)
	assert_float(_river_rain()).is_equal(0.0)
	assert_object(_layer("WeatherRain")).is_null()


# Night missions (2027-01-01): daylight beams go out.

func test_night_puts_out_the_sunbeams_and_keeps_the_lamp_halos() -> void:
	# Arrange
	_make(DUSKWOOD_PROFILE)
	var mat := (_scenery.find_child("LightShafts", false, false) as MeshInstance3D).material_override as ShaderMaterial
	var halos: int = mat.get_shader_parameter(&"halo_count")
	assert_float(mat.get_shader_parameter(&"strength")).is_greater(0.0)
	# Act
	_scenery.show_night()
	# Assert
	assert_float(mat.get_shader_parameter(&"strength")).is_equal(0.0)
	assert_int(mat.get_shader_parameter(&"halo_count")).is_equal(halos)
