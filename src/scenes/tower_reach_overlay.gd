class_name TowerReachOverlay
extends Node2D

## How far a built tower reaches (2026-12-31): see-through circles while the pointer is
## on a tower and for as long as one is selected. PlacementRangeOverlay does the same for
## a tower still to be placed. MissionScene decides which towers; the radii are the
## circles the game itself checks (TowerSystem.reach_rings).
##   - attack: cream; a support tower's aura: pale blue; both around the tower.
##   - effect (splash, chain, bind, spores): orange dashes where a hit would land.
##   - detection (reveals stealth): violet dashes. blind (siege): dark, red dashes.
## Colourblind colours also tell them apart by line: an aura has a second, inner ring,
## detection short dashes, a blind zone long ones.
##
## Example:
##   overlay.show_rings([{"kind": &"attack", "center": Vector2(320, 192), "radius": 250.0}])

const COLORS: Dictionary[StringName, Color] = {
	&"attack": Color(1.0, 0.95, 0.82),
	&"aura": Color(0.55, 0.8, 1.0),
	&"effect": Color(1.0, 0.62, 0.22),
	&"detection": Color(0.8, 0.6, 1.0),
	&"blind": Color(1.0, 0.4, 0.32),
}
const FILL_ALPHA: Dictionary[StringName, float] = {
	&"attack": 0.13, &"aura": 0.15, &"effect": 0.24, &"detection": 0.06, &"blind": 0.0,
}
const BLIND_FILL: Color = Color(0.05, 0.03, 0.02, 0.28)
const DASHED: Array[StringName] = [&"effect", &"detection", &"blind"]
const OUTLINE_COLOR: Color = Color(0.08, 0.06, 0.02, 0.5)
const LINE_ALPHA: float = 0.85
const LINE_WIDTH: float = 2.5
const ARC_POINTS: int = 72
const DASH_PX: float = 22.0
const SAFE_DASH_PX: Dictionary[StringName, float] = {&"detection": 11.0, &"blind": 44.0}
const SAFE_INNER_RING_PX: float = 9.0

var _rings: Array[Dictionary] = []


## Shows exactly `rings` ({"kind", "center", "radius"}); an empty list hides everything.
func show_rings(rings: Array[Dictionary]) -> void:
	if rings == _rings:
		return
	_rings = rings
	queue_redraw()


func get_rings() -> Array[Dictionary]:
	return _rings


func _draw() -> void:
	var batch := ShapeBatch.new()  # dozens of dashes, one draw call (ADR-0050)
	var safe: bool = Colourblind.enabled()
	for ring: Dictionary in _rings:
		var kind: StringName = ring["kind"]
		var center: Vector2 = ring["center"]
		var radius: float = ring["radius"]
		var color: Color = Colourblind.pick(COLORS[kind], Colourblind.REACH[kind])
		batch.ellipse(center, Vector2.ONE * radius, BLIND_FILL if kind == &"blind" else Color(color, FILL_ALPHA[kind]), ARC_POINTS)
		var dash: float = SAFE_DASH_PX.get(kind, DASH_PX) if safe else DASH_PX
		var dashes: int = maxi(8, roundi(TAU * radius / dash)) if DASHED.has(kind) else 1
		var line := Color(color, LINE_ALPHA)
		if safe and kind == &"aura":
			batch.arc(center, Vector2.ONE * (radius - SAFE_INNER_RING_PX), 0.0, TAU, ARC_POINTS, line, LINE_WIDTH)
		for i: int in dashes:
			var from: float = TAU * i / dashes
			var to: float = from + TAU / dashes * (0.58 if dashes > 1 else 1.0)
			var points: int = maxi(4, ARC_POINTS / dashes) if dashes > 1 else ARC_POINTS
			batch.arc(center, Vector2.ONE * radius, from, to, points, OUTLINE_COLOR, LINE_WIDTH + 2.0)
			batch.arc(center, Vector2.ONE * radius, from, to, points, line, LINE_WIDTH)
	batch.flush(self)
