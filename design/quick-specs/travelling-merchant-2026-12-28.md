# The travelling merchant (2026-12-28)

Late in the campaign Sanctuary gold piles up, and a missing material can only be farmed. Pell, a trader in a green hat, gives gold a use and makes the town worth a look after each mission: what he sells is never the same twice.

## Visits

- His wagon rolls in after the first mission played (won or lost), stays for 2 missions, is away for 1, and comes back with a new stall. The outcome screen says when he has arrived.
- He stands at the bottom left of the town. The gold badge counts the goods on a stall the player hasn't looked at yet.

## The stall

| Place | What |
|---|---|
| 1 to 3 | A bundle each of a common, an uncommon and a rare material |
| 4 | Menagerie lures |
| 5 and 6 | Two pieces of gear the hero does not own, compared with what is worn |
| 7 | A skill modifier the player does not own, for a skill the hero has learned (nothing if there is none) |

- Everything is sold once per visit. One of them is a bargain, 40 % off.
- Gear quality follows the maps already open (1, 3, 6 and 9 maps for quality 1 to 4) and costs 25 % more than its worth in materials and gold at the forge. Ascendant gear is never sold.
- One trade per visit: a bundle of one material for a pile of another. No gold involved; he asks for about three quarters of what his side is worth, so it is a good deal for whoever has a surplus.
- A skill modifier costs 400 gold.
- Bought gear does not count as crafted for achievements.

## Saves

Key `travelling_merchant`, restore order 42: whether he is here, missions left, item ids on the stall, what is sold. A save without it starts with him away, one mission from arriving.

## Where it lives

Rules: `src/core/merchant/` (autoload `GMerchant`). Goods, prices and rhythm: `assets/data/merchant/merchant_catalog.tres`; a new bundle is one more entry. Town: `MerchantWagonView` and `MerchantPanel`, opened by the `Diorama`. Models: `town_buildings.py merchant_wagon`, `villagers.py villager_merchant`.

## Slices

1. **Done 2026-12-28**: visits, stall, bargain, trade.
2. **Done 2026-12-29**: the 13 skill modifiers (`sup_mod_*`) work, have icons, and Pell sells one per visit. What each does: hero-skill-build.md Rule 14. They are fitted in the Skills room, where a button beside each active skill shows its sockets and lists the player's modifiers. Icons: `tools/asset-pipeline/skill_modifier_icons.py`.
