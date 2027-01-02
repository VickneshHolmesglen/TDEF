class_name MonsterResource
extends Resource

## Data definition for a single monster archetype.
##
## GDD source: design/gdd/monster.md — Group 1 (Entity Data Schema)
## ADR-0009: Resource data model — one class_name per file, exported fields only.
##
## tier values: 0=STANDARD  1=ELITE  2=BOSS
## archetype_tag: &"" (untagged, default) or &"armored" (50% tower damage mitigation).
## base_damage / base_attack_interval / boss_attack_range_cells / hero_attack_windup_seconds:
## attack settings for the attack-capable tiers (hero-damage spec §4.1). ELITE attacks the
## Hero only; BOSS attacks towers and the Hero. STANDARD must leave them at 0.

@export_group("Identity")
@export var monster_id: StringName = &""
@export var display_name: String = ""
@export_range(0, 2) var tier: int = 0
@export var archetype_tag: StringName = &""

@export_group("Combat Stats")
@export var base_hp: float = 100.0
@export var base_speed: float = 1.0  ## cells per second at wave 1
## Tower Stats System Phase 1 (player-requested 2026-08-16): StringName
## element (matching WeaponComponent.element -- "fire"/"ice"/"poison"/
## "lightning"/"arcane", per HeroSkillEffectResource.VALID_DAMAGE_TYPES'
## canonical "frost" -> "ice" rename, 2026-09-04 -- corrected here 2026-09-18,
## this doc comment was stale) -> float resist fraction [0.0, 0.9]. Missing
## key = 0.0 (no resistance) -- fully backward-compatible, no data migration
## needed for existing monster content. Read by TowerSystem's monster cache
## (see tower_system.gd::_on_monster_spawned()) and applied in
## _try_attack()'s damage formula; physical hits (WeaponComponent.element ==
## "") never consult this dictionary at all. Capped at 0.9, not 1.0, so no
## element can make a monster fully damage-immune. Hero Combat & Stats
## Redesign (2026-09-18): this same dict now also mitigates the Hero's own
## Magic Attack damage (Hero._on_monster_spawned() caches it for that
## purpose too) -- one shared resistance value per element, not a separate
## tower-vs-hero pair.
## Damage-type resistances (backlog 2026-12-15): a NEGATIVE value is a
## weakness, e.g. {"lightning": -0.5} = takes x1.5 lightning damage. Floor
## MIN_ELEMENTAL_RESISTANCE. Frost towers ("frost") read the "ice" key.
## Shown on the Next Wave card (PlanningCluster.resist_lines).
@export var elemental_resistances: Dictionary = {}
## Lowest allowed elemental_resistances value: a weakness of at most +50%.
const MIN_ELEMENTAL_RESISTANCE: float = -0.5
## Hero Combat & Stats Redesign (2026-09-18), Section 3.3: mitigates the
## Hero's own outgoing PHYSICAL Attack damage only (never tower damage --
## that stays on archetype_tag/is_armored, untouched by this field). Formula:
## Mitigation% = Armor / (Armor + 50 x hero_level), hero_level hardcoded to 1
## in damage_status.gd pending the not-yet-designed Hero Leveling system.
## Default 0.0 = no mitigation (fully backward-compatible with every existing
## monster .tres, none of which author this field yet).
@export var armor: float = 0.0
## Hero Combat & Stats Redesign (2026-09-18), Section 3.3: flat percentage
## [0, 100] chance the Hero's attack (any damage_type) misses this monster
## entirely -- rolled before any damage math in damage_status.gd. Default 0.0
## = never evades (fully backward-compatible).
@export_range(0.0, 100.0, 0.1) var evasion: float = 0.0

@export_group("Drop / Economy")
@export var drop_table_id: StringName = &""
@export_range(0.0, 1.0, 0.01) var menagerie_attraction_drop_chance: float = 0.0

@export_group("Attack Settings (ELITE / BOSS)")
@export var boss_attack_range_cells: int = 0
@export var base_damage: float = 0.0
@export var base_attack_interval: float = 0.0
## Seconds between an attacker locking the Hero and the hit resolving (hero-damage spec §4.2).
## A boss's blow at a tower winds up for the same time (red ground marking, 2026-12-23).
@export var hero_attack_windup_seconds: float = 0.0

## Boss phases (2026-12-07, auto-improve "Boss phases"). When a BOSS first drops
## to phase2_hp_fraction of its max HP it enters phase 2 once: it summons
## phase2_summon_count of phase2_summon_id around itself, then moves
## phase2_speed_mult faster and attacks with phase2_attack_interval_mult of its
## interval. phase2_hp_fraction 0 = no second phase (the default).
@export_group("Boss Phase")
@export_range(0.0, 1.0, 0.01) var phase2_hp_fraction: float = 0.0
@export var phase2_summon_id: StringName = &""
@export var phase2_summon_count: int = 0
@export var phase2_speed_mult: float = 1.0
@export var phase2_attack_interval_mult: float = 1.0
## Localization key of the phase 2 banner subtitle (e.g. "War Cry").
@export var phase2_title_key: String = ""


## Archetype behaviours (2026-11-02, enemy-variety pass). All default to "off", so
## existing monsters are unchanged. Each one exists to counter a build:
##   flying  -- crosses the map in a straight line, ignoring the maze; BALLISTIC
##              (lobbed) weapons cannot hit it, HOMING/BEAM can.
##   heal_*  -- periodically heals every other monster within the radius; kill it first.
##   split_* -- on death (not breach) releases split_count of split_into_monster_id
##              where it fell, continuing along its path.
##   stealth -- towers cannot target it unless the Hero is within
##              stealth_reveal_radius_cells (Chebyshev); the Hero can always hit it.
##   dash_*  -- (2026-11-04) every dash_interval_seconds it runs at
##              dash_speed_multiplier for dash_duration_seconds. Slows multiply
##              on top and a stun cancels the burst, so control blunts it.
##              dash_windup_seconds > 0 (2026-12-16, Charger): before each burst
##              it plants its feet for that long at MonsterManager's
##              CHARGE_WINDUP_SPEED_MULT with a ground arrow telegraph; a stun
##              during the wind-up cancels that charge.
##   haste_* -- (2026-11-04) every haste_interval_seconds it hastes every OTHER
##              monster within haste_radius_cells (Chebyshev) to
##              haste_speed_multiplier for haste_duration_seconds; kill it first.
@export_group("Archetype Behaviour")
@export_enum("ground", "flying") var movement_type: String = "ground"
@export var heal_radius_cells: int = 0
## Fraction of each ally's max HP restored per pulse.
@export_range(0.0, 1.0, 0.01) var heal_fraction: float = 0.0
@export var heal_interval_seconds: float = 0.0
@export var split_into_monster_id: StringName = &""
@export var split_count: int = 0
@export var stealthed: bool = false
## Captives (2027-01-03): this kind can drag a roped villager in (it has hands and walks).
@export var takes_captives: bool = false
@export var stealth_reveal_radius_cells: int = 0
@export var dash_speed_multiplier: float = 1.0
@export var dash_duration_seconds: float = 0.0
@export var dash_interval_seconds: float = 0.0
## Charger wind-up before each dash (0 = bursts start at once, like the Rift Hound).
@export var dash_windup_seconds: float = 0.0
@export var haste_radius_cells: int = 0
@export var haste_speed_multiplier: float = 1.0
@export var haste_duration_seconds: float = 0.0
@export var haste_interval_seconds: float = 0.0
## Burrow (2026-12-07, monster roles): seconds on the surface between digs
## (also the delay before the first dig), seconds spent tunnelling, and the
## speed multiplier underground. While burrowed the monster is untargetable
## and direct hits miss it; damage over time already on it keeps ticking.
@export var burrow_interval_seconds: float = 0.0
@export var burrow_duration_seconds: float = 0.0
@export var burrow_speed_multiplier: float = 1.0
## Sabotage (2026-12-07, monster roles): every sabotage_interval_seconds (also
## the delay before the first throw) it hurls a jinx bomb at the nearest tower
## within sabotage_range_cells, which stops attacking for
## sabotage_duration_seconds. With no tower in reach it keeps looking.
@export var sabotage_interval_seconds: float = 0.0
@export var sabotage_duration_seconds: float = 0.0
@export var sabotage_range_cells: float = 0.0
## Siege (2026-12-18, monster roles): every siege_interval_seconds (also the
## delay before the first slam) it stops beside the nearest tower within
## siege_range_cells, winds up for MonsterManager.SIEGE_HOLD_SECONDS and slams
## it for siege_damage tower HP. With no tower in reach it keeps looking.
@export var siege_damage: float = 0.0
@export var siege_interval_seconds: float = 0.0
@export var siege_range_cells: float = 0.0
## Shield-bearer (2026-12-07, monster roles): ground monsters within
## guard_radius_cells that are further back along the lane (behind the
## shield) take guard_damage_reduction less damage from towers. Hero hits and
## damage over time ignore the shield; a stunned or buried bearer guards no one.
@export var guard_radius_cells: float = 0.0
@export var guard_damage_reduction: float = 0.0
## Thief (2026-12-16, monster roles): on reaching the gate it grabs up to
## steal_gold of the player's mission gold instead of breaching, turns round
## and runs back to its spawn at flee_speed_multiplier. Killed on the way,
## it drops all of it back; reaching the spawn it escapes (a leak) with it.
## With nothing to steal it breaches like any other monster. 0 = not a thief.
@export var steal_gold: int = 0
@export var flee_speed_multiplier: float = 1.0
## Swimmer (2026-12-25, map hazards): a flood speeds it up
## (TerrainTuning.flood_swimmer_speed_mult) instead of slowing it. Permanent
## fords still slow it like any walker.
@export var swims: bool = false

## Necromancer (2026-12-16): every raise_interval_seconds it raises up to
## raise_count monsters that died within raise_radius_cells of it in the last
## MonsterManager.CORPSE_LIFETIME_SECONDS, as "risen" copies with
## raise_hp_fraction of their max HP. Each body rises once (risen never leave a
## corpse). 0 interval = not a necromancer.
@export var raise_interval_seconds: float = 0.0
@export var raise_radius_cells: int = 0
@export var raise_count: int = 0
@export var raise_hp_fraction: float = 0.5

## Flying carrier (2026-12-18): a flyer that hauls carry_count ground monsters
## of carry_monster_id and drops them onto the lane under it every
## carry_interval_seconds, carry_drops times in all (the first drop comes one
## interval after it spawns). Killing it first loses the rest of its cargo.
## Must be flying, except a BOSS (2026-12-22, the Warren Queen): a ground boss
## carrier lays its load on the lane where it walks (no fall-in).
## carry_drops 0 = not a carrier.
@export var carry_monster_id: StringName = &""
@export var carry_count: int = 0
@export var carry_drops: int = 0
@export var carry_interval_seconds: float = 0.0

## Curler (2026-12-20, The Narrows' Cragcurl): when the damage it took recently
## (a leaky bucket that drains curl_trigger_fraction of its max HP every
## MonsterManager.CURL_WINDOW_SECONDS) reaches curl_trigger_fraction of its max
## HP, it rolls up into a stone ball for curl_duration_seconds: it stops and
## takes curl_damage_reduction less damage from tower and hero hits (damage
## over time seeps through). Then it unrolls and can't curl again for
## curl_cooldown_seconds. 0 trigger = not a curler.
@export_range(0.0, 1.0, 0.01) var curl_trigger_fraction: float = 0.0
@export var curl_duration_seconds: float = 0.0
@export_range(0.0, 0.9, 0.01) var curl_damage_reduction: float = 0.0
@export var curl_cooldown_seconds: float = 0.0

## Shardback (2026-12-20, The Shardplain's Shardback): every tower or hero hit
## grows one crystal on its back, up to shard_max_stacks; each crystal cuts
## later tower and hero hits by shard_stack_reduction (damage over time is not
## cut). One crystal sheds every shard_decay_seconds. A single hit of at least
## shard_shatter_fraction of its max HP shatters every crystal and lands in
## full. 0 reduction or 0 stacks = not a shardback.
@export_range(0.0, 0.2, 0.01) var shard_stack_reduction: float = 0.0
@export var shard_max_stacks: int = 0
@export var shard_decay_seconds: float = 0.0
@export_range(0.0, 1.0, 0.01) var shard_shatter_fraction: float = 0.0

## Blinker (2026-12-21, The Riftgate's Rift Warper): every
## blink_interval_seconds it tears through the rift and reappears blink_cells
## further along its path (never onto the gate cell). A slow, stun or block
## pins it: the blink fizzles and it tries again after
## MonsterManager.BLINK_RETRY_SECONDS. 0 cells or 0 interval = not a blinker.
@export var blink_cells: float = 0.0
@export var blink_interval_seconds: float = 0.0
## Warded (2026-12-21, The Gap's Runeling): a rune ward swallows the next
## ward_hits tower or hero hits whole (damage over time is not stopped). Once
## broken, the ward re-forms in full after ward_regrow_seconds without a hit
## (0 = never re-forms). 0 hits = not warded.
@export var ward_hits: int = 0
@export var ward_regrow_seconds: float = 0.0


## How to beat it in one line, for the one-time tips, the Next Wave card and the
## Bestiary; empty for a monster without tricks. Text key: MONSTER_HINT_<ID>.
func hint() -> String:
	var key: String = "MONSTER_HINT_%s" % String(monster_id).to_upper()
	var text: String = TranslationServer.translate(key)
	return text if text != key else ""


## True when this monster flies (straight-line path, untargetable by BALLISTIC).
func is_flying() -> bool:
	return movement_type == "flying"


## True when this monster heals nearby allies.
func is_healer() -> bool:
	return heal_radius_cells > 0 and heal_fraction > 0.0 and heal_interval_seconds > 0.0


## True when this monster splits on death.
func is_splitter() -> bool:
	return split_into_monster_id != &"" and split_count > 0


## True when this monster dashes (periodic speed burst).
func is_dasher() -> bool:
	return dash_speed_multiplier > 1.0 and dash_duration_seconds > 0.0 and dash_interval_seconds > 0.0


## True when this dasher winds up visibly before each burst (a Charger).
func is_charger() -> bool:
	return is_dasher() and dash_windup_seconds > 0.0


## True when this monster hastes nearby allies.
func is_haster() -> bool:
	return haste_radius_cells > 0 and haste_speed_multiplier > 1.0 			and haste_duration_seconds > 0.0 and haste_interval_seconds > 0.0


## True when this monster periodically tunnels under the lane.
func is_burrower() -> bool:
	return burrow_interval_seconds > 0.0 and burrow_duration_seconds > 0.0


## True when this monster steals gold at the gate and runs back with it.
func is_thief() -> bool:
	return steal_gold > 0


## True when this monster raises fallen monsters.
func is_necromancer() -> bool:
	return raise_interval_seconds > 0.0 and raise_radius_cells > 0 and raise_count > 0


## True when this flyer drops ground monsters onto the lane as it passes.
func is_carrier() -> bool:
	return carry_monster_id != &"" and carry_count > 0 and carry_drops > 0 and carry_interval_seconds > 0.0


## True when this monster stops to slam towers beside the lane.
func is_siege_breaker() -> bool:
	return siege_damage > 0.0 and siege_interval_seconds > 0.0 and siege_range_cells > 0.0


## True when this monster jams nearby towers.
func is_saboteur() -> bool:
	return sabotage_interval_seconds > 0.0 and sabotage_duration_seconds > 0.0 and sabotage_range_cells > 0.0


## True when this monster shields the monsters marching behind it.
func is_shieldbearer() -> bool:
	return guard_radius_cells > 0.0 and guard_damage_reduction > 0.0


## True when this monster rolls up into a ball after a burst of damage.
func is_curler() -> bool:
	return curl_trigger_fraction > 0.0 and curl_duration_seconds > 0.0


## True when this monster grows damage-cutting crystals under rapid hits.
func is_shardback() -> bool:
	return shard_stack_reduction > 0.0 and shard_max_stacks > 0


## True when a rune ward swallows its first hits (ward_hits > 0).
## Example: `if res.is_warded(): entity.ward_remaining = res.ward_hits`
func is_warded() -> bool:
	return ward_hits > 0


## True when this monster blinks forward along its path on a timer.
func is_blinker() -> bool:
	return blink_cells > 0.0 and blink_interval_seconds > 0.0


## Load-time validation. Called by GameDataRegistry at boot (ADR-0009).
## Returns [] when valid; one string per invalid field otherwise. Note:
## tier's valid range is also enforced here even though @export_range(0, 2)
## already constrains the editor UI — that constraint is not a runtime
## guarantee for values assigned programmatically.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if monster_id == &"":
		errors.append("monster_id must not be empty")
	if base_hp <= 0.0:
		errors.append("base_hp must be > 0 (got %.2f)" % base_hp)
	if base_speed <= 0.0:
		errors.append("base_speed must be > 0 (got %.2f)" % base_speed)
	if tier < 0 or tier > 2:
		errors.append("tier must be 0/1/2 (got %d)" % tier)
	if tier == 2:  # BOSS
		if base_damage <= 0.0:
			errors.append("BOSS tier requires base_damage > 0")
		if base_attack_interval <= 0.0:
			errors.append("BOSS tier requires base_attack_interval > 0")
		if boss_attack_range_cells <= 0:
			errors.append("BOSS tier requires boss_attack_range_cells > 0")
		if hero_attack_windup_seconds <= 0.0:
			errors.append("BOSS tier requires hero_attack_windup_seconds > 0")
	if tier == 1 and base_damage > 0.0:  # ELITE attacker (base_damage == 0 is a valid non-attacker)
		if base_attack_interval <= 0.0:
			errors.append("ELITE attacker requires base_attack_interval > 0")
		if boss_attack_range_cells <= 0:
			errors.append("ELITE attacker requires boss_attack_range_cells > 0")
		if hero_attack_windup_seconds <= 0.0:
			errors.append("ELITE attacker requires hero_attack_windup_seconds > 0")
	if tier == 0 and base_damage > 0.0:
		errors.append("STANDARD tier must have base_damage == 0")
	if hero_attack_windup_seconds < 0.0:
		errors.append("hero_attack_windup_seconds must not be negative (got %.2f)" % hero_attack_windup_seconds)
	for element: Variant in elemental_resistances:
		var resistance: float = elemental_resistances[element] as float
		if resistance < MIN_ELEMENTAL_RESISTANCE or resistance > 0.9:
			errors.append("elemental_resistances[%s] must be in [%.1f, 0.9] (got %.2f)" % [element, MIN_ELEMENTAL_RESISTANCE, resistance])
	if armor < 0.0:
		errors.append("armor must not be negative (got %.2f)" % armor)
	if evasion < 0.0 or evasion > 100.0:
		errors.append("evasion must be in [0.0, 100.0] (got %.2f)" % evasion)
	if movement_type != "ground" and movement_type != "flying":
		errors.append("movement_type must be ground/flying (got %s)" % movement_type)
	if heal_radius_cells < 0 or heal_fraction < 0.0 or heal_interval_seconds < 0.0:
		errors.append("heal_* fields must not be negative")
	if split_count < 0 or split_count > 8:
		errors.append("split_count must be in [0, 8] (got %d)" % split_count)
	if split_into_monster_id == monster_id and monster_id != &"":
		errors.append("split_into_monster_id must not be the monster itself (infinite split)")
	if stealthed and stealth_reveal_radius_cells <= 0:
		errors.append("stealthed monsters need stealth_reveal_radius_cells > 0")
	if dash_speed_multiplier < 1.0 or dash_speed_multiplier > 5.0:
		errors.append("dash_speed_multiplier must be in [1.0, 5.0] (got %.2f)" % dash_speed_multiplier)
	if dash_duration_seconds < 0.0 or dash_interval_seconds < 0.0:
		errors.append("dash_* durations must not be negative")
	if dash_windup_seconds < 0.0 or dash_windup_seconds > 3.0:
		errors.append("dash_windup_seconds must be in [0, 3] (got %.2f)" % dash_windup_seconds)
	if haste_speed_multiplier < 1.0 or haste_speed_multiplier > 3.0:
		errors.append("haste_speed_multiplier must be in [1.0, 3.0] (got %.2f)" % haste_speed_multiplier)
	if haste_radius_cells < 0 or haste_duration_seconds < 0.0 or haste_interval_seconds < 0.0:
		errors.append("haste_* fields must not be negative")
	if burrow_interval_seconds < 0.0 or burrow_duration_seconds < 0.0:
		errors.append("burrow_* durations must not be negative")
	if burrow_speed_multiplier < 1.0 or burrow_speed_multiplier > 3.0:
		errors.append("burrow_speed_multiplier must be in [1.0, 3.0] (got %.2f)" % burrow_speed_multiplier)
	if sabotage_interval_seconds < 0.0 or sabotage_duration_seconds < 0.0 or sabotage_range_cells < 0.0:
		errors.append("sabotage_* fields must not be negative")
	if is_saboteur() and sabotage_duration_seconds >= sabotage_interval_seconds:
		errors.append("sabotage_duration_seconds must be shorter than sabotage_interval_seconds")
	if siege_damage < 0.0 or siege_interval_seconds < 0.0 or siege_range_cells < 0.0:
		errors.append("siege_* fields must not be negative")
	if siege_range_cells > 4.0:
		errors.append("siege_range_cells must be at most 4.0 (got %.2f)" % siege_range_cells)
	if guard_radius_cells < 0.0:
		errors.append("guard_radius_cells must not be negative")
	if guard_damage_reduction < 0.0 or guard_damage_reduction > 0.9:
		errors.append("guard_damage_reduction must be in [0.0, 0.9] (got %.2f)" % guard_damage_reduction)
	if steal_gold < 0:
		errors.append("steal_gold must not be negative")
	if flee_speed_multiplier < 1.0 or flee_speed_multiplier > 3.0:
		errors.append("flee_speed_multiplier must be in [1.0, 3.0] (got %.2f)" % flee_speed_multiplier)
	if raise_interval_seconds < 0.0 or raise_radius_cells < 0 or raise_count < 0:
		errors.append("raise_interval_seconds, raise_radius_cells and raise_count must not be negative")
	if raise_hp_fraction <= 0.0 or raise_hp_fraction > 1.0:
		errors.append("raise_hp_fraction must be in (0.0, 1.0] (got %.2f)" % raise_hp_fraction)
	if carry_count < 0 or carry_count > 6 or carry_drops < 0 or carry_drops > 6:
		errors.append("carry_count and carry_drops must be in [0, 6]")
	if carry_interval_seconds < 0.0:
		errors.append("carry_interval_seconds must not be negative")
	if carry_drops > 0 and not is_flying() and tier != 2:
		errors.append("a carrier (carry_drops > 0) must be flying or a BOSS")
	if carry_monster_id == monster_id and monster_id != &"":
		errors.append("a carrier cannot carry its own kind")
	if curl_trigger_fraction < 0.0 or curl_trigger_fraction > 1.0:
		errors.append("curl_trigger_fraction must be in [0.0, 1.0] (got %.2f)" % curl_trigger_fraction)
	if curl_damage_reduction < 0.0 or curl_damage_reduction > 0.9:
		errors.append("curl_damage_reduction must be in [0.0, 0.9] (got %.2f)" % curl_damage_reduction)
	if curl_duration_seconds < 0.0 or curl_cooldown_seconds < 0.0:
		errors.append("curl_duration_seconds and curl_cooldown_seconds must not be negative")
	if shard_max_stacks < 0 or shard_decay_seconds < 0.0:
		errors.append("shard_max_stacks and shard_decay_seconds must not be negative")
	if shard_stack_reduction * float(shard_max_stacks) > 0.8:
		errors.append("shard_stack_reduction x shard_max_stacks must be at most 0.8 (got %.2f)"
				% (shard_stack_reduction * float(shard_max_stacks)))
	if ward_hits < 0 or ward_hits > 3:
		errors.append("ward_hits must be 0-3 (got %d)" % ward_hits)
	if ward_regrow_seconds < 0.0:
		errors.append("ward_regrow_seconds must not be negative")
	if is_shardback() and shard_decay_seconds <= 0.0:
		errors.append("a shardback needs shard_decay_seconds > 0 or its crystals never shed")
	if blink_cells < 0.0 or blink_interval_seconds < 0.0:
		errors.append("blink_cells and blink_interval_seconds must not be negative")
	if blink_cells > 4.0:
		errors.append("blink_cells must be at most 4.0 (got %.2f)" % blink_cells)
	return errors
