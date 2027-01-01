class_name HeroSkillEffectResource
extends Resource

## Formalized `effect_data` schema for SkillDefinitionResource, per
## design/gdd/hero-skill-build.md Rule 2 (amended 2026-09-01, PoE-scale
## content pass — "No longer deferred"). Distinct from SkillResource's own
## skill_power_coefficient (src/core/hero/skill_resource.gd) — that field is
## the one already fixed and consumed by Damage & Status's live combat
## pipeline (Formula D7); this Resource's own copy of the same-named field
## is catalogue/identity metadata (SkillDefinitionResource's consumers —
## Hero Skill Build's category-profile derivation, Hero Skill Tree's
## Choice-node candidate resolution — never read it for combat math).
##
## Named `HeroSkillEffectResource` (not the GDD's bare "SkillEffectResource")
## to avoid a project-wide naming collision risk with any future non-hero
## skill/ability system — matches this project's existing disambiguation
## precedent (e.g. `TowerMissionState` vs. a bare `MissionState`).

## physical | fire | ice | poison | lightning | arcane, or "" for non-damage
## support/buff skills ("" is distinct from "physical" — see VALID_DAMAGE_TYPES).
## Renamed 2026-09-04 (player decision): "frost" -> "ice", the canonical name
## for this project's damage-classification taxonomy (see VALID_TAGS below) —
## same underlying type, only the name changed; no gameplay change.
## Open, growing list, not a fixed enum closed for all time (player's own
## framing: "we can add more tags/classification as necessary later") — adding
## a new value here is expected as real content needs it, same as any other
## VALID_* const in this codebase.
@export var damage_type: String = ""

## melee_arc | projectile_pierce | projectile_spread | beam | aoe_zone |
## self_buff | totem | channel | dash | ward
## dash (2026-12-08): the hero lunges up to reach_cells toward its priority
## target (or along its walk input when nothing is in range) and strikes every
## monster along the line. ward (2026-12-08): the hero plants a ward at its
## feet that lasts zone_duration s and strikes every monster within reach_cells
## of it on placement and every zone_pulse_interval s after. Resolved by Hero.
## Since 2026-12-23 (GDD hero.md Rule 12a) every delivery has its own shape, see
## HeroSkillShape: melee_arc a wide swing, projectile_pierce a line,
## projectile_spread a narrow cone, beam one monster (then its chain), aoe_zone a
## disc, totem a planted ward, channel a ward that follows the hero.
@export var delivery: String = ""

## How far the skill reaches, in cells: lunge length (dash), shot length
## (projectiles, beam), swing or disc radius (the rest), and for tower buffs how
## far from the hero they reach.
@export var reach_cells: float = 0.0
## aoe_zone: drop the disc on the priority target instead of around the hero.
@export var zone_at_target: bool = false
## Looks only, for zone_at_target: the zone comes down from the sky (a meteor)
## instead of out of the hero's hand.
@export var falls_from_sky: bool = false
## ward / totem / channel: seconds it lasts.
@export var zone_duration: float = 0.0
## ward / totem / channel: seconds between its strikes.
@export var zone_pulse_interval: float = 0.0

## Cast buffs (2026-12-23), for any delivery. The first two are shares of the
## hero's max HP; hero_power raises both attack stats and tower_haste /
## tower_damage raise nearby towers' fire rate / damage (0.2 = +20%).
## Everything but the heal lasts buff_duration s; a recast refreshes it.
@export var cast_heal: float = 0.0
@export var cast_shield: float = 0.0
@export var hero_power: float = 0.0
@export var tower_haste: float = 0.0
@export var tower_damage: float = 0.0
@export var buff_duration: float = 0.0

## Per-skill scalar, [0.5, 3.0]. Catalogue/identity copy — see class doc
## comment for why this duplicates SkillResource's own field of the same name.
@export var skill_power_coefficient: float = 1.0

## slow | knockback | armor_shred | dot_burn | dot_poison | dot_bleed |
## dot_haemorrhage | chain | fork | stun | lifesteal_bonus | none
@export var secondary_effect: String = "none"

## Bleed/haemorrhage spec (2026-10-06): only read when secondary_effect is
## dot_bleed or dot_haemorrhage (applied on hit by MonsterManager). bleed_value
## is the fraction of the target's HP each stack deals over bleed_duration;
## bleed_stacks is how many stacks one hit adds (capped per monster at
## MonsterManager.BLEED_MAX_STACKS). dot_haemorrhage also ruptures at max stacks.
@export var bleed_value: float = 0.0
@export var bleed_duration: float = 0.0
@export var bleed_stacks: int = 0

## Skill secondary effects spec (2026-10-07): parameters for every other
## secondary_effect, applied on hit (monster effects by MonsterManager, chain
## and lifesteal_bonus by Hero). Meaning per effect:
##   dot_burn / dot_poison: secondary_value = fraction of target HP over secondary_duration s
##   slow:            secondary_value = slow fraction (0.3 = 30% slower) for secondary_duration s
##   stun:            secondary_duration = seconds stunned (halved on bosses)
##   armor_shred:     secondary_value = extra damage taken (0.2 = +20%) for secondary_duration s
##   knockback:       secondary_value = cells pushed back along the path (bosses immune)
##   chain:           secondary_count = extra targets, secondary_value = power per jump (0.6 = 60%)
##   lifesteal_bonus: secondary_value = flat lifesteal added for secondary_duration s (on cast)
@export var secondary_value: float = 0.0
@export var secondary_duration: float = 0.0
@export var secondary_count: int = 0

## Set only by the skill modifiers fitted to the skill (SkillModifierResource,
## 2026-12-29), never in a skill's own .tres.
@export_group("From modifiers")
@export var cooldown_scale: float = 1.0
## Further monsters the cast is aimed at, each with a shot of its own.
@export var extra_shots: int = 0
## Leaps to monsters the cast did not strike, at this share of its power.
@export var bonus_chain_jumps: int = 0
@export var bonus_chain_power: float = 0.0
## Shield per monster struck, as a share of the hero's max HP.
@export var fortify_shield: float = 0.0
## Every nth cast hits this many times as hard. 0 = never.
@export var nth_cast: int = 0
@export var nth_cast_scale: float = 1.0
## Damage every cast adds to the hero's next casts.
@export var surge: float = 0.0
@export_group("")

## Which of secondary_value / secondary_duration / secondary_count each effect requires.
const SECONDARY_PARAM_RULES: Dictionary = {
	"dot_burn": ["value", "duration"], "dot_poison": ["value", "duration"],
	"slow": ["value", "duration"], "stun": ["duration"], "armor_shred": ["value", "duration"],
	"knockback": ["value"], "chain": ["value", "count"], "lifesteal_bonus": ["value", "duration"],
}

## Two independent tag families share this one array (both consumed by
## hero-skill-build.md Rule 13's typed passive-slot skill-modifier
## compatibility check, `requires_tag`):
##   (a) delivery-shape tags (pre-existing): Area/Projectile/Duration/
##       Channeling/Totem/Melee/Ranged/Buff.
##   (b) damage-classification tags (added 2026-09-04, player-directed
##       reclassification pass — see this const's own doc comment below).
## A skill's `tags` array is the union of whichever of both families apply —
## e.g. a fire melee skill carries both `Melee` and `Fire`/`Basic`/
## `Elemental`/`DifferentDamage`.
@export var tags: Array[String] = []

const VALID_DAMAGE_TYPES: Array[String] = ["", "physical", "fire", "ice", "poison", "lightning", "arcane"]
const VALID_DELIVERIES: Array[String] = [
	"melee_arc", "projectile_pierce", "projectile_spread", "beam", "aoe_zone", "self_buff", "totem", "channel", "dash", "ward",
]
const VALID_SECONDARY_EFFECTS: Array[String] = [
	"slow", "knockback", "armor_shred", "dot_burn", "dot_poison", "dot_bleed", "dot_haemorrhage",
	"chain", "fork", "stun", "lifesteal_bonus", "none",
]
## Damage-classification tags (2026-09-04, player-directed reclassification
## pass — `docs/tech-debt-register.md` TD-hero-skill-003 has the full history).
## Authored directly onto each damage-dealing skill's own `tags` array (not a
## separate central lookup table — same authoring convention as the
## pre-existing delivery-shape tags), per damage_type:
##   fire/water/earth/wind/poison ("Basic Elemental") -> own name + Basic + Elemental + DifferentDamage
##   ice/lightning/light/dark/solar/steam/spark ("Advanced Elemental") -> Advanced + Elemental + DifferentDamage (no own-name tag)
##   arcane ("Magic")                            -> Basic + Magic + DifferentDamage (no own-name tag)
##   physical, "" (no damage_type)                -> no classification tags at all
##   bleed/haemorrhage (future, not-yet-authored physical-lineage DoT family) ->
##     Physical + DoT (player decision, 2026-09-08: "Bleed gets 'physical'" plus
##     a dedicated DoT tag, not Physical alone) — no `damage_type` value exists
##     for either yet, so no skill carries this combination today; the DoT tag
##     is added to VALID_TAGS in advance of that content, not speculatively used.
## poison classified 2026-09-08 (player decision): Basic Elemental, same
## treatment as fire — see `elem_poison_nova.tres`.
## Player's own framing: "we can add more tags/classification as necessary
## later" — this list grows as real content needs new values, same pattern
## as VALID_DAMAGE_TYPES above.
##
## ItemDefinitionResource.VALID_REQUIRES_TAGS (src/core/inventory/
## item_definition_resource.gd) intentionally duplicates only the pre-
## existing delivery-shape half of VALID_TAGS, not this new classification
## half — no skill-modifier currently needs to gate on a damage
## classification, so extending that duplicate now would be speculative.
## Flagged here so the two lists' "mirrors X" doc comments don't silently
## drift further out of sync without a reader knowing why.
const VALID_TAGS: Array[String] = [
	"Area", "Projectile", "Duration", "Channeling", "Totem", "Melee", "Ranged", "Buff",
	"Fire", "Water", "Earth", "Wind", "Poison", "Basic", "Advanced", "Elemental", "Magic", "DifferentDamage", "Physical", "DoT",
]


func validate() -> Array[String]:
	var errors: Array[String] = []
	if not VALID_DAMAGE_TYPES.has(damage_type):
		errors.append("damage_type must be one of %s (got '%s')" % [VALID_DAMAGE_TYPES, damage_type])
	if not VALID_DELIVERIES.has(delivery):
		errors.append("delivery must be one of %s (got '%s')" % [VALID_DELIVERIES, delivery])
	if skill_power_coefficient < 0.5 or skill_power_coefficient > 3.0:
		errors.append("skill_power_coefficient must be in [0.5, 3.0] (got %.2f)" % skill_power_coefficient)
	var buffs_towers: bool = tower_haste > 0.0 or tower_damage > 0.0
	if (damage_type != "" or buffs_towers or delivery in ["dash", "ward"]) and reach_cells <= 0.0:
		errors.append("reach_cells must be > 0 for delivery %s (got %s)" % [delivery, reach_cells])
	if (delivery == "ward" or (damage_type != "" and delivery in ["totem", "channel"])) and (zone_duration <= 0.0 or zone_pulse_interval <= 0.0):
		errors.append("zone_duration and zone_pulse_interval must be > 0 for delivery %s" % delivery)
	if (buffs_towers or cast_shield > 0.0 or hero_power > 0.0) and buff_duration <= 0.0:
		errors.append("buff_duration must be > 0 for a skill with a shield, power or tower buff")
	if not VALID_SECONDARY_EFFECTS.has(secondary_effect):
		errors.append("secondary_effect must be one of %s (got '%s')" % [VALID_SECONDARY_EFFECTS, secondary_effect])
	if secondary_effect == "dot_bleed" or secondary_effect == "dot_haemorrhage":
		if bleed_value <= 0.0 or bleed_value > 1.0:
			errors.append("bleed_value must be in (0, 1] for %s (got %s)" % [secondary_effect, bleed_value])
		if bleed_duration <= 0.0:
			errors.append("bleed_duration must be > 0 for %s (got %s)" % [secondary_effect, bleed_duration])
		if bleed_stacks < 1:
			errors.append("bleed_stacks must be >= 1 for %s (got %d)" % [secondary_effect, bleed_stacks])
	if SECONDARY_PARAM_RULES.has(secondary_effect):
		var needed: Array = SECONDARY_PARAM_RULES[secondary_effect]
		if needed.has("value") and secondary_value <= 0.0:
			errors.append("secondary_value must be > 0 for %s" % secondary_effect)
		if needed.has("duration") and secondary_duration <= 0.0:
			errors.append("secondary_duration must be > 0 for %s" % secondary_effect)
		if needed.has("count") and secondary_count < 1:
			errors.append("secondary_count must be >= 1 for %s" % secondary_effect)
		if secondary_effect in ["dot_burn", "dot_poison", "slow", "chain"] and secondary_value > 1.0:
			errors.append("secondary_value must be <= 1 for %s" % secondary_effect)
	for tag: String in tags:
		if not VALID_TAGS.has(tag):
			errors.append("tags entry '%s' is not one of %s" % [tag, VALID_TAGS])
	return errors
