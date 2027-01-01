class_name RunTwists
extends Resource

## Rules that change a whole run. The Daily Challenge rolls one `monster` twist
## and one `defence` twist per day (design/quick-specs/daily-twists-2026-12-24.md);
## each map names its own `difficulty` rules for Hard and Nightmare
## (MissionEntry.difficulty_rules, design/quick-specs/difficulty-rules-2026-12-26.md).
## The ids travel in mission_launched's `modifiers`, so a Retry keeps them. MonsterManager reads
## the monster effects, MissionBoons the tower, Hero and gold ones.
##
## Effects (shares are added to 1.0 unless noted):
##   monster_hp, monster_speed      share of every monster's HP / speed
##   monster_regen                  share of max HP regrown per second (never bosses)
##   monster_affix_chance           added chance for an ordinary monster to roll an affix
##   monster_rush, monster_rush_below   speed share gained under that share of HP (never bosses)
##   monster_rise_chance, monster_rise_hp   chance an ordinary monster stands up once more, with that share of its HP
##   monster_ward_chance            chance an ordinary monster's first hit is swallowed
##   monster_bond_heal, monster_bond_cells  share of max HP a death heals those within that many cells (never bosses)
##   everything else                the effect ids of BoonCatalog
##
## Example:
##   var twists: RunTwists = RunTwists.load_default()
##   twists.total(PackedStringArray(["stampede"]), &"monster_speed")  # 0.3

const PATH: String = "res://assets/data/run_twists/run_twists.tres"

## twist id -> {effect id: value}. Twists that change the monsters.
@export var monster: Dictionary[StringName, Dictionary] = {}
## twist id -> {effect id: value}. Twists that change towers, Hero or gold.
@export var defence: Dictionary[StringName, Dictionary] = {}
## rule id -> {effect id: value}. Rules of Hard and Nightmare, never rolled by the daily.
@export var difficulty: Dictionary[StringName, Dictionary] = {}
## dare id -> {effect id: value}. Monster rules of one wave (WaveDares), never part of a launch.
@export var dare: Dictionary[StringName, Dictionary] = {}
## great dare id -> {effect id: value}. Two dares' worth of rules on one wave, for a bigger prize.
@export var great_dare: Dictionary[StringName, Dictionary] = {}


## The shipped twists.
static func load_default() -> RunTwists:
	return load(PATH) as RunTwists


## One monster twist and one defence twist. Ids are sorted first, so the same
## seed always gives the same pair.
## Example: twists.roll(DailyChallenge.rng_for("2026-12-24", 2)).size() == 2
func roll(rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	for group: Dictionary[StringName, Dictionary] in [monster, defence]:
		var ids: Array[String] = []
		for id: StringName in group:
			ids.append(String(id))
		ids.sort()
		if not ids.is_empty():
			out.append(StringName(ids[rng.randi_range(0, ids.size() - 1)]))
	return out


## The twists among a launch's modifiers; other modifiers are left out.
## Example: twists.ids_in(PackedStringArray(["endless", "stampede"])) == [&"stampede"]
func ids_in(modifiers: PackedStringArray) -> Array[StringName]:
	var out: Array[StringName] = []
	for modifier: String in modifiers:
		var id := StringName(modifier)
		if monster.has(id) or defence.has(id) or difficulty.has(id) or dare.has(id) or great_dare.has(id):
			out.append(id)
	return out


## Summed value of `effect` over the twists among `modifiers` (0.0 if none).
func total(modifiers: PackedStringArray, effect: StringName) -> float:
	return totals(modifiers).get(effect, 0.0)


## Every effect of the twists among `modifiers`, summed. For readers that ask
## often: cache this at launch instead of calling total() each time.
## Example: twists.totals(PackedStringArray(["stampede"])) == {&"monster_hp": -0.15, &"monster_speed": 0.3}
func totals(modifiers: PackedStringArray) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	for id: StringName in ids_in(modifiers):
		var effects: Dictionary = monster.get(id, defence.get(id, difficulty.get(id, dare.get(id, great_dare.get(id, {})))))
		for effect: StringName in effects:
			out[effect] = out.get(effect, 0.0) + (effects[effect] as float)
	return out


## Localization key of a twist's name, e.g. TWIST_STAMPEDE_NAME.
static func name_key(id: StringName) -> String:
	return "TWIST_%s_NAME" % String(id).to_upper()


## Localization key of a twist's one-line rule, e.g. TWIST_STAMPEDE_DESC.
static func desc_key(id: StringName) -> String:
	return "TWIST_%s_DESC" % String(id).to_upper()
