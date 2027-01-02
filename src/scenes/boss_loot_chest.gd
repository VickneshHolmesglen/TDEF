class_name BossLootChest
extends Node2D

## Boss loot chest (2026-12-23): what the player sees of a boss kill's drops.
## Placed by MissionScene on GEventBus.boss_chest_dropped; the materials are
## already in the inventory, so this is cosmetic only.
##   1. Pop (LAND_AT): the 3D chest leaps spinning out of the boss and lands in
##      front of it with a squash, a dust ring and a jolt.
##   2. Rattle (RATTLE_FROM..OPEN_AT): it shakes harder and harder while light
##      leaks from under the lid.
##   3. Burst (OPEN_AT): the lid flies open, light rays fan out, a gem fountain
##      (LootBurst) flies to the hero and the drops are named one by one.
##   4. Done (GONE_AT): the chest shrinks away and the node frees itself.
## The victory panel waits for seconds_left(). Needs Hd2dScenery for the model;
## without one the burst, gems and names still play.
## Reduce Motion: no leap, spin or rattle, and the rays stand still.

const MODEL_PATH: String = "res://assets/art/props3d/loot_chest.gltf"
const GROUP_NAME: StringName = &"boss_loot_chest"
## Kit units -> 2D gameplay pixels: the chest is about one cell wide.
const PX_PER_UNIT: float = 54.0
const YAW: float = 0.42
## The chest lands this far in front of the boss, clear of where its body falls.
const LAND_OFFSET: Vector2 = Vector2(0.0, 76.0)
const LAND_AT: float = 0.55
## The body falls over the chest and has all but faded (UnitModel3D.DEATH_SECONDS_BOSS)
## by the time the rattle builds up.
const RATTLE_FROM: float = 1.0
const OPEN_AT: float = 1.65
const LID_SECONDS: float = 0.2
const LID_OPEN_DEGREES: float = -108.0
const GONE_AT: float = 3.95
const SHRINK_SECONDS: float = 0.3
## The victory panel may cover the chest from here on.
const PANEL_FREE_AT: float = 3.65
const HOP_HEIGHT: float = 95.0
const SQUASH: Vector3 = Vector3(1.18, 0.76, 1.18)
const SQUASH_SECONDS: float = 0.18
const LAND_TRAUMA: float = 0.3
const OPEN_TRAUMA: float = 0.4
## Chest mouth above the ground on screen, where gems and light come out.
const MOUTH_PX: float = 24.0
const GEMS_PER_UNIT: int = 2
const MIN_GEMS: int = 4
const MAX_GEMS: int = 8
const FOUNTAIN_POWER: float = 1.45
const RAY_COUNT: int = 9
const LABEL_STAGGER: float = 0.22
const LABEL_SPACING: float = 26.0
const LABEL_SIZE: int = 22
const OUTLINE: Color = Color(0.1, 0.07, 0.06)
const LIGHT: Color = Color(1.0, 0.82, 0.28)
const DUST: Color = Color(0.93, 0.87, 0.74)

var _contents: Dictionary[StringName, int] = {}
var _target_source: Callable = Callable()
var _scenery: Hd2dScenery = null
var _flat_position: Vector2 = Vector2.ZERO
var _model: Node3D = null
var _lid: Node3D = null
var _still: bool = false
var _time: float = 0.0
var _landed: bool = false
var _opened: bool = false
var _rattled: bool = false


## Seconds until every chest in the tree may be covered by the victory panel
## (0 with none playing).
## Example: BossLootChest.seconds_left(get_tree()) -> 2.1
static func seconds_left(tree: SceneTree) -> float:
	var left: float = 0.0
	for node: Node in tree.get_nodes_in_group(GROUP_NAME):
		var chest := node as BossLootChest
		if chest != null and not chest.is_queued_for_deletion():
			left = maxf(left, PANEL_FREE_AT - chest._time)
	return left


## Starts the chest. `flat_position` is the boss's spot on the flat map;
## `target_source` is where gems fly to (see LootBurst.setup).
## Example: fx.setup({&"warlord_iron": 8}, loot_target_point, scenery, boss_position)
func setup(contents: Dictionary[StringName, int], target_source: Callable, scenery: Hd2dScenery = null,
		flat_position: Vector2 = Vector2.ZERO) -> void:
	_contents = contents
	_target_source = target_source
	_scenery = scenery
	_still = ReduceMotion.enabled()
	_flat_position = flat_position + LAND_OFFSET
	if _scenery != null:
		global_position = _flat_position - Vector2(0.0, _scenery.screen_lift(_flat_position))
		_build_model()
	else:
		global_position += LAND_OFFSET
	_pose()


func has_landed() -> bool:
	return _landed


func is_open() -> bool:
	return _opened


## The 3D chest, or null without scenery.
func get_model() -> Node3D:
	return _model


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)
	z_index = 1  # the drop names stay readable over the flying gems


## The model lives under Hd2dScenery, so it has to go with this node.
func _exit_tree() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null


func _build_model() -> void:
	_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
	_model.name = "BossLootChestModel"
	_scenery.get_dynamic_root().add_child(_model)
	_lid = _model.find_child("Lid", true, false) as Node3D
	for mesh: Node in _model.find_children("*", "VisualInstance3D", true, false):
		(mesh as VisualInstance3D).layers = Hd2dScenery.RENDER_LAYER
	if _scenery.profile != null and _scenery.profile.art_style == "painted":
		TowerModel3D.repaint(_model)


func _process(delta: float) -> void:
	_time += delta
	if not _landed and _time >= LAND_AT:
		_landed = true
		_shake(LAND_TRAUMA)
		GEventBus.boss_chest_landed.emit(_flat_position)
	if _landed and not _rattled and _time >= (LAND_AT + OPEN_AT) * 0.5:
		_rattled = true
		GEventBus.cue_requested.emit(&"boss_chest_rattled")
	if not _opened and _time >= OPEN_AT:
		_opened = true
		_shake(OPEN_TRAUMA)
		_burst()
		GEventBus.boss_chest_opened.emit(_flat_position)
	if _time >= GONE_AT:
		queue_free()
		return
	_pose()
	queue_redraw()


func _shake(trauma: float) -> void:
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(trauma)


## The gem fountain: one LootBurst per dropped material, siblings of this node.
func _burst() -> void:
	for material_id: StringName in _contents:
		var fx := LootBurst.new()
		get_parent().add_child(fx)
		fx.global_position = global_position
		var gems: int = clampi(_contents[material_id] * GEMS_PER_UNIT, MIN_GEMS, MAX_GEMS)
		fx.setup(material_id, gems, _target_source, 0, MAX_GEMS)
		fx.launch_from(MOUTH_PX, FOUNTAIN_POWER)


## Places the model for the current time: leap, squash, rattle, lid, shrink.
func _pose() -> void:
	if not is_instance_valid(_model):
		return
	var leap: float = clampf(_time / LAND_AT, 0.0, 1.0)
	var height: float = 0.0
	var size := Vector3.ONE
	var turn := Vector3(0.0, YAW, 0.0)
	if leap < 1.0:
		size *= lerpf(0.25, 1.0, leap)
		if not _still:
			height = HOP_HEIGHT * 4.0 * leap * (1.0 - leap)
			turn.y += TAU * (leap - 1.0)
	elif not _still:
		var settle: float = clampf((_time - LAND_AT) / SQUASH_SECONDS, 0.0, 1.0)
		size = SQUASH.lerp(Vector3.ONE, settle)
		if _time > RATTLE_FROM and not _opened:
			var strength: float = _rattle()
			turn.z = 0.13 * strength * sin(_time * 52.0)
			height = 7.0 * strength * absf(sin(_time * 26.0))
	var lid: float = clampf((_time - OPEN_AT) / LID_SECONDS, 0.0, 1.0)
	if lid > 0.0 and not _still:
		var kick: float = clampf(1.0 - (_time - OPEN_AT) / 0.3, 0.0, 1.0)
		size *= Vector3(1.0 - 0.1 * kick, 1.0 + 0.22 * kick, 1.0 - 0.1 * kick)
	size *= clampf((GONE_AT - _time) / SHRINK_SECONDS, 0.01, 1.0)
	_model.position = _scenery.to_world(_flat_position, _scenery.ground_height(_flat_position) + height)
	_model.rotation = turn
	_model.scale = size * PX_PER_UNIT
	if _lid != null:
		_lid.rotation.x = deg_to_rad(LID_OPEN_DEGREES) * ease(lid, 0.4)


## 0..1 build-up of the rattle before the burst.
func _rattle() -> float:
	return clampf((_time - RATTLE_FROM) / (OPEN_AT - RATTLE_FROM), 0.0, 1.0)


func _draw() -> void:
	var mouth := Vector2(0.0, -MOUTH_PX)
	if _landed and _time < LAND_AT + 0.35:
		var k: float = (_time - LAND_AT) / 0.35
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 34.0 + 44.0 * k, 0.0, TAU, 40, Color(DUST, 0.8 * (1.0 - k)), 9.0 * (1.0 - k) + 1.0, true)
		draw_set_transform(Vector2.ZERO)
	if not _opened:
		if _time > RATTLE_FROM:
			_draw_glow(mouth, 20.0 + 26.0 * _rattle(), 0.55 * _rattle())
		return
	var since: float = _time - OPEN_AT
	var fade: float = clampf((GONE_AT - 0.5 - _time) / 0.8, 0.0, 1.0)
	_draw_rays(mouth, since, fade)
	_draw_glow(mouth, 46.0, 0.5 * fade)
	if since < 0.45:
		var k: float = since / 0.45
		draw_circle(mouth, 34.0 * (1.0 - k), Color(1.0, 0.98, 0.88, 0.9 * (1.0 - k)))
		draw_arc(mouth, 20.0 + 110.0 * k, 0.0, TAU, 56, Color(LIGHT, 0.9 * (1.0 - k)), 8.0 * (1.0 - k) + 1.0, true)
	_draw_names(since)


func _draw_glow(center: Vector2, radius: float, alpha: float) -> void:
	for i: int in 4:
		draw_circle(center, radius * (1.0 - 0.22 * i), Color(LIGHT, alpha * 0.42))


## Light rays fanning up out of the chest, bright at the mouth, clear at the tip.
func _draw_rays(mouth: Vector2, since: float, fade: float) -> void:
	var reach: float = 175.0 * ease(clampf(since / 0.25, 0.0, 1.0), 0.4)
	for i: int in RAY_COUNT:
		var share: float = float(i) / (RAY_COUNT - 1)
		var sway: float = 0.0 if _still else 0.07 * sin(_time * 1.7 + i * 2.1)
		var dir := Vector2.UP.rotated(lerpf(-1.15, 1.15, share) + sway)
		var length: float = reach * (0.7 + 0.3 * sin(i * 2.7 + 1.0))
		var side: Vector2 = dir.orthogonal()
		var base := Color(LIGHT.lightened(0.45), 0.85 * fade)
		var tip := Color(LIGHT, 0.0)
		draw_polygon(PackedVector2Array([mouth - side * 4.0, mouth + side * 4.0,
				mouth + dir * length + side * 17.0, mouth + dir * length - side * 17.0]),
				PackedColorArray([base, base, tip, tip]))


## "Warlord Iron x8" lines popping up above the chest, one after another.
func _draw_names(since: float) -> void:
	var font: Font = ThemeDB.fallback_font
	var line: int = 0
	# A boss killed on the top row: bring the names down so they stay on screen.
	var canvas: Transform2D = get_global_transform_with_canvas()
	var room: float = canvas.origin.y / maxf(canvas.get_scale().y, 0.01)
	var lowest: float = -minf(MOUTH_PX + 62.0, room - LABEL_SPACING * _contents.size())
	for material_id: StringName in _contents:
		var age: float = since - 0.15 - LABEL_STAGGER * line
		var y: float = lowest - LABEL_SPACING * (_contents.size() - 1 - line)
		line += 1
		if age <= 0.0:
			continue
		var pop: float = 1.0 if _still else 1.0 + 0.5 * clampf(1.0 - age / 0.18, 0.0, 1.0)
		var alpha: float = clampf(age / 0.1, 0.0, 1.0) * clampf((GONE_AT - _time) / 0.35, 0.0, 1.0)
		var text: String = "%s x%d" % [_name_of(material_id), _contents[material_id]]
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE).x
		draw_set_transform(Vector2(0.0, y), 0.0, Vector2.ONE * pop)
		var spot := Vector2(-width / 2.0, 0.0)
		draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE, 7, Color(OUTLINE, alpha))
		draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE,
				Color(LootBurst.color_for(material_id), alpha))
	draw_set_transform(Vector2.ZERO)


func _name_of(material_id: StringName) -> String:
	var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(material_id)
	return tr(item.display_name) if item != null else String(material_id).capitalize()
