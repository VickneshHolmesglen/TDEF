# Hard and Nightmare rules

Date: 2026-12-26. Status: **built**. Queue item: "Hard and Nightmare difficulty per map with modifiers".

## Why

The three difficulties and Ascension existed, but a harder run only gave the same monsters more health for more reward. Now each map has rules of its own, so playing it again on Hard or Nightmare asks for a different defence.

## Rules

- Hard adds the map's first rule. Nightmare adds a second one on top, and Ascension keeps both. Normal has none.
- The third difficulty is now called Nightmare instead of Brutal. Only the name changed; saves and code still use tier 3.
- Each rule also takes 10 % of base health off all monsters (20 % with two), so difficulty comes less from raw health. Rewards are unchanged.
- The Daily Challenge plays under its own twists only.

| Rule | Effect | Asks for |
|---|---|---|
| Forced March | monsters 15 % faster | slows, longer coverage |
| Blood Rush | below 40 % health they run 50 % faster; never bosses | big finishing hits, towers near the gate |
| Restless Dead | 25 % of ordinary monsters stand up once more with half their health | depth: a second line behind the kill zone |
| Rune Wards | 30 % of ordinary monsters shrug off their first hit | fast, light shots before the heavy ones |
| Blood Bond | a dying monster heals those within 2 cells by 10 % of their health; never bosses | splash and focus rather than picking them off |

| Map | Hard | Nightmare adds |
|---|---|---|
| The Gap | Forced March | Blood Bond |
| The Foothills | Blood Rush | Rune Wards |
| The Narrows | Rune Wards | Restless Dead |
| The Hollow | Restless Dead | Blood Rush |
| The Ashfields | Blood Rush | Restless Dead |
| The Mirefen | Blood Bond | Forced March |
| The Broodwarrens | Blood Bond | Blood Rush |
| The Duskwood | Restless Dead | Forced March |
| The Twinpass | Forced March | Rune Wards |
| The Coilmarsh | Rune Wards | Blood Bond |
| The Shardplain | Rune Wards | Forced March |
| The Rift Gate | Blood Rush | Blood Bond |

## Edge cases

- A body risen by Restless Dead is the Necromancer's Risen: it pays a quarter of a kill, rolls no lure and never rises again. Splitting monsters, swarmlings, captains and elites don't rise, and nothing rises when a wave is force-ended.
- A rule's rune ward never re-forms. A Runeling keeps its own, which does. Broods, risen bodies and swarmlings get none.
- A Retry keeps the rules. They combine with Endless, Night, Escort and Two Gates.

## Where

Numbers: `difficulty` in `assets/data/run_twists/run_twists.tres`. Maps: `hard_rule` and `nightmare_rule` in each mission entry. Effects: `monster_manager.gd`. The ids travel in `mission_launched`'s modifiers like the daily twists, so Mission Select and the strip at the bottom of the mission name them the same way.

## Not measured

How much harder or easier each rule makes a map. The progression sim has no model of these effects. Restless Dead adds up to about 6 % kill XP from ordinary monsters (25 % x a quarter).
