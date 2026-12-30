class_name PaintedVfx
extends RefCounted

## Plays the painted Effekseer effects in assets/vfx/effekseer/ (recipes in
## tools/asset-pipeline/effekseer/). Every effect is drawn one unit in radius and
## plays once, then frees itself.
##
## play() returns null when the effect can't or shouldn't show: Reduce Motion is
## on, the game runs headless, or MAX_LIVE effects are already playing. Callers
## then draw their own simpler look, so the event is always visible.
## Example: var painted: bool = PaintedVfx.play(self, &"Fire_Impact", Vector2.ZERO, 30.0) != null

const PATH: String = "res://assets/vfx/effekseer/VFX_%s.efkefc"
## Above this many at once a big wave would only stack smoke on smoke.
const MAX_LIVE: int = 40
## Elements (tower and hero-skill names) with a look of their own.
const ELEMENT_EFFECTS: Dictionary[String, StringName] = {
	"fire": &"Fire_Impact", "frost": &"Frost_Impact", "ice": &"Frost_Impact",
	"poison": &"Poison_Impact", "lightning": &"Lightning_Impact",
}

## Area bursts are painted at most this wide and a little see-through, so a big
## blast never hides the lane. The ring drawn with them shows the exact reach.
const AREA_SHARE: float = 0.75
const AREA_MAX_PX: float = 76.0
const AREA_TINT: Color = Color(1.0, 1.0, 1.0, 0.8)

static var _live: int = 0


## Plays effect `id` as a child of `parent` at `at` (local), reaching `radius` px.
## tint colours the near-white effects (Magic_Impact, Slash, Spark, Death_Puff,
## Blessing, Shout, Ultimate). angle turns Slash (which bulges up) and
## Muzzle_Blast (which fires right).
static func play(parent: Node, id: StringName, at: Vector2, radius: float, tint: Color = Color.WHITE,
		angle: float = 0.0, z: int = 0) -> EffekseerEmitter2D:
	if parent == null or radius <= 0.0 or _live >= MAX_LIVE or ReduceMotion.enabled() \
			or DisplayServer.get_name() == "headless":
		return null
	var effect: EffekseerEffect = load(PATH % id) as EffekseerEffect
	if effect == null:
		return null
	var emitter := EffekseerEmitter2D.new()
	emitter.effect = effect
	emitter.autofree = true
	emitter.color = tint
	emitter.position = at
	emitter.scale = Vector2.ONE * radius
	emitter.rotation = angle
	emitter.z_index = z
	_live += 1
	emitter.tree_exited.connect(func() -> void: _live -= 1, CONNECT_ONE_SHOT)
	parent.add_child(emitter)
	emitter.play()
	return emitter


## The painted radius for a tower's or reaction's area burst of `reach` px.
## Example: PaintedVfx.area_radius(256.0) -> 76.0
static func area_radius(reach: float) -> float:
	return minf(reach * AREA_SHARE, AREA_MAX_PX)


## Plays the impact of `element`; one without a look of its own (arcane) gets the
## magic swirl in `color`.
static func play_element(parent: Node, element: String, at: Vector2, radius: float, color: Color,
		z: int = 0) -> EffekseerEmitter2D:
	if ELEMENT_EFFECTS.has(element):
		return play(parent, ELEMENT_EFFECTS[element], at, radius, Color(1.0, 1.0, 1.0, color.a), 0.0, z)
	return play(parent, &"Magic_Impact", at, radius, color, 0.0, z)
