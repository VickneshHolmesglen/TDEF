class_name AchievementMedal
extends Control

## A drawn medal (achievements spec 2026-12-26): a ribbon, a scalloped disc in
## bronze, silver or gold, and the achievement's picture. Dull grey while none
## is won.
##
## Example:
##   var medal := AchievementMedal.new()
##   medal.setup(load(achievement.icon_path), GAchievements.get_medals(achievement))

const DISC_SIZE: Vector2 = Vector2(76, 84)
const SCALLOPS: int = 16
const BLANK: Color = Color(0.56, 0.53, 0.5)
## Bronze, silver, gold.
const METALS: Array[Color] = [Color(0.8, 0.5, 0.28), Color(0.78, 0.82, 0.88), Color(1.0, 0.78, 0.25)]
const RIBBON: Color = Color(0.62, 0.15, 0.17)
const STRIKE_SECONDS: float = 0.4

var _picture: TextureRect = null
var _medals: int = 0
var _zoom: float = 1.0


## `medals` is how many are won, 0 to 3; the disc shows the best. `zoom` scales
## the whole medal.
func setup(picture: Texture2D, medals: int, zoom: float = 1.0) -> void:
	_medals = medals
	_zoom = zoom
	custom_minimum_size = DISC_SIZE * zoom
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = TownPanel._icon(picture, 40.0 * zoom)
	add_child(_picture)
	_picture.size = Vector2.ONE * 40.0 * zoom
	_picture.position = _centre() * zoom - _picture.size * 0.5
	if medals == 0:
		_picture.modulate = Color(0.25, 0.22, 0.22, 0.55)
	queue_redraw()


## The colour of a medal count: grey for none.
static func metal(medals: int) -> Color:
	return METALS[medals - 1] if medals > 0 else BLANK


## Drops the medal into place when it is collected.
func strike(delay: float) -> void:
	if ReduceMotion.enabled():
		return
	pivot_offset = _centre() * _zoom
	scale = Vector2.ONE * 1.5
	modulate.a = 0.0
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2.ONE, STRIKE_SECONDS).set_delay(delay).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, STRIKE_SECONDS * 0.3).set_delay(delay)


func _centre() -> Vector2:
	return Vector2(DISC_SIZE.x * 0.5, 36.0)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _zoom)
	var centre: Vector2 = _centre()
	var color: Color = metal(_medals)
	var dark: Color = color.darkened(0.45)
	if _medals > 0:
		for side: float in [-1.0, 1.0]:
			var tail := PackedVector2Array([centre + Vector2(side * 4.0, 14.0), centre + Vector2(side * 24.0, 20.0),
					centre + Vector2(side * 28.0, 47.0), centre + Vector2(side * 18.0, 40.0), centre + Vector2(side * 10.0, 47.0)])
			draw_colored_polygon(tail, RIBBON.darkened(0.12 if side > 0.0 else 0.0))
	draw_circle(centre + Vector2(1.5, 2.5), 34.0, Color(0, 0, 0, 0.25))
	for i: int in SCALLOPS:
		draw_circle(centre + Vector2.from_angle(TAU * i / SCALLOPS) * 29.5, 6.5, dark)
	for i: int in SCALLOPS:
		draw_circle(centre + Vector2.from_angle(TAU * i / SCALLOPS) * 29.0, 5.0, color)
	draw_circle(centre, 30.0, color)
	draw_circle(centre, 25.5, dark)
	draw_circle(centre, 24.0, color.lerp(Color(0.2, 0.16, 0.2), 0.62))
	draw_arc(centre, 28.0, PI * 1.05, PI * 1.6, 14, Color(1, 1, 1, 0.55), 2.0, true)
