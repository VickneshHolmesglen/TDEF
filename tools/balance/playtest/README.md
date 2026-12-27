# Sanctuary Defenders combat playtest

Run from the repository root with Python 3.10+ and Godot 4.6.2. The runner uses only the Python standard library. Open the project once in Godot to populate its import and script class caches. Set the GODOT environment variable or pass --godot with the executable path if Godot is outside PATH.

## Run

~~~powershell
python tools/balance/playtest/playtest.py
python tools/balance/playtest/playtest.py --full --workers 6 --out reports/campaign
python tools/balance/playtest/playtest.py --missions the_ashfields the_riftgate --strategies archer storm_turret firebolt_turret firebolt_turret+storm_turret --seeds 2026 7319 --workers 2 --out reports/air
python tools/balance/playtest/playtest.py --analyze reports/campaign/runs.jsonl --out reports/review
python -m unittest discover -s tools/balance/playtest
~~~

The first command plays The Gap three times. Open reports/playtest/index.html locally. No server or internet connection is needed. Use a new --out for each experiment to retain earlier measurements. Add --help to list the currently available missions and strategies. Use one worker for timing comparisons and multiple workers for throughput. Each worker has its own save directory. The runner copies the project code, game assets, addons and import cache to a temporary folder once per invocation. It omits art source files, redirects user data, removes editor capture and gives the copy a unique application name. It never opens the original project in Godot.

## What runs

The full preset crosses every mission in campaign order with the policies in matrix.py and seeds 2026 and 7319. The current catalog produces 720 trials across 24 maps. To test other layouts, pass more seeds. Each run uses Classic tier 1 without modifiers, account upgrades or restrictions on blueprint ownership. The bot places a fresh hero 60% along the first route. Hero progression within the mission, auto-attacks, tower costs, spawn timing, paths, affixes, damage, targeting, wave rewards and outcomes use game code. These are isolated encounters. They do not model the unlock sequence, a player moving the hero, or a saved campaign.

The driver mounts the gameplay nodes under a temporary Node2D and connects the same combat callbacks as MissionScene. If MissionScene wiring changes, update driver.gd and replay a known scenario. The runner bypasses menu navigation and presentation. Audio is disabled. No new editor node, Autoload or export is required.

- Tower policies buy during scout and intermission, then call the wave early. Cells score the sum of max(0, 10 − squared tile distance) over all ground route tiles. Ties use cell coordinates. The bot tries affordable locations in score order and saves for the next item in a fixed purchase cycle. It never sells, upgrades, rerolls, casts skills or places traps.
- Each attack tower gets a solo policy. Each aura is tested after every two archers. Other pairs alternate in the order shown. A support comparison measures the opportunity cost of replacing an archer in this particular pattern.
- Hero-only policies use either automatic attacks alone or one active skill attempted every quarter-second with a valid auto-attack target. The game enforces cooldowns and buffering. This isolates the skill from tower kills. Utility skills may perform differently with towers.
- Seeds control map generation, monster affixes and global combat randomness. Different actions can consume random rolls in different orders. A matched map does not guarantee identical crits. Spawn counts can vary with splitting and early boss resolution.

## Read the results

| Output | Interpretation |
| --- | --- |
| index.html | Offline sortable report. Mission, wave and enemy summaries use tower runs when available. |
| runs.jsonl | One record per mission, including map hash, purchase counts, hero HP, ledger, outcome and per-wave observations. |
| strategies.csv | All policies. Clean means a win without breaches or forced clears. Kills exclude wave cleanup. |
| comparisons.csv | Paired by mission, seed and map hash. Escape and hero damage savings are control minus treatment among pairs where both won. Net wins and clean wins use all pairs. |
| missions.csv | Completion, clean defense, leak rates, boss escapes and per-run gold averages. |
| coverage.csv | Clean win percentage for each tested policy and mission. A blank means there was no matching run. |
| trials.csv | One flat row per trial, including the mission, seed and strategy needed to replay it. |
| waves.csv | Change in escape percentage points from the previous wave for the same runs, peak concurrent enemies, hero damage and timing. |
| enemies.csv | Individual spawns and escapes by monster type. The rate includes spawns removed at wave end in its denominator. |

A boss dying or breaching can terminate a wave with enemies still alive. Other removals are spawned enemies without a confirmed kill or breach at termination. The runner reports forced clears separately. It rejects missing jobs, script errors, stalled phases, impossible counts, mismatched map hashes and broken gold ledgers.

Godot advances at a fixed 60 frames per simulated second. Timing samples measure wall time between successive active driver frames, excluding setup and intermission. The wave report takes the median across trial-level 95th percentiles. This includes headless engine work, scheduling and bot input. Compare only on the same host under similar load. Measure actual rendering and input latency in a graphical build.

## Extend the matrix

Add a policy in matrix.py as a purchase cycle and optional skill ID. Use a unique name, retain a control in the same run, and verify purchase and cast counts in runs.jsonl. The launcher discovers authored tower IDs and campaign order from the resource files. To reproduce a finding, pass its mission, strategy and seed to the CLI and compare the raw rows excluding p95_us and max_us. Use the separate progression_sim.py for account rewards and unlock estimates.
