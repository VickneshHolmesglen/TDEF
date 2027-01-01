class_name TrapPicture
extends RefCounted

## The small drawn picture of a path trap on its build tile (see BuildTileMarks).


## Adds the picture for a trap's `effect`, centred on `middle`, to `batch`.
## Example: TrapPicture.add_to(batch, "tar", button.size * 0.5, Color.WHITE)
static func add_to(batch: ShapeBatch, effect: String, middle: Vector2, tint: Color) -> void:
	var c: Vector2 = middle + Vector2(0.0, 6.0)
	if effect == "tar":
		var pool := PackedVector2Array()
		for k: int in 18:
			var a: float = TAU * float(k) / 18.0
			pool.append(c + Vector2(cos(a) * 18.0, sin(a) * 9.0) * (1.0 + 0.07 * sin(float(k) * 2.3)))
		batch.polygon(pool, PathTrapVisual.COLOR_TAR_RIM * tint)
		var inner := PackedVector2Array()
		for p: Vector2 in pool:
			inner.append(c + (p - c) * 0.82)
		batch.polygon(inner, PathTrapVisual.COLOR_TAR * tint)
		batch.polyline(pool, PathTrapVisual.COLOR_OUTLINE * tint, 1.5, true)
		batch.arc(c + Vector2(4.0, -3.0), Vector2(5.0, 5.0), PI, TAU, 8, PathTrapVisual.COLOR_TAR_SHEEN * tint, 1.5)
		batch.line(c + Vector2(-11.0, -1.0), c + Vector2(-4.0, -3.0), PathTrapVisual.COLOR_TAR_SHEEN * tint, 1.5)
		return
	if effect == "barricade":
		# Four sharpened stakes on a cross beam.
		for k: int in 4:
			var base: Vector2 = c + Vector2(-15.0 + 10.0 * float(k), 8.0)
			var h: float = 26.0 - float(k % 2) * 4.0
			var stake := PackedVector2Array([base + Vector2(-3.5, 0.0), base + Vector2(-3.5, -h + 6.0),
					base + Vector2(0.0, -h), base + Vector2(3.5, -h + 6.0), base + Vector2(3.5, 0.0)])
			batch.polygon(stake, (PathTrapVisual.COLOR_WOOD_LIGHT if k % 2 == 0 else PathTrapVisual.COLOR_WOOD) * tint)
			batch.polyline(stake, PathTrapVisual.COLOR_OUTLINE * tint, 1.2, true)
		batch.line(c + Vector2(-19.0, -4.0), c + Vector2(19.0, -4.0), PathTrapVisual.COLOR_OUTLINE * tint, 5.0)
		batch.line(c + Vector2(-19.0, -4.0), c + Vector2(19.0, -4.0), PathTrapVisual.COLOR_ROPE * tint, 2.5)
		return
	if effect == "snare":
		batch.line(c + Vector2(-20.0, 0.0), c + Vector2(20.0, 0.0), PathTrapVisual.COLOR_OUTLINE * tint, 4.0)
		batch.line(c + Vector2(-20.0, 0.0), c + Vector2(20.0, 0.0), PathTrapVisual.COLOR_IRON * tint, 2.0)
		for side: float in [-1.0, 1.0]:
			var pts := PackedVector2Array()
			for k: int in 13:
				var a: float = PI * float(k) / 12.0
				var p: Vector2 = c + Vector2(-cos(a) * 15.0, side * sin(a) * 8.0)
				pts.append(p)
				if k % 2 == 1:
					batch.line(p, p + (c - p).normalized() * 3.5, PathTrapVisual.COLOR_STEEL * tint, 1.5)
			batch.polyline(pts, PathTrapVisual.COLOR_OUTLINE * tint, 3.5)
			batch.polyline(pts, PathTrapVisual.COLOR_STEEL * tint, 2.0)
		return
	var plate := PackedVector2Array([c + Vector2(-15, -5), c + Vector2(15, -5), c + Vector2(17, 5), c + Vector2(-17, 5)])
	batch.polygon(plate, PathTrapVisual.COLOR_WOOD * tint)
	batch.polyline(plate, PathTrapVisual.COLOR_OUTLINE * tint, 1.5, true)
	for x: float in [-9.0, 0.0, 9.0]:
		var base: Vector2 = c + Vector2(x, 0.0)
		var tip: Vector2 = base + Vector2(0.0, -16.0)
		batch.polygon(PackedVector2Array([base + Vector2(-3.5, 0), tip, base]), PathTrapVisual.COLOR_STEEL * tint)
		batch.polygon(PackedVector2Array([base, tip, base + Vector2(3.5, 0)]), PathTrapVisual.COLOR_STEEL_DARK * tint)
		batch.polyline(PackedVector2Array([base + Vector2(-3.5, 0), tip, base + Vector2(3.5, 0)]), PathTrapVisual.COLOR_OUTLINE * tint, 1.0)
