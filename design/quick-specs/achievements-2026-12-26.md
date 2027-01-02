# Achievements (2026-12-26)

Bounties are short jobs and stars belong to one map. Nothing remembered what a player has done over the whole game. Achievements are lifetime totals with three marks each, shown in the Castle, which until now opened nothing.

## Rules

- 28 achievements in four tabs: Battle and Hero (8 each), Campaign and Sanctuary (6 each). A tab holds up to eight; above six its cards get slimmer, so the panel keeps its size. Each follows one total and wins a bronze, silver and gold medal as the total passes three marks (84 medals).
- Totals count in every mission and mode, won or lost. Monsters swept away at the end of a wave are not kills, and a wave that ended because the boss got through is not cleared.
- A medal waits in the Castle until it is collected. One button pays every waiting medal.
- A medal is never lost: totals read from other systems (hero level, maps, stars, creatures) keep their best value, and a paid medal stays won if a mark is raised later.
- Older saves: medals for maps, stars, Endless, bonus objectives, creatures, Keep works and discoveries are waiting at the first load, without a toast. The hero's level follows with the first mission. Kills and other counted deeds start at 0, since nothing recorded them before.

## Rewards

15 Sanctuary gold for bronze, 40 for silver, 100 for gold: 4,340 in all, spread over the whole game.

`progression_sim.py --missions 70 --objective-gold 165` (25 a mission on top of 140 for objectives and bounties, itself a high guess) gives the same gear and purchases as 140 at every checkpoint up to mission 40: at that point materials are the limit, not gold.

The marks are guesses. The highest ones cannot ask for more than the game holds (a test checks maps, stars, creatures, Keep works, hero level and discoveries).

## Where it shows

- Town: a gold badge over the Castle counts waiting medals. Pressing the Castle plays its show, then opens the Hall of Deeds at the first tab with something to collect (Close, Esc or B, or a click beside it puts it away).
- Mission: a toast when a medal is won; the end screen names one or two, and only counts them above that.

## Where it lives

`achievements.gd` (autoload GAchievements: totals, medals, paying, saving), `achievement_resource.gd` and `achievement_catalog.tres` (add one there with two strings), `hall_of_deeds_panel.gd` and `achievement_medal.gd` (looks). `town_panel.gd` is the frame it now shares with the bounty board, and the badge moved from the board to `town_building_view.gd`.

Save key `achievements` (restore order 40): totals and paid medals. A save without it starts empty and reads the standing totals.
