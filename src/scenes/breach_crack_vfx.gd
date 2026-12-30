class_name BreachCrackVfx
extends Node2D

## Tower upgrade branches, slice 3: the Breacher path's hit mark. Jagged
## cracks burst out from the hit point in the path colour around a white
## flash, then fade, so the armour-piercing branch reads on every hit (the
## silver ArmoredHitSparkVFX only shows on armoured targets). Cosmetic only;
## frees itself after DURATION. Crack shapes are rolled once in _ready().
##
## [codeblock]
## var crack := BreachCrackVfx.new()
## parent.add_child(crack)
## crack.setup(TowerSpecialization.color_of(&"breacher"))
## [/codeblock]

const DURATION: float = 0.35
const CRACK_COUNT: int = 5
const CRACK_LENGTH: float = 16.0   ## px, full length of one crack at the end of its growth
const CRACK_JOINTS: int = 3        ## bends per crack
const FLASH_RADIUS: float = 6.0

var _color: Color = Color(0.85, 0.3, 0.36)
var _elapsed: float = 0.0
var _painted: bool = false
var _cracks: Array[PackedVector2Array] = []


func _ready() -> void:
	z_index = 5
	var turn: float = randf() * TAU
	for i in CRACK_COUNT:
		var angle: float = turn + TAU * float(i) / float(CRACK_COUNT) + randf_range(-0.3, 0.3)
		var points := PackedVector2Array([Vector2.ZERO])
		var at := Vector2.ZERO
		for j in CRACK_JOINTS:
			angle += randf_range(-0.6, 0.6)
			at += Vector2.from_angle(angle) * CRACK_LENGTH / float(CRACK_JOINTS) * randf_range(0.7, 1.3)
			points.append(at)
		_cracks.append(points)


## Sets the crack colour (the Breacher path colour).
func setup(color: Color) -> void:
	_color = color
	_painted = PaintedVfx.play(self, &"Spark", Vector2.ZERO, CRACK_LENGTH * 1.5, color.lightened(0.25)) != null


## Number of crack lines drawn (for tests).
func get_crack_count() -> int:
	return _cracks.size()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_elapsed / DURATION, 0.0, 1.0)
	var grow: float = minf(t * 3.0, 1.0)
	var alpha: float = 1.0 - t * t
	if not _painted:
		draw_circle(Vector2.ZERO, FLASH_RADIUS * (1.0 - t), Color(1.0, 1.0, 1.0, alpha))
	for crack in _cracks:
		var scaled := PackedVector2Array()
		for p in crack:
			scaled.append(p * grow)
		draw_polyline(scaled, Color(0.12, 0.08, 0.08, alpha * 0.8), 3.5)
		draw_polyline(scaled, Color(_color.lightened(0.25), alpha), 2.0)
