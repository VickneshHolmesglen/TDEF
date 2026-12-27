class_name CreatureInstance
extends RefCounted

## Runtime creature entity (Story 007, ADR-0026). Plain RefCounted, never a
## Resource — mirrors InventorySlot's precedent (ADR-0016) for flat-primitive
## playthrough-scoped runtime entities.

enum CreatureState { RESERVE, HABITAT, BREEDING_PEN, SACRIFICED }

var creature_id: int = -1
var species: StringName = &""
var state: CreatureState = CreatureState.RESERVE
var happiness: float = 70.0
var missions_since_tended: int = 0
## Temperament (design/quick-specs/menagerie-rehoming-2026-11-05.md): trait from
## the species tier's pool and a 1-5 star grade, rolled once at creation.
var trait_id: StringName = &""
var grade: int = 1
## Bond (design/quick-specs/creature-care-2026-12-28.md): grows from feeding and
## petting, never drops.
var bond: int = 0
## Whether the player has found out its favourite treat.
var favourite_known: bool = false
## Bond already earned from treats since the last mission began.
var fed_bond: int = 0
var petted: bool = false
