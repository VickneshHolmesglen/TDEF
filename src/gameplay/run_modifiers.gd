class_name RunModifiers
extends RefCounted

## What the two run modifiers of Mission Select do to a mission's waves
## (mission-select.md Rule 5, Formulas 1 and 2). Pure; WaveManager applies them.

const EXTEND_WAVES: StringName = &"extend_waves"
const GROWTH_BOOST: StringName = &"difficulty_growth_boost"


## `config` with `extra` more waves ahead of its last one, so the mission still ends
## on its boss. They are built like Endless waves: the map's second half again, with
## more monsters. `config` itself is never changed.
## Example: extended(gap_waves, 2, tuning) has 10 waves; 8 and 9 are new.
static func extended(config: WaveConfig, extra: int, tuning: EndlessTuning) -> WaveConfig:
	var own_waves: int = config.wave_scripts.size()
	if extra <= 0 or own_waves == 0:
		return config
	var result := config.duplicate() as WaveConfig
	result.wave_scripts = config.wave_scripts.duplicate()
	var finale: WaveScript = result.wave_scripts.pop_back()
	var boss_ids: Array[StringName] = EndlessWaves.all_boss_ids()
	for i: int in extra:
		var script := WaveScript.new()
		script.entries = EndlessWaves.entries_for(config, own_waves + 1 + i, boss_ids, tuning)
		result.wave_scripts.append(script)
	result.wave_scripts.append(finale)
	return result


## Monster health factor of wave `wave_number` (1-based) under a growth boost. Grows
## about as fast as the boost raises the wave's rewards.
## Example: hp_multiplier(0.05, 8) == 1.35
static func hp_multiplier(boost: float, wave_number: int) -> float:
	return 1.0 + boost * float(maxi(0, wave_number - 1))
