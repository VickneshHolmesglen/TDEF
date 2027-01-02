class_name MissionCompanion
extends Node

## The Menagerie creature that follows the hero through a mission and uses its
## species' ability by itself during waves (GDD menagerie.md Rule 15). Nothing
## attacks it. This node owns position, timing and effects; CompanionView draws it.
##
## Mission-scoped: MissionScene creates one in _ready() and injects the sources.
## It reads the player's pick from companion_source on mission_launched.
##
## Usage:
## [codeblock]
## var companion := MissionCompanion.new()
## companion.monster_manager = monster_manager
## companion.hero_position_source = func() -> Vector2: return hero.global_position
## add_child(companion)
## [/codeblock]

const GROUP_NAME: StringName = &"mission_companion"
## MonsterDamageTaken.source_type: the hero's hit, so kills count as the hero's.
const DAMAGE_SOURCE_TYPE: int = 1
## One shared slow instance per monster, refreshed instead of stacked.
const SLOW_SOURCE: StringName = &"companion"
const TIER_BOSS: int = 2
## Cells it keeps from the hero, and the share of the gap closed per second.
const HEEL_CELLS: float = 0.8
const FOLLOW_RATE: float = 5.0
## Farther than this (a teleport or a new mission) it appears beside the hero.
const SNAP_CELLS: float = 8.0
const DART_CELLS_PER_S: float = 11.0
const DART_HIT_CELLS: float = 0.45
const DART_MAX_SECONDS: float = 1.2

var monster_manager: MonsterManager = null
## Returns the hero's world position (Vector2.INF: no living hero).
var hero_position_source: Callable
## Returns the CreatureInstance to bring, or null for none.
var companion_source: Callable = func() -> CreatureInstance: return GMenagerie.get_companion()
## func(amount: int): heals the hero.
var hero_heal_sink: Callable
var hero_max_hp_source: Callable
## (point: Vector2) -> bool, whether a tower stands there. Optional.
var tower_at_source: Callable = Callable()
## TowerSystem.rally_towers.
var tower_rally_sink: Callable
## Cell size in world units; <= 0 reads the GGrid autoload.
var cell_size: float = 0.0

var _ability: CompanionAbilityResource = null
var _strength: float = 1.0
## Its ability's recharge time after its bond with the player.
var _cooldown_s: float = 1.0
var _position: Vector2 = Vector2.INF
var _cooldown_left: float = 0.0
var _dart_target: MonsterEntity = null
var _dart_left: float = 0.0
var _wave_number: int = 1
var _phase: String = ""


func _ready() -> void:
	add_to_group(GROUP_NAME)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## The running companion's ability, or null when none came along.
func get_ability() -> CompanionAbilityResource:
	return _ability


## World position, or Vector2.INF before it has joined the hero.
func get_position() -> Vector2:
	return _position


## 0..1: how far its ability has recharged.
func get_readiness() -> float:
	return 1.0 - _cooldown_left / _cooldown_s if _ability != null else 0.0


## Brings `creature` along (null: nobody). Runs on mission_launched.
## Example: companion.bring(GMenagerie.get_companion())
func bring(creature: CreatureInstance) -> void:
	_ability = CompanionAbilityResource.for_species(creature.species) if creature != null else null
	_strength = CompanionAbilityResource.strength_for(creature.happiness) if creature != null else 1.0
	if _ability != null:
		_cooldown_s = _ability.cooldown_s * Menagerie.CARE.recharge_factor(Menagerie.bond_rank(creature))
	_position = Vector2.INF
	_dart_target = null
	_cooldown_left = 0.0
	GEventBus.companion_joined.emit(_ability.species_id if _ability != null else &"")


## Advances the companion by `delta` s. Runs from _physics_process; tests call it.
func tick(delta: float) -> void:
	var hero: Vector2 = _hero_position()
	if _ability == null or hero == Vector2.INF:
		return
	if _position == Vector2.INF or _position.distance_to(hero) > SNAP_CELLS * _cell():
		_position = hero + Vector2(-HEEL_CELLS * _cell(), 0.0)
		_dart_target = null
	var fighting: bool = _phase == "WAVE_ACTIVE"
	if fighting:
		_cooldown_left = maxf(0.0, _cooldown_left - delta)
	if _dart_target != null:
		_tick_dart(delta, fighting)
		return
	var gap: float = _position.distance_to(hero) - HEEL_CELLS * _cell()
	if gap > 0.0:
		_position = _step_past_towers(_position.move_toward(hero, gap * minf(1.0, FOLLOW_RATE * delta)))
	if not fighting or _cooldown_left > 0.0:
		return
	var target: MonsterEntity = _nearest_monster()
	if target == null:
		return
	if _ability.darts:
		_dart_target = target
		_dart_left = DART_MAX_SECONDS
		_cooldown_left = _cooldown_s
	else:
		_strike(target)


func _physics_process(delta: float) -> void:
	tick(delta)


func _tick_dart(delta: float, fighting: bool) -> void:
	_dart_left -= delta
	if not fighting or _dart_left <= 0.0 or not is_instance_valid(_dart_target) \
			or not _can_hit(_dart_target):
		_dart_target = null
		_cooldown_left = 0.0  # nothing was hit: ready for the next monster
		return
	var at: Vector2 = _dart_target.global_position
	_position = _position.move_toward(at, DART_CELLS_PER_S * _cell() * delta)
	if _position.distance_to(at) <= DART_HIT_CELLS * _cell():
		var target: MonsterEntity = _dart_target
		_dart_target = null
		_strike(target)


func _strike(target: MonsterEntity) -> void:
	_cooldown_left = _cooldown_s
	var at: Vector2 = _position if _ability.around_self else target.global_position
	var radius: float = _ability.radius_cells * _cell()
	# The list is copied: a kill can change active_monsters while we go through it.
	for entity: MonsterEntity in monster_manager.active_monsters.duplicate():
		if entity == target or (_can_hit(entity) and entity.global_position.distance_to(at) <= radius):
			_affect(entity)
	if _ability.hero_heal_share > 0.0 and hero_heal_sink.is_valid() and hero_max_hp_source.is_valid():
		hero_heal_sink.call(roundi(float(hero_max_hp_source.call()) * _ability.hero_heal_share * _strength))
	if _ability.tower_haste > 0.0 and tower_rally_sink.is_valid():
		tower_rally_sink.call(at, radius, _ability.tower_haste * _strength, 0.0, _ability.tower_haste_s)
	GEventBus.companion_ability_used.emit(_ability.species_id, at, radius)


## Riders first, damage last, so a killing blow never leaves effects on a corpse.
func _affect(entity: MonsterEntity) -> void:
	var id: int = entity.entity_id
	if entity.resource.tier != TIER_BOSS:
		monster_manager.apply_stun(id, _ability.stun_s * _strength)
	monster_manager.apply_zone_slow(id, SLOW_SOURCE, _ability.slow * _strength, _ability.slow_s)
	if _ability.burn_share > 0.0:
		monster_manager.apply_dot(id, "burn", _ability.burn_share * _strength, _ability.burn_s, &"hero")
	monster_manager.apply_bleed(id, _ability.bleed_share * _strength, _ability.bleed_s, 1, false, &"hero")
	if _ability.damage > 0.0:
		var ev := MonsterDamageTaken.new()
		ev.entity_id = id
		ev.amount = roundi(_ability.damage * _strength
				* (1.0 + _ability.damage_growth_per_wave * float(maxi(_wave_number - 1, 0))))
		ev.source_type = DAMAGE_SOURCE_TYPE
		ev.number_type = &"arcane"  # the same violet as its strike
		GEventBus.monster_damage_taken.emit(ev)


func _nearest_monster() -> MonsterEntity:
	var best: MonsterEntity = null
	var best_distance: float = _ability.reach_cells * _cell()
	if monster_manager == null:
		return null
	for entity: MonsterEntity in monster_manager.active_monsters:
		if not _can_hit(entity) or (_only_stuns() and entity.resource.tier == TIER_BOSS):
			continue
		var distance: float = entity.global_position.distance_to(_position)
		if distance <= best_distance:
			best_distance = distance
			best = entity
	return best


## A pure stunner has nothing to do to a boss, so it waits for something smaller.
func _only_stuns() -> bool:
	return _ability.stun_s > 0.0 and _ability.damage <= 0.0


func _can_hit(entity: MonsterEntity) -> bool:
	return is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE \
			and monster_manager.is_monster_targetable(entity.entity_id)


## `to`, or a step along one axis only where a tower stands in the way. A companion that
## is boxed in, or already on a tower's spot, walks straight on so it never gets stuck.
func _step_past_towers(to: Vector2) -> Vector2:
	if not _tower_at(to) or _tower_at(_position):
		return to
	var step: Vector2 = to - _position
	var along := Vector2(signf(step.x) * step.length(), 0.0)
	var across := Vector2(0.0, signf(step.y) * step.length())
	for detour: Vector2 in ([along, across] if absf(step.x) > absf(step.y) else [across, along]):
		if detour != Vector2.ZERO and not _tower_at(_position + detour):
			return _position + detour
	return to


func _tower_at(point: Vector2) -> bool:
	return tower_at_source.is_valid() and bool(tower_at_source.call(point))


func _cell() -> float:
	return cell_size if cell_size > 0.0 else float(GGrid.get_cell_size())


func _hero_position() -> Vector2:
	return hero_position_source.call() if hero_position_source.is_valid() else Vector2.INF


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_wave_number = 1
	bring(companion_source.call())


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_wave_number = wave_number


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_phase = new_phase
