# Constellations go live (2027-01-02)

Base document: `design/gdd/constellation.md`. Everything there stays except what is listed here.

## Why

The pattern detection was written and tested in Sprint 6, but no mission ever mounted it and
no tower read its bonuses, so it did nothing. Placement asked only "what does this tower
reach?". Constellations add "what does it stand beside?". Sources:

- [Optimizing Tower Defense for Focus and Thinking (Defender's Quest)](https://gamedeveloper.com/design/optimizing-tower-defense-for-focus-and-thinking---defender-s-quest): the thinking in the genre is in the placement.
- [Tower defense as a genre (Stardock)](https://www.stardock.com/games/article/494035/tower-defense-as-a-genre): what placement depth needs, and what kills it.
- [Five Tower Types, Real Combo Mechanics](https://kody-w.github.io/learnwithkody/examples/tower-defense/): bonuses between neighbours, worked out again at every build and sale.

## Rules

| Shape | Name | Gives |
|---|---|---|
| Three in a line (diagonals too) | The Spear | +10 % damage |
| Four in a line | The Hunter | +13.5 points of crit chance |
| Three in a line and one around the corner | The Plough | +15.5 % attack speed |
| One tower with four around it | The Great Star | +20 % damage |
| Three in a line, each with another sign | The Rainbow | hits ignore half of armor and resistance |

The values are the GDD's Formula 1. New decisions:

1. **Sign.** Towers match when their build tiles carry the same badge: the element, or else
   the archetype (`TowerSystem.star_sign`). Support towers have no sign. This replaces the
   authored `constellation_eligibility_tag` values, which no player could see and which left
   the Archer out. Crafted towers get a sign the same way.
2. **One bonus of a kind.** A tower in several constellations takes the strongest damage,
   crit and speed bonus, never their sum (this replaces GDD Core Rule 6's stacking). A block
   of nine holds dozens of overlapping shapes, so a sum would have no ceiling. The most a
   tower can get is +20 % damage, +13.5 points of crit and +15.5 % speed.
3. **Orientation in the id.** A row and a column from the same tower used to share one id, so
   the second never formed. Every orientation but the first now adds its number
   (`triad_line@(3,5)#1`).
4. **Counterweight.** One sign in one place means one damage type: resistant monsters,
   splash and boss blows hurt such a group most, and elemental reactions need two elements.

## Feedback

- Blue-white threads with a star at each end link the towers. The GDD's amber disappeared on
  sunlit grass and among the gold range circles. A new thread flares (not with Reduce
  Motion), a broken one turns grey and fades.
- With a tower in hand, dashed threads show what it would form, with the name and bonus.
- A message when one forms and when monsters break one, a line on the tower card, a one-time tip.
- The first of each shape finds its Forge rune. The Forge is not mounted in a mission, so it
  collects runes from the Encyclopedia when the Sanctuary opens (Tarot runes had the same gap).

## Slices

1. Mechanic, threads, preview, messages, card line, tip, runes. Done 2027-01-02.
2. A star chart to read: Hall of Deeds, Discoveries tab (`ConstellationChart`). All five shapes can be read from the start; the rune is what one finds. Done 2027-01-02.
3. The Rainbow, a line of three different signs. It answers the counterweight above (one element in one place): half of armor and of a positive resistance is ignored, a weakness stays whole. Done 2027-01-02.
4. A Records entry and the Star Reader achievement (10 / 150 / 600): each shape that stands when a wave begins counts once per mission. Done 2027-01-02.

Open: how much this eases missions is unmeasured; the progression sim has no tower layouts.
