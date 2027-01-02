class_name HeroTaunt
extends Node

## Taunt (2026-12-24, GDD hero.md Rule 26e): the hero roars and the monsters
## around go for the hero instead of the towers. Walkers bunch up beside the
## hero for a few seconds, a clump for the slam, bombs and towers. The price is
## the hero's own skin: elites and bosses swing at the hero, and ordinary
## monsters standing next to the hero claw at them.
##
## Mission-scoped: MissionScene creates one in _ready() and injects the hero and
## the monster manager, which holds and re-aims the monsters. Nothing is saved.
## Numbers live in HeroTuning (taunt_*).
##
## Usage:
## [codeblock]
## var taunt := HeroTaunt.new()
## taunt.hero = hero
## taunt.monster_manager = monster_manager
## add_child(taunt)
## taunt.try_taunt()  # false: cooling down, or no monster in reach
## [/codeblock]

var hero: Hero = null
var monster_manager: MonsterManager = null

var _tuning: HeroTuning = HeroTuning.load_default()
var _cooldown_remaining: float = 0.0
var _active_remaining: float = 0.0
var _jab_remaining: float = 0.0


func _ready() -> void:
	GEventBus.mission_launched.connect(_on_mission_launched)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)


func _physics_process(delta: float) -> void:
	tick(delta)


## Taunts every monster in reach. Returns false, and stays ready, while cooling
## down, once the hero is down, or with nothing in reach.
## Example: taunt.try_taunt()
func try_taunt() -> bool:
	if _cooldown_remaining > 0.0 or hero.get_current_hp() <= 0.0:
		return false
	var radius: float = _cells(_tuning.taunt_radius_cells)
	if monster_manager.taunt_around(hero.global_position, radius, _tuning.taunt_duration_s) == 0:
		GEventBus.hero_taunt_out_of_reach.emit()
		return false
	_cooldown_remaining = _tuning.taunt_cooldown_s
	_active_remaining = _tuning.taunt_duration_s
	_jab_remaining = _tuning.taunt_jab_interval_s
	GEventBus.hero_taunted.emit(hero.global_position, radius, _active_remaining, _cooldown_remaining)
	return true


## Seconds until the next taunt is ready.
func get_cooldown_remaining() -> float:
	return _cooldown_remaining


## Advances the cooldown and the monsters' claws by `delta` s; monsters that
## walk into reach meanwhile join in for the time that is left. Runs from
## _physics_process; tests call it.
func tick(delta: float) -> void:
	_cooldown_remaining = maxf(0.0, _cooldown_remaining - delta)
	if _active_remaining <= 0.0:
		return
	_active_remaining -= delta
	monster_manager.taunt_around(hero.global_position, _cells(_tuning.taunt_radius_cells), _active_remaining)
	_jab_remaining -= delta
	if _jab_remaining <= 0.0001:
		_jab_remaining += _tuning.taunt_jab_interval_s
		_claw_at_hero()


## One round of claws: a single blow from all of them together. A dodge roll
## slips it.
func _claw_at_hero() -> void:
	if hero.get_current_hp() <= 0.0 or hero.is_invulnerable():
		return
	var reach: float = _cells(_tuning.taunt_jab_range_cells)
	var attackers: int = 0
	var source_id: int = -1
	for entity: MonsterEntity in monster_manager.active_monsters:
		if attackers >= _tuning.taunt_jab_max_attackers:
			break
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE \
				or entity.taunt_remaining <= 0.0 or entity.stun_remaining > 0.0 or entity.burrowed \
				or entity.resource.tier != 0 or entity.global_position.distance_to(hero.global_position) > reach:
			continue
		attackers += 1
		source_id = entity.entity_id
		if is_instance_valid(entity.monster_instance):
			entity.monster_instance.play_attack()
	if attackers == 0:
		return
	var ev := HeroIncomingDamageEvent.new()
	ev.amount = hero.get_max_hp() * _tuning.taunt_jab_share * attackers
	ev.damage_type = "physical"
	ev.source_type = 0
	ev.source_entity_id = source_id
	GEventBus.hero_incoming_damage.emit(ev)


static func _cells(cells: float) -> float:
	return cells * MonsterManager.CELL_SIZE


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_cooldown_remaining = 0.0
	_active_remaining = 0.0
