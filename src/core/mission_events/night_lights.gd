class_name NightLights
extends Node

## Night missions (night-missions spec 2026-12-25): a launch option that covers
## the map in darkness. Towers can only shoot a monster that stands in some
## light. Light comes from:
##   - the hero's lantern,
##   - every placed tower that isn't jammed; Support towers shine furthest, and
##     a detection tower lights at least its detection circle,
##   - the gate,
##   - the caravan's lantern in an escort mission,
##   - burning monsters, which light themselves and those beside them.
## Bosses are always visible. The hero, traps and bombs don't need light.
##
## This node only keeps the list of lights and says who stands in the dark:
## TowerSystem asks is_in_dark(), NightOverlay draws the same circles.
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var night := NightLights.new()
## night.monster_manager = monster_manager
## night.tower_system = tower_system
## night.hero_position_source = _living_hero_position
## add_child(night)
## tower_system.monster_in_dark_source = night.is_in_dark
## [/codeblock]

## The launch modifier of a night mission (mission_launched payload).
const MODIFIER_ID: StringName = &"night"
const NUMBERS_PATH: String = "res://assets/data/mission_events/night_lights.tres"
const BURN_EFFECT: String = "burn"
const BOSS_TIER: int = 2

var monster_manager: MonsterManager = null
var tower_system: TowerSystem = null
## -> Vector2, Vector2.INF without a living hero.
var hero_position_source: Callable = Callable()
## -> Vector2, the caravan's lantern; Vector2.INF without a caravan. Optional.
var caravan_position_source: Callable = Callable()
var _caravan_cells: float = (load(EscortCaravan.NUMBERS_PATH) as EscortCaravanResource).lantern_cells
## The grid the gate stands on; defaults to the GGrid autoload.
var grid: Grid = null
## The night's numbers; defaults to NUMBERS_PATH.
var numbers: NightLightsResource = null
## True in a night mission. Set on mission_launched.
var night: bool = false

## The lights of this physics frame: centre on the flat map, radius in world units.
var _centers: PackedVector2Array = PackedVector2Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
var _lit_ids: Dictionary[int, bool] = {}


func _ready() -> void:
	if grid == null:
		grid = GGrid
	if numbers == null:
		numbers = load(NUMBERS_PATH) as NightLightsResource
	GEventBus.mission_launched.connect(_on_mission_launched)


func _exit_tree() -> void:
	if GEventBus.mission_launched.is_connected(_on_mission_launched):
		GEventBus.mission_launched.disconnect(_on_mission_launched)


## Reward factor of a launch: the night bonus with the night modifier, else 1.
## Example: NightLights.reward_mult_for(PackedStringArray(["night"])) == 1.2
static func reward_mult_for(modifiers: PackedStringArray) -> float:
	if not modifiers.has(MODIFIER_ID):
		return 1.0
	return (load(NUMBERS_PATH) as NightLightsResource).reward_mult


## How far a tower with these parts shines, in cells.
## Example: night.tower_light_cells(state.weapon, state.focus) -> 1.25
func tower_light_cells(weapon: WeaponComponent, focus: FocusComponent) -> float:
	var cells: float = numbers.tower_cells
	if weapon != null and weapon.projectile_type == "AURA":
		cells = numbers.support_cells
	if focus != null:
		cells = maxf(cells, float(focus.detection_radius_cells))
	return cells


## True when no light reaches `point` (flat map, world units). Never by day.
## Example: night.is_dark_at(Vector2(320, 192))
func is_dark_at(point: Vector2) -> bool:
	if not night:
		return false
	for i: int in _centers.size():
		if point.distance_squared_to(_centers[i]) <= _radii[i] * _radii[i]:
			return false
	return true


## True when towers can't see this monster because it stands in the dark. A
## monster not looked at yet counts as dark. Never by day.
## Example: tower_system.monster_in_dark_source = night.is_in_dark
func is_in_dark(entity_id: int) -> bool:
	return night and not _lit_ids.has(entity_id)


## This frame's lights: get_light_centers()[i] shines get_light_radii()[i] far.
func get_light_centers() -> PackedVector2Array:
	return _centers


func get_light_radii() -> PackedFloat32Array:
	return _radii


## Rebuilds the lights and who stands in them. Runs from _physics_process;
## tests call it.
func refresh() -> void:
	_centers.clear()
	_radii.clear()
	_lit_ids.clear()
	if not night:
		return
	if hero_position_source.is_valid():
		var hero_position: Vector2 = hero_position_source.call()
		if hero_position != Vector2.INF:
			_add_light(hero_position, numbers.hero_cells)
	if caravan_position_source.is_valid():
		var caravan_position: Vector2 = caravan_position_source.call()
		if caravan_position != Vector2.INF:
			_add_light(caravan_position, _caravan_cells)
	if grid != null:
		for goal: Vector2i in grid.get_goal_cells():
			_add_light(grid.cell_to_world(goal), numbers.gate_cells)
	if tower_system != null:
		for id: int in tower_system.placed_towers:
			var state: TowerMissionState = tower_system.placed_towers[id] as TowerMissionState
			if state.sabotaged_remaining <= 0.0:
				_add_light(tower_system.center_of(state), tower_light_cells(state.weapon, state.focus))
	if monster_manager == null:
		return
	for entity: MonsterEntity in monster_manager.active_monsters:
		if _is_live(entity) and _is_burning(entity):
			_add_light(entity.global_position, numbers.burning_cells)
	for entity: MonsterEntity in monster_manager.active_monsters:
		if _is_live(entity) and (entity.resource.tier == BOSS_TIER or not is_dark_at(entity.global_position)):
			_lit_ids[entity.entity_id] = true


func _add_light(center: Vector2, cells: float) -> void:
	_centers.append(center)
	_radii.append(WorldRange.radius_px(cells))


func _is_live(entity: MonsterEntity) -> bool:
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and entity.resource != null


func _is_burning(entity: MonsterEntity) -> bool:
	for effect: ActiveStatusEffect in entity.active_status_effects:
		if effect.effect_type == BURN_EFFECT:
			return true
	return false


func _physics_process(_delta: float) -> void:
	if night:
		refresh()


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	night = modifiers.has(MODIFIER_ID)
	refresh()
