class_name PlacementRangeOverlay
extends Node2D

## Placement range preview (2026-12-14): while a tower blueprint is armed, the
## map shows the ghost's range and every placed tower's range, so the player
## can see where coverage overlaps before paying.
##   - Every placed tower: a faint fill and a thin outline (attack range in
##     cream, a Support tower's aura in pale blue). Fills are translucent, so
##     ground two towers both cover reads darker.
##   - The ghost: a brighter fill and a thick outline, green where it can be
##     placed and red where it can't (blue, and orange with a broken outline, in the
##     colour-blind mode).
##   - Linked towers get a bright gold outline: with an attacking ghost, the
##     towers whose range circles overlap its own; with a Support ghost, the
##     towers standing inside its aura (they will get the buff); and any
##     placed Support tower whose aura covers the ghost's spot.
##   - A siege tower's blind zone (Focus.min_range_cells) is cut out of its
##     ring: a dark disc with a dashed red edge, where it can't shoot.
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
const BLIND_FILL: Color = Color(0.05, 0.03, 0.02, 0.28)
const BLIND_EDGE: Color = Color(1.0, 0.4, 0.32, 0.85)
const BLIND_DASHES: int = 24

var _ghost_center: Vector2 = Vector2.ZERO
var _ghost_radius: float = 0.0
var _ghost_aura: bool = false
var _ghost_valid: bool = true
var _ghost_min_radius: float = 0.0
var _others: Array[Dictionary] = []
var _linked: Array[int] = []


## Shows the ghost's ring at `ghost_center` and one ring per entry of
## `others` ({"center": Vector2, "radius": float, "aura": bool, and an
## optional "min_radius": float blind zone}). A ghost_radius <= 0 hides
## everything. `ghost_min_radius` > 0 draws the ghost's blind zone.
## Example: overlay.show_rings(Vector2(96, 96), 250.0, false, true, [], 180.0)
func show_rings(ghost_center: Vector2, ghost_radius: float, ghost_aura: bool, ghost_valid: bool,
		others: Array[Dictionary], ghost_min_radius: float = 0.0) -> void:
	_ghost_min_radius = ghost_min_radius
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
	var batch := ShapeBatch.new()
	var aura_color: Color = ColorblindColors.of(ColorblindColors.MARKS, &"aura", AURA_COLOR)
	var link_color: Color = ColorblindColors.of(ColorblindColors.MARKS, &"link", LINK_COLOR)
	for i: int in _others.size():
		var other: Dictionary = _others[i]
		var radius: float = other.get("radius", 0.0)
		if radius <= 0.0:
			continue
		var center: Vector2 = other.get("center", Vector2.ZERO)
		var base: Color = aura_color if other.get("aura", false) else ATTACK_COLOR
		if _linked.has(i):
			batch.ellipse(center, Vector2.ONE * radius, Color(link_color, LINK_FILL_ALPHA), ARC_POINTS)
			batch.arc(center, Vector2.ONE * radius, 0.0, TAU, ARC_POINTS, OUTLINE_COLOR, LINK_LINE_WIDTH + 2.0)
			batch.arc(center, Vector2.ONE * radius, 0.0, TAU, ARC_POINTS, link_color, LINK_LINE_WIDTH)
		else:
			batch.ellipse(center, Vector2.ONE * radius, Color(base, OTHER_FILL_ALPHA), ARC_POINTS)
			batch.arc(center, Vector2.ONE * radius, 0.0, TAU, ARC_POINTS, Color(base, OTHER_LINE_ALPHA), OTHER_LINE_WIDTH)
		_draw_blind_zone(batch, center, other.get("min_radius", 0.0) as float, 2.0)
	var ghost: Color = ColorblindColors.of(ColorblindColors.MARKS, &"valid" if _ghost_valid else &"invalid",
			GHOST_VALID_COLOR if _ghost_valid else GHOST_INVALID_COLOR)
	if _ghost_aura and _ghost_valid:
		ghost = aura_color
	batch.ellipse(_ghost_center, Vector2.ONE * _ghost_radius, Color(ghost, GHOST_FILL_ALPHA), ARC_POINTS)
	if not _ghost_valid and ColorblindColors.enabled():
		_draw_dashes(batch, _ghost_center, _ghost_radius, ghost, GHOST_LINE_WIDTH)
	else:
		batch.arc(_ghost_center, Vector2.ONE * _ghost_radius, 0.0, TAU, ARC_POINTS, OUTLINE_COLOR, GHOST_LINE_WIDTH + 2.5)
		batch.arc(_ghost_center, Vector2.ONE * _ghost_radius, 0.0, TAU, ARC_POINTS, ghost, GHOST_LINE_WIDTH)
	_draw_blind_zone(batch, _ghost_center, _ghost_min_radius, 3.0)
	batch.flush(self)


## A blind zone: a dark disc and a dashed red edge. No-op for radius <= 0.
func _draw_blind_zone(batch: ShapeBatch, center: Vector2, radius: float, width: float) -> void:
	if radius <= 0.0:
		return
	batch.ellipse(center, Vector2.ONE * radius, BLIND_FILL, ARC_POINTS)
	_draw_dashes(batch, center, radius, ColorblindColors.of(ColorblindColors.REACH, &"blind", BLIND_EDGE), width)


func _draw_dashes(batch: ShapeBatch, center: Vector2, radius: float, color: Color, width: float) -> void:
	var step: float = TAU / BLIND_DASHES
	for i: int in BLIND_DASHES:
		var a: float = i * step
		batch.arc(center, Vector2.ONE * radius, a, a + step * 0.55, 6, OUTLINE_COLOR, width + 2.0)
		batch.arc(center, Vector2.ONE * radius, a, a + step * 0.55, 6, color, width)
