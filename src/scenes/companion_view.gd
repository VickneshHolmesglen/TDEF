class_name CompanionView
extends Node2D

## Draws the MissionCompanion: its rigged 3D model in the mission scenery,
## trotting after the hero, and a CompanionAbilityEffect when it acts.
## Without a scenery (no 3D backdrop) only the effects show.

## Model size next to ordinary monsters: small enough to read as a pet.
const MODEL_SIZE: float = 1.0

var _companion: MissionCompanion = null
var _scenery: Hd2dScenery = null
var _model: UnitModel3D = null
var _last: Vector2 = Vector2.INF


## Example: view.setup(mission_companion)
func setup(companion: MissionCompanion) -> void:
	_companion = companion


func _ready() -> void:
	GEventBus.companion_joined.connect(_on_joined)
	GEventBus.companion_ability_used.connect(_on_ability_used)
	GEventBus.hero_emoted.connect(_on_hero_emoted)


func _exit_tree() -> void:
	GEventBus.companion_joined.disconnect(_on_joined)
	GEventBus.companion_ability_used.disconnect(_on_ability_used)
	GEventBus.hero_emoted.disconnect(_on_hero_emoted)


## The scenery the model stands in; null hides it. Call again when it changes.
## Example: view.set_scenery(scenery)  # after scenery.build()
func set_scenery(scenery: Hd2dScenery) -> void:
	_scenery = scenery
	_rebuild_model()


## The 3D model, or null when no companion is shown.
func get_model_3d() -> UnitModel3D:
	return _model


## Where its feet are, or Vector2.INF while it flies or none is shown.
func get_walking_position() -> Vector2:
	return Vector2.INF if _model == null or _companion.get_ability().flies else _companion.get_position()


func _rebuild_model() -> void:
	_free_model()
	var ability: CompanionAbilityResource = _companion.get_ability() if _companion != null else null
	if ability == null or _scenery == null or not UnitModel3D.has_model(ability.species_id):
		return
	_model = UnitModel3D.new()
	_model.name = "CompanionModel3D"
	_scenery.get_dynamic_root().add_child(_model)
	_model.build(ability.species_id, MODEL_SIZE)
	_model.set_flying(ability.flies)
	_last = Vector2.INF


func _process(delta: float) -> void:
	if _model == null or not is_instance_valid(_scenery):
		return
	var at: Vector2 = _companion.get_position()
	if at == Vector2.INF:
		return
	var moved: Vector2 = at - _last if _last != Vector2.INF else Vector2.ZERO
	_last = at
	var lift: float = MonsterInstance.FLY_HEIGHT_PX if _companion.get_ability().flies else 0.0
	_model.advance(_scenery.to_world(at, _scenery.ground_height(at) + lift), moved, delta, _scenery.get_z_stretch())


func _on_joined(_species_id: StringName) -> void:
	_rebuild_model()


func _on_ability_used(_species_id: StringName, at: Vector2, radius: float) -> void:
	var ability: CompanionAbilityResource = _companion.get_ability()
	if _model != null:
		_model.play_attack(ability.flies)
	var fx := CompanionAbilityEffect.new()
	add_child(fx)
	var terrain: bool = is_instance_valid(_scenery) and _scenery.get_terrain() != null
	fx.global_position = at - Vector2(0.0, _scenery.screen_lift(at) if terrain else 0.0)
	fx.setup(ability, radius)


## The hero emotes (GDD hero.md Rule 26f): the creature hops along.
func _on_hero_emoted(_emote: StringName) -> void:
	if _model != null:
		_model.play_hop()


func _free_model() -> void:
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = null


# The model lives in the scenery, outside this subtree: free it with the view.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_model()
