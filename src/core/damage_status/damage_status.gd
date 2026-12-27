class_name DamageStatus
extends Node

## Damage & Status pipeline — single event-driven node. No public method API.
##
## Attacks are dispatched one frame later through GEventBus. Only the exact
## auto-attack payload can report its resolved HP loss for lifesteal.

const ARMORED_MITIGATION_MULTIPLIER: float = 0.50
const HERO_DAMAGE_BONUS_MULTIPLIER: float = 1.50

## Hero Leveling System (2026-09-19): the Hero Combat & Stats Redesign's
## HERO_LEVEL_PLACEHOLDER=1 constant is now retired -- _resolve_target_
## mitigation() below takes the real per-attack hero_level as a parameter
## instead (see HeroAutoAttackEvent.hero_level/HeroSkillAttackEvent.hero_level).
const HERO_ARMOR_MITIGATION_LEVEL_SCALAR: float = 50.0
const COMBAT_VARIANCE_MIN: float = 0.95
const COMBAT_VARIANCE_MAX: float = 1.05

## Hero-damage spec §4.4 (damage-status.md Rule V): incoming damage to the Hero.
## Physical uses the armor coefficient; fire/frost use the resist stat, capped.
const HERO_INCOMING_ARMOR_COEFFICIENT: float = 100.0
const HERO_INCOMING_RESIST_CAP: float = 0.75


## Evasion roll (Section 3.5.1): true if the attack misses entirely.
## evasion_percent is MonsterResource.evasion, already in [0,100] units (not
## a 0.0-1.0 fraction) -- matches that field's own @export_range.
static func _roll_evasion(evasion_percent: float) -> bool:
	return randf() * 100.0 < evasion_percent


## Target mitigation (Section 3.5.4): returns a 0.0-1.0 multiplier to apply
## to raw damage. "physical" uses the Armor diminishing-returns curve
## (Mitigation% = Armor / (Armor + 50 x hero_level), hero_level now the real
## per-attack value passed in by the caller -- see Hero Leveling System
## 2026-09-19 note above); any other damage_type (fire/ice/poison/
## lightning/arcane) uses the caller-resolved target_elemental_resist
## directly (Hero already looked this up from the target's
## MonsterResource.elemental_resistances dict by the ability's own
## damage_type before emitting -- this function never does that lookup
## itself, matching the project's existing "caller resolves, D&S only does
## math" division of labor already established by _on_tower_attacked()'s
## is_armored parameter); "true" bypasses both, returning 1.0 (no
## mitigation) per Section 3.3's dormant-capability note.
static func _resolve_target_mitigation(damage_type: String, target_armor: float, target_elemental_resist: float, hero_level: int) -> float:
	if damage_type == "true":
		return 1.0
	if damage_type == "physical":
		# MonsterResource.validate() rejects negative armor at content-authoring
		# time, but validate() is advisory -- a malformed .tres can still load at
		# runtime. Clamp to 0 here so a bad negative value degrades to "no
		# mitigation" instead of driving the denominator to 0/negative and
		# producing inf/nonsensical results.
		var clamped_armor: float = maxf(0.0, target_armor)
		# maxi(1, hero_level) guards against a malformed/zero level ever
		# producing a divide-by-zero -- hero_level is always >= 1 in practice
		# per Hero._current_level's own field default and save-restore
		# validation, but this keeps the formula itself defensively correct
		# regardless of caller discipline, mirroring the clamped_armor guard
		# immediately above it.
		var armor_mitigation: float = clamped_armor / (clamped_armor + HERO_ARMOR_MITIGATION_LEVEL_SCALAR * float(maxi(1, hero_level)))
		return 1.0 - armor_mitigation
	return 1.0 - target_elemental_resist


## Combat variance (Section 3.5.5): a fixed +/-5% multiplier per the source
## doc's own stated range -- not meant to be re-tuned casually (see the
## governing spec's Tuning Knobs table).
static func _apply_combat_variance(damage: float) -> float:
	return damage * randf_range(COMBAT_VARIANCE_MIN, COMBAT_VARIANCE_MAX)


## Invalidate in-flight damage across waves and retries, where entity IDs
## can be reused. A hero death cancels healing without cancelling tower hits.
var _combat_epoch: int = 0
var _healing_epoch: int = 0

## Injected stat provider for Rule V (exposes get_effective_stat(stat: StringName) -> float).
## Set by the mission scene at assembly (dependency injection, not an autoload lookup).
## Null means armor and resists are treated as 0.
var _hero_stats: Object = null


func _ready() -> void:
	GEventBus.tower_attacked.connect(_on_tower_attacked)
	GEventBus.hero_auto_attacked.connect(_on_hero_auto_attacked)
	GEventBus.hero_skill_attacked.connect(_on_hero_skill_attacked)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.hero_died.connect(_on_hero_died)
	GEventBus.hero_incoming_damage.connect(_on_hero_incoming_damage)


func _exit_tree() -> void:
	_invalidate_combat()
	GEventBus.tower_attacked.disconnect(_on_tower_attacked)
	GEventBus.hero_auto_attacked.disconnect(_on_hero_auto_attacked)
	GEventBus.hero_skill_attacked.disconnect(_on_hero_skill_attacked)
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.hero_died.disconnect(_on_hero_died)
	GEventBus.hero_incoming_damage.disconnect(_on_hero_incoming_damage)


## D1 formula: floor(raw_damage × mitigation). is_siege unused at MVP.
## effect_type/effect_value/effect_duration (2026-08-13): burn/poison status
## ticks are resolved by Monster System's own status-tick pass, not D&S — see
## damage-status.md Rule I.3's exception note. Ignored here on purpose.
##
## armor_penetration/is_crit (Tower Stats System Phase 1, 2026-08-16):
## armor_penetration reduces the armored-mitigation multiplier itself —
## effective_mitigation = ARMORED_MITIGATION_MULTIPLIER + (1.0 -
## ARMORED_MITIGATION_MULTIPLIER) × armor_penetration, clamped to
## [ARMORED_MITIGATION_MULTIPLIER, 1.0] (0% pen = today's flat 0.5, 100% pen
## = mitigation fully countered). damage_amount arrives with crit already
## applied (TowerSystem's own job) — is_crit is only forwarded here so
## MonsterDamageTaken carries a real value instead of the previous hardcoded
## false, for any VFX/audio/HUD hook that wants to react to a tower crit.
func _on_tower_attacked(tower_id: int, target_monster_id: int, damage_amount: float,
		_is_siege: bool, is_armored: bool, _effect_type: String, _effect_value: float,
		_effect_duration: float, armor_penetration: float, is_crit: bool) -> void:
	var mitigation: float = 1.0
	if is_armored:
		mitigation = clampf(
			ARMORED_MITIGATION_MULTIPLIER + (1.0 - ARMORED_MITIGATION_MULTIPLIER) * armor_penetration,
			ARMORED_MITIGATION_MULTIPLIER, 1.0
		)
	var resolved: float = damage_amount * mitigation
	var final_damage: int = floori(resolved)
	if final_damage <= 0:
		return
	var ev: MonsterDamageTaken = MonsterDamageTaken.new()
	ev.entity_id = target_monster_id
	ev.amount = final_damage
	ev.source_type = MonsterDamageTaken.Source.TOWER
	ev.source_tower_id = tower_id
	ev.is_crit = is_crit
	ev.hero_bonus_tier = 0
	_dispatch_damage(ev)


## Capture the attacker's lifesteal rate when the attack is rolled. The
## receipt stays attached to this attack even if another hits the same enemy.
func _on_hero_auto_attacked(event: HeroAutoAttackEvent) -> void:
	if _roll_evasion(event.target_evasion):
		return
	var tier_dmg: float = event.base_damage * (HERO_DAMAGE_BONUS_MULTIPLIER if event.hero_bonus_tier > 0 else 1.0)
	var crit_dmg: float = tier_dmg * (event.crit_multiplier_effective if event.is_crit else 1.0)
	var mitigated_dmg: float = crit_dmg * _resolve_target_mitigation(event.damage_type, event.target_armor, event.target_elemental_resist, event.hero_level)
	var final_dmg: float = _apply_combat_variance(mitigated_dmg)
	var final_damage: int = floori(final_dmg)
	if final_damage <= 0:
		return
	var fraction: float = event.hero_lifesteal_fraction
	var healing_epoch: int = _healing_epoch
	var ev: MonsterDamageTaken = MonsterDamageTaken.new()
	ev.entity_id = event.target_id
	ev.amount = final_damage
	ev.source_type = MonsterDamageTaken.Source.HERO
	ev.element = StringName(event.damage_type)
	ev.is_crit = event.is_crit
	ev.hero_bonus_tier = event.hero_bonus_tier
	if fraction > 0.0:
		ev.hp_resolved.connect(_resolve_lifesteal.bind(fraction, healing_epoch), CONNECT_ONE_SHOT)
	_dispatch_damage(ev)


## D7 formula (Rule IX, added 2026-08-26 — closes TD-hero-001's Skill Power
## GDScript implementation gap): floor(base × tier_mult × crit_mult),
## structurally identical to D2/_on_hero_auto_attacked() from the tier step
## onward — only the base term differs (skill_power × skill_power_coefficient
## instead of a pre-resolved base_damage). Reuses the same
## HERO_DAMAGE_BONUS_MULTIPLIER constant as D2 — Rule IX.3 is explicit that
## no second constant is introduced for skills.
##
## Only auto-attacks register a lifesteal receipt.
func _on_hero_skill_attacked(event: HeroSkillAttackEvent) -> void:
	if _roll_evasion(event.target_evasion):
		return
	var base_skill_damage: float = event.skill_power * event.skill_power_coefficient
	var tier_dmg: float = base_skill_damage * (HERO_DAMAGE_BONUS_MULTIPLIER if event.hero_bonus_tier > 0 else 1.0)
	var crit_dmg: float = tier_dmg * (event.crit_multiplier_effective if event.is_crit else 1.0)
	var mitigated_dmg: float = crit_dmg * _resolve_target_mitigation(event.damage_type, event.target_armor, event.target_elemental_resist, event.hero_level)
	var final_dmg: float = _apply_combat_variance(mitigated_dmg)
	var final_damage: int = floori(final_dmg)
	if final_damage <= 0:
		return
	var ev: MonsterDamageTaken = MonsterDamageTaken.new()
	ev.entity_id = event.target_id
	ev.amount = final_damage
	ev.source_type = MonsterDamageTaken.Source.HERO
	ev.element = StringName(event.damage_type)
	ev.is_crit = event.is_crit
	ev.hero_bonus_tier = event.hero_bonus_tier
	_dispatch_damage(ev)


## Snapshot every field before waiting. Retry can reuse an entity ID while
## a previous mission's attack is waiting for the next process frame.
func _dispatch_damage(hit: MonsterDamageTaken) -> void:
	var combat_epoch: int = _combat_epoch
	await get_tree().process_frame
	if not is_instance_valid(self) or not is_inside_tree() or combat_epoch != _combat_epoch:
		return
	GEventBus.monster_damage_taken.emit(hit)


## Round once per hit, after guard, vulnerability, shields and the overkill cap.
func _resolve_lifesteal(hp_lost: float, fraction: float, healing_epoch: int) -> void:
	if healing_epoch != _healing_epoch:
		return
	var heal_amount: int = floori(hp_lost * fraction)
	if heal_amount > 0:
		GEventBus.hero_healed.emit(heal_amount)


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	# HP receipts resolve before the death flush can end the wave.
	_invalidate_combat()


func _on_mission_launched(_id: String, _modifiers: PackedStringArray, _difficulty: int) -> void:
	_invalidate_combat()


func _invalidate_combat() -> void:
	_combat_epoch += 1
	_healing_epoch += 1


func _on_hero_died() -> void:
	_healing_epoch += 1


## Hero-damage spec §4.4: DI seam for the Hero's armor and elemental resists.
func set_hero_stats(provider: Object) -> void:
	_hero_stats = provider


func _hero_stat(stat: StringName) -> float:
	if _hero_stats == null or not is_instance_valid(_hero_stats) or not _hero_stats.has_method(&"get_effective_stat"):
		return 0.0
	return float(_hero_stats.call(&"get_effective_stat", stat))


## Pure Rule V mitigation (unit-tested directly). "physical": armor; "fire"/"frost": the
## caller passes the matching resist fraction; any other type is unmitigated. Floored at 1
## so no hit is ever fully negated.
static func mitigate_hero_incoming(amount: float, damage_type: String, armor: float, resist: float) -> int:
	var mitigated: float = amount
	match damage_type:
		"physical":
			mitigated = amount * HERO_INCOMING_ARMOR_COEFFICIENT / (maxf(0.0, armor) + HERO_INCOMING_ARMOR_COEFFICIENT)
		"fire", "frost":
			mitigated = amount * (1.0 - clampf(resist, 0.0, HERO_INCOMING_RESIST_CAP))
	return maxi(1, floori(mitigated))


## Rule V: mitigate using the Hero's stats AT HIT TIME, defer one frame (same cascade budget as
## monster_damage_taken, Rule V.2), then emit hero_damage_taken for Hero to apply. Hero itself owns
## the phase guard (Rule 20) and DEFEAT at 0 HP.
func _on_hero_incoming_damage(event: HeroIncomingDamageEvent) -> void:
	var resist: float = 0.0
	match event.damage_type:
		"fire":
			resist = _hero_stat(&"elemental_resist_fire")
		"frost":
			resist = _hero_stat(&"elemental_resist_frost")
	var effective: int = mitigate_hero_incoming(event.amount, event.damage_type, _hero_stat(&"armor"), resist)
	var source_type: int = event.source_type
	await get_tree().process_frame
	if not is_instance_valid(self):
		return
	GEventBus.hero_damage_taken.emit(effective, source_type)
