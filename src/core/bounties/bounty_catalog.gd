class_name BountyCatalog
extends Resource

## Every bounty in the game (bounty-board spec 2026-12-26), read from
## assets/data/bounties/bounty_catalog.tres.

@export var bounties: Array[BountyResource] = []


## The bounty called `bounty_id`, or null.
func find(bounty_id: StringName) -> BountyResource:
	for bounty: BountyResource in bounties:
		if bounty.bounty_id == bounty_id:
			return bounty
	return null
