class_name MonsterDamageTaken
extends Resource

## Event-payload Resource for the monster_damage_taken EventBus signal.
##
## ADR-0001 Rule 3: the combat event uses a Resource payload.
## ADR-0007: Deferred dispatch — this event is NEVER emitted synchronously.
##   Emitted via call_deferred or after await get_tree().process_frame.
## ADR-0009: Event-payload Resources are short-lived; never saved as .tres files.
## GDD source: design/gdd/event-bus.md — Damage & Status System event catalogue.
##
## Emitted by: Damage & Status System (deferred one frame after tower_attacked or
##   hero_auto_attacked fires — never synchronous, per EventBus cascade budget rule).
## Key subscribers: Monster System (apply HP reduction), Mission HUD.
##
## source_type values (GDD event-bus.md note after D&S section):
##   0 = tower, 1 = hero, 2 = trap (path traps and map hazards).
##   Consuming systems must not assume additional values without updating the catalogue.
##
## hero_bonus_tier values:
##   0 = STANDARD, 1 = ELITE, 2 = BOSS.
##   Forwarded from HeroAutoAttackEvent — used by D&S for damage bonus multiplier.
##   Set to 0 for tower-sourced damage.

## One-shot receipt for the attacker that requested this exact hit. A miss,
## discarded hit or shield-only impact never grants health.
signal hp_resolved(hp_lost: float)

enum Source { TOWER, HERO, TRAP }

@export var entity_id: int = -1
@export var amount: int = 0
@export var source_type: int = Source.TOWER
@export var is_crit: bool = false
@export var hero_bonus_tier: int = 0  ## 0 = STANDARD, 1 = ELITE, 2 = BOSS
## Tower veterancy (design/quick-specs/tower-veterancy-2026-11-04.md): the
## tower that dealt this hit, -1 for hero/other sources.
@export var source_tower_id: int = -1

## Element of the resolved hit. Empty for untyped physical and trap damage.
var element: StringName = &""
## Colour of the damage number when it is not the element's: a look only, no
## water reaction or resistance comes from it.
var number_type: StringName = &""
