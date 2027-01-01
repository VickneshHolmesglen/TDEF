# Endless mode

Date: 2026-12-24. Status: **built**. Source: backlog Queue, "Endless mode per map, tracking your best wave".

## Rules

- **Opening it.** An "Endless" button under the run modifiers on Mission Select. It opens per map and difficulty once that difficulty is cleared there, so an endless run never has to double as a first clear. It is off again whenever a mission is selected.
- **Waves.** The map's own waves play as usual. After them the second half of the map's waves repeats as a cycle, so each cycle builds up to a boss. In cycle `c` (1, 2, ...):
  - standard monsters: x(1 + 0.25c), at most x2.5; swarms grow the same way, at most 60; elites and bosses do not grow in number;
  - gaps between spawns: x0.9^c, at least x0.5;
  - monster HP: x1.08 per wave past the map's own, compounding, on top of the normal per-wave growth;
  - the boss: the map's own in cycle 1, then the other bosses take turns.
- **The gate.** Since 2027-01-01 every normal mission has this gate too (wave-manager.md, "The gate"). The gate has 25 strength; a standard monster that gets through costs 1, an elite 3, a boss 10. A wave the watchdog has to force-clear costs 1 per monster left. At 0 the run ends, and the current wave does not count. The hero's death still ends the run too.
- **Best wave.** Most waves survived, per map and difficulty, saved wave by wave, so leaving early still counts. Beating an earlier best is announced once per run.
- **Rewards.** Waves past the map's own pay half the gold and drop scalar and 60 % of the hero XP. Every 5th wave past the map's own pays 3 Ascendant Shards, once ever per map and difficulty. An endless run records no clear.

Numbers: `assets/data/endless/endless_tuning.tres`.

## Why these numbers

- Counted from the wave files (kill XP and wave XP, all kills in full range), an endless wave pays 0.75 to 0.88 of the XP of an average wave of the same map in cycles 1 and 2, and 0.95 to 1.13 in cycle 6. Replaying the map stays the normal way to level. `progression_sim.py` was not run: it has no notion of endless waves.
- HP alone is 3.7 times higher ten waves past an 8-wave map than on its last wave. How far a real build gets is not measured.

## How it works

- Mission Select adds `endless` to the `mission_launched` modifiers. `WaveManager` then sends `total_waves` 0 in `wave_started`, which every listener treats as "no last wave".
- `EndlessWaves.entries_for()` is pure: the same wave number always gives the same wave, so the preview matches the spawn.
- The save key is `mission_select.endless_best` (optional; older saves load without it).

## Not done

- Three swarm members count as one leak (only The Broodwarrens has a swarm in its cycle).
- The Enemy Forces roster on Mission Select lists the map's own monsters, not the visiting bosses.
