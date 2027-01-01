class_name MainMenuAmbience
extends Node

## Ambient life for the Main Menu (2026-10-25 AAA UI pass). The painted backdrop
## used to be a still image under still buttons; this adds:
##   * the painting breathes: it swells and settles about its centre
##     (menu_breath.gdshader)
##   * round, glowing fireflies drifting up through the valley
##   * an entrance: the title settles in from above, then the buttons fade and
##     slide in one after another
##
## Pure presentation: touches only modulate/position of the title and buttons, gives
## the backdrop a material and adds one particle emitter under the backdrop (so the fireflies
## draw above the painting and below the title and buttons). Honors
## ReduceMotion: with reduced motion on, nothing moves and no particles spawn.
##
## Usage (from MainMenu._ready()):
##   var ambience := MainMenuAmbience.new()
##   add_child(ambience)
##   ambience.setup($Background, $TitleLabel, $Buttons)

const BREATH_SHADER: Shader = preload("res://src/shaders/menu_breath.gdshader")
## One breath in and out (seconds), and how far the painting swells at its fullest.
const BREATH_SECONDS: float = 7.5
const BREATH_SWELL: float = 0.028
const TITLE_DROP_PX: float = 18.0
const TITLE_IN_SECONDS: float = 0.7
const BUTTON_SLIDE_PX: float = 36.0
const BUTTON_IN_SECONDS: float = 0.35
const BUTTON_STAGGER_SECONDS: float = 0.07
const FIREFLY_COLOR: Color = Color(1.0, 0.9, 0.5, 1.0)
## Firefly glow texture size (px); a fly is drawn at 0.35 to 0.9 of it.
const FIREFLY_TEXTURE_PX: int = 64


## Starts everything. Safe to call once; does nothing under ReduceMotion.
func setup(backdrop: Control, title: Control, buttons: Container) -> void:
	if ReduceMotion.enabled():
		return
	_start_breathing(backdrop)
	_add_fireflies(backdrop)
	_play_entrance(title, buttons)


## After the player flips Reduce Motion: stops or starts the backdrop's life.
func refresh_motion(backdrop: Control) -> void:
	var flies: Node = backdrop.get_node_or_null(^"Fireflies")
	if ReduceMotion.enabled():
		backdrop.material = null
		if flies != null:
			backdrop.remove_child(flies)
			flies.queue_free()
	elif flies == null:
		_start_breathing(backdrop)
		_add_fireflies(backdrop)


## In a shader, not on the node: Controls snap to whole pixels, which made the old
## slow drift move in visible steps.
func _start_breathing(backdrop: Control) -> void:
	var breath := ShaderMaterial.new()
	breath.shader = BREATH_SHADER
	breath.set_shader_parameter(&"breath_seconds", BREATH_SECONDS)
	breath.set_shader_parameter(&"swell", BREATH_SWELL)
	backdrop.material = breath
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _add_fireflies(backdrop: Control) -> void:
	var area: Vector2 = backdrop.get_viewport_rect().size
	var flies := CPUParticles2D.new()
	flies.name = "Fireflies"
	flies.amount = 34
	flies.lifetime = 7.0
	flies.preprocess = 7.0  # already in the air on the first frame
	flies.position = Vector2(area.x * 0.62, area.y * 0.72)
	flies.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	flies.emission_rect_extents = Vector2(area.x * 0.4, area.y * 0.22)
	flies.direction = Vector2(0.2, -1.0)
	flies.spread = 35.0
	flies.gravity = Vector2(0.0, -4.0)
	flies.initial_velocity_min = 6.0
	flies.initial_velocity_max = 18.0
	flies.texture = _glow_texture()
	flies.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	flies.scale_amount_min = 0.35
	flies.scale_amount_max = 0.9
	flies.color_ramp = _twinkle()
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flies.material = glow
	backdrop.add_child(flies)


## A round light: a small bright core in a wide soft halo.
static func _glow_texture() -> GradientTexture2D:
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.12, 0.24, 0.55, 1.0])
	falloff.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = falloff
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = FIREFLY_TEXTURE_PX
	tex.height = FIREFLY_TEXTURE_PX
	return tex


## A fly's light over its life: fades in, dims and brightens again, fades out.
static func _twinkle() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.42, 0.65, 1.0])
	g.colors = PackedColorArray([Color(FIREFLY_COLOR, 0.0), FIREFLY_COLOR, Color(FIREFLY_COLOR, 0.35), FIREFLY_COLOR, Color(FIREFLY_COLOR, 0.0)])
	return g


func _play_entrance(title: Control, buttons: Container) -> void:
	var title_rest: float = title.position.y
	title.modulate.a = 0.0
	title.position.y = title_rest - TITLE_DROP_PX
	var title_in: Tween = title.create_tween().set_parallel(true)
	title_in.tween_property(title, "modulate:a", 1.0, TITLE_IN_SECONDS)
	title_in.tween_property(title, "position:y", title_rest, TITLE_IN_SECONDS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# Only buttons visible now take part; a hidden one (Continue with no save)
	# must not be left at alpha 0 in case it is shown later.
	var entering: Array[Control] = []
	for child: Node in buttons.get_children():
		if child is Control and (child as Control).visible:
			entering.append(child as Control)
			(child as Control).modulate.a = 0.0
	# Wait one frame so the container has laid its children out before their
	# positions are read as the slide-in rest points.
	await get_tree().process_frame
	var delay: float = TITLE_IN_SECONDS * 0.4
	for button: Control in entering:
		if not is_instance_valid(button):
			continue
		var rest_x: float = button.position.x
		button.position.x = rest_x - BUTTON_SLIDE_PX
		var slide: Tween = button.create_tween().set_parallel(true)
		slide.tween_property(button, "modulate:a", 1.0, BUTTON_IN_SECONDS).set_delay(delay)
		slide.tween_property(button, "position:x", rest_x, BUTTON_IN_SECONDS).set_delay(delay) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		delay += BUTTON_STAGGER_SECONDS
