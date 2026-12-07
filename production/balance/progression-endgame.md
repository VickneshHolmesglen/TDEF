# Progression simulation

Expected values (no RNG), from the live game data. Re-run after any data or formula edit.

## Assumptions

- Level curve: `100 x 1.067^(L-1)`, cap 50; skill point every 5 levels
- XP: kill {0: 5, 1: 15, 2: 100} (standard/elite/boss), wave 25, mission 150
- Affixes: every elite rolls; standards from wave 3 at +4%/wave (cap 25%); affixed kills x1.5
- Hero kill share: 35% full XP, 15% half XP, rest none (`--hero-inner/--hero-outer`)
- 6 towers placed, foundation tier 1, archetype `physical` (surplus)
- Difficulty 1; reward multiplier per tier [1.0, 1.3, 1.7] (game values)
- Menagerie quality bonus x1.0, win rate 100%, no tarot
- Plan (cycled): the_ashfields -> the_broodwarrens -> the_coilmarsh -> the_duskwood -> the_foothills -> the_gap -> the_hollow -> the_mirefen -> the_narrows -> the_riftgate -> the_shardplain -> the_twinpass
- Endgame from mission 66: each map visit climbs one Ascension rank, up to the rank the hero's power supports (max 15); shards 10 x rank first clear + 2 x rank every win (`--ascend-after`)
- Bag: 8 slots (Inventory slots minus the hero's equip slots), stacks of 99 (ascendant_shard 999); overflow lost, shards held; equipment assumed worn, crafted goods used; no discard
- Sanctuary gold: mission income = scout 50 + wave grants `round(20 x min(4.768, (1+growth)^(w-1)))`; no early calls (`--early-call`); towers cost 125 a mission (`--tower-gold`; 6 x avg blueprint 20.9); held gold banks at 25% + 10% per Treasury tech owned; crafting costs 80 x tier (tier 4+ = 320); imbues and rune slots not modelled; Menagerie Rehoming from the first Ascension 1 clear spends leftover gold at 200 x tier 2 each (temperament payoffs not modelled; `--no-rehome`)

## One run of each mission

| Mission | Waves | Kills S/E/B | XP | Common | Uncommon | Rare | Surplus each | Lures |
|---|---|---|---|---|---|---|---|---|
| The Ashfields | 8 | 41/4/1 | 521 | 146 | 3.6 | 21 | 6.0 | 3.27 |
| The Broodwarrens | 9 | 48/4/1 | 562 | 199 | 12 | 33 | 6.0 | 3.51 |
| The Coilmarsh | 10 | 69/7/1 | 664 | 314 | 83 | 103 | 6.0 | 4.97 |
| The Duskwood | 10 | 51/6/1 | 615 | 228 | 54 | 81 | 6.0 | 3.89 |
| The Foothills | 8 | 38/5/1 | 524 | 125 | 4.8 | 30 | 6.0 | 3.54 |
| The Gap | 8 | 34/8/1 | 545 | 133 | 28 | 50 | 6.0 | 3.40 |
| The Hollow | 9 | 34/17/1 | 660 | 242 | 14 | 81 | 6.0 | 5.14 |
| The Mirefen | 9 | 46/5/1 | 568 | 158 | 28 | 52 | 6.0 | 3.70 |
| The Narrows | 7 | 27/4/1 | 465 | 84 | 0.0 | 13 | 6.0 | 2.60 |
| The Rift Gate | 11 | 89/9/2 | 797 | 481 | 137 | 204 | 6.0 | 6.54 |
| The Shardplain | 9 | 53/7/1 | 603 | 223 | 17 | 105 | 6.0 | 4.56 |
| The Twinpass | 9 | 58/6/1 | 604 | 203 | 43 | 83 | 6.0 | 4.58 |

## Campaign timeline (160 missions)

| Missions | Hero level | Skill pts (levels) | Total XP | Purchases owned | Gear owned |
|---|---|---|---|---|---|
| 1 | 5 | 1 | 521 | 17/118 | 0/67 |
| 2 | 9 | 1 | 1,084 | 27/118 | 1/67 |
| 4 | 15 | 3 | 2,363 | 40/118 | 5/67 |
| 8 | 22 | 4 | 4,660 | 52/118 | 10/67 |
| 12 | 28 | 5 | 7,129 | 60/118 | 14/67 |
| 20 | 34 | 6 | 11,789 | 70/118 | 21/67 |
| 30 | 40 | 8 | 17,690 | 80/118 | 30/67 |
| 40 | 44 | 8 | 23,749 | 90/118 | 40/67 |
| 60 | 50 | 10 | 35,645 | 95/118 | 45/67 |
| 80 | 50 | 10 | 55,886 | 95/118 | 45/67 |
| 100 | 50 | 10 | 83,082 | 95/118 | 45/67 |
| 160 | 50 | 10 | 203,274 | 95/118 | 45/67 |

## Hero power vs enemy HP

Hero attack = 25 base + 2/level + best owned gear per slot (physical_attack), x (1 + skill tree: +71% at 46 purchases, 1 per mission; permanent stat nodes only, best side per fork). Enemy HP: Brutal x1.7, each Ascension rank x1.15 (max 15). `Rank to match` = the Ascension rank whose HP has grown as much as the hero has since mission 1 on Normal, i.e. the rank that should feel like the first mission. Towers, skills, tree notables and tarot are NOT modelled; they push the real number higher.

| Missions | Hero level | Gear attack | Tree | Hero attack | Power vs mission 1 | Rank to match |
|---|---|---|---|---|---|---|
| 1 | 5 | 0.0 | +2% | 34 | x1.32 | Brutal or lower |
| 2 | 9 | 2.5 | +3% | 45 | x1.77 | 1 |
| 4 | 15 | 3.7 | +6% | 60 | x2.37 | 3 |
| 8 | 22 | 3.7 | +12% | 79 | x3.13 | 5 |
| 12 | 28 | 5.2 | +19% | 100 | x3.93 | 6 |
| 20 | 34 | 7.9 | +31% | 129 | x5.10 | 8 |
| 30 | 40 | 20 | +46% | 179 | x7.06 | 11 |
| 40 | 44 | 25 | +62% | 219 | x8.64 | 12 |
| 60 | 50 | 29 | +71% | 259 | x10.21 | 13 |
| 80 | 50 | 29 | +71% | 259 | x10.21 | 13 |
| 100 | 50 | 29 | +71% | 259 | x10.21 | 13 |
| 160 | 50 | 29 | +71% | 259 | x10.21 | 13 |

## Ascension endgame

Best rank = highest Ascension rank cleared on any map. Shards = total earned so far. The Ascendant set needs 2,000 shards in all.

| Missions | Best rank | Shards earned | Ascendant pieces owned |
|---|---|---|---|
| 65 | 0 | 0.0 | 0/9 |
| 75 | 1 | 120 | 0/9 |
| 80 | 2 | 216 | 0/9 |
| 85 | 2 | 336 | 0/9 |
| 95 | 3 | 648 | 0/9 |
| 100 | 3 | 828 | 0/9 |
| 105 | 4 | 1,056 | 0/9 |
| 115 | 5 | 1,560 | 0/9 |
| 125 | 5 | 2,160 | 0/9 |
| 135 | 6 | 2,880 | 0/9 |
| 145 | 7 | 3,696 | 0/9 |
| 155 | 8 | 4,608 | 0/9 |
| 160 | 8 | 5,088 | 0/9 |

Ranks reached per map: The Gap 8, The Hollow 8, The Mirefen 8, The Narrows 8, The Rift Gate 8, The Shardplain 8, The Twinpass 8, The Ashfields 8, The Broodwarrens 8, The Coilmarsh 8, The Duskwood 8, The Foothills 7

## Bag

Slots used at the end of each shopping trip, and income lost because the bag was full during that mission.

| Missions | Slots used | Lost that mission |
|---|---|---|
| 1 | 7/14 | 37 |
| 2 | 12/26 | 17 |
| 4 | 14/38 | 0.0 |
| 8 | 14/38 | 0.0 |
| 12 | 24/38 | 0.0 |
| 20 | 29/38 | 0.0 |
| 30 | 36/38 | 62 |
| 40 | 36/38 | 239 |
| 60 | 38/38 | 354 |
| 80 | 38/38 | 566 |
| 100 | 38/38 | 933 |
| 160 | 38/38 | 1,643 |

Lost to a full bag over 160 missions: 106,184 of 150,385 (71%): goblin_hide 16,785, iron_plating 13,280, spore_dust 12,360, troll_hide 8,428, goblin_fang 8,365, iron_ore 7,463, common_scrap 6,246, brute_core 4,735
Shards still held for lack of room at the end: 5,088

## Missions to reach each level

| Level | XP to next | Cumulative XP | Missions (avg yield) |
|---|---|---|---|
| 2 | 106 | 100 | 0.2 |
| 5 | 129 | 440 | 0.7 |
| 10 | 179 | 1,179 | 2.0 |
| 15 | 247 | 2,202 | 3.7 |
| 20 | 342 | 3,617 | 6.1 |
| 25 | 474 | 5,574 | 9.4 |
| 30 | 655 | 8,282 | 13.9 |
| 40 | 1,254 | 17,209 | 29.0 |
| 50 | 2,399 | 34,290 | 57.7 |

## Sanctuary gold

Banked = Sanctuary gold from that mission's held gold. Balance = after that visit's shopping. Waiting = purchases whose materials were ready that visit but the gold was short.

| Missions | Treasury | Rate | Banked | Balance | Spent so far | Waiting on gold |
|---|---|---|---|---|---|---|
| 1 | 0/3 | 25% | 63 | 63 | 0.0 | 1 |
| 2 | 0/3 | 25% | 93 | 76 | 80 | 7 |
| 4 | 1/3 | 35% | 164 | 44 | 400 | 3 |
| 8 | 1/3 | 35% | 119 | 6.0 | 880 | 8 |
| 12 | 2/3 | 45% | 168 | 75 | 1,520 | 0 |
| 20 | 3/3 | 55% | 187 | 13 | 3,040 | 13 |
| 30 | 3/3 | 55% | 140 | 35 | 5,040 | 18 |
| 40 | 3/3 | 55% | 257 | 112 | 7,120 | 4 |
| 60 | 3/3 | 55% | 205 | 2,671 | 8,560 | 0 |
| 80 | 3/3 | 55% | 187 | 278 | 14,960 | 0 |
| 100 | 3/3 | 55% | 257 | 57 | 19,360 | 0 |
| 160 | 3/3 | 55% | 257 | 242 | 31,360 | 0 |

Treasury bought: tech_treasury_1 @ 3, tech_treasury_2 @ 8, tech_treasury_3 @ 15. Gold banked over 160 missions: 31,602; spent 31,360.
Menagerie Rehoming: unlocked at mission 66; 57 rehomes for 22,800 gold (included in Spent).
Longest gold waits (visits with materials ready, gold short): riftrunner_coat 28, riftrunner_striders 27, drumskin_talisman 25, steelwrought_kite_shield 22, steelwrought_cuirass 22, steelwrought_longsword 22, steelwrought_legplates 21, steelwrought_helm 20

## Sanctuary purchases

`Affordable` = the first mission whose cumulative income covers this item alone. `Bought` = when a greedy cheapest-first shopper actually gets it, respecting prerequisites. `-` = not within the simulated missions.

| Item | Kind | Cost | Needs | Affordable | Bought |
|---|---|---|---|---|---|
| bag_expansion_1 | bag | 10 Common | -> 14 slots | 1 | 1 |
| bag_expansion_2 | bag | 18 Common, 4.0 Uncommon | bag_expansion_1 -> 20 slots | 1 | 2 |
| bag_expansion_3 | bag | 28 Common, 10 Uncommon | bag_expansion_2 -> 26 slots | 1 | 2 |
| bag_expansion_4 | bag | 36 Common, 18 Uncommon, 5.0 Rare | bag_expansion_3 -> 32 slots | 1 | 3 |
| goblinhide_bandage | crafted good | 5.0 goblin_hide |  | 1 | 1 |
| healing_salve | crafted good | 3.0 Material |  | 1 | 1 |
| healing_salve | crafted good | 6.0 Common |  | 1 | 1 |
| hunters_draught | crafted good | 4.0 Material |  | 1 | 1 |
| ironplate_ration | crafted good | 4.0 iron_plating |  | 1 | 1 |
| spore_poultice | crafted good | 5.0 spore_dust |  | 1 | 1 |
| travelers_bedroll | crafted good | 7.0 troll_hide, 3.0 common_scrap |  | 1 | 1 |
| warlords_field_ration | crafted good | 6.0 warlord_iron, 3.0 iron_plating |  | 1 | 1 |
| habitat_expansion_tier_1 | structure | 20 Common |  | 1 | 2 |
| habitat_expansion_tier_2 | structure | 35 Common, 12 Uncommon | habitat_expansion_tier_1 | 1 | 3 |
| habitat_expansion_tier_3 | structure | 55 Common, 25 Uncommon, 8.0 Rare | habitat_expansion_tier_2 | 1 | 3 |
| watchtower_tier_1 | structure | 25 Common | tech_structural_1 | 1 | 5 |
| tech_production_2 | tech | 100 Common |  | 1 | 4 |
| tech_structural_1 | tech | 100 Common |  | 1 | 4 |
| tech_treasury_1 | tech | 80 Common |  | 1 | 3 |
| advanced_weapon_component | tower component | 2.0 Material | tech_production_2 | 1 | 5 |
| archer_focus_component | tower component | 3.0 focus_surplus |  | 1 | 2 |
| archer_foundation_component | tower component | 3.0 foundation_surplus |  | 1 | 2 |
| archer_power_component | tower component | 3.0 power_surplus |  | 1 | 3 |
| archer_weapon_component | tower component | 3.0 weapon_surplus |  | 1 | 2 |
| basic_focus_component | tower component | 6.0 Material |  | 1 | 1 |
| basic_shaft_component | tower component | 6.0 Material |  | 1 | 1 |
| basic_top_component | tower component | 8.0 Material |  | 1 | 1 |
| iron_foundation_component | tower component | 5.0 Material |  | 1 | 1 |
| masterwork_power_component | tower component | 19 Common, 10 Uncommon | tech_production_3 | 1 | 11 |
| masterwork_weapon_component | tower component | 19 Common, 10 Uncommon | tech_production_3 | 1 | 11 |
| reinforced_focus_component | tower component | 4.0 Material | tech_production_2 | 1 | 5 |
| reinforced_foundation_component | tower component | 4.0 Material | tech_production_2 | 1 | 5 |
| reinforced_power_component | tower component | 4.0 Material | tech_production_2 | 1 | 5 |
| tier4_power_component | tower component | 32 Common, 16 Uncommon, 8.0 Rare | tech_production_4 | 1 | 19 |
| upgrade_habitat_expansion_boundless | upgrade | 12 Common | creature:emberwing_moth, tarot:apex_predator, equipment:brutes_bulwark_plate | 1 | 1 |
| upgrade_habitat_expansion_bountiful | upgrade | 12 Common | equipment:iron_greaves, creature:mossback_toad | 1 | 1 |
| upgrade_habitat_expansion_flourishing | upgrade | 22 Common | upgrade_habitat_expansion_bountiful creature:aurora_stag, tarot:bountiful_harvest, equipment:warding_band | 1 | 2 |
| upgrade_habitat_expansion_sheltered | upgrade | 12 Common | creature:aurora_stag, equipment:leather_leggings | 1 | 1 |
| upgrade_habitat_expansion_thriving | upgrade | 12 Common | creature:duskfang_fox, tarot:steady_hand | 1 | 1 |
| upgrade_watchtower_reinforced | upgrade | 12 Common | building:habitat_expansion_tier_1, creature:glimmer_hare, tarot:iron_resolve | 1 | 1 |
| upgrade_watchtower_vigilant | upgrade | 22 Common | upgrade_watchtower_reinforced creature:duskfang_fox, tarot:grim_resolve, equipment:iron_helm | 1 | 2 |
| bag_expansion_5 | bag | 45 Common, 28 Uncommon, 12 Rare | bag_expansion_4 -> 38 slots | 2 | 3 |
| bogwater_tonic | crafted good | 6.0 lurker_ichor |  | 2 | 2 |
| iron_helm | equipment | 65 Material, 80 gold |  | 2 | 4 |
| iron_sword | equipment | 20 Material, 80 gold |  | 2 | 2 |
| leather_gloves | equipment | 55 Material, 80 gold |  | 2 | 4 |
| leather_jerkin | equipment | 30 Material, 80 gold |  | 2 | 3 |
| leather_leggings | equipment | 75 Material, 80 gold |  | 2 | 5 |
| lucky_charm_trinket | equipment | 95 Material, 80 gold |  | 2 | 7 |
| traveler_boots | equipment | 45 Material, 80 gold |  | 2 | 3 |
| warding_band | equipment | 100 Common, 80 gold |  | 2 | 7 |
| wooden_buckler | equipment | 85 Material, 80 gold |  | 2 | 6 |
| habitat_expansion_tier_4 | structure | 80 Common, 45 Uncommon, 15 Rare | habitat_expansion_tier_3 | 2 | 5 |
| tech_production_3 | tech | 220 Common, 30 Uncommon | tech_production_2 | 2 | 10 |
| tech_structural_2 | tech | 220 Common, 30 Uncommon | tech_structural_1 | 2 | 11 |
| tech_treasury_2 | tech | 180 Common, 20 Uncommon | tech_treasury_1 | 2 | 8 |
| tech_treasury_3 | tech | 320 Common, 40 Uncommon, 20 Rare | tech_treasury_2 | 2 | 15 |
| riftglass_ward | crafted good | 8.0 rift_shard |  | 3 | 3 |
| ichor_charm | equipment | 39 lurker_ichor, 18 Uncommon, 240 gold | tech_production_3 | 3 | 20 |
| iron_band | equipment | 150 Common, 14 Uncommon, 160 gold | tech_production_2 | 3 | 14 |
| iron_buckler | equipment | 130 Common, 12 Uncommon, 160 gold | tech_production_2 | 3 | 12 |
| iron_greaves | equipment | 120 Common, 11 Uncommon, 160 gold | tech_production_2 | 3 | 11 |
| lurker_claw_gauntlets | equipment | 39 lurker_ichor, 18 Uncommon, 240 gold | tech_production_3 | 3 | 23 |
| lurker_fang_blade | equipment | 39 lurker_ichor, 20 iron_ore, 240 gold | tech_production_3 | 3 | 27 |
| reinforced_boots | equipment | 100 Common, 9.0 Uncommon, 160 gold | tech_production_2 | 3 | 10 |
| reinforced_gauntlets | equipment | 110 Common, 10 Uncommon, 160 gold | tech_production_2 | 3 | 10 |
| reinforced_helm | equipment | 90 Common, 8.0 Uncommon, 160 gold | tech_production_2 | 3 | 8 |
| reinforced_plate | equipment | 140 Common, 13 Uncommon, 160 gold | tech_production_2 | 3 | 13 |
| silver_pendant | equipment | 160 Common, 15 Uncommon, 160 gold | tech_production_2 | 3 | 17 |
| steel_greatsword | equipment | 175 Common, 16 Uncommon, 160 gold | tech_production_2 | 3 | 22 |
| steelwrought_cuirass | equipment | 265 Common, 26 Uncommon, 16 iron_ore, 160 gold | tech_production_2 | 3 | 40 |
| steelwrought_gauntlets | equipment | 220 Common, 21 Uncommon, 12 iron_ore, 160 gold | tech_production_2 | 3 | 34 |
| steelwrought_helm | equipment | 230 Common, 22 Uncommon, 12 iron_ore, 160 gold | tech_production_2 | 3 | 35 |
| steelwrought_kite_shield | equipment | 240 Common, 23 Uncommon, 14 iron_ore, 160 gold | tech_production_2 | 3 | 37 |
| steelwrought_legplates | equipment | 250 Common, 24 Uncommon, 14 iron_ore, 160 gold | tech_production_2 | 3 | 38 |
| steelwrought_longsword | equipment | 280 Common, 28 Uncommon, 18 iron_ore, 160 gold | tech_production_2 | 3 | 41 |
| steelwrought_sabatons | equipment | 190 Common, 18 Uncommon, 10 iron_ore, 160 gold | tech_production_2 | 3 | 29 |
| steelwrought_signet | equipment | 200 Common, 19 Uncommon, 160 gold | tech_production_2 | 3 | 30 |
| steelwrought_torc | equipment | 210 Common, 20 Uncommon, 160 gold | tech_production_2 | 3 | 32 |
| tech_production_4 | tech | 380 Common, 50 Uncommon, 32 Rare | tech_production_3 | 3 | 18 |
| tech_structural_3 | tech | 380 Common, 50 Uncommon, 32 Rare | tech_structural_2 | 3 | 21 |
| goblin_raider_leggings | equipment | 170 goblin_hide, 18 Uncommon, 240 gold | tech_production_3 | 4 | 31 |
| goblin_signet | equipment | 170 goblin_hide, 18 Uncommon, 240 gold | tech_production_3 | 4 | - |
| sentinel_visor | equipment | 20 rift_shard, 18 Uncommon, 240 gold | tech_production_3 | 4 | 16 |
| sentinel_ward | equipment | 20 rift_shard, 18 Uncommon, 240 gold | tech_production_3 | 4 | 22 |
| troll_hide_mantle | equipment | 84 troll_hide, 18 Uncommon, 240 gold | tech_production_3 | 4 | 24 |
| trollhide_buckler | equipment | 84 troll_hide, 18 Uncommon, 240 gold | tech_production_3 | 4 | 28 |
| bogpearl_amulet | equipment | 70 lurker_ichor, 26 Uncommon, 11 bog_pearl, 320 gold | tech_production_4 | 5 | - |
| brute_gauntlets | equipment | 146 iron_plating, 18 Uncommon, 240 gold | tech_production_3 | 5 | 36 |
| brute_legguards | equipment | 146 iron_plating, 18 Uncommon, 240 gold | tech_production_3 | 5 | - |
| warlords_greaves | equipment | 23 warlord_iron, 18 Uncommon, 240 gold | tech_production_3 | 5 | 15 |
| goblin_claw_gauntlets | equipment | 306 goblin_hide, 26 Uncommon, 49 goblin_fang, 320 gold | tech_production_4 | 7 | - |
| goblin_fang_circlet | equipment | 306 goblin_hide, 26 Uncommon, 49 goblin_fang, 320 gold | tech_production_4 | 7 | - |
| trollhide_striders | equipment | 151 troll_hide, 26 Uncommon, 17 troll_marrow, 320 gold | tech_production_4 | 7 | - |
| trollmarrow_band | equipment | 151 troll_hide, 26 Uncommon, 17 troll_marrow, 320 gold | tech_production_4 | 7 | - |
| brute_core_band | equipment | 263 iron_plating, 26 Uncommon, 25 brute_core, 320 gold | tech_production_4 | 8 | - |
| brutes_bulwark_plate | equipment | 263 iron_plating, 26 Uncommon, 25 brute_core, 320 gold | tech_production_4 | 8 | - |
| brutes_war_helm | equipment | 263 iron_plating, 26 Uncommon, 25 brute_core, 320 gold | tech_production_4 | 8 | - |
| sentinels_aegis | equipment | 36 rift_shard, 26 Uncommon, 8.0 sentinel_core, 320 gold | tech_production_4 | 8 | 34 |
| sentinels_lance | equipment | 36 rift_shard, 26 Uncommon, 8.0 sentinel_core, 320 gold | tech_production_4 | 8 | 39 |
| sentinels_striders | equipment | 36 rift_shard, 26 Uncommon, 8.0 sentinel_core, 320 gold | tech_production_4 | 8 | 43 |
| drumskin_talisman | equipment | 44 drum_hide, 24 rift_fang, 8.0 Rare, 320 gold | tech_production_4 | 10 | 44 |
| riftrunner_coat | equipment | 48 rift_fang, 30 drum_hide, 24 Uncommon, 320 gold | tech_production_4 | 10 | 47 |
| riftrunner_hood | equipment | 34 rift_fang, 22 drum_hide, 18 Uncommon, 320 gold | tech_production_4 | 10 | 19 |
| riftrunner_striders | equipment | 40 rift_fang, 20 drum_hide, 18 Uncommon, 320 gold | tech_production_4 | 10 | 46 |
| warlords_battleplate | equipment | 41 warlord_iron, 26 Uncommon, 8.0 warlord_emblem, 320 gold | tech_production_4 | 10 | 26 |
| warlords_greatblade | equipment | 41 warlord_iron, 26 Uncommon, 8.0 warlord_emblem, 320 gold | tech_production_4 | 10 | - |
| warlords_legguards | equipment | 41 warlord_iron, 26 Uncommon, 8.0 warlord_emblem, 320 gold | tech_production_4 | 10 | - |
| warlords_standard_amulet | equipment | 41 warlord_iron, 26 Uncommon, 8.0 warlord_emblem, 320 gold | tech_production_4 | 10 | - |
| ascendant_aegis | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_band | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_crown | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_greaves | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_grips | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_pendant | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_treads | equipment | 200 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 80 | - |
| ascendant_blade | equipment | 300 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 84 | - |
| ascendant_cuirass | equipment | 300 ascendant_shard, 20 Rare, 30 Uncommon, 320 gold | tech_production_4 | 84 | - |
