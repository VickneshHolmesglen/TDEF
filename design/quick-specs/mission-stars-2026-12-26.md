# Mission stars (2026-12-26)

Outside Endless and Two Gates, a monster that got through the gate cost nothing, so a win was a win. Stars make a clean defence the goal, and give cleared maps a reason to be replayed.

## Rules

- A victory is worth 1 to 3 stars, counted from launch (or Retry):
  - 3: nothing got through.
  - 2: at most 5 monsters got through, none of them a boss (`two_star_max_leaks`).
  - 1: any other win.
- What counts is what the HUD's Breaches line counts, a thief that escapes with gold included. A captain counts as one monster.
- The best rating is kept per map and difficulty, apart from the best time. Endless has no victory and is not rated. Night, Escort, Two Gates and the Daily rate like a normal run of that map and difficulty.
- Stars pay nothing. A reward would be a separate call (see "Optional mission objectives" in the backlog).
- Clears from before this change stay cleared and show three empty stars until the map is won again.

## Where it shows

- Mission Select card: a column of stars beside the medallion, for the highest difficulty cleared (the one the card names). Locked maps show none.
- Mission Select details: the selected difficulty's stars and the rule. Hidden while Endless is on.
- Victory screen: the earned stars land one after the other (at once with Reduce Motion).

## Where it lives

`mission_rating.gd` (rule) with `assets/data/mission_rating/mission_rating.tres` (number); counting, record and save in `mission_select.gd`; `star_row.gd` draws the stars. `best_stars` is an optional field of the saved completion record, so old saves load.

Leaks are counted on `gate_reached`, not `monster_breached`: WaveManager can win the mission on the last breach before MissionSelect would hear of it.
