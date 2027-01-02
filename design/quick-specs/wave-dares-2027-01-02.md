# Wave dares (quick spec, 2027-01-02)

Status: all four slices built. Backlog Roadmap item "Wave dares".

## What

Before every second wave a card beside the boons offers a dare: a rule that toughens
that one wave. Accept it, let nothing through, and a second boon offer follows
with only Rare and Epic boons.

## Why

Boons are always a gain, and the difficulty is fixed when the mission starts. So
a player whose defence is holding easily had nothing to do about it, and nothing
between waves carried a risk. A dare asks "is my defence good enough for this?"
about one named threat.
Stepping it up is always the player's choice, and refusing costs nothing.

Sources: Kingdom Rush pays for calling waves early, "better reward for the risk"
(https://www.gamedeveloper.com/design/kingdom-rush---the-wonderful-campaign-level-design);
Siege of Centauri's developers on calculated decisions over guesswork
(https://forums.deadmansdrawgame.com/495008/siege-of-centauri-dev-journal-what-makes-a-good-tower-defense-game),
which is why the card states the rule's numbers and the prize.

## Rules (slice 1)

- Offered before waves 3, 5, 7, ... but never the last one (its clear ends the
  mission, so there is no boon to win). In Endless, every odd wave from 3 on.
- Accept or take it back until the wave starts: the button on the card, J, or RB
  while the gamepad's build cursor is open.
- Won when the wave ends and nothing reached the gate, a thief getting away with
  gold included. One leak loses it at once; the rule stays until the wave ends.
- The prize waits behind the wave's usual boon offer. Eagle Eye and Bounty only
  exist as Common, so they are left out of it unless nothing else remains.
- A dare that repeats what the launch's own rules do (Hard, Nightmare, daily
  twist) is not offered: the effects add up, and two rush or rise rules together
  would get out of hand. Health may stack.
- Each dare comes once before any repeats. Nothing is saved.

| Dare | Rule |
|---|---|
| Iron Hides | +50% health |
| Hard Gallop | +30% speed |
| Wildblood | 3% health back per second (not bosses) |
| Second Breath | 40% of ordinary monsters stand up again with 50% health |
| Rune Shells | 60% of ordinary monsters shrug off the first hit |
| Death Frenzy | below 50% health, 80% faster (not bosses) |

No dare adds elites, as elites pay more. The one gold effect is War Chest, still
at most 2 a mission, so the prize can raise it from 40 to 60 or 80 gold a pick.

Owner: `WaveDares` (src/core/mission_events/). Numbers: the `dare` group of
`assets/data/run_twists/run_twists.tres`. `MonsterManager` applies the rule with
the run rules' own code.

## The look of a dared wave (slice 2)

Each dare has a colour (`WaveDares.COLORS`): its name on the card and the status
card, the spawn portals and the edge of every monster of that wave use it.

| Dare | Colour |
|---|---|
| Iron Hides | steel blue |
| Hard Gallop | yellow |
| Wildblood | green |
| Second Breath | turquoise |
| Rune Shells | orange |
| Death Frenzy | red |

- The portals open as soon as the dare is accepted and close if it is taken back.
  Dared portals are 25% wider and throw more and higher sparks.
- The glow replaces the monster's paint material (`dared_body.gdshader`) instead of
  adding a pass, so it costs no draw calls. It stays until the wave ends, as the rule does.
- Reduce Motion holds the glow still.

## Great dares (slice 3)

The dare before wave 5, and every sixth wave after it (11, 17, ... in Endless and
long missions), is a great one: two rules at once.

| Great dare | Rules |
|---|---|
| Iron Tide | +50% health, +25% speed |
| Blood Moon | 3% health back per second, and 80% faster below 50% health (neither for bosses) |
| Deathless Host | 40% of ordinary monsters stand up again with 50% health, 50% shrug off the first hit |
| Rune Riders | +25% speed, 60% of ordinary monsters shrug off the first hit |

- Prize: one boon offer with only Epic cards, plus one more reroll for the mission.
  An Epic card alone is worth just a third more than a Rare one, too little for
  two rules; the reroll makes up for some of that.
- Wave 5 and not the last dare of the mission: the prize then still serves a few
  waves, the boss included, in the shortest missions (7 waves).
- Winning, losing and taking it back work as for any dare. If the launch's own
  rules leave no great dare over, an ordinary one is offered instead.
- All four share one colour, magenta, close to the Epic cards' own, so the stakes
  are known at a glance.

Numbers: the `great_dare` group of `run_twists.tres`.

## In the Hall of Deeds (slice 4)

- Achievement Daredevil (Battle): win 3, 30 and 100 dares. A mission offers two to
  four, so gold is a goal for the whole campaign. Great dares count too.
- Records: dares won with their share of those fought, and great dares won. A dare
  counts as fought once its wave starts, so taking it back costs nothing here either.
- Counted by `Achievements` from `wave_dare_changed`. Dares won before this was
  built were never recorded.

## Teaching (2027-01-02)

`FirstMissionHints` owns every one-time card. Each monster with a trick explains itself the first time
it walks in (`MonsterResource.hint()`, text `MONSTER_HINT_<ID>`, at most one waiting, a boss first), and
dares, constellations, traps, captains, the boss's blow, boulders, lava, caches, the golden monster, the
Ultimate and the crossbow have a card too. Tips keep 3 s apart. The same hints stand on the Next Wave card's
tooltips and in the Hall of Deeds' Bestiary tab (`BestiaryPage`); between waves the card also names the two
damage types that hurt the coming wave most.
