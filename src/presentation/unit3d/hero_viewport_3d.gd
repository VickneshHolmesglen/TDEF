class_name HeroViewport3D
extends SubViewport

## Off-screen view of the hero's 3D model (UnitModel3D, ADR-0045 creatures
## amendment) wearing whatever GInventory has equipped. Its texture is the
## hero figure in the Inventory paperdoll. It re-dresses itself on every
## equipment change, and the turntable spins while `spin_speed_deg` > 0.
##
## Example:
##     var view := HeroViewport3D.new()
##     container.add_child(view)   # a SubViewportContainer with stretch = true
##     view.show_hero()

## A low camera so the figure reads face-on, unlike the mission's 50 degrees.
const PITCH_DEG: float = 12.0
const CAMERA_DISTANCE: float = 1000.0
## Model yaw that faces the camera (models face +X; the camera looks down -Z).
const FACE_CAMERA_YAW: float = -PI / 2.0

## Parent of the model; turned to spin the figure.
var turntable: Node3D
var camera: Camera3D
## The model shown, or null.
var model: UnitModel3D = null
## Frame height as a multiple of the figure's height.
var frame_margin: float = 1.12
## Turntable speed in degrees per second; 0 holds the front view.
var spin_speed_deg: float = 30.0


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
	camera.rotation_degrees = Vector3(-PITCH_DEG, 0.0, 0.0)
	camera.far = CAMERA_DISTANCE * 4.0
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.layers = Hd2dScenery.RENDER_LAYER  # VERSION.md: a light off the camera's layers is ignored
	sun.light_cull_mask = Hd2dScenery.RENDER_LAYER
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	add_child(sun)


func _ready() -> void:
	if not GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed):
		GEventBus.equipment_slot_changed.connect(_on_equipment_slot_changed)


func _exit_tree() -> void:
	if GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed):
		GEventBus.equipment_slot_changed.disconnect(_on_equipment_slot_changed)


func _process(delta: float) -> void:
	if model != null and spin_speed_deg != 0.0:
		turntable.rotation.y = wrapf(turntable.rotation.y + deg_to_rad(spin_speed_deg) * delta, -PI, PI)


## Builds the hero model dressed in the equipped gear and frames it. Returns
## null when the hero has no 3D model file.
func show_hero() -> UnitModel3D:
	clear()
	if not UnitModel3D.has_model(Hero.MODEL_ID):
		return null
	model = UnitModel3D.new()
	model.name = "HeroModel3D"
	turntable.add_child(model)
	model.build(Hero.MODEL_ID)
	model.set_attachments(Hero.model_gear_ids())
	model.advance(Vector3.ZERO, Vector2.ZERO, 0.0, 1.0)  # shows it, rest pose
	model.rotation.y = FACE_CAMERA_YAW
	_frame_on_model()
	return model


## Removes the shown model.
func clear() -> void:
	if model != null:
		turntable.remove_child(model)
		model.queue_free()
		model = null


## Re-dresses the shown model in the currently equipped gear.
func refresh_gear() -> void:
	if model != null:
		model.set_attachments(Hero.model_gear_ids())


func _on_equipment_slot_changed(_slot: String, _new_item_id: String, _previous_item_id: String) -> void:
	refresh_gear()


## Centres the camera on the figure's height. Width is not fitted: a spinning
## weapon sweeps past the sides briefly, which reads better than a tiny hero.
func _frame_on_model() -> void:
	var box: AABB = model.bounds()
	var pitch: float = deg_to_rad(PITCH_DEG)
	var back := Vector3(0.0, sin(pitch), cos(pitch))  # toward the camera
	var height: float = box.size.y
	var mid := Vector3(0.0, box.position.y + height * 0.5, 0.0)
	camera.size = height * frame_margin
	camera.position = mid + back * CAMERA_DISTANCE
