class_name ColorGrade
extends RefCounted

## Colour grading of a map (ADR-0046) as a 3D lookup table for
## Environment.adjustment_color_correction: shadows and highlights each lean toward a
## tint, and vibrance lifts dull colours more than strong ones.
##
## Example:
##   env.adjustment_color_correction = ColorGrade.lut(Color(0.9, 0.96, 1.1), Color(1.05, 1.0, 0.92), 0.2)

const SIZE: int = 17

static var _cache: Dictionary[String, ImageTexture3D] = {}


## Graded colour of `c` (sRGB). White tints and zero vibrance change nothing.
static func grade(c: Color, shadows: Color, highlights: Color, vibrance: float) -> Color:
	var light: float = c.get_luminance()
	var dark_share: float = (1.0 - light) * (1.0 - light)
	var bright_share: float = light * light
	var r: float = c.r * lerpf(1.0, shadows.r, dark_share) * lerpf(1.0, highlights.r, bright_share)
	var g: float = c.g * lerpf(1.0, shadows.g, dark_share) * lerpf(1.0, highlights.g, bright_share)
	var b: float = c.b * lerpf(1.0, shadows.b, dark_share) * lerpf(1.0, highlights.b, bright_share)
	var grey: float = r * 0.2126 + g * 0.7152 + b * 0.0722
	var strength: float = maxf(r, maxf(g, b)) - minf(r, minf(g, b))
	var lift: float = 1.0 + vibrance * (1.0 - clampf(strength, 0.0, 1.0))
	return Color(clampf(grey + (r - grey) * lift, 0.0, 1.0), clampf(grey + (g - grey) * lift, 0.0, 1.0),
			clampf(grey + (b - grey) * lift, 0.0, 1.0))


static func lut(shadows: Color, highlights: Color, vibrance: float) -> ImageTexture3D:
	var key := "%s|%s|%.3f" % [shadows, highlights, vibrance]
	if _cache.has(key):
		return _cache[key]
	var slices: Array[Image] = []
	var last: float = SIZE - 1.0
	for b: int in SIZE:
		var slice := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for g: int in SIZE:
			for r: int in SIZE:
				slice.set_pixel(r, g, grade(Color(r / last, g / last, b / last), shadows, highlights, vibrance))
		slices.append(slice)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, SIZE, SIZE, SIZE, false, slices)
	_cache[key] = tex
	return tex
