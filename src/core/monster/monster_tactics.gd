extends RefCounted

const RULES = preload("res://src/core/combat_rules.tres")

## Empty pulses hold their cooldown, but retry at a bounded rate. The manager
## remains responsible for applying effects and emitting existing events.


static func support_ready(entity: MonsterEntity, delta: float) -> bool:
	if entity.stun_remaining > 0.0 or entity.burrowed:
		return false
	if not entity.resource.is_healer() and not entity.resource.is_haster():
		return false
	entity.heal_cooldown_remaining -= delta
	return entity.heal_cooldown_remaining <= 0.0


static func schedule_support(entity: MonsterEntity, applied: bool) -> void:
	var res: MonsterResource = entity.resource
	var interval: float = res.heal_interval_seconds if res.is_healer() else res.haste_interval_seconds
	entity.heal_cooldown_remaining = maxf(0.0, entity.heal_cooldown_remaining + interval) if applied else minf(RULES.support_retry_seconds, interval)


static func tick_dash(entity: MonsterEntity, delta: float) -> void:
	var res: MonsterResource = entity.resource
	if res.is_dasher():
		if entity.stun_remaining > 0.0:
			entity.dash_remaining = 0.0  # a stun cancels the burst
		elif entity.dash_remaining > 0.0:
			entity.dash_remaining = maxf(0.0, entity.dash_remaining - delta)
		else:
			entity.dash_cooldown_remaining -= delta
			if entity.dash_cooldown_remaining <= 0.0:
				entity.dash_cooldown_remaining += res.dash_interval_seconds
				entity.dash_remaining = res.dash_duration_seconds
