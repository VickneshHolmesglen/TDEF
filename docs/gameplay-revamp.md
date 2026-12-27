# Sanctuary Defenders gameplay revamp

Godot 4.6.2 | 13 December 2026

## What was merged

Written on 13 December 2026, merged on 27 December on top of the castable skills, Ultimates and Endless mode that main had gained since. Where both had built the same thing, main's version stayed:

- **Kept from main:** skill keys, tiles and gamepad buttons, the 0.3 s skill buffer, the Ultimate blasts and their cooldowns, Endless mode.
- **Left on `wip/december-edits`:** the Ultimate that refreshed skills and gave six seconds of bonuses, and the adaptive and challenge wave modes with their early-call streak (`wave_director.gd`), which only a launch argument could reach.
- **Added to main's Hero:** analog movement keeps partial stick deflection. A press waiting on a cooldown is dropped when the phase or the slot's skill changes. The whole loadout is read again at the start of a mission.
- **Added to main's waves:** a delayed spawn from an abandoned mission can no longer appear in the next one.

## Combat and counterplay

- **Targeting.** Threat order uses remaining path distance in world units. HP priority reads live health after shields and heals. Hero and tower targeting share a spatial index with monster support checks from 16 entities onward. Exact radius checks and stable ordering preserve deterministic ties.
- **Attack timing.** Empty lanes get another target check after 60 ms. Actual shots keep their reload interval, while aura pulses and idle statistics retain their normal cadence. Overcharge increases firing speed and draws attention from saboteurs and bosses. A boss keeps its chosen target through the windup.
- **Enemy support.** Menders save their pulse when nobody needs healing. Drummers avoid shortening a stronger or longer boost. Empty pulses retry after at most 250 ms. Stuns interrupt dashes and suspend support decisions.
- **Water.** A lightning hit that removes health from a wading ground enemy stuns it for 350 ms, with a two-second per-enemy lockout. Frost or ice refreshes a 20% slow for 1.25 seconds. Flyers ignore both. Existing boss stun scaling, Combust and Shatter remain in place. The water slow does not prime Shatter.
- **Credit.** Each hit carries its own source. Lifesteal uses actual HP lost, excluding shields and overkill. Damage over time and reactions retain attribution. A mission or wave change invalidates delayed combat work.
- **Timing and sound.** Fast-forward and hit stop compose through GameSpeed. The audio pool releases finished voices, protects warnings from ordinary impacts and varies repeated impact pitch by up to 3% with up to 0.8 dB attenuation. A dedicated audio random generator keeps combat rolls independent.

## Progress and recovery

Crafting and the equipment forge now allocate recipe inputs once per transaction. A unit of scrap can pay one requirement, even when it matches several. Both the full output and its available space are checked before spending. Failed placement leaves items and gold intact. Equipment sacrifices check the output definition before consuming the creature.

Saves and checkpoints use separate temporary files. Writes check the flush and file length before replacement. Loading validates the binary length prefix and enforces a 64 MiB limit. Future-version files remain on disk. An invalid subsystem block resets that subsystem. The existing version-1 format and recovery menu are retained.

## Implementation map

| Area | Source |
| --- | --- |
| Shared timing and terrain tuning | [Combat rules](../src/core/combat_rules.tres) and [schema](../src/core/combat_rules.gd) |
| Commands and skills | [Hero](../src/core/hero/hero.gd) |
| Targeting and AI | [Combat registry](../src/core/monster/combat_registry.gd), [Monster tactics](../src/core/monster/monster_tactics.gd), [Monster manager](../src/core/monster/monster_manager.gd) |
| Damage and tower timing | [Damage resolution](../src/core/damage_status/damage_status.gd), [Tower system](../src/core/tower/tower_system.gd), [tower state](../src/core/tower/tower_mission_state.gd) |
| Wave loop | [Wave manager](../src/gameplay/wave_manager.gd) |
| Progression | [Payment planner](../src/core/inventory/recipe_payment.gd), [Inventory](../src/core/inventory/inventory.gd), [Crafting](../src/core/crafting/crafting.gd), [Forge](../src/core/equipment_forge/equipment_forge.gd) |
| Recovery | [Save persistence](../src/foundation/save_persistence/save_persistence.gd), [existing menu handlers](../src/scenes/main_menu.gd) |
| Pacing and audio | [Game speed](../src/core/game_speed.gd), [Impact timing](../src/core/visual_presentation/impact_feedback.gd), [Cue dispatcher](../src/core/audio/audio_cue_dispatcher.gd), [Voice limiter](../src/core/audio/voice_limiter.gd) |

The gameplay pass leaves the scene files, node hierarchy, art, shaders, animation triggers, lighting, themes and UI styling intact. The project already had unrelated visual work in the working tree. Keep those changes separate when reviewing the gameplay changes.

## Verification

These results are from 13 December, before the merge. Godot 4.6.2 ran the complete unit and integration suite in two isolated working copies. Their tested source and tuning files matched the project byte for byte. The test groups were disjoint.

| Group | Suites | Cases | Failures | Errors | Skipped | Test orphans |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Unit and core integration | 296 | 3,106 | 0 | 0 | 0 | 0 |
| Remaining integration | 89 | 786 | 0 | 0 | 0 | 0 |
| **Total** | **385** | **3,892** | **0** | **0** | **0** | **0** |

- A seeded headless comparison covered 600 moving entities over 20 updates and 1,000 queries. The spatial index returned the same ordered IDs as a direct scan in every case. Cumulative query times were 112 ms for the index and 418 ms for the direct scan, including index rebuilds. This measures the query workload only. It does not predict overall frame rate.
- The suite also checked all 256 combinations of the four skill categories, stale mission timers, save corruption, failed crafting, damage credit, voice replacement and cooldown expiry.
- The main scene ran headlessly for 120 frames without a script error. A graphics, controller and listening playtest remains outside this automated check. In this environment Godot reported a Windows root certificate store error and intermittent ObjectDB warnings on exit. A separate startup test reproduced references to the menu music and ambient Ogg streams on exit with the original audio scripts as well.
- Three old test assumptions were updated. A failed salve craft now preserves its inputs. The skill tooltip check uses an explicit newline on Windows. The paperdoll test checks the existing 3D viewport when a model exists and the 2D fallback otherwise.

To repeat the combined test run with the Godot executable on the path, run the following command from the project root.

```powershell
godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -c -a res://tests/unit -a res://tests/integration
```
