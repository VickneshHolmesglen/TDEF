class_name DamageNumberEvent
extends Resource

## Payload of GEventBus.monster_damage_number_requested: one number to show over
## a monster that was just hit (event-bus.md Core Rule 4: five fields or more
## travel as a Resource). Short-lived, never saved.

@export var entity_id: int = -1
@export var world_position: Vector2 = Vector2.ZERO
## Damage dealt, after guards, wards and armour shred.
@export var amount: int = 0
@export var is_crit: bool = false
## "physical", "fire", "ice"/"frost", "poison", "lightning", "arcane" or "bleed".
## Empty for untyped hits (traps, boulders, bombs). Colours the number only.
@export var damage_type: StringName = &""
## The hero's extra damage against an elite (1) or a boss (2); 0 for every other hit.
@export var hero_bonus_tier: int = 0
## A burn, poison or bleed tick: a small number, no shake, no yelp.
@export var over_time: bool = false


## Example: `DamageNumberEvent.create(7, monster.global_position, 42, false, &"fire")`
static func create(id: int, position: Vector2, damage: int, crit: bool,
		type: StringName = &"") -> DamageNumberEvent:
	var event := DamageNumberEvent.new()
	event.entity_id = id
	event.world_position = position
	event.amount = damage
	event.is_crit = crit
	event.damage_type = type
	return event
