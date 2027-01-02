# Bounty board (2026-12-26)

Stars and bonus objectives ask for something on one map. Nothing ran across missions: a short list of jobs that any mission moves forward, and a reason to look at the town between them.

## Rules

- A notice board stands in the Sanctuary town with three open bounties, always one of each kind:
  - **Hunt**: defeat a number of one sort of monster (12 of them).
  - **Wanted**: defeat one named boss, seen on the map the notice names (12, one per map).
  - **Feat**: something other than killing by count: hero kills, early calls, elemental reactions, wins, a three-star win, captains, supply caches, war totems, captives, a win on Hard (10).
- They fill up in any mission and mode, won or lost, and carry over between missions. Any kill counts, by tower, trap or hero; monsters swept away at the end of a wave don't.
- A finished bounty waits at the board. Collecting it pays Sanctuary gold and a material, and pins up another of its kind. It never pays into a bag without room: the bounty waits.
- A new notice is random among the maps (and difficulty) the player can play, and not the one that just hung there unless the kind has no other. On a new game that means one Wanted notice, the Goblin Warlord, until The Gap is won.
- **Swap**: one unfinished bounty can be swapped after each mission. Its progress is lost. Unused swaps don't add up.

## Rewards

50 to 120 gold, more for later maps, plus a material that fits (8 goblin fangs for goblins, 3 emblems or cores for a boss). A hunt takes one to two missions on a map where its monster lives.

`progression_sim.py --missions 70 --objective-gold 140` (100 of it as bounties, a high guess: about one and a half a mission) against 40 (objectives alone): gear at mission 12 is 19 pieces instead of 17, at mission 20 29 instead of 25, at mission 40 43 instead of 45 (the greedy shopper wobbles by a few, see the backlog). 180 gives the same as 140: gold stops being the limit there. The materials are small beside the 100 to 500 a mission drops; they are not modelled.

## Where it shows

- Town: the board, with a gold badge counting finished bounties. Pressing it opens the panel over the town (Close, Esc or B, or a click beside it puts it away). The info strip explains it on hover and focus.
- Mission: a toast when one is finished, a line on the end screen, and all three under Objective in the pause menu.

## Where it lives

`bounty_board.gd` (autoload GBountyBoard: rules, progress, saving), `bounty_resource.gd` and `bounty_catalog.tres` (the 33 bounties; add one there with two strings), `bounty_board_view.gd` (town), `bounty_panel.gd` (panel), art from `bounty_board.py`.

Save key `bounty_board` (restore order 39): only ids, progress and the swap, so rebalancing reaches bounties already on the board. A save without the key gets three fresh ones; an id that no longer exists is replaced.
