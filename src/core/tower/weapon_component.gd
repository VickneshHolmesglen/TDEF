class_name WeaponComponent
extends Resource

## Weapon slot component (ADR-0008 Amendment 2026-07-19 — implementation
## catch-up). Schema per design/gdd/tower.md's Weapon table (lines ~65-75).

## Content-authored identifier for this named component asset (e.g.
## "weap_frost_bolt") — see FoundationComponent.component_id's doc comment.
@export var component_id: String = ""

@export var weapon_damage: float = 10.0     # [8.0, 120.0]
@export var attack_speed: float = 1.0       # [0.5, 4.0]
@export var projectile_type: String = "BALLISTIC"  # HOMING | BALLISTIC | BEAM | AURA | QUAKE (hits all in range) | ROLL (TowerBoulder) | HUNT (TowerMoth) | SWALLOW | BROOD (TowerHatchling) | WALL (RoadWall) | RIFT (RiftStrike)
## Elemental archetype — "" | fire | frost | poison | lightning | arcane
## (design/gdd/tower.md "Elemental sub-type color language"). Drives
## ProjectileVisual's VFX color AND, as of the Tower Stats System Phase 1
## (player-requested 2026-08-16), real damage resolution: TowerSystem looks
## up the target's MonsterResource.elemental_resistances by this key and
## reduces damage accordingly (see tower_system.gd::_try_attack()). "" means
## physical — no resistance lookup, matches every monster's default (missing-
## key) resistance of 0.0. Poison/lightning/arcane have no assigned VFX color
## yet (Vertical Slice/Alpha scope); an unrecognized value falls back to the
## generic elemental placeholder color in ProjectileVisual but still resolves
## correctly for damage (resistance lookup and VFX color are independent).
@export var element: String = ""
@export var aura_effect_type: String = ""   # Support/AURA only, any effect id or ""
@export var aura_effect_value: float = 0.0  # Support/AURA only, [0.0, ...]
@export var aura_radius_cells: int = 0      # Support/AURA only, [1, 6]
@export var aoe_radius_cells: int = 0       # BALLISTIC only, [0, 4]
## Tower Stats System Phase 1 (player-requested 2026-08-16). Chance per
## attack to land a critical hit, applying crit_multiplier to that hit's
## damage. Mirrors Hero's crit concept (HeroTuning.crit_chance_cap, 0.85) but
## as a plain flat field, not Hero's Dictionary+get_effective_stat() runtime-
## modifier system — towers have no equipment/rune modifier stack today, so
## introducing one just for crit would be disproportionate scope.
@export var crit_chance: float = 0.0        # [0.0, 0.8]
## Flat multiplier applied to a hit's damage when crit_chance rolls true.
## No base-plus-bonus split (unlike Hero's CRIT_MULTIPLIER_BASE) — see
## crit_chance's own doc comment for why.
@export var crit_multiplier: float = 1.5    # [1.0, 3.0]
## Fraction of armored-monster damage mitigation (ARMORED_MITIGATION_
## MULTIPLIER in damage_status.gd, currently a flat 50%) this weapon negates.
## 0.0 = no change to today's mitigation; 1.0 = mitigation fully countered.
@export var armor_penetration: float = 0.0  # [0.0, 1.0]
## Chance per attack that this weapon's Power effect (PowerComponent.
## effect_type) actually applies. Previously effects always applied on every
## hit (no roll existed) — 1.0 preserves that behavior for existing content;
## values below 1.0 make status-effect towers a real probabilistic choice
## rather than a guarantee.
@export var status_proc_chance: float = 1.0 # [0.0, 1.0]
## Chain lightning (backlog 2026-12-13): after a hit lands, the shot arcs on
## to this many more monsters, each the nearest not-yet-hit one within
## TowerSystem.CHAIN_RANGE_CELLS of the last, for a falling share of the
## damage (TowerSystem.CHAIN_DAMAGE_FALLOFF per jump). 0 = no chain.
@export var chain_count: int = 0            # [0, 5]
## Executioner (boss-blueprints spec 2026-12-27): a monster other than a boss
## left at or below this share of its health by this weapon's hit dies at once.
## 0 = no finishing blow.
@export var finish_below: float = 0.0       # [0.0, 0.5]
## Rockslide (boss-blueprints spec 2026-12-27), ROLL only: how many cells of road
## the boulder rolls back along from where it lands.
@export var roll_cells: int = 0             # [0, 10]
## Spirits (boss-blueprints spec 2026-12-27): how many monsters that fall in range
## stay with the tower as spirits until the wave ends. Each throws a wisp of its
## own with every shot (TowerSystem.SPIRIT_DAMAGE_SHARE). HOMING only, 0 = none.
@export var spirit_cap: int = 0             # [0, 8]
## Emberwing (boss-blueprints spec 2026-12-27), HUNT only: how many ember moths
## the roost sends out. attack_speed is how often one bites a lone monster.
@export var moth_count: int = 0             # [0, 3]
## Mire Maw (boss-blueprints spec 2026-12-27), SWALLOW only: how many monsters it
## takes in at once.
@export var belly_size: int = 0             # [0, 3]
## Brood Nest (boss-blueprints spec 2026-12-27), BROOD only: how many eggs the
## nest holds. attack_speed is how many it lays per second, wave or not.
@export var clutch_size: int = 0            # [0, 10]
## Duskbinder (boss-blueprints spec 2026-12-27), BEAM only: each hit ties the
## shadows of this many monsters together, 0 = none, and this share of the health
## one of them loses to a hit the others lose too.
@export var bind_count: int = 0             # 0 or [2, 8]
@export var bind_share: float = 0.0         # [0.0, 0.5]
## Warden's Wall (boss-blueprints spec 2026-12-27), WALL only: how long its wall
## stands, and the longest it holds any one monster (seconds). It strikes the
## monsters pressed against it at attack_speed.
@export var wall_seconds: float = 0.0       # [0.0, 6.0]
## Sporecap (boss-blueprints spec 2026-12-27), HOMING only: a monster it has hit
## leaves a toadstool where it falls, and that bursts for this share of the
## tower's hit. 0 = none.
@export var spore_burst: float = 0.0        # [0.0, 3.0]
## Prism Horn (boss-blueprints spec 2026-12-27), BEAM only: each hit on the same
## monster adds this share to the next one, up to heat_cap; when it falls or gets
## away, heat_kept of the heat stays for the next monster.
@export var heat_step: float = 0.0          # [0.0, 1.0]
@export var heat_cap: float = 0.0           # [0.0, 4.0]
@export var heat_kept: float = 0.0          # [0.0, 1.0]
## Rift Obelisk (boss-blueprints spec 2026-12-27), RIFT only: how many monsters one
## attack strikes, and what each cell between tower and monster adds to the hit
## (TowerSystem.RIFT_FAR_CELLS at most).
@export var rift_count: int = 0             # [0, 3]
@export var distance_step: float = 0.0      # [0.0, 0.3]
@export var damaged: bool = false


func validate() -> bool:
	var valid: bool = true
	if weapon_damage < 8.0 or weapon_damage > 120.0:
		push_error("[WeaponComponent] weapon_damage %.1f outside [8.0, 120.0]" % weapon_damage)
		valid = false
	if attack_speed < 0.5 or attack_speed > 4.0:
		push_error("[WeaponComponent] attack_speed %.2f outside [0.5, 4.0]" % attack_speed)
		valid = false
	if aoe_radius_cells < 0 or aoe_radius_cells > 4:
		push_error("[WeaponComponent] aoe_radius_cells %d outside [0, 4]" % aoe_radius_cells)
		valid = false
	if crit_chance < 0.0 or crit_chance > 0.8:
		push_error("[WeaponComponent] crit_chance %.2f outside [0.0, 0.8]" % crit_chance)
		valid = false
	if crit_multiplier < 1.0 or crit_multiplier > 3.0:
		push_error("[WeaponComponent] crit_multiplier %.2f outside [1.0, 3.0]" % crit_multiplier)
		valid = false
	if armor_penetration < 0.0 or armor_penetration > 1.0:
		push_error("[WeaponComponent] armor_penetration %.2f outside [0.0, 1.0]" % armor_penetration)
		valid = false
	if status_proc_chance < 0.0 or status_proc_chance > 1.0:
		push_error("[WeaponComponent] status_proc_chance %.2f outside [0.0, 1.0]" % status_proc_chance)
		valid = false
	if chain_count < 0 or chain_count > 5:
		push_error("[WeaponComponent] chain_count %d outside [0, 5]" % chain_count)
		valid = false
	if finish_below < 0.0 or finish_below > 0.5:
		push_error("[WeaponComponent] finish_below %.2f outside [0.0, 0.5]" % finish_below)
		valid = false
	if roll_cells < 0 or roll_cells > 10 or (projectile_type == "ROLL" and roll_cells == 0):
		push_error("[WeaponComponent] roll_cells %d outside [0, 10], or 0 on a ROLL weapon" % roll_cells)
		valid = false
	if spirit_cap < 0 or spirit_cap > 8:
		push_error("[WeaponComponent] spirit_cap %d outside [0, 8]" % spirit_cap)
		valid = false
	if moth_count < 0 or moth_count > 3 or (projectile_type == "HUNT") != (moth_count > 0):
		push_error("[WeaponComponent] moth_count %d outside [0, 3], or not on a HUNT weapon only" % moth_count)
		valid = false
	if belly_size < 0 or belly_size > 3 or (projectile_type == "SWALLOW") != (belly_size > 0):
		push_error("[WeaponComponent] belly_size %d outside [0, 3], or not on a SWALLOW weapon only" % belly_size)
		valid = false
	if clutch_size < 0 or clutch_size > 10 or (projectile_type == "BROOD") != (clutch_size > 0):
		push_error("[WeaponComponent] clutch_size %d outside [0, 10], or not on a BROOD weapon only" % clutch_size)
		valid = false
	if bind_count != 0 and (bind_count < 2 or bind_count > 8 or projectile_type != "BEAM"):
		push_error("[WeaponComponent] bind_count %d outside [2, 8], or not on a BEAM weapon" % bind_count)
		valid = false
	if bind_share < 0.0 or bind_share > 0.5 or (bind_share > 0.0) != (bind_count > 0):
		push_error("[WeaponComponent] bind_share %.2f outside [0.0, 0.5], or without a bind_count" % bind_share)
		valid = false
	if wall_seconds < 0.0 or wall_seconds > 6.0 or (projectile_type == "WALL") != (wall_seconds > 0.0):
		push_error("[WeaponComponent] wall_seconds %.1f outside [0.0, 6.0], or not on a WALL weapon only" % wall_seconds)
		valid = false
	if spore_burst < 0.0 or spore_burst > 3.0 or (spore_burst > 0.0 and projectile_type != "HOMING"):
		push_error("[WeaponComponent] spore_burst %.2f outside [0.0, 3.0], or not on a HOMING weapon" % spore_burst)
		valid = false
	if heat_step < 0.0 or heat_step > 1.0 or heat_cap < 0.0 or heat_cap > 4.0 or heat_kept < 0.0 or heat_kept > 1.0 \
			or (heat_step > 0.0) != (heat_cap > 0.0) or (heat_step > 0.0 and projectile_type != "BEAM"):
		push_error("[WeaponComponent] heat %.2f/%.2f/%.2f out of range, or not on a BEAM weapon" % [heat_step, heat_cap, heat_kept])
		valid = false
	if rift_count < 0 or rift_count > 3 or (projectile_type == "RIFT") != (rift_count > 0):
		push_error("[WeaponComponent] rift_count %d outside [0, 3], or not on a RIFT weapon only" % rift_count)
		valid = false
	if distance_step < 0.0 or distance_step > 0.3 or (distance_step > 0.0 and projectile_type != "RIFT"):
		push_error("[WeaponComponent] distance_step %.2f outside [0.0, 0.3], or not on a RIFT weapon" % distance_step)
		valid = false
	return valid


## Player-facing line for the one rule only a boss tower has, "" for the others.
## Example: axe.rule_summary() -> "Kills monsters at 20% health or less (not bosses)"
func rule_summary() -> String:
	if finish_below > 0.0:
		return TranslationServer.translate(&"TOWER_RULE_FINISH") % roundi(finish_below * 100.0)
	if projectile_type == "QUAKE":
		return TranslationServer.translate(&"TOWER_RULE_QUAKE")
	if projectile_type == "ROLL":
		return TranslationServer.translate(&"TOWER_RULE_ROLL") % roll_cells
	if spirit_cap > 0:
		return TranslationServer.translate(&"TOWER_RULE_SPIRITS") % spirit_cap
	if projectile_type == "HUNT":
		return TranslationServer.translate(&"TOWER_RULE_HUNT")
	if projectile_type == "SWALLOW":
		return TranslationServer.translate(&"TOWER_RULE_SWALLOW") % TowerSystem.SPIT_CELLS
	if projectile_type == "BROOD":
		return TranslationServer.translate(&"TOWER_RULE_BROOD") % clutch_size
	if bind_count > 0:
		return TranslationServer.translate(&"TOWER_RULE_BIND") % [bind_count, roundi(bind_share * 100.0)]
	if projectile_type == "WALL":
		return TranslationServer.translate(&"TOWER_RULE_WALL") % String.num(wall_seconds, 1)
	if spore_burst > 0.0:
		return TranslationServer.translate(&"TOWER_RULE_SPORES")
	if heat_step > 0.0:
		return TranslationServer.translate(&"TOWER_RULE_HEAT") % [roundi(heat_step * 100.0), roundi(heat_cap * 100.0)]
	if projectile_type == "RIFT":
		return TranslationServer.translate(&"TOWER_RULE_RIFT") % [roundi(distance_step * 100.0),
				roundi(distance_step * TowerSystem.RIFT_FAR_CELLS * 100.0)]
	return ""


## Player-facing one-line summary of a Support/AURA weapon's buff, for the
## build panel tooltip and the tower stats card. "" for non-AURA weapons.
## Example: weapon.aura_summary() -> "Aura: Haste +20% (3 cells)"
func aura_summary() -> String:
	if projectile_type != "AURA":
		return ""
	match aura_effect_type:
		"damage_buff":
			return "Aura: Damage +%d%% (%d cells)" % [roundi(aura_effect_value * 100.0), aura_radius_cells]
		"haste":
			return "Aura: Haste +%d%% (%d cells)" % [roundi(aura_effect_value * 100.0), aura_radius_cells]
		"range_buff":
			return "Aura: Range +%d (%d cells)" % [roundi(aura_effect_value), aura_radius_cells]
	return "Aura: %s (%d cells)" % [aura_effect_type.capitalize(), aura_radius_cells]
