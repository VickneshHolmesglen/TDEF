class_name ShadowBond
extends RefCounted

## Monsters whose shadows a Duskbinder tied together (boss-blueprints spec
## 2026-12-27): `share` of the health one of them loses to a hit, the others lose
## too. MonsterManager keeps it; ShadowBondVisual only reads it.
## Example: ShadowBond.new([4, 7], tower_id, 0.2, 4.0)

## Entity ids still tied. Fewer than two and the bond breaks.
var ids: Array[int] = []
var tower_id: int = -1
var share: float = 0.0
var remaining: float = 0.0
## No longer in force.
var broken: bool = false
## Hits passed on so far, and the monster the last one landed on.
var echoes: int = 0
var last_hit_id: int = -1


func _init(entity_ids: Array[int], tower: int, damage_share: float, seconds: float) -> void:
	ids = entity_ids
	tower_id = tower
	share = damage_share
	remaining = seconds
