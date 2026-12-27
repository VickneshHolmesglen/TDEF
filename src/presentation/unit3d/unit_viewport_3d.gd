class_name UnitViewport3D
extends SubViewport

## Off-screen view of one rigged 3D unit (UnitModel3D, ADR-0045 creatures
## amendment) for UI: a low camera, its own lit world and a transparent
## background, shown through a SubViewportContainer. The figure either turns
## on a turntable (`spin_speed_deg`) or marches in place (`march_speed_px`).
## HeroViewport3D adds the hero's gear; Mission Select's enemy roster shows
## monsters marching.
##
## Example:
##     var view := UnitViewport3D.new()
##     container.add_child(view)   # a SubViewportContainer with stretch = true
##     view.march_speed_px = 30.0
##     view.show_model(&"goblin_runner")

## A low camera so the figure reads face-on, unlike the mission's 50 degrees.
const PITCH_DEG: float = 12.0
## A higher camera for flying monsters: their spread wings are flat, so the
## low camera sees them edge-on as a thin line.
const FLYER_PITCH_DEG: float = 40.0
const CAMERA_DISTANCE: float = 1000.0
## Model yaw that faces the camera (models face +X; the camera looks down -Z).
const FACE_CAMERA_YAW: float = -PI / 2.0
## 2D travel direction while marching: right and toward the viewer, so the
## figure shows its face and flank (three-quarter view).
const MARCH_DIRECTION: Vector2 = Vector2(1.0, 0.75)
## Seconds the slow turntable waits after the player last turned the figure.
const RESUME_SPIN_DELAY_SEC: float = 3.0
## Right-stick turn speed at full tilt, in degrees per second.
const STICK_TURN_DEG_PER_SEC: float = 180.0
## Right-stick tilt below this is ignored (stick drift).
const STICK_DEADZONE: float = 0.2
## How quickly face_viewer() turns the figure (share of the way per second).
const FACE_TURN_SPEED: float = 7.0

## Parent of the model; turned to spin the figure.
var turntable: Node3D
var camera: Camera3D
## The model shown, or null.
var model: UnitModel3D = null
## Frame size as a multiple of the figure's size.
var frame_margin: float = 1.12
## Turntable speed in degrees per second; 0 holds the front view.
var spin_speed_deg: float = 30.0
## Walk-in-place speed in 2D px per second; above 0 the figure marches in
## MARCH_DIRECTION instead of turning, and the frame fits its width too.
var march_speed_px: float = 0.0
## When true, a spinning figure is also fitted to the widest circle it sweeps
## while turning, so long or wide creatures (stag, toad, moth) never leave the
## frame. Off by default: the hero keeps the bigger height-only fit.
var fit_turn_width: bool = false
## When true, the first gamepad's right stick turns the figure (the Inventory
## hero). Off by default so screens with several views don't all turn.
var stick_turn: bool = false
## When true, a standing figure breathes, looks about or flutters as it does in
## the town. Off by default: small pictures of units hold still.
var lively: bool = false
## Turntable yaw it eases to while it looks at the player (NAN: none).
var _face_yaw: float = NAN
## Seconds left before the turntable starts again after a player turn.
var _spin_hold_sec: float = 0.0
## Camera angle above the horizon in degrees. Set it before `show_model`
## (FLYER_PITCH_DEG for flyers); changing it later re-frames the figure.
var pitch_deg: float = PITCH_DEG:
	set(value):
		pitch_deg = value
		if camera != null:
			camera.rotation_degrees = Vector3(-pitch_deg, 0.0, 0.0)
		if model != null:
			_frame_on_model()


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	turntable = Node3D.new()
	turntable.name = "Turntable"
	add_child(turntable)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.55
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.cull_mask = Hd2dScenery.RENDER_LAYER
	camera.environment = env
	camera.rotation_degrees = Vector3(-pitch_deg, 0.0, 0.0)
	camera.far = CAMERA_DISTANCE * 4.0
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.layers = Hd2dScenery.RENDER_LAYER  # VERSION.md: a light off the camera's layers is ignored
	sun.light_cull_mask = Hd2dScenery.RENDER_LAYER
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	add_child(sun)
	size_changed.connect(_on_size_changed)


func _process(delta: float) -> void:
	if model == null:
		return
	if march_speed_px > 0.0:
		model.advance(Vector3.ZERO, MARCH_DIRECTION.normalized() * march_speed_px * delta, delta, 1.0)
		return
	if lively:
		model.advance(Vector3.ZERO, Vector2.ZERO, delta, 1.0)
	if stick_turn:
		var tilt: float = _right_stick_x()
		if absf(tilt) > STICK_DEADZONE:
			turn_by(tilt * STICK_TURN_DEG_PER_SEC * delta)
	if _spin_hold_sec > 0.0:
		_spin_hold_sec = maxf(_spin_hold_sec - delta, 0.0)
		if not is_nan(_face_yaw):
			turntable.rotation.y = lerp_angle(turntable.rotation.y, _face_yaw, minf(1.0, FACE_TURN_SPEED * delta))
	elif spin_speed_deg != 0.0:
		turntable.rotation.y = wrapf(turntable.rotation.y + deg_to_rad(spin_speed_deg) * delta, -PI, PI)


## Turns the figure by `degrees` (positive turns its front to the right) and
## pauses the slow turntable for RESUME_SPIN_DELAY_SEC. Used for mouse drags
## and the right stick.
func turn_by(degrees: float) -> void:
	turntable.rotation.y = wrapf(turntable.rotation.y + deg_to_rad(degrees), -PI, PI)
	_spin_hold_sec = RESUME_SPIN_DELAY_SEC
	_face_yaw = NAN


## Turns the figure toward the viewer, `yaw_deg` off straight on, and keeps it
## there for `seconds` before the turntable goes on.
## Example: `view.face_viewer(35.0, 2.0)`
func face_viewer(yaw_deg: float, seconds: float) -> void:
	_face_yaw = deg_to_rad(yaw_deg)
	_spin_hold_sec = maxf(_spin_hold_sec, seconds)


## Where a spot on the figure shows, in viewport pixels. `share` is measured in
## the figure's box as built: x from tail (0) to nose (1), y from the ground (0)
## to the top (1), on its middle line.
## Example: `view.figure_point(Vector2(0.9, 0.7))  # about the mouth`
func figure_point(share: Vector2) -> Vector2:
	if model == null:
		return Vector2(size) / 2.0
	var box: AABB = model.bounds()  # in turntable space, nose toward +Z
	var spot := Vector3(0.0, box.position.y + box.size.y * share.y, box.position.z + box.size.z * share.x)
	return camera.unproject_position(turntable.transform * spot)


## True while a player turn is holding the turntable still.
func is_spin_held() -> bool:
	return _spin_hold_sec > 0.0


## Right-stick X tilt of the first connected gamepad, or 0 with none.
func _right_stick_x() -> float:
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return 0.0
	return Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X)


## Builds `model_id` wearing `attachments` and frames it. Returns null when
## the id has no 3D model file.
func show_model(model_id: StringName, attachments: Array[StringName] = []) -> UnitModel3D:
	clear()
	if not UnitModel3D.has_model(model_id):
		return null
	model = UnitModel3D.new()
	model.name = "Model3D"
	turntable.add_child(model)
	model.build(model_id)
	if not attachments.is_empty():
		model.set_attachments(attachments)
	if march_speed_px > 0.0:
		model.advance(Vector3.ZERO, MARCH_DIRECTION, 0.0, 1.0)  # first step sets the facing
	else:
		model.advance(Vector3.ZERO, Vector2.ZERO, 0.0, 1.0)  # shows it, rest pose
		model.rotation.y = FACE_CAMERA_YAW
	_frame_on_model()
	return model


## A ready-to-add UI figure: a SubViewportContainer ("Figure3D") of
## `figure_size` holding a view ("UnitViewport3D") of `model_id` marching in
## place at `march_speed_px`, as monsters do in the mission. Flyers get the
## higher FLYER_PITCH_DEG camera; `margin` is its frame_margin. The view only renders while visible and the
## container ignores the mouse, so a parent's tooltip still shows. Used by
## Mission Select's enemy roster and the HUD's Next Wave card.
static func make_marching_figure(model_id: StringName, figure_size: Vector2, march_speed: float, flying: bool = false,
		margin: float = 1.12) -> SubViewportContainer:
	var holder := SubViewportContainer.new()
	holder.name = "Figure3D"
	holder.stretch = true
	holder.custom_minimum_size = figure_size
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := UnitViewport3D.new()
	view.name = "UnitViewport3D"
	view.size = Vector2i(figure_size)
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.march_speed_px = march_speed
	view.frame_margin = margin
	if flying:
		view.pitch_deg = FLYER_PITCH_DEG
	holder.add_child(view)
	view.show_model(model_id)
	return holder


## A container sets the real size only after layout: re-frame then.
func _on_size_changed() -> void:
	if model != null:
		_frame_on_model()


## Removes the shown model.
func clear() -> void:
	if model != null:
		turntable.remove_child(model)
		model.queue_free()
		model = null


## Centres the camera on the figure. A spinning figure is fitted to its
## height only (a weapon sweeping past the sides briefly reads better than a
## tiny hero) unless `fit_turn_width` is on; a marching one, which keeps its
## facing, to its width as well.
func _frame_on_model() -> void:
	var box: AABB = model.walking_bounds() if march_speed_px > 0.0 else model.bounds()
	var pitch: float = deg_to_rad(pitch_deg)
	var back := Vector3(0.0, sin(pitch), cos(pitch))  # toward the camera
	var centre: Vector3 = box.get_center()
	var extent: float = box.size.y
	var mid := Vector3(0.0, centre.y, 0.0)
	if march_speed_px > 0.0:
		# Screen height of the box seen from the tilted camera: its height plus
		# the depth it shows from above (wings, for a high flyer camera).
		var aspect: float = float(size.y) / float(size.x) if size.x > 0 else 1.0
		extent = maxf(box.size.y * cos(pitch) + box.size.z * sin(pitch), box.size.x * aspect)
		mid = centre
	elif fit_turn_width:
		# Screen height of the turning figure: its height seen from the tilted
		# camera plus the depth of the circle it sweeps.
		var aspect: float = float(size.y) / float(size.x) if size.x > 0 else 1.0
		var radius: float = turn_radius(box)
		extent = maxf(box.size.y * cos(pitch) + 2.0 * radius * sin(pitch), 2.0 * radius * aspect)
	camera.size = extent * frame_margin
	camera.position = mid + back * CAMERA_DISTANCE


## Radius of the circle `box` sweeps when turned about the vertical axis
## through the turntable's centre (the farthest corner from that axis).
static func turn_radius(box: AABB) -> float:
	var radius: float = 0.0
	for x: float in [box.position.x, box.end.x]:
		for z: float in [box.position.z, box.end.z]:
			radius = maxf(radius, Vector2(x, z).length())
	return radius
