class_name EndlessWaves
extends RefCounted

## Builds the waves of Endless mode after a map's own waves run out
## (design/quick-specs/endless-mode-2026-12-24.md). Pure: the same wave number
## always gives the same wave, so the preview matches what spawns.

## The launch modifier that marks an endless run (mission_launched payload).
const MODIFIER_ID: StringName = &"endless"


## Entries of wave `wave_number` (1-based, past `config`'s own waves). The second
## half of the map's waves repeats, so every cycle builds up to a boss again; each
## cycle brings more standard monsters, closer together. The first cycle ends in
## the map's own boss, later ones in a visiting boss out of `boss_ids`.
## Example: on an 8-wave map, wave 9 is built from wave 5 and wave 12 from wave 8.
static func entries_for(config: WaveConfig, wave_number: int, boss_ids: Array[StringName],
		tuning: EndlessTuning) -> Array[WaveSpawnEntry]:
	var result: Array[WaveSpawnEntry] = []
	var own_waves: int = config.wave_scripts.size()
	if own_waves == 0 or wave_number <= own_waves:
		return result
	var half_start: int = own_waves / 2
	var cycle_length: int = own_waves - half_start
	var past: int = wave_number - own_waves - 1
	var cycle: int = past / cycle_length + 1
	var source: Array[WaveSpawnEntry] = config.wave_scripts[half_start + past % cycle_length].entries

	var copies: float = minf(tuning.count_max, 1.0 + tuning.count_growth * float(cycle))
	var delay_mult: float = maxf(tuning.delay_min, pow(tuning.delay_factor, float(cycle)))
	var owed: float = 0.0
	for entry: WaveSpawnEntry in source:
		var spawn: WaveSpawnEntry = entry.duplicate() as WaveSpawnEntry
		spawn.pre_delay = entry.pre_delay * delay_mult
		if boss_ids.has(entry.monster_id):
			spawn.monster_id = _boss_for_cycle(entry.monster_id, cycle, boss_ids)
			result.append(spawn)
			continue
		result.append(spawn)
		if entry.swarm_count > 0:
			spawn.swarm_count = mini(60, roundi(float(entry.swarm_count) * copies))
			continue
		var resource: MonsterResource = GGameDataRegistry.get_monster_resource(entry.monster_id)
		if resource != null and resource.tier > 0:
			continue  # elites grow through HP, not numbers
		owed += copies - 1.0
		while owed >= 1.0:
			owed -= 1.0
			result.append(spawn.duplicate() as WaveSpawnEntry)
	return result


## Cycle 1 keeps the map's own boss; after that the others take turns.
static func _boss_for_cycle(home: StringName, cycle: int, boss_ids: Array[StringName]) -> StringName:
	var others: Array[StringName] = boss_ids.duplicate()
	others.erase(home)
	if cycle <= 1 or others.is_empty():
		return home
	return others[(boss_ids.find(home) + cycle - 2) % others.size()]


## Every boss id, in a stable order.
static func all_boss_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	var resources: Dictionary[StringName, MonsterResource] = GGameDataRegistry.get_all_monster_resources()
	for id: StringName in resources:
		if resources[id].tier == 2:
			ids.append(id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids
