class_name CreatureCareTuning
extends Resource

## Numbers for feeding and petting Menagerie creatures, and for the bond that
## grows from it (design/quick-specs/creature-care-2026-12-28.md). One file:
## assets/data/menagerie/creature_care.tres.

## The treats on offer, in button order. Each needs a TREAT_<ID> string and a
## picture in TreatIcon.
@export var treats: Array[StringName] = []
## Bond a creature gains between two missions: for any treat, for its favourite
## one (instead of, not on top of, the first), and for petting.
@export var bond_fed: int = 1
@export var bond_favourite: int = 2
@export var bond_petted: int = 1
## Bond needed for rank 1, 2, 3 ... in rising order.
@export var rank_marks: PackedInt32Array = []
## Share of a companion's recharge time taken off per bond rank.
@export_range(0.0, 0.3) var recharge_cut_per_rank: float = 0.08


## Bond rank for `bond` points: 0 up to rank_marks.size().
##     tuning.rank_for(18)  # -> 2
func rank_for(bond: int) -> int:
	var rank: int = 0
	for mark: int in rank_marks:
		if bond >= mark:
			rank += 1
	return rank


## How much of its usual recharge time a companion of `rank` needs.
##     ability.cooldown_s * tuning.recharge_factor(rank)
func recharge_factor(rank: int) -> float:
	return maxf(0.1, 1.0 - recharge_cut_per_rank * rank)
