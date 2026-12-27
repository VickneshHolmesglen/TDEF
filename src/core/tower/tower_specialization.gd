class_name TowerSpecialization
extends RefCounted

## Tower upgrade branches (backlog 2026-12-12). Once per mission, between
## waves, a placed tower can be specialised down one of two paths for its
## attack style. The path rewrites the tower's mission copies of its Weapon,
## Focus and Power (ADR-0008: never the blueprint), so every existing damage,
## range and splash rule picks the change up with no new code in the combat
## loop. Mission runtime only: nothing is saved and a sold tower loses it.
##
## Paths per style (AttackStyle, plus "support" for AURA towers). Each path is
## a list of edits: "stat" is a WeaponComponent property, "range" (Focus
## attack range in cells) or "effect_duration" (Power); "mul" multiplies,
## "add" adds, "max" caps the result after the edit.
##
## [codeblock]
## var paths: Array[StringName] = TowerSpecialization.paths_for_style(&"cannon")
## TowerSpecialization.apply(state, paths[0])  # Mortar
## [/codeblock]

const SUPPORT: StringName = &"support"

## Price of a specialisation as a share of the price paid for the tower.
const COST_FRACTION: float = 0.6

## style -> [path A, path B]
const STYLE_PATHS: Dictionary[StringName, Array] = {
	AttackStyle.ARROW: [&"longbow", &"volley"],
	AttackStyle.CANNON: [&"mortar", &"rapid_shot"],
	AttackStyle.MAGIC: [&"arcane_focus", &"spellweaver"],
	AttackStyle.SIEGE: [&"earthshaker", &"breacher"],
	SUPPORT: [&"wide_aura", &"strong_aura"],
	AttackStyle.AXE: [&"keen_edge", &"twin_axes"],
	AttackStyle.QUAKE: [&"aftershock", &"heavy_head"],
	AttackStyle.ROLL: [&"long_slide", &"spiked_stone"],
	AttackStyle.SPIRIT: [&"deep_hollow", &"restless_dead"],
	AttackStyle.MOTH: [&"second_moth", &"wide_wings"],
	AttackStyle.TONGUE: [&"second_stomach", &"strong_acid"],
	AttackStyle.BROOD: [&"fat_clutch", &"early_hatch"],
	AttackStyle.SHADOW: [&"long_shadows", &"deep_dusk"],
	AttackStyle.WALL: [&"long_watch", &"iron_teeth"],
	AttackStyle.SPORE: [&"swollen_caps", &"drifting_spores"],
	AttackStyle.RAY: [&"white_heat", &"afterglow"],
	AttackStyle.RIFT: [&"twin_rifts", &"long_fall"],
}

## path -> edits. Names and descriptions: TOWER_SPEC_<ID> / TOWER_SPEC_<ID>_DESC.
const PATH_EDITS: Dictionary[StringName, Array] = {
	# Arrow: reach and crits, or a hail of weaker arrows.
	&"longbow": [{"stat": "range", "add": 2}, {"stat": "crit_chance", "add": 0.15, "max": 0.8}],
	&"volley": [{"stat": "attack_speed", "mul": 1.6}, {"stat": "weapon_damage", "mul": 0.85}],
	# Cannon: slow heavy splash, or fast single shots.
	&"mortar": [{"stat": "aoe_radius_cells", "add": 1}, {"stat": "weapon_damage", "mul": 1.25},
			{"stat": "attack_speed", "mul": 0.8}],
	&"rapid_shot": [{"stat": "attack_speed", "mul": 1.5}, {"stat": "weapon_damage", "mul": 0.85}],
	# Magic: raw power, or more frequent, longer-lasting status effects.
	&"arcane_focus": [{"stat": "weapon_damage", "mul": 1.4}, {"stat": "attack_speed", "mul": 0.9}],
	&"spellweaver": [{"stat": "attack_speed", "mul": 1.25},
			{"stat": "status_proc_chance", "add": 0.35, "max": 1.0}, {"stat": "effect_duration", "mul": 1.5}],
	# Siege: a wider blast, or armour-breaking hits.
	&"earthshaker": [{"stat": "aoe_radius_cells", "add": 1}, {"stat": "weapon_damage", "mul": 1.15}],
	&"breacher": [{"stat": "armor_penetration", "add": 0.5, "max": 1.0}, {"stat": "weapon_damage", "mul": 1.3}],
	# Support: a bigger aura, or a stronger one.
	&"wide_aura": [{"stat": "aura_radius_cells", "add": 1}],
	&"strong_aura": [{"stat": "aura_effect_value", "mul": 1.5}],
	# Axe: finishes monsters earlier, or throws more axes.
	&"keen_edge": [{"stat": "finish_below", "add": 0.1, "max": 0.5}],
	&"twin_axes": [{"stat": "attack_speed", "mul": 1.4}, {"stat": "weapon_damage", "mul": 0.9}],
	# Quake: a wider circle, or a harder blow.
	&"aftershock": [{"stat": "range", "add": 1}, {"stat": "weapon_damage", "mul": 0.9}],
	&"heavy_head": [{"stat": "weapon_damage", "mul": 1.5}, {"stat": "attack_speed", "mul": 0.85}],
	# Rockslide: rolls farther, or crushes armour.
	&"long_slide": [{"stat": "roll_cells", "add": 3, "max": 10}],
	&"spiked_stone": [{"stat": "armor_penetration", "add": 0.5, "max": 1.0}, {"stat": "weapon_damage", "mul": 1.2}],
	# Spirits: room for more of them, or a quicker hand.
	&"deep_hollow": [{"stat": "spirit_cap", "add": 2, "max": 8}],
	&"restless_dead": [{"stat": "attack_speed", "mul": 1.3}],
	# Moths: another one, or one that roams farther and bites harder.
	&"second_moth": [{"stat": "moth_count", "add": 1, "max": 3}, {"stat": "weapon_damage", "mul": 0.7}],
	&"wide_wings": [{"stat": "range", "add": 2}, {"stat": "weapon_damage", "mul": 1.2}],
	# Maw: room for two, or one that comes out in a worse state.
	&"second_stomach": [{"stat": "belly_size", "add": 1, "max": 3}],
	&"strong_acid": [{"stat": "weapon_damage", "mul": 1.5}, {"stat": "armor_penetration", "add": 0.5, "max": 1.0}],
	# Brood: more eggs saved up, or laid quicker.
	&"fat_clutch": [{"stat": "clutch_size", "add": 4, "max": 10}],
	&"early_hatch": [{"stat": "attack_speed", "mul": 1.4}],
	# Shadows: more monsters tied, or more of each hit passed on.
	&"long_shadows": [{"stat": "bind_count", "add": 2, "max": 8}],
	&"deep_dusk": [{"stat": "bind_share", "add": 0.1, "max": 0.5}],
	# Wall: it stands longer, or its spikes bite deeper.
	&"long_watch": [{"stat": "wall_seconds", "add": 1.5, "max": 6.0}],
	&"iron_teeth": [{"stat": "weapon_damage", "mul": 1.7}],
	# Spores: heavier bursts, or spores on more monsters sooner.
	&"swollen_caps": [{"stat": "spore_burst", "add": 0.75, "max": 3.0}],
	&"drifting_spores": [{"stat": "attack_speed", "mul": 1.4}, {"stat": "range", "add": 1}],
	# Ray: hotter on one monster, or still hot when it moves on.
	&"white_heat": [{"stat": "heat_cap", "add": 1.0, "max": 4.0}],
	&"afterglow": [{"stat": "heat_kept", "add": 0.6, "max": 1.0}],
	# Rift: two blades at once, or one that gains more from afar.
	&"twin_rifts": [{"stat": "rift_count", "add": 1, "max": 3}, {"stat": "weapon_damage", "mul": 0.7}],
	&"long_fall": [{"stat": "distance_step", "add": 0.06, "max": 0.3}],
}


## path -> emblem colour (TowerBranchEmblem, the pick flourish). The two
## paths of a style get clearly different hues so a glance tells them apart.
const PATH_COLORS: Dictionary[StringName, Color] = {
	&"longbow": Color(0.36, 0.72, 0.36), &"volley": Color(0.78, 0.86, 0.3),
	&"mortar": Color(0.92, 0.42, 0.2), &"rapid_shot": Color(0.98, 0.72, 0.22),
	&"arcane_focus": Color(0.66, 0.4, 0.95), &"spellweaver": Color(0.3, 0.8, 0.92),
	&"earthshaker": Color(0.74, 0.54, 0.3), &"breacher": Color(0.85, 0.3, 0.36),
	&"wide_aura": Color(0.3, 0.78, 0.68), &"strong_aura": Color(1.0, 0.84, 0.36),
	&"keen_edge": Color(0.86, 0.26, 0.24), &"twin_axes": Color(0.96, 0.66, 0.3),
	&"aftershock": Color(0.5, 0.66, 0.8), &"heavy_head": Color(0.62, 0.5, 0.38),
	&"long_slide": Color(0.86, 0.62, 0.32), &"spiked_stone": Color(0.52, 0.56, 0.64),
	&"deep_hollow": Color(0.26, 0.6, 0.46), &"restless_dead": Color(0.64, 0.9, 0.5),
	&"second_moth": Color(0.96, 0.44, 0.16), &"wide_wings": Color(0.98, 0.72, 0.24),
	&"second_stomach": Color(0.44, 0.66, 0.28), &"strong_acid": Color(0.74, 0.86, 0.2),
	&"fat_clutch": Color(0.98, 0.7, 0.6), &"early_hatch": Color(0.72, 0.34, 0.54),
	&"long_shadows": Color(0.42, 0.36, 0.78), &"deep_dusk": Color(0.42, 0.88, 0.78),
	&"long_watch": Color(0.36, 0.56, 0.9), &"iron_teeth": Color(0.72, 0.7, 0.66),
	&"swollen_caps": Color(0.88, 0.42, 0.2), &"drifting_spores": Color(0.78, 0.94, 0.38),
	&"white_heat": Color(0.96, 0.98, 1.0), &"afterglow": Color(0.4, 0.86, 0.94),
	&"twin_rifts": Color(0.62, 0.46, 1.0), &"long_fall": Color(0.92, 0.72, 0.34),
}

## The style a placed tower specialises under: SUPPORT for AURA weapons,
## otherwise its AttackStyle (arrow/cannon/magic/siege).
## Example: TowerSpecialization.style_of(state) -> &"cannon"
static func style_of(state: TowerMissionState) -> StringName:
	if state.weapon.projectile_type == "AURA":
		return SUPPORT
	return AttackStyle.resolve(String(state.foundation.archetype), state.foundation.tier,
			state.weapon.component_id)


## The two path ids of a style (empty for an unknown style).
static func paths_for_style(style: StringName) -> Array[StringName]:
	var paths: Array[StringName] = []
	for path: StringName in STYLE_PATHS.get(style, []):
		paths.append(path)
	return paths


## Gold to specialise a tower bought for `placement_cost` (at least 1).
## Example: TowerSpecialization.cost_for(90) == 54
static func cost_for(placement_cost: int) -> int:
	return maxi(1, roundi(placement_cost * COST_FRACTION))


## Player-facing name of a path ("Mortar").
static func display_name(path: StringName) -> String:
	return TranslationServer.translate(StringName("TOWER_SPEC_" + String(path).to_upper()))


## Player-facing one-line effect of a path ("+1 splash, +25% damage, -20% speed").
static func description(path: StringName) -> String:
	return TranslationServer.translate(StringName("TOWER_SPEC_" + String(path).to_upper() + "_DESC"))


## Rewrites the tower's mission components with the path's edits. Returns
## false (and changes nothing) for an unknown path. Does not check style,
## phase or gold: TowerSystem.specialize_tower() owns those rules.
static func apply(state: TowerMissionState, path: StringName) -> bool:
	if not PATH_EDITS.has(path):
		return false
	for edit: Dictionary in PATH_EDITS[path]:
		var stat: String = edit["stat"]
		var target: Object = state.weapon
		var property: String = stat
		if stat == "range":
			target = state.focus
			property = "attack_range_cells"
		elif stat == "effect_duration":
			target = state.power
		var value: Variant = target.get(property)
		var result: float = float(value) * float(edit.get("mul", 1.0)) + float(edit.get("add", 0.0))
		if edit.has("max"):
			result = minf(result, float(edit["max"]))
		target.set(property, roundi(result) if value is int else result)
	return true


## Emblem colour of a path (white for an unknown path).
## Example: TowerSpecialization.color_of(&"mortar") -> orange
static func color_of(path: StringName) -> Color:
	return PATH_COLORS.get(path, Color.WHITE)
