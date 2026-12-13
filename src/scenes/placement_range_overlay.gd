class_name PlacementRangeOverlay
extends Node2D

## Placement range preview (2026-12-14): while a tower blueprint is armed, the
## map shows the ghost's range and every placed tower's range, so the player
## can see where coverage overlaps before paying.
##   - Every placed tower: a faint fill and a thin outline (attack range in
##     cream, a Support tower's aura in pale blue). Fills are translucent, so
##     ground two towers both cover reads darker.
##   - The ghost: a brighter fill and a thick outline, green where it can be
##     placed and red where it can't.
##   - Linked towers get a bright gold outline: with an attacking ghost, the
##     towers whose range circles overlap its own; with a Support ghost, the
##     towers standing inside its aura (they will get the buff); and any
##     placed Support tower whose aura covers the ghost's spot.
## Radii are world units (WorldRange.radius_px), the same circles the range
## checks use. Redrawn only when the hover changes, never per frame.
## Usage:
##   overlay.show_rings(center, WorldRange.radius_px(4), false, true,
##       [{"center": Vector2(320, 192), "radius": 250.0, "aura": false}])
##   overlay.clear_rings()

const ATTACK_COLOR: Color = Color(1.0, 0.95, 0.82)
const AURA_COLOR: Color = Color(0.55, 0.8, 1.0)
const LINK_COLOR: Color = Color(1.0, 0.82, 0.3)
const GHOST_VALID_COLOR: Color = Color(0.55, 1.0, 0.6)
const GHOST_INVALID_COLOR: Color = Color(1.0, 0.45, 0.4)
const OUTLINE_COLOR: Color = Color(0.08, 0.06, 0.02, 0.6)
const OTHER_FILL_ALPHA: float = 0.10
const OTHER_LINE_ALPHA: float = 0.45
const LINK_FILL_ALPHA: float = 0.14
const GHOST_FILL_ALPHA: float = 0.18
const OTHER_LINE_WIDTH: float = 2.0
const LINK_LINE_WIDTH: float = 3.0
const GHOST_LINE_WIDTH: float = 3.5
const ARC_POINTS: int = 64

var _ghost_center: Vector2 = Vector2.ZERO
var _ghost_radius: float = 0.0
var _ghost_aura: bool = false
var _ghost_valid: bool = true
var _others: Array[Dictionary] = []
var _linked: Array[int] = []


## Shows the ghost's ring at `ghost_center` and one ring per entry of
## `others` ({"center": Vector2, "radius": float, "aura": bool}). A
## ghost_radius <= 0 hides everything.
## Example: overlay.show_rings(Vector2(96, 96), 250.0, false, true, [])
func show_rings(ghost_center: Vector2, ghost_radius: float, ghost_aura: bool, ghost_valid: bool,
		others: Array[Dictionary]) -> void:
	_ghost_center = ghost_center
	_ghost_radius = ghost_radius
	_ghost_aura = ghost_aura
	_ghost_valid = ghost_valid
	_others = others
	_linked = linked_indices(ghost_center, ghost_radius, ghost_aura, others)
	visible = ghost_radius > 0.0
	queue_redraw()


## Hides every ring (no blueprint armed).
func clear_rings() -> void:
	_ghost_radius = 0.0
	_others = []
	_linked = []
	visible = false
	queue_redraw()


## Indices of the rings in `others` the ghost links to (see the class doc):
## two attack rings link when the circles overlap; an aura and an attack ring
## link when the attacker's centre lies inside the aura; two auras never link.
## Example: PlacementRangeOverlay.linked_indices(Vector2.ZERO, 100.0, false,
##     [{"center": Vector2(150, 0), "radius": 60.0, "aura": false}]) == [0]
static func linked_indices(ghost_center: Vector2, ghost_radius: float, ghost_aura: bool,
		others: Array[Dictionary]) -> Array[int]:
	var linked: Array[int] = []
	if ghost_radius <= 0.0:
		return linked
	for i: int in others.size():
		var other: Dictionary = others[i]
		var center: Vector2 = other.get("center", Vector2.ZERO)
		var radius: float = other.get("radius", 0.0)
		var aura: bool = other.get("aura", false)
		var distance: float = ghost_center.distance_to(center)
		var hit: bool = false
		if ghost_aura and aura:
			hit = false
		elif ghost_aura:
			hit = distance <= ghost_radius
		elif aura:
			hit = distance <= radius
		else:
			hit = radius > 0.0 and distance < ghost_radius + radius
		if hit:
			linked.append(i)
	return linked


func _draw() -> void:
	if _ghost_radius <= 0.0:
		return
	for i: int in _others.size():
		var other: Dictionary = _others[i]
		var radius: float = other.get("radius", 0.0)
		if radius <= 0.0:
			continue
		var center: Vector2 = other.get("center", Vector2.ZERO)
		var base: Color = AURA_COLOR if other.get("aura", false) else ATTACK_COLOR
		if _linked.has(i):
			draw_circle(center, radius, Color(LINK_COLOR, LINK_FILL_ALPHA))
			draw_arc(center, radius, 0.0, TAU, ARC_POINTS, OUTLINE_COLOR, LINK_LINE_WIDTH + 2.0, true)
			draw_arc(center, radius, 0.0, TAU, ARC_POINTS, LINK_COLOR, LINK_LINE_WIDTH, true)
		else:
			draw_circle(center, radius, Color(base, OTHER_FILL_ALPHA))
			draw_arc(center, radius, 0.0, TAU, ARC_POINTS, Color(base, OTHER_LINE_ALPHA), OTHER_LINE_WIDTH, true)
	var ghost: Color = GHOST_VALID_COLOR if _ghost_valid else GHOST_INVALID_COLOR
	if _ghost_aura and _ghost_valid:
		ghost = AURA_COLOR
	draw_circle(_ghost_center, _ghost_radius, Color(ghost, GHOST_FILL_ALPHA))
	draw_arc(_ghost_center, _ghost_radius, 0.0, TAU, ARC_POINTS, OUTLINE_COLOR, GHOST_LINE_WIDTH + 2.5, true)
	draw_arc(_ghost_center, _ghost_radius, 0.0, TAU, ARC_POINTS, ghost, GHOST_LINE_WIDTH, true)
