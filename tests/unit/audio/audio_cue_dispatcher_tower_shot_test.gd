## Unit tests for the tower firing sounds (2026-12-30): every shipped tower that looses a shot has
## a firing cue matching its look, it plays as the shot leaves (not on the hit), a volley of one
## family collapses to one cue, and a tower that is gone is silent.
extends GdUnitTestSuite

## Every blueprint whose weapon emits tower_projectile_fired, and the family it must sound like.
const SHOOTERS: Dictionary[StringName, String] = {
	&"archer": "arrow", &"longshot_sniper": "arrow", &"volley_crossbow": "arrow",
	&"skyhook_ballista": "arrow", &"piercing_ballista": "arrow",
	&"bulwark": "cannon", &"warbreaker": "cannon",
	&"stonehurler_trebuchet": "siege", &"siege_cannon": "siege", &"railgun_emplacement": "siege",
	&"firebolt_turret": "fire", &"firestorm_spire": "fire", &"frostbolt_turret": "frost",
	&"storm_turret": "lightning", &"venomdart_turret": "poison", &"arcane_lance": "arcane",
	&"headsmans_axe": "axe", &"wraithwood": "spirit", &"sporecap": "spore",
	&"prism_horn": "ray", &"duskbinder": "shadow",
}
const SHOT_TYPES: Array[String] = ["BALLISTIC", "HOMING", "BEAM"]
const BLUEPRINT_DIR: String = "res://assets/data/towers/blueprints/"

var _dispatcher: AudioCueDispatcher


func before_test() -> void:
	_dispatcher = AudioCueDispatcher.new()
	add_child(_dispatcher)


func after_test() -> void:
	if _dispatcher != null and is_instance_valid(_dispatcher):
		_dispatcher.free()
	_dispatcher = null


func _placed(tower_id: int, blueprint: TowerBlueprintData, cell: Vector2i = Vector2i(5, 5)) -> TowerPlacedEvent:
	var ev := TowerPlacedEvent.make(tower_id, cell, String(blueprint.foundation.archetype),
			blueprint.foundation.footprint, false, "", "", blueprint.weapon.component_id)
	ev.tier = blueprint.foundation.tier
	ev.element = blueprint.weapon.element
	return ev


func _blueprint(id: StringName) -> TowerBlueprintData:
	return load("%sblueprint_%s.tres" % [BLUEPRINT_DIR, id]) as TowerBlueprintData


func test_tower_shot_every_shipped_shooter_has_its_family() -> void:
	# Arrange
	var shooters: Array[StringName] = []
	for file: String in DirAccess.get_files_at(BLUEPRINT_DIR):
		var blueprint: TowerBlueprintData = load(BLUEPRINT_DIR + file) as TowerBlueprintData
		if SHOT_TYPES.has(blueprint.weapon.projectile_type):
			shooters.append(blueprint.tower_id)
	# Act / Assert: the table is complete, and each family's cue ships with sound
	assert_array(shooters).contains_exactly_in_any_order(SHOOTERS.keys())
	for id: StringName in SHOOTERS:
		var cue: StringName = AudioCueDispatcher.tower_shot_cue(_placed(1, _blueprint(id)))
		assert_str(cue).is_equal("tower_fired_%s" % SHOOTERS[id])
		var entry: AudioCueEntry = _dispatcher._lookup.get(cue) as AudioCueEntry
		assert_object(entry).override_failure_message("%s: no cue %s" % [id, cue]).is_not_null()
		assert_object(entry.stream).is_not_null()
		assert_str(entry.polyphony_group).is_equal("tower_shot")


func test_tower_shot_plays_as_the_shot_leaves_with_distance() -> void:
	# Arrange
	GEventBus.hero_position_changed.emit(Vector2i(0, 0))
	GEventBus.tower_placed.emit(_placed(701, _blueprint(&"frostbolt_turret"), Vector2i(3, 4)))
	_dispatcher.voice_limiter = VoiceLimiter.new()
	# Act
	GEventBus.tower_projectile_fired.emit(701, 1, false)
	# Assert
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"tower_fired_frost")
	var entry: AudioCueEntry = _dispatcher._lookup[&"tower_fired_frost"]
	assert_float(_dispatcher.get_last_effective_volume_linear()).is_equal_approx(
			db_to_linear(entry.volume_db_offset) * (1.0 - 5.0 / AudioCueDispatcher.MAX_AUDIBLE_RADIUS), 0.001)


func test_tower_shot_volley_of_one_family_is_one_cue_but_others_still_sound() -> void:
	# Arrange
	GEventBus.tower_placed.emit(_placed(711, _blueprint(&"archer")))
	GEventBus.tower_placed.emit(_placed(712, _blueprint(&"longshot_sniper")))
	GEventBus.tower_placed.emit(_placed(713, _blueprint(&"bulwark")))
	var count_before: int = _dispatcher.get_dispatch_count()
	# Act
	for tower_id: int in [711, 712, 713]:
		GEventBus.tower_projectile_fired.emit(tower_id, 1, false)
	# Assert
	assert_int(_dispatcher.get_dispatch_count() - count_before).is_equal(2)
	assert_that(_dispatcher.get_last_played_event()).is_equal(&"tower_fired_cannon")


func test_tower_shot_of_a_removed_or_unknown_tower_is_silent() -> void:
	# Arrange
	GEventBus.tower_placed.emit(_placed(721, _blueprint(&"archer")))
	GEventBus.tower_removed.emit(721, Vector2i(5, 5), "physical", "")
	var count_before: int = _dispatcher.get_dispatch_count()
	# Act
	GEventBus.tower_projectile_fired.emit(721, 1, false)
	GEventBus.tower_projectile_fired.emit(722, 1, false)
	# Assert
	assert_int(_dispatcher.get_dispatch_count()).is_equal(count_before)


func test_tower_shot_keeps_to_its_own_voices() -> void:
	# Arrange: every family fires at once
	var id: int = 730
	for blueprint: StringName in SHOOTERS:
		id += 1
		GEventBus.tower_placed.emit(_placed(id, _blueprint(blueprint)))
	# Act
	for tower_id: int in range(731, id + 1):
		GEventBus.tower_projectile_fired.emit(tower_id, 1, false)
	# Assert
	assert_int(_dispatcher.voice_limiter.get_active_voice_count(&"tower_shot")).is_equal(4)
	assert_int(_dispatcher.voice_limiter.get_active_voice_count(&"combat_impact")).is_equal(0)
