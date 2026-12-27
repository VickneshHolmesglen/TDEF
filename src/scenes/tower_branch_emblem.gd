class_name TowerBranchEmblem
extends Node2D

## Tower upgrade branches, slice 2 (backlog 2026-12-12): the badge that shows
## which branch a specialised tower took. Added by
## TowerInstance.set_specialization() beside the tower's crown.
##   - A small heraldic shield in the path's colour (TowerSpecialization
##     .color_of) with a pale rim and a dark outline, and a glyph that hints
##     at the path (a long arrow for Longbow, a fat shell for Mortar, ...).
##   - When the branch is picked (animate = true) the shield pops in with an
##     overshoot and a ring of the path colour bursts out from the crown.
## Reduce Motion: no pop and no burst; the shield just appears.

const SHIELD_HALF_WIDTH: float = 9.0
const SHIELD_HEIGHT: float = 22.0
const OUTLINE_WIDTH: float = 2.0
const RIM_COLOR: Color = Color(1.0, 0.96, 0.86)
const OUTLINE_COLOR: Color = Color(0.12, 0.08, 0.04, 0.9)
const GLYPH_COLOR: Color = Color(1.0, 0.98, 0.92)
const GLYPH_WIDTH: float = 2.0
const POP_SECONDS: float = 0.32
const POP_PEAK: float = 1.35
const BURST_SECONDS: float = 0.6
const BURST_RADIUS: float = 46.0
const BURST_WIDTH: float = 4.0

## Glyph per path, drawn inside the shield in unit coords (x and y in -1..1,
## y down, scaled by GLYPH_SCALE). Each entry: "line" (polyline points),
## "ring" ([centre, radius]) or "dot" ([centre, radius]).
const GLYPH_SCALE: float = 5.5
const GLYPHS: Dictionary[StringName, Array] = {
	&"longbow": [{"line": [Vector2(0, 1.2), Vector2(0, -1.2)]},
			{"line": [Vector2(-0.6, -0.5), Vector2(0, -1.2), Vector2(0.6, -0.5)]}],
	&"volley": [{"line": [Vector2(-0.8, 1.0), Vector2(-0.8, -0.8)]}, {"line": [Vector2(0, 1.0), Vector2(0, -1.0)]},
			{"line": [Vector2(0.8, 1.0), Vector2(0.8, -0.8)]}],
	&"mortar": [{"dot": [Vector2(0, 0.1), 0.85]}],
	&"rapid_shot": [{"dot": [Vector2(-0.55, 0.0), 0.42]}, {"dot": [Vector2(0.55, 0.0), 0.42]}],
	&"arcane_focus": [{"line": [Vector2(0, -1.1), Vector2(0.75, 0), Vector2(0, 1.1), Vector2(-0.75, 0), Vector2(0, -1.1)]}],
	&"spellweaver": [{"line": [Vector2(0, -1.1), Vector2(0, 1.1)]}, {"line": [Vector2(-1.0, 0), Vector2(1.0, 0)]},
			{"line": [Vector2(-0.65, -0.65), Vector2(0.65, 0.65)]}, {"line": [Vector2(0.65, -0.65), Vector2(-0.65, 0.65)]}],
	&"earthshaker": [{"line": [Vector2(-1.0, 0.2), Vector2(-0.45, -0.5), Vector2(0, 0.5), Vector2(0.45, -0.5), Vector2(1.0, 0.2)]}],
	&"breacher": [{"line": [Vector2(-0.9, -0.9), Vector2(0.5, 0.5)]},
			{"line": [Vector2(0.1, 0.6), Vector2(0.6, 0.6), Vector2(0.6, 0.1)]},
			{"line": [Vector2(-0.2, 1.1), Vector2(1.1, -0.2)]}],
	&"wide_aura": [{"ring": [Vector2.ZERO, 1.0]}, {"ring": [Vector2.ZERO, 0.45]}],
	&"strong_aura": [{"line": [Vector2(0, -1.0), Vector2(0, 1.0)]}, {"line": [Vector2(-1.0, 0), Vector2(1.0, 0)]}],
	&"keen_edge": [{"line": [Vector2(-0.8, 1.0), Vector2(0.5, -0.9)]},
			{"line": [Vector2(0.0, -1.1), Vector2(0.9, -0.9), Vector2(0.95, 0.05)]}],
	&"twin_axes": [{"line": [Vector2(-0.8, 1.0), Vector2(0.8, -1.0)]}, {"line": [Vector2(0.8, 1.0), Vector2(-0.8, -1.0)]}],
	&"aftershock": [{"dot": [Vector2.ZERO, 0.3]}, {"ring": [Vector2.ZERO, 1.05]}, {"ring": [Vector2.ZERO, 0.65]}],
	&"heavy_head": [{"line": [Vector2(0, 1.1), Vector2(0, -0.4)]},
			{"line": [Vector2(-0.8, -0.4), Vector2(-0.8, -1.0), Vector2(0.8, -1.0), Vector2(0.8, -0.4), Vector2(-0.8, -0.4)]}],
	&"long_slide": [{"dot": [Vector2(-0.65, -0.55), 0.42]}, {"line": [Vector2(-1.0, 0.1), Vector2(1.0, 0.95)]},
			{"line": [Vector2(0.35, 1.05), Vector2(1.0, 0.95), Vector2(0.75, 0.35)]}],
	&"spiked_stone": [{"dot": [Vector2.ZERO, 0.55]}, {"line": [Vector2(0, -1.1), Vector2(0, 1.1)]},
			{"line": [Vector2(-0.95, -0.55), Vector2(0.95, 0.55)]}, {"line": [Vector2(-0.95, 0.55), Vector2(0.95, -0.55)]}],
	&"deep_hollow": [{"ring": [Vector2(0, 0.1), 1.0]}, {"dot": [Vector2(-0.38, 0.1), 0.26]}, {"dot": [Vector2(0.38, 0.1), 0.26]}],
	&"restless_dead": [{"dot": [Vector2(-0.5, 0.5), 0.42]}, {"line": [Vector2(-0.3, 0.2), Vector2(0.3, -0.2), Vector2(0.2, -0.7), Vector2(0.8, -1.1)]}],
	&"second_moth": [{"dot": [Vector2(-0.5, -0.4), 0.2]}, {"line": [Vector2(-1.05, -0.9), Vector2(-0.5, -0.4), Vector2(0.05, -0.9)]},
			{"dot": [Vector2(0.5, 0.5), 0.2]}, {"line": [Vector2(-0.05, 0.0), Vector2(0.5, 0.5), Vector2(1.05, 0.0)]}],
	&"wide_wings": [{"dot": [Vector2(0, 0.2), 0.24]}, {"line": [Vector2(0, 0.2), Vector2(-1.1, -0.7), Vector2(-0.8, 0.5), Vector2(0, 0.2)]},
			{"line": [Vector2(0, 0.2), Vector2(1.1, -0.7), Vector2(0.8, 0.5), Vector2(0, 0.2)]}],
	&"second_stomach": [{"ring": [Vector2(-0.45, -0.3), 0.55]}, {"ring": [Vector2(0.45, 0.45), 0.55]}],
	&"strong_acid": [{"line": [Vector2(0, -1.1), Vector2(-0.62, 0.2), Vector2(-0.4, 0.8), Vector2(0.4, 0.8), Vector2(0.62, 0.2), Vector2(0, -1.1)]},
			{"dot": [Vector2(0, 0.3), 0.24]}],
	&"fat_clutch": [{"dot": [Vector2(-0.55, 0.45), 0.4]}, {"dot": [Vector2(0.55, 0.45), 0.4]}, {"dot": [Vector2(0, -0.45), 0.4]}],
	&"early_hatch": [{"ring": [Vector2(0, 0.1), 0.95]}, {"line": [Vector2(-0.9, 0.0), Vector2(-0.4, -0.3), Vector2(-0.05, 0.25), Vector2(0.4, -0.25), Vector2(0.9, 0.1)]}],
	&"long_shadows": [{"dot": [Vector2(0, -0.75), 0.26]}, {"line": [Vector2(-0.95, 0.8), Vector2(0, -0.75), Vector2(0.95, 0.8)]}, {"line": [Vector2(0, -0.75), Vector2(0, 0.95)]}],
	&"deep_dusk": [{"dot": [Vector2(0, 0.1), 0.5]}, {"ring": [Vector2(0, 0.1), 1.0]}, {"line": [Vector2(-0.6, -1.1), Vector2(0.6, -1.1)]}],
	&"long_watch": [{"line": [Vector2(-0.8, -0.9), Vector2(0.8, -0.9), Vector2(0.8, 0.2), Vector2(0, 1.1), Vector2(-0.8, 0.2), Vector2(-0.8, -0.9)]},
			{"line": [Vector2(-0.4, -0.3), Vector2(0, 0.1), Vector2(0.4, -0.3)]}],
	&"iron_teeth": [{"line": [Vector2(-1.0, 0.8), Vector2(1.0, 0.8)]}, {"line": [Vector2(-0.9, 0.7), Vector2(-0.6, -0.8), Vector2(-0.3, 0.7), Vector2(0, -1.0), Vector2(0.3, 0.7), Vector2(0.6, -0.8), Vector2(0.9, 0.7)]}],
	&"swollen_caps": [{"line": [Vector2(-1.0, 0.1), Vector2(-0.7, -0.6), Vector2(0, -0.95), Vector2(0.7, -0.6), Vector2(1.0, 0.1), Vector2(-1.0, 0.1)]},
			{"line": [Vector2(0, 0.1), Vector2(0, 1.0)]}],
	&"drifting_spores": [{"dot": [Vector2(-0.6, 0.6), 0.34]}, {"dot": [Vector2(0.1, -0.1), 0.26]}, {"dot": [Vector2(0.75, -0.75), 0.2]}],
	&"white_heat": [{"dot": [Vector2.ZERO, 0.42]}, {"line": [Vector2(0, -1.1), Vector2(0, 1.1)]}, {"line": [Vector2(-1.1, 0), Vector2(1.1, 0)]},
			{"line": [Vector2(-0.7, -0.7), Vector2(0.7, 0.7)]}, {"line": [Vector2(-0.7, 0.7), Vector2(0.7, -0.7)]}],
	&"afterglow": [{"ring": [Vector2(-0.45, 0.3), 0.55]}, {"dot": [Vector2(0.6, -0.5), 0.4]}, {"line": [Vector2(-0.05, 0.0), Vector2(0.35, -0.3)]}],
	&"twin_rifts": [{"line": [Vector2(-0.5, -1.1), Vector2(-0.85, 0), Vector2(-0.5, 1.1), Vector2(-0.15, 0), Vector2(-0.5, -1.1)]},
			{"line": [Vector2(0.5, -1.1), Vector2(0.15, 0), Vector2(0.5, 1.1), Vector2(0.85, 0), Vector2(0.5, -1.1)]}],
	&"long_fall": [{"line": [Vector2(0, -1.1), Vector2(0, 0.7)]}, {"line": [Vector2(-0.5, 0.2), Vector2(0, 0.85), Vector2(0.5, 0.2)]},
			{"line": [Vector2(-0.9, 1.1), Vector2(0.9, 1.1)]}],
}

## The branch this emblem shows.
var path: StringName = &""
## Where the burst ring starts, relative to this node (the crown's middle).
var burst_origin: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _animate: bool = false


## Sets the branch and whether to play the pick flourish. Call before
## add_child(). Example: emblem.setup(&"mortar", true)
func setup(branch: StringName, animate: bool) -> void:
	path = branch
	_animate = animate and not ReduceMotion.enabled()
	_age = 0.0 if _animate else BURST_SECONDS
	scale = Vector2.ONE * (0.01 if _animate else 1.0)


## True while the pick flourish is still playing.
func is_animating() -> bool:
	return _age < BURST_SECONDS


func _process(delta: float) -> void:
	if not is_animating():
		set_process(false)
		return
	_age += delta
	scale = Vector2.ONE * pop_scale(_age)
	queue_redraw()


## Shield scale during the pop: 0 at the start, overshoots to POP_PEAK and
## settles at 1.0 by POP_SECONDS.
## Example: TowerBranchEmblem.pop_scale(0.32) == 1.0
static func pop_scale(age: float) -> float:
	var t: float = clampf(age / POP_SECONDS, 0.0, 1.0)
	if t < 0.55:
		return lerpf(0.01, POP_PEAK, ease(t / 0.55, 0.4))
	return lerpf(POP_PEAK, 1.0, ease((t - 0.55) / 0.45, 0.6))


## The shield outline: flat top, straight sides, pointed bottom.
static func shield_points() -> PackedVector2Array:
	var w: float = SHIELD_HALF_WIDTH
	var h: float = SHIELD_HEIGHT
	return PackedVector2Array([Vector2(-w, -h * 0.5), Vector2(w, -h * 0.5), Vector2(w, h * 0.1),
			Vector2(0.0, h * 0.5), Vector2(-w, h * 0.1)])


func _draw() -> void:
	var color: Color = TowerSpecialization.color_of(path)
	if is_animating():
		_draw_burst(color)
	var shield: PackedVector2Array = shield_points()
	var closed := PackedVector2Array(shield)
	closed.append(shield[0])
	draw_colored_polygon(shield, color)
	draw_polyline(closed, OUTLINE_COLOR, OUTLINE_WIDTH + 2.0, true)
	draw_polyline(closed, RIM_COLOR, OUTLINE_WIDTH * 0.6, true)
	for entry: Dictionary in GLYPHS.get(path, []):
		_draw_glyph_part(entry)


func _draw_glyph_part(entry: Dictionary) -> void:
	var offset := Vector2(0.0, -SHIELD_HEIGHT * 0.06)
	if entry.has("line"):
		var points := PackedVector2Array()
		for p: Vector2 in entry["line"]:
			points.append(p * GLYPH_SCALE + offset)
		draw_polyline(points, GLYPH_COLOR, GLYPH_WIDTH, true)
	elif entry.has("ring"):
		draw_arc(entry["ring"][0] * GLYPH_SCALE + offset, entry["ring"][1] * GLYPH_SCALE, 0.0, TAU, 20,
				GLYPH_COLOR, GLYPH_WIDTH * 0.8, true)
	elif entry.has("dot"):
		draw_circle(entry["dot"][0] * GLYPH_SCALE + offset, entry["dot"][1] * GLYPH_SCALE, GLYPH_COLOR)


## The burst ring grows from the crown and fades; drawn in this node's space,
## so it is divided by the pop scale to keep its true size.
func _draw_burst(color: Color) -> void:
	var t: float = clampf(_age / BURST_SECONDS, 0.0, 1.0)
	var s: float = maxf(scale.x, 0.01)
	var ring_color := color
	ring_color.a = 0.9 * (1.0 - t)
	var radius: float = lerpf(8.0, BURST_RADIUS, ease(t, 0.35))
	draw_set_transform(burst_origin / s, 0.0, Vector2(1.0, 0.6) / s)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, ring_color, BURST_WIDTH, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
