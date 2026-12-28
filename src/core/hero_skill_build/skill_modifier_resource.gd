class_name SkillModifierResource
extends Resource

## What a skill modifier item does to the skill it is fitted to
## (hero-skill-build.md Rule 14). Lives inside the item's own .tres
## (ItemDefinitionResource.skill_modifier). HeroSkillBuild.get_effect() applies
## every fitted modifier to a copy of the skill's data, so the hero, the monsters,
## the visuals and the tooltips all read the same changed skill. All factors
## multiply, so the order of the modifiers never matters.
##
## Example:
##   var data: HeroSkillEffectResource = skill.effect_data.duplicate()
##   item.skill_modifier.apply(data)

## Damage; for skills that strike nothing, how much their heal, shield or buff gives.
@export var power: float = 1.0
## Reach; skills without one last longer (or shorter) instead.
@export var reach: float = 1.0
## Seconds between two casts.
@export var cooldown: float = 1.0
## How long totems, wards, channels and buffs last.
@export var lasting: float = 1.0
## Strength and duration of the skill's own side effect (its burn, for example).
@export var side_effect_power: float = 1.0
@export var side_effect_time: float = 1.0
## The skill loses its side effect.
@export var removes_side_effect: bool = false
## Shots at further monsters. Skills that already strike everything in reach get
## `volley_reach` and keep their full power.
@export var extra_shots: int = 0
@export var volley_reach: float = 1.0
## Leaps to further monsters, at this share of the power.
@export var bonus_chain_jumps: int = 0
@export var bonus_chain_power: float = 0.0
## Shield per monster struck, as a share of the hero's max HP.
@export var fortify_shield: float = 0.0
## Every nth cast hits this many times as hard as the others. 0 = never.
@export var nth_cast: int = 0
@export var nth_cast_scale: float = 1.0
## Damage every cast adds to the hero's next casts.
@export var surge: float = 0.0


## Changes `data` in place; pass a copy, never the catalogue's own.
func apply(data: HeroSkillEffectResource) -> void:
	var strikes: bool = HeroSkillShape.strikes(data)
	if extra_shots > 0 and not HeroSkillShape.is_aimed(data):
		_scale_reach(data, volley_reach)
	else:
		data.extra_shots += extra_shots
		_scale_power(data, power, strikes)
	_scale_reach(data, reach)
	_scale_lasting(data, lasting, strikes)
	data.cooldown_scale *= cooldown
	if removes_side_effect:
		data.secondary_effect = "none"
	if strikes:
		data.secondary_value *= side_effect_power
		data.secondary_duration *= side_effect_time
	if bonus_chain_jumps > 0:
		data.bonus_chain_jumps += bonus_chain_jumps
		data.bonus_chain_power = bonus_chain_power
	data.fortify_shield += fortify_shield
	if nth_cast > 0:
		data.nth_cast = nth_cast
		data.nth_cast_scale = nth_cast_scale
	data.surge += surge


static func _scale_power(data: HeroSkillEffectResource, factor: float, strikes: bool) -> void:
	if strikes:
		data.skill_power_coefficient *= factor
		return
	data.cast_heal *= factor
	data.cast_shield *= factor
	data.hero_power *= factor
	data.tower_haste *= factor
	data.tower_damage *= factor


static func _scale_reach(data: HeroSkillEffectResource, factor: float) -> void:
	if data.reach_cells > 0.0:
		data.reach_cells *= factor
	else:
		_scale_lasting(data, factor, HeroSkillShape.strikes(data))


static func _scale_lasting(data: HeroSkillEffectResource, factor: float, strikes: bool) -> void:
	data.zone_duration *= factor
	data.buff_duration *= factor
	if not strikes:  # lifesteal from a cast; a struck monster's slow is not the skill's own time
		data.secondary_duration *= factor
