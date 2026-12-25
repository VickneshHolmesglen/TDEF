# Bonus objectives (2026-12-26)

A cleared map gave no reason to play it differently. A bonus objective asks for another way of winning: fewer towers, more hero, faster calls. Missing one costs nothing.

## Rules

- Each map offers one objective at a time, on every difficulty. It stays until a win with it met, then the next in the list takes its place, round and round. Map N of the campaign starts at the Nth, so neighbouring maps ask for different things.
- The six, in order:

| Kind | Asks for | Missed when |
|---|---|---|
| `hero_kills` | defeat 15 monsters with the hero | the mission ends short of it |
| `no_tower_lost` | win without losing a tower | a tower is destroyed (selling is fine) |
| `early_calls` | call 3 waves early | the mission ends short of it |
| `few_towers` | at most 5 towers standing | a wave starts with more |
| `hero_healthy` | hero never below 50 % health | it happens during a wave |
| `mixed_towers` | at most 2 of the same tower | a wave starts with more |

- The two tower limits only warn while building, so a tower too many can be sold or undone. Traps and barricades don't count.
- Pays 60 Sanctuary gold on Normal, 30 more per difficulty above. Retry starts it over. Works with Night, Escort, Two Gates and the Daily; Endless has none, as it has no victory.

## Where it shows

Mission Select (under the stars, with how many are done on the map), a line in the mission's status card, a toast when it is met or missed, and a line on the victory screen. The state is always in words, not only in colour.

## Balance

`progression_sim.py --missions 70 --objective-gold 40` (new what-if flag; 40 = two in three met on Normal): 17 gear pieces instead of 15 at mission 12, 45 instead of 42 at mission 40, hero level unchanged. Small enough to leave prices alone. How hard each objective is has not been measured beyond The Gap.

## Where it lives

`mission_objectives.gd` (mission-scoped rules), `mission_objectives.tres` (order, targets, reward), `objective_line.gd` (HUD), `mission_select.gd` (which one, and the saved count: optional save field `objectives_met`, so old saves load).

The win is judged at the end of the frame: WaveManager can win the mission on the final kill before this node hears of that kill.

Background: tower limits as a common genre challenge, [Giant Bomb: Tower Defense](https://giantbomb.com/wiki/Concepts/Tower_Defense).
