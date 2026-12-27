class_name PrismRay
extends RefCounted

## The ray of a Prism Horn (boss-blueprints spec 2026-12-27). It stays on one
## monster until that falls or leaves its reach, and every hit there makes the next
## one stronger. TowerSystem keeps one per tower and deals the damage;
## PrismRayVisual only reads it.
## Example: a ray at heat 0.5 of cap 2.0 -> the next hit deals 150 %

var tower_id: int = -1
## The monster it burns, or -1 while it is dark.
var target_id: int = -1
## What the next hit gains, as a share of the plain hit, and the most it can be.
var heat: float = 0.0
var cap: float = 1.0
## Its tower was sold or destroyed.
var gone: bool = false


func _init(tower: int) -> void:
	tower_id = tower


## How far it has heated up, 0..1.
func glow() -> float:
	return clampf(heat / cap, 0.0, 1.0) if cap > 0.0 else 0.0
