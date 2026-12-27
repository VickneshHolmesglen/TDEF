## Imbued runes show on worn gear (design/quick-specs/rune-marks-2026-12-28.md):
## one glowing mark per rune on the 3D model, one stone per socket on item tiles.
extends GdUnitTestSuite

const HERO_SCENE: PackedScene = preload("res://src/core/hero/Hero.tscn")
const RUNE: String = "rune_triad_line"

var _scenery: Hd2dScenery
var _hero: Hero


func before_test() -> void:
	GInventory.reset_to_defaults()
	_scenery = Hd2dScenery.new()
	add_child(_scenery)
	_hero = HERO_SCENE.instantiate() as Hero
	add_child(_hero)


func after_test() -> void:
	_hero.free()
	_scenery.free()
	GInventory.reset_to_defaults()


## Equips `item_id` holding `runes` runes in `sockets` sockets.
func _wear(slot: String, item_id: StringName, runes: int, sockets: int = 2) -> void:
	GInventory.equip_item(slot, GGameDataRegistry.get_item_definition(item_id))
	var instance_id: int = GInventory.get_equipped_item(slot)["instance_id"]
	for i: int in sockets:
		GInventory.add_rune_slot(instance_id)
	for i: int in runes:
		assert_bool(GInventory.apply_rune_to_item(instance_id, RUNE, {})).is_true()


func _shells(model: UnitModel3D) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for node: Node in model.find_children("runes_*", "MeshInstance3D", true, false):
		if not node.is_queued_for_deletion():
			found.append(node as MeshInstance3D)
	return found


func test_gear_without_runes_has_no_marks() -> void:
	_wear("helmet", &"iron_helm", 0)
	_hero.set_scenery(_scenery)
	assert_dict(_hero.get_model_3d().get_rune_marks()).is_empty()
	assert_array(_shells(_hero.get_model_3d())).is_empty()


func test_marks_match_the_rune_count_and_share_the_body_skeleton() -> void:
	_wear("helmet", &"iron_helm", 1)
	_wear("main_hand", &"iron_sword", 2)
	_hero.set_scenery(_scenery)
	var model: UnitModel3D = _hero.get_model_3d()
	assert_dict(model.get_rune_marks()).is_equal({&"iron_helm": 1, &"iron_sword": 2})
	var shells: Array[MeshInstance3D] = _shells(model)
	assert_int(shells.size()).is_equal(2)
	for shell: MeshInstance3D in shells:
		assert_object(shell.get_node(shell.skeleton)).is_instanceof(Skeleton3D)
		assert_object(shell.skin).is_not_null()


func test_imbuing_worn_gear_adds_its_mark_at_once() -> void:
	_wear("helmet", &"iron_helm", 1)
	_hero.set_scenery(_scenery)
	var instance_id: int = GInventory.get_equipped_item("helmet")["instance_id"]
	GInventory.apply_rune_to_item(instance_id, RUNE, {})
	GEventBus.item_rune_imbued.emit("iron_helm", RUNE, "constellation")
	assert_dict(_hero.get_model_3d().get_rune_marks()).is_equal({&"iron_helm": 2})
	assert_int(_shells(_hero.get_model_3d()).size()).is_equal(1)


func test_taking_gear_off_removes_its_marks() -> void:
	_wear("helmet", &"iron_helm", 2)
	_hero.set_scenery(_scenery)
	GInventory.unequip_item("helmet")
	assert_dict(_hero.get_model_3d().get_rune_marks()).is_empty()
	assert_array(_shells(_hero.get_model_3d())).is_empty()


func test_weapon_runes_follow_into_the_crossbow() -> void:
	_wear("main_hand", &"iron_sword", 2)
	assert_dict(Hero.model_rune_marks()).is_equal({&"iron_sword": 2})
	assert_dict(Hero.model_rune_marks(Hero.MODEL_LONGSHOT_WEAPON)).is_equal({Hero.MODEL_LONGSHOT_WEAPON: 2})


func test_marks_fade_with_the_body() -> void:
	_wear("helmet", &"iron_helm", 1)
	_hero.set_scenery(_scenery)
	_hero.get_model_3d().set_alpha(0.25)
	assert_float(_shells(_hero.get_model_3d())[0].transparency).is_equal_approx(0.75, 0.001)


## Every gear model takes the most runes an item can hold (2 + 2 bought) and
## every one of them is drawn.
func test_every_gear_model_can_show_four_marks() -> void:
	var broken: Array[String] = []
	for file: String in DirAccess.get_files_at(UnitModel3D.ATTACHMENT_DIR):
		if not file.ends_with(".glb"):
			continue
		var gear_id := StringName(file.get_basename())
		var root: Node = (load(UnitModel3D.ATTACHMENT_DIR + file) as PackedScene).instantiate()
		var source := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(gear_id)
		var is_weapon: bool = definition == null or definition.equipment_category == "weapon"
		for held: bool in ([true] if is_weapon else [false]):
			var shell: MeshInstance3D = RuneEngraving.build(source, gear_id, 4, held)
			var marks: Dictionary = {}
			if shell != null:
				for uv2: Vector2 in shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] as PackedVector2Array:
					marks[uv2.x] = true
				shell.free()
			if marks.size() != 4:
				broken.append("%s held=%s: %d" % [gear_id, held, marks.size()])
		root.free()
	assert_array(broken).is_empty()


func test_socket_row_counts_stones_and_hides_without_sockets() -> void:
	var row: RuneSocketRow = auto_free(RuneSocketRow.new())
	assert_bool(row.visible).is_false()
	_wear("helmet", &"iron_helm", 1, 3)
	row.show_contents(GInventory.get_equipped_item("helmet"))
	assert_bool(row.visible).is_true()
	assert_int(row.filled).is_equal(1)
	assert_int(row.total).is_equal(3)
	assert_bool(row.is_processing()).is_true()
	row.show_contents({})
	assert_bool(row.visible).is_false()
	assert_bool(row.is_processing()).is_false()
