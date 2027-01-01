class_name PowerComponent
extends Resource

## Power slot component (ADR-0008 Amendment 2026-07-19 — implementation
## catch-up). Schema per design/gdd/tower.md's Power table (lines ~86-93).
##
## constellation_eligibility_tag is not authored: TowerSystem sets it on a placed
## tower's own copy (TowerSystem.star_sign), so that the sign always matches the badge
## on the build tile.

## Content-authored identifier for this named component asset (e.g.
## "power_none" for an unequipped Power slot) — see
## FoundationComponent.component_id's doc comment.
@export var component_id: String = ""

@export var effect_type: String = ""        # any effect id, or ""
@export var effect_value: float = 0.0       # [0.0, ...]
@export var effect_duration: float = 0.0    # [0.0, ...], 0 = instant
var constellation_eligibility_tag: String = ""
@export var damaged: bool = false


func validate() -> bool:
	if effect_value < 0.0:
		push_error("[PowerComponent] effect_value %.2f must be >= 0.0" % effect_value)
		return false
	if effect_duration < 0.0:
		push_error("[PowerComponent] effect_duration %.2f must be >= 0.0" % effect_duration)
		return false
	return true
