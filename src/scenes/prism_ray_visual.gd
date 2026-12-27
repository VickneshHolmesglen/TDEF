class_name PrismRayVisual
extends Node2D

## The ray of a Prism Horn (boss-blueprints spec 2026-12-28): thin and blue on a
## fresh monster, broad and white once it is hot, with splinters of colour thrown
## off where it burns. The horn's crystals light up one by one with it. It only
## reads its PrismRay, which TowerSystem keeps, and stays as long as the tower.
## MissionScene places it at the root's origin.
## Reduce Motion: the ray doesn't flicker and throws no splinters.
## Example: fx.setup(ray, horn_tip, _monster_foot_on_screen, tower_vis.get_model_3d())

const EDGE: Color = Color(0.5, 0.36, 0.95)
const COLD: Color = Color(0.42, 0.86, 0.96)
const HOT: Color = Color(1.0, 0.98, 0.9)
## The colours the light breaks into at the monster.
const SPLINTERS: Array[Color] = [Color(1.0, 0.45, 0.42), Color(1.0, 0.85, 0.4), Color(0.5, 1.0, 0.6),
		Color(0.4, 0.85, 1.0), Color(0.72, 0.5, 1.0)]
const THIN_PX: float = 2.5
const BROAD_PX: float = 8.0
const BODY_PX: float = 20.0  ## how far over its feet a monster is hit
const FADE_SECONDS: float = 0.18
const GLOW_PARTS: int = 6    ## Glow0..Glow5 in weapon_prismhorn.gltf

var _ray: PrismRay = null
var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
## (entity id) -> Vector2, where its feet are on screen; Vector2.INF when gone.
var _foot_source: Callable
var _model: TowerModel3D = null
var _age: float = 0.0
var _shown: float = 0.0
var _lit_parts: int = -1
var _still: bool = false


## `from`: the tip of the horn on screen.
func setup(ray: PrismRay, from: Vector2, foot_source: Callable, model: TowerModel3D = null) -> void:
	_ray = ray
	_from = from
	_foot_source = foot_source
	_model = model
	_still = ReduceMotion.enabled()
	z_index = 4
	_light_crystals()


## How many of the horn's crystals glow at this heat.
func lit_parts() -> int:
	return ceili(_ray.glow() * GLOW_PARTS)


## How wide the ray is now, in px.
func width() -> float:
	return lerpf(THIN_PX, BROAD_PX, _ray.glow())


func _process(delta: float) -> void:
	if _ray == null or _ray.gone:
		queue_free()
		return
	_age += delta
	var foot: Vector2 = _foot_source.call(_ray.target_id) if _ray.target_id != -1 else Vector2.INF
	if foot != Vector2.INF:
		_to = foot - Vector2(0.0, BODY_PX)
		_shown = 1.0
	else:
		_shown = maxf(0.0, _shown - delta / FADE_SECONDS)
	_light_crystals()
	queue_redraw()


func _light_crystals() -> void:
	if lit_parts() == _lit_parts or not is_instance_valid(_model):
		return
	_lit_parts = lit_parts()
	_model.show_parts("Glow", _lit_parts)


func _draw() -> void:
	if _shown <= 0.0:
		return
	var glow: float = _ray.glow()
	var wide: float = width() * _shown * (1.0 if _still else 1.0 + 0.12 * sin(_age * 38.0))
	var core: Color = COLD.lerp(HOT, glow)
	draw_line(_from, _to, Color(EDGE, 0.22 * _shown), wide * 3.2, true)
	draw_line(_from, _to, Color(COLD, 0.55 * _shown), wide * 1.7, true)
	draw_line(_from, _to, Color(core, _shown), wide, true)
	draw_circle(_from, wide * 1.5, Color(core, 0.8 * _shown))
	draw_circle(_to, wide * 2.4 + 3.0, Color(COLD, 0.35 * _shown))
	draw_circle(_to, wide * 1.2 + 1.5, Color(core, 0.95 * _shown))
	if _still:
		return
	var back: float = (_from - _to).angle()
	for i: int in SPLINTERS.size():
		var life: float = fposmod(_age * 3.4 + i * 0.37, 1.0)
		var way: Vector2 = Vector2.from_angle(back + (i - 2) * 0.62 + 0.25 * sin(_age * 5.0 + i))
		var out: float = (10.0 + 24.0 * glow) * life + 5.0
		draw_line(_to + way * out, _to + way * (out + 6.0 + 7.0 * glow), Color(SPLINTERS[i], (1.0 - life) * _shown), 2.0 + 1.5 * glow, true)
