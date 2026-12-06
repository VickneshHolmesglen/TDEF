# Between-wave boons (quick spec, 2026-12-07)

Status: built (slices 1-3). Backlog Queue item "Boons between waves".

## What

After every wave but the last, the player picks 1 of 3 boons that last for
the rest of the mission. Boons are separate from Tarot (which is set before
the mission in the Sanctuary): Tarot shapes the mission, boons are choices
made *inside* it, reacting to how the run is going.

## Why

Missions had no decisions between waves except build/sell. Picking a boon
each intermission adds a small draft layer (power now vs gold for more towers,
range vs damage) and makes two runs of the same map play differently. Well-liked
TD hybrids lean on exactly this kind of in-run choice to stay replayable.

## Rules (slice 1)

- Offer: 3 distinct boons, uniform from the boons not yet at their stack cap.
  Fewer when fewer remain; none left means no offer.
- After each `wave_completed` except the final wave. Unpicked offers queue
  ("2 waiting"); nothing is lost by building first. Offers are dropped when the
  mission ends; everything resets on `mission_launched` (Retry included).
- Not saved: mission-runtime state, like gold.
- Owner: `MissionBoons` (src/core/boons/), mission-scoped node created by
  MissionScene, injected into `TowerSystem.boons`. Table: `BoonCatalog`.
- UI: `BoonPickPanel` (Mission HUD), bottom centre between Ultimate and Ready;
  focusable cards (mouse, keyboard, gamepad); springs in, Reduce Motion skips it.

| Boon | Effect per stack | Max |
|---|---|---|
| Sharpened Steel | all towers +12% damage | 3 |
| Quick Hands | all towers +10% attack speed | 3 |
| Eagle Eye | all towers +1 range cell | 1 |
| Keen Sight | all towers +5% crit chance | 2 |
| Bounty | +1 gold per monster killed (not wave-end clears) | 2 |
| War Chest | +40 gold now | 2 |

Gold boons pay through `resources_changed` (sources `boon_bounty`,
`boon_war_chest`), so leftover gold banks into Sanctuary gold as usual.
Balance check (tools/balance/progression_sim.py): a player who always takes the
gold boons holds roughly +15% mission gold; simulated as a what-if
(`--gold-rate 0.2875` vs 0.25), Sanctuary gold banked over 40 missions goes
7,232 -> 7,830 (+8%), and purchases still wait on gold early on, so gold keeps
pacing the Forge. Taking them costs tower power, so no retune.

## Slice 2: family and hero boons

| Boon | Effect per stack | Max |
|---|---|---|
| Honed Edges | towers with no element +20% damage | 2 |
| Elemental Surge | fire/frost/lightning/poison/arcane towers +20% damage | 2 |
| Heroic Might | Hero physical and magic attack +15% | 3 |
| Fleet Foot | Hero move speed +12% | 2 |

Design calls: the "family" split is element vs no element (weapon.element),
since every tower has one or the other, so the boon is never dead; it adds on
top of the global damage boons (Sharpened Steel + Honed Edges = x1.32).
Per-element boons (fire only, etc.) were left out because few blueprints carry
each element. Hero boons fold into one Hero effect modifier
(`MissionBoons.HERO_MODIFIER_KEY`), reapplied after hero death because the
set-effect controller clears every modifier then. Regen and cooldown boons
were left out: those stats have a 0 base, and effect modifiers are additive
shares. No gold or XP effect, so no sim run.

## Slice 3: rarity, reroll, active-boons strip

- Rarity per offered card: Common 70% (x1), Rare 24% (x1.5), Epic 6% (x2) of
  the per-stack value (`BoonCatalog.RARITY_WEIGHTS` / `RARITY_MULT`). A pick is
  still one stack toward the cap. Eagle Eye and Bounty (whole-number effects)
  always roll Common. Cards show the scaled value; Rare/Epic get a tag and a
  blue / violet border.
- One free reroll per mission (`MissionBoons.FREE_REROLLS`), a button under the
  cards; resets on launch/Retry.
- `ActiveBoonsStrip`: chips at the bottom centre ("Sharpened Steel x2") in each
  boon's colour, hidden while an offer is open (same spot). Mouse-transparent.
- Balance: only War Chest touches gold. Its expected value rises x1.18 (40 ->
  ~47 gold per pick, at most 2 picks), well inside the +15% held-gold upper
  bound already simulated for slice 1, so no new sim run.

## Slices

1. Core + six global boons + pick panel (this run).
2. Family/element boons (e.g. fire towers +1 range, frost slows last longer)
   and hero boons (hero damage, regen, skill cooldown).
3. Rarity (common/rare/epic with weighted rolls and bigger values), one free
   reroll per mission, and a small "active boons" strip on the HUD.
