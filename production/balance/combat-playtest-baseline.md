# Campaign combat baseline

16 December 2026 · Godot 4.6.2 · Classic tier 1 · seeds 2026 and 7319

**Every mission had at least one breach-free defense on both maps.** The strongest signal was how the game awards victory. The stationary hero won 24 of 24 trials without towers or active skills while allowing 1,211 enemies through, including 24 bosses. No mission in that control group was breach-free.

| Trials | Runs | Game wins | Clean wins | Escapes | Boss escapes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Tower builds | 576 | 576 | 376 | 1,057 | 38 |
| Hero alone | 24 | 24 | 0 | 1,211 | 24 |
| Hero with one active skill | 120 | 115 | 0 | 5,452 | 115 |
| All | 720 | 715 | 376 | 7,720 | 177 |

The matrix played 6,420 waves on 24 generated maps. No watchdog forced a clear. The tower trials recorded 41,899 spawns, 40,015 confirmed kills and 827 other removals in addition to the escapes. Boss resolution can clear remaining enemies. A clean win requires zero breaches and zero forced clears.

## What to test next

1. **Separate completion from defense quality.** The wave manager can end a wave on a boss breach. Test a boss-interception objective or a reward tied to breaches before increasing enemy health. Both ideas can be scored from existing results before changing live rules.
2. **Test early access to anti-air on The Ashfields.** Ashwing Moths accounted for 987 of 1,057 tower-trial escapes (93.4%). Ballistic towers explicitly skip flying targets. The largest spike occurred on wave 6 of The Ashfields, where the escape rate rose from 0% to 39.32%. Wave 2 also rose to 32.81%. Reproduce both with the same seeds and compare Firebolt, Storm and their alternating build.
3. **Compare support placement before changing stats.** Replacing every third archer with an aura tower never improved the total number of clean wins over archer alone. These tests rank locations by route coverage. They do not optimize aura overlap or isolate the value of defensive buffs.

## Build and skill comparisons

Six solo builds cleared all 24 mission and seed pairs without a breach. They were Longshot Sniper, Piercing Ballista, Railgun Emplacement, Siege Cannon, Venomdart Turret and Volley Crossbow. This test cannot separate their power at the top of the range.

Firebolt plus Storm cleared 24 of 24 cleanly, compared with 13 for Firebolt and 22 for Storm. Venomdart plus Frostbolt and Longshot plus Siege also went 24 for 24, tying at least one solo control. None of these results establishes that the relevant blueprint will already be unlocked in a real campaign.

Cleave prevented 182 escapes across the 23 matched trials where both hero-only runs won, an average of 7.91. Rally averaged 5.26, Frostbolt 4.78, Volley 3.65 and Arc Lightning 3.00. All five active skills lost on The Riftgate, seed 7319, where the no-cast hero survived with 166 HP. Early defeats are excluded from escape savings and included in net wins. These are stationary no-tower tests. Movement and allied tower buffs could change the ranking.

## Economy and timing

Tower trials averaged 603.33 mission gold earned, 480.60 spent and 122.73 left. These totals describe the in-mission ledger, including early calls, and exclude account progression. Every ledger balanced.

Across the parallel tower trials, the median per-wave 95th percentile step took 400 µs on opening waves and 582 µs on final waves. In a separate single-worker check with eight tower trials on The Gap and The Riftgate, those values were 310 and 516 µs. Background load varied. Peak concurrent enemies reached nine. Profile larger crowds and rendering separately before drawing frame-rate conclusions.

## Verification

The pilot exposed a delayed hit that could access a freed monster. MonsterManager now removes a dead ID from the combat lookup immediately. A regression test exercises a status kill between physics passes while damage is queued. All 333 monster tests and 13 Python runner tests passed.

The full normal-timing Godot suite passed 3,892 of 3,893 cases. The existing damage-number animation test sampled scale 0.834 where it expected greater than 1.5. The five tests in that file passed in isolation. The animation test also passed at a fixed 60 Hz, where a separate audio ducking test missed two assertions. That audio test passed at normal timing. GdUnit also reported resources still in use at exit. No animation, audio or presentation code was changed for these checks.

## Reproduction

~~~powershell
python tools/balance/playtest/playtest.py --full --workers 6 --out reports/campaign
python tools/balance/playtest/playtest.py --missions the_ashfields --strategies firebolt_turret storm_turret firebolt_turret+storm_turret --seeds 2026 7319 --out reports/ashfields
python tools/balance/playtest/playtest.py --missions the_riftgate --strategies hero_only skill_phys_cleave --seeds 7319 --out reports/riftgate
~~~

Open index.html in the selected output directory. The original local output is under reports/playtest-baseline. The runner guide is in tools/balance/playtest/README.md. The 195 trials rerun after the shutdown fix and 16 single-worker replays matched the original non-timing data. Replays were counted once in the matrix. The results describe these policies on two seeds per mission. They cannot predict player win rates.
