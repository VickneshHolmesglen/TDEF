class_name TownBuildingView
extends Button

## One Sanctuary town building in the OVERVIEW diorama (sanctuary town
## buildings spec, 2026-10-07, §4). This button is the building's hit area, name and
## badge; its current tier stands behind it as a 3D model in the town's scenery
## (show_in, ADR-0047). Without a model it shows the tier's flat art, and without
## that draws a clearly-
## placeholder block whose height grows with the tier, a roof band, its name
## and 5 tier pips, so growth already reads before Codex art lands. Focusable
## (keyboard/gamepad) as well as clickable; the Diorama owns what a press does.
##
## Example:
##   var view := TownBuildingView.new()
##   view.setup(load("res://assets/data/sanctuary_buildings/armoury.tres"))
##   view.set_progress(0.45)  # tier 3

const ROOF_COLOR_DARKEN: float = 0.35
const PIP_RADIUS: float = 3.5
const PIP_GAP: float = 10.0
const MIN_HEIGHT_FRACTION: float = 0.55  ## tier 1 block height; tier 5 fills the footprint
const POP_SCALE: float = 1.12
const POP_SECONDS: float = 0.18
## Bounce when pressed: a squash into the ground, then a small stretch.
const PRESS_SQUASH: Vector2 = Vector2(1.07, 0.9)
const PRESS_STRETCH: Vector2 = Vector2(0.97, 1.05)
const PRESS_SECONDS: float = 0.34
## The placeholder block's round shadow (ADR-0042).
const SHADOW_WIDTH_FRACTION: float = 0.8
const SHADOW_DARKNESS: float = 0.8
## The gold badge over the roof (set_waiting).
const BADGE_RADIUS: float = 13.0
const BADGE_BOB_PX: float = 4.0
const BADGE_BOB_SECONDS: float = 0.7

const MODEL_SHADER: Shader = preload("res://src/shaders/town_building.gdshader")
## The town camera's pitch the models are fitted to (CAMERA_PITCH in town_buildings.py).
const MODEL_PITCH_DEG: float = 50.0

var building: SanctuaryBuildingResource = null
var tier: int = 1
var score: float = 0.0

## The current tier's 3D model (ADR-0047), or null for a building of flat art.
var _mesh: Mesh = null
## Shows _mesh in the town's scenery; null until show_in().
var _model: MeshInstance3D = null
var _art: TextureRect = null
var _ground: BuildingGround = null
var _name_label: Label = null
var _reaction: TownBuildingReaction = null
var _pop_tween: Tween = null
## Holds the bobbing badge over the roof; null until something waits.
var _badge_mount: Control = null
var _badge: Label = null
## Visible (non-transparent) part of the current tier art, in local coords.
## Tier art shares one padded canvas per building so tiers keep their relative
## size; low tiers leave most of the footprint empty, so hover, clicks and
## the name follow this rect instead of the whole footprint.
var _art_rect: Rect2 = Rect2()


func setup(res: SanctuaryBuildingResource) -> void:
	building = res
	name = "Building_%s" % res.building_id
	flat = true
	focus_mode = Control.FOCUS_ALL
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())  # _draw() owns the focus highlight
	# Own scale pop on tier-up; keep the global hover/press scaling off it.
	set_meta(ButtonFeedbackBinder.META_KEY, ButtonFeedbackBinder.KIND_NONE)
	# Every building has a sound of its own (sanctuary_building_pressed).
	set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)
	size = res.footprint
	custom_minimum_size = res.footprint
	position = res.position - Vector2(res.footprint.x * 0.5, res.footprint.y)
	pivot_offset = Vector2(res.footprint.x * 0.5, res.footprint.y)  # pops grow from the ground up
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_art = TextureRect.new()
	_art.name = "Art"
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_ground = BuildingGround.new()
	add_child(_ground)
	_name_label = Label.new()
	_name_label.name = "NameLabel"
	_name_label.text = tr(res.name_key)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	_name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_name_label.add_theme_constant_override("outline_size", 4)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_label)
	_reaction = TownBuildingReaction.new()
	add_child(_reaction)
	_apply_tier_visual()


## Stands the 3D model in the town's scenery. Call after each rebuild of it.
func show_in(scenery: Hd2dScenery) -> void:
	if _model == null:
		_model = MeshInstance3D.new()
		_model.name = "TownBuilding_%s" % building.building_id
		_model.layers = Hd2dScenery.RENDER_LAYER
		var paint := ShaderMaterial.new()
		paint.shader = MODEL_SHADER
		_model.material_override = paint
		scenery.get_dynamic_root().add_child(_model)
	_model.position = scenery.to_world(building.position, scenery.ground_height(building.position))
	_wear_mesh()


## Puts the tier's mesh on the model, with the light its windows and fires throw.
func _wear_mesh() -> void:
	_model.mesh = _mesh
	if _mesh != null:
		BuildingGlow.of(_mesh).apply_to(_model.material_override as ShaderMaterial)


## The building's model in the scenery, or null (for tests and live checks).
func get_model() -> MeshInstance3D:
	return _model


## Lights the 3D model's windows and roofs for a time of day.
func set_daylight(time: TownTimeResource) -> void:
	if _model != null:
		var paint := _model.material_override as ShaderMaterial
		paint.set_shader_parameter(&"glow_energy", time.window_glow)
		paint.set_shader_parameter(&"sky_color", time.sky_color)
		paint.set_shader_parameter(&"dark", time.lamps)


## The model shares the button's pops and squashes.
func _process(_delta: float) -> void:
	if _model != null:
		_model.scale = Vector3(scale.x, scale.y, scale.x)


## Updates the score and tier (tier_for). Returns true when the tier rose.
func set_progress(new_score: float) -> bool:
	score = clampf(new_score, 0.0, 1.0)
	var new_tier: int = SanctuaryProgress.tier_for(score)
	var rose: bool = new_tier > tier
	tier = new_tier
	_apply_tier_visual()
	return rose


## Shows a gold badge over the roof with how many things wait inside to be
## collected; no badge for none.
func set_waiting(count: int) -> void:
	if _badge == null:
		if count <= 0:
			return
		_build_badge()
	_badge.visible = count > 0
	_badge.text = str(count)
	_place_badge()


## The badge's number, 0 while it is hidden.
func get_waiting() -> int:
	return int(_badge.text) if _badge != null and _badge.visible else 0


func _build_badge() -> void:
	_badge_mount = Control.new()
	_badge_mount.name = "BadgeMount"
	_badge_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge_mount)
	_badge = Label.new()
	_badge.name = "Badge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.size = Vector2.ONE * BADGE_RADIUS * 2.0
	_badge.position = -_badge.size * 0.5
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.add_theme_font_size_override("font_size", 15)
	_badge.add_theme_color_override("font_color", Color(0.22, 0.13, 0.05))
	var coin := StyleBoxFlat.new()
	coin.bg_color = Color(1.0, 0.8, 0.32)
	coin.border_color = Color(0.45, 0.27, 0.1)
	coin.set_border_width_all(2)
	coin.set_corner_radius_all(int(BADGE_RADIUS))
	_badge.add_theme_stylebox_override("normal", coin)
	_badge_mount.add_child(_badge)
	if not ReduceMotion.enabled():
		var bob: Tween = _badge.create_tween().set_loops()
		bob.tween_property(_badge, "position:y", _badge.position.y - BADGE_BOB_PX, BADGE_BOB_SECONDS).set_trans(Tween.TRANS_SINE)
		bob.tween_property(_badge, "position:y", _badge.position.y, BADGE_BOB_SECONDS).set_trans(Tween.TRANS_SINE)


func _place_badge() -> void:
	if _badge_mount != null:
		var body: Rect2 = _body_rect()
		_badge_mount.position = Vector2(body.get_center().x, body.position.y - BADGE_RADIUS * 1.4)


## True when the current tier shows real art rather than the placeholder.
func has_tier_art() -> bool:
	return building != null and (_mesh != null or building.has_tier_texture(tier))


## Height of the placeholder block for the current tier, in pixels.
func placeholder_height() -> float:
	var t: float = float(tier - 1) / float(SanctuaryProgress.TIER_COUNT - 1)
	return size.y * lerpf(MIN_HEIGHT_FRACTION, 1.0, t)


## Small scale pop (skipped under reduce-motion).
func play_tier_up() -> void:
	if ReduceMotion.enabled():
		return
	_restart_pop_tween()
	_pop_tween.tween_property(self, "scale", Vector2.ONE * POP_SCALE, POP_SECONDS * 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(self, "scale", Vector2.ONE, POP_SECONDS * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reaction.play(building.building_id, _body_rect())


## The answer to a press: a squashy bounce and the building's own little show
## (skipped under reduce-motion).
func play_reaction() -> void:
	if ReduceMotion.enabled():
		return
	_restart_pop_tween()
	_pop_tween.tween_property(self, "scale", PRESS_SQUASH, PRESS_SECONDS * 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(self, "scale", PRESS_STRETCH, PRESS_SECONDS * 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pop_tween.tween_property(self, "scale", Vector2.ONE, PRESS_SECONDS * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reaction.play(building.building_id, _body_rect())


## Ends a reaction at once (the town went out of sight).
func stop_reaction() -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	scale = Vector2.ONE
	_reaction.stop()


## True while the building's show runs.
func is_reacting() -> bool:
	return _reaction.is_playing()


func _restart_pop_tween() -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	scale = Vector2.ONE
	_pop_tween = create_tween()


func _apply_tier_visual() -> void:
	if building == null:
		return
	_mesh = building.get_tier_mesh(tier)
	if _model != null:
		_wear_mesh()
	_art.texture = building.get_tier_texture(tier) if _mesh == null else null
	_art.visible = _art.texture != null
	if _mesh != null:
		_art_rect = _model_rect(_mesh)
	else:
		_art_rect = _visible_art_rect() if has_tier_art() else Rect2()
	_ground.set_art(_art.texture, _art_fit())
	_name_label.size = Vector2(size.x, 18.0)
	if has_tier_art():
		# Under the base: real art has no flat roof band to sit on.
		_name_label.position = Vector2(0.0, size.y + 2.0)
	else:
		# Just under the placeholder's top so it never floats in empty air.
		_name_label.position = Vector2(0.0, size.y - placeholder_height() + 4.0)
	_place_badge()
	queue_redraw()


## Where the art's opaque pixels land once aspect-fit into the footprint
## (mirrors TextureRect STRETCH_KEEP_ASPECT_CENTERED). Runs on tier change only.
func _visible_art_rect() -> Rect2:
	var tex: Texture2D = _art.texture
	var image: Image = tex.get_image()
	if image == null:
		return Rect2(Vector2.ZERO, size)
	if image.is_compressed():
		image.decompress()
	var fit: Rect2 = _art_fit()
	var px: Vector2 = fit.size / Vector2(tex.get_size())
	var used := Rect2(image.get_used_rect())
	return Rect2(fit.position + used.position * px, used.size * px)


## What `mesh` covers on screen, local px: its origin stands on the middle of the
## footprint's bottom edge and the town camera looks down on it.
func _model_rect(mesh: Mesh) -> Rect2:
	var pitch: float = deg_to_rad(MODEL_PITCH_DEG)
	var low := Vector2.INF
	var high := -Vector2.INF
	for surface: int in mesh.get_surface_count():
		for v: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var p := Vector2(v.x, v.z * sin(pitch) - v.y * cos(pitch))
			low = low.min(p)
			high = high.max(p)
	return Rect2(low + Vector2(size.x * 0.5, size.y), high - low)


## The whole art canvas as the TextureRect draws it, local px.
func _art_fit() -> Rect2:
	if _art.texture == null:
		return Rect2()
	var tex_size := Vector2(_art.texture.get_size())
	var drawn: Vector2 = tex_size * minf(size.x / tex_size.x, size.y / tex_size.y)
	return Rect2((size - drawn) * 0.5, drawn)


## What this view covers on screen, in its parent's space: the visible tier
## art (or the placeholder block) plus the name label's text. The town hero
## (TownHeroWalker) keeps its figure out of these so the 2D art never cuts it.
func occupied_rect() -> Rect2:
	var body: Rect2 = _body_rect()
	var text_w: float = minf(size.x, _name_label.get_minimum_size().x)
	var label := Rect2(_name_label.position + Vector2((size.x - text_w) * 0.5, 0.0), Vector2(text_w, _name_label.size.y))
	return Rect2(position + body.position, body.size).merge(Rect2(position + label.position, label.size))


## The visible tier art, or the placeholder block, in local px.
func _body_rect() -> Rect2:
	if has_tier_art():
		return _art_rect
	var h: float = placeholder_height()
	return Rect2(Vector2(0.0, size.y - h), Vector2(size.x, h))


func _has_point(point: Vector2) -> bool:
	if has_tier_art():
		return _art_rect.has_point(point)
	return Rect2(Vector2.ZERO, size).has_point(point)


func _draw() -> void:
	if building == null:
		return
	var focus_highlight: bool = has_focus() or is_hovered()
	_draw_ground_shadow()
	if not has_tier_art():
		var h: float = placeholder_height()
		var w: float = size.x * 0.82
		var body := Rect2(Vector2((size.x - w) * 0.5, size.y - h), Vector2(w, h))
		draw_rect(body, building.placeholder_color)
		var roof := Rect2(body.position, Vector2(w, h * 0.18))
		draw_rect(roof, building.placeholder_color.darkened(ROOF_COLOR_DARKEN))
		draw_rect(body, Color(0, 0, 0, 0.6), false, 2.0)
		# Tier pips along the base: filled up to the current tier.
		var row_width: float = PIP_GAP * float(SanctuaryProgress.TIER_COUNT - 1)
		var origin := Vector2(size.x * 0.5 - row_width * 0.5, size.y - 9.0)
		for i: int in SanctuaryProgress.TIER_COUNT:
			var c := Vector2(origin.x + PIP_GAP * float(i), origin.y)
			if i < tier:
				draw_circle(c, PIP_RADIUS, Color(1.0, 0.85, 0.4))
			else:
				draw_arc(c, PIP_RADIUS, 0.0, TAU, 12, Color(1, 1, 1, 0.55), 1.0)
	if focus_highlight:
		var outline: Rect2 = _art_rect.grow(3.0) if has_tier_art() else Rect2(Vector2.ZERO, size)
		draw_rect(outline, Color(1.0, 0.9, 0.55, 0.9), false, 2.0)


## A model casts a real one. Flat art sits on its plinth's outline (BuildingGround); a placeholder block gets
## the units' round shadow.
func _draw_ground_shadow() -> void:
	if _mesh != null:
		return
	if has_tier_art():
		BuildingGround.draw_behind(self, _ground)
		return
	var width: float = size.x * 0.82 * SHADOW_WIDTH_FRACTION
	GroundShadow.draw_on(self, Vector2(size.x * 0.5, size.y) + width * GroundShadow.SUN_OFFSET, width * 0.5, SHADOW_DARKNESS)



func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT \
			or what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		queue_redraw()
