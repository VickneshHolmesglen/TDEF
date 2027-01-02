## Unit tests for TowerModel3D: assembly of 3D tower pieces on Seat markers,
## tier detail groups, render layer and idle crown motion (ADR-0043,
## docs/superpowers/specs/2026-11-07-3d-towers-design.md §5.1-5.3, §5.8).
## Uses the real octagon/siege pieces in assets/art/towers3d/.
extends GdUnitTestSuite

var _model: TowerModel3D


func before_test() -> void:
	_model = TowerModel3D.new()
	add_child(_model)


func after_test() -> void:
	remove_child(_model)
	_model.free()


func _named(node: Node, name: String) -> Array[Node]:
	var out: Array[Node] = []
	for n: Node in node.find_children(name, "", true, false):
		out.append(n)
	return out


func test_tower_model_has_models_true_for_octagon_siege() -> void:
	assert_bool(TowerModel3D.has_models(&"octagon", &"siege")).is_true()


func test_tower_model_has_models_false_for_unmodelled_crown() -> void:
	assert_bool(TowerModel3D.has_models(&"triangle", &"no_such_crown")).is_false()


func test_tower_model_has_models_true_for_family_top_crown() -> void:
	assert_bool(TowerModel3D.has_models(&"octagon", &"top_octagon")).is_true()


func test_tower_model_build_stacks_crown_on_shaft_seat() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	var seats: Array[Node] = _named(_model, "Seat")
	assert_int(seats.size()).is_equal(2)
	var top_seat_y: float = maxf((seats[0] as Node3D).global_position.y, (seats[1] as Node3D).global_position.y)
	var crown: Node3D = _named(_model, "Crown")[0] as Node3D
	assert_float(crown.global_position.y).is_equal_approx(top_seat_y, 0.001)


func test_tower_model_set_tier_shows_groups_up_to_tier() -> void:
	_model.build(&"octagon", &"siege", 3, 1.0, 7)
	for t: int in [2, 3, 4]:
		var groups: Array[Node] = _named(_model, "Tier%d" % t)
		assert_int(groups.size()).is_equal(3)  # base, shaft, crown
		for g: Node in groups:
			assert_bool((g as Node3D).visible).is_equal(t <= 3)


func test_tower_model_all_visual_instances_on_render_layer() -> void:
	_model.build(&"octagon", &"siege", 4, 1.0, 7)
	var visuals: Array[Node] = _model.find_children("*", "VisualInstance3D", true, false)
	assert_int(visuals.size()).is_greater(0)
	for v: Node in visuals:
		assert_int((v as VisualInstance3D).layers).is_equal(Hd2dScenery.RENDER_LAYER)


func test_tower_model_process_turns_crown_while_idle() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	var crown: Node3D = _named(_model, "Crown")[0] as Node3D
	var before: float = crown.rotation.y
	_model._process(1.0)
	assert_float(absf(wrapf(crown.rotation.y - before, -PI, PI))).is_greater(0.5)


func test_tower_model_different_seeds_start_at_different_yaws() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	var other := TowerModel3D.new()
	add_child(other)
	other.build(&"octagon", &"siege", 1, 1.0, 8)
	var a: float = (_named(_model, "Crown")[0] as Node3D).rotation.y
	var b: float = (_named(other, "Crown")[0] as Node3D).rotation.y
	remove_child(other)
	other.free()
	assert_float(absf(a - b)).is_greater(0.01)


func test_tower_model_aim_at_turns_crown_toward_target() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.aim_at(Vector2(1, 0), 5.0)
	for i: int in 20:
		_model._process(0.1)
	var crown: Node3D = _named(_model, "Crown")[0] as Node3D
	assert_float(wrapf(crown.rotation.y, -PI, PI)).is_equal_approx(PI / 2, 0.001)


# --- veterancy flourishes (spec §5.8) --------------------------------------

func _visible_ranks(model: TowerModel3D) -> Array[int]:
	var out: Array[int] = []
	for r: int in [1, 2, 3]:
		var node: Node3D = model.get_node_or_null("Rank%d" % r) as Node3D
		if node != null and node.visible:
			out.append(r)
	return out


func test_tower_model_set_rank_shows_flourishes_up_to_rank() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_rank(2, false)
	assert_array(_visible_ranks(_model)).contains_exactly([1, 2])


func test_tower_model_set_rank_lowering_hides_extra_flourishes() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_rank(3, false)
	_model.set_rank(0, false)
	assert_array(_visible_ranks(_model)).is_empty()


func test_tower_model_set_rank_twice_does_not_duplicate() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_rank(2, false)
	_model.set_rank(2, true)
	var count: int = 0
	for child: Node in _model.get_children():
		if String(child.name).begins_with("Rank2"):
			count += 1
	assert_int(count).is_equal(1)


func test_tower_model_flourishes_on_render_layer() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_rank(3, false)
	for v: Node in _model.get_node("Rank3").find_children("*", "VisualInstance3D", true, false):
		assert_int((v as VisualInstance3D).layers).is_equal(Hd2dScenery.RENDER_LAYER)


## Review finding (2026-11-07): the hit-flash overlay stayed on every mesh
## after the first hit (an extra transparent pass per mesh for the rest of
## the mission).
func test_tower_model_hit_flash_overlay_removed_after_flash() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.play_hit_flash()
	await get_tree().create_timer(TowerModel3D.HIT_FLASH_DURATION + 0.15).timeout
	for mesh: Node in _model.find_children("*", "GeometryInstance3D", true, false):
		assert_object((mesh as GeometryInstance3D).material_overlay).is_null()


# --- Painted-vector style (ADR-0045) -------------------------------------------

func _surface_materials() -> Array[Material]:
	var out: Array[Material] = []
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			out.append(mi.get_active_material(i))
	return out


func test_painted_style_repaints_every_surface_keeping_textures() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_painted_style(true)
	_model.set_rank(3, false)  # flourishes added after the switch are painted too
	var mats: Array[Material] = _surface_materials()
	assert_int(mats.size()).is_greater(0)
	for m: Material in mats:
		assert_object(m).is_instanceof(ShaderMaterial)
		assert_array([TowerModel3D.PAINTED_TOWER_SHADER, TowerModel3D.PAINTED_CLOTH_SHADER, TowerMeshMerger.MERGED_SHADER]) \
				.contains([(m as ShaderMaterial).shader])


func test_unpainted_model_keeps_imported_materials() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	for m: Material in _surface_materials():
		assert_bool(m is ShaderMaterial).is_false()


func test_painted_style_keeps_glow() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	var src := StandardMaterial3D.new()
	src.emission_enabled = true
	src.emission = Color(1, 0.5, 0)
	src.emission_energy_multiplier = 2.0
	var m: ShaderMaterial = TowerModel3D._painted_for(src)
	assert_float(m.get_shader_parameter(&"emission_energy")).is_equal(2.0)
	assert_object(m.get_shader_parameter(&"emission_color")).is_equal(Color(1, 0.5, 0))


func _tint(m: Material) -> Color:
	var tint: Variant = (m as ShaderMaterial).get_shader_parameter(&"skin_tint")
	return tint if tint != null else Color.TRANSPARENT


func _pieces_tinted() -> int:
	return _surface_materials().filter(func(m: Material) -> bool: return _tint(m).a > 0.0).size()


func test_a_look_colours_the_tower_but_not_its_glow_or_rank_flourishes() -> void:
	var gilded: TowerSkinResource = GTowerSkins.get_catalog().find(&"gilded")
	_model.build(&"octagon", &"siege", 4, 1.0, 7)
	_model.skin = gilded
	_model.set_painted_style(true)
	var tinted: int = _pieces_tinted()
	assert_int(tinted).is_greater(0)
	for m: Material in _surface_materials():
		if (m as ShaderMaterial).get_shader_parameter(&"emission_energy") != null:
			assert_float(_tint(m).a).is_equal(0.0)
	_model.set_rank(3, false)
	assert_int(_pieces_tinted()).is_equal(tinted)


func test_the_same_tower_in_two_looks_shares_no_material() -> void:
	var src := StandardMaterial3D.new()
	src.resource_name = "tk_stone"
	var catalog: TowerSkinCatalog = GTowerSkins.get_catalog()
	assert_object(TowerModel3D._painted_for(src, catalog.skins[0])).is_not_same(TowerModel3D._painted_for(src, catalog.skins[1]))
	assert_object(TowerModel3D._painted_for(src, catalog.skins[0])).is_same(TowerModel3D._painted_for(src, catalog.skins[0]))
	assert_float(_tint(TowerModel3D._painted_for(src)).a).is_equal(0.0)


func _overlays(model: TowerModel3D) -> Array[Material]:
	var out: Array[Material] = []
	for mesh: Node in model.find_children("*", "GeometryInstance3D", true, false):
		out.append((mesh as GeometryInstance3D).material_overlay)
	return out


func test_tower_model_set_jammed_holds_tint_overlay_then_clears() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_jammed(true)
	assert_bool(_model.is_jammed()).is_true()
	for overlay: Material in _overlays(_model):
		assert_object(overlay).is_not_null()
		assert_float((overlay as StandardMaterial3D).albedo_color.a).is_equal(TowerModel3D.JAM_TINT.a)
	_model.set_jammed(false)
	for overlay: Material in _overlays(_model):
		assert_object(overlay).is_null()


func test_tower_model_hit_flash_hands_overlay_back_to_jam_tint() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_jammed(true)
	_model.play_hit_flash()
	await get_tree().create_timer(TowerModel3D.HIT_FLASH_DURATION + 0.1).timeout
	var overlays: Array[Material] = _overlays(_model)
	assert_bool(overlays.is_empty()).is_false()
	for overlay: Material in overlays:
		assert_float((overlay as StandardMaterial3D).albedo_color.a).is_equal(TowerModel3D.JAM_TINT.a)


# --- Build / sell animation (2026-12-10) --------------------------------------

func _base_shaft_crown() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child: Node in _model.get_children():
		if child is Node3D and not String(child.name).begins_with("Rank"):
			out.append(child as Node3D)
	return out


func test_tower_model_play_build_drops_pieces_in_order_then_seats_them() -> void:
	# Arrange
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	var pieces: Array[Node3D] = _base_shaft_crown()
	var rest: Array[Vector3] = []
	for p: Node3D in pieces:
		rest.append(p.position)
	var landed: Array[int] = []
	_model.piece_landed.connect(func(i: int) -> void: landed.append(i))
	# Act
	_model.play_build()
	# Assert: all hidden and raised at the start, base first
	assert_int(pieces.size()).is_equal(3)
	assert_bool(_model.is_building()).is_true()
	for i: int in pieces.size():
		assert_float(pieces[i].position.y).is_greater(rest[i].y)
	await get_tree().create_timer(TowerModel3D.BUILD_DROP_SECONDS + 0.04).timeout
	assert_array(landed).contains_exactly([0])
	assert_bool(pieces[0].visible).is_true()
	assert_bool(pieces[2].visible).is_false()
	await get_tree().create_timer(TowerModel3D.build_seconds() + TowerModel3D.BUILD_SQUASH_SECONDS).timeout
	assert_array(landed).contains_exactly([0, 1, 2])
	assert_bool(_model.is_building()).is_false()
	for i: int in pieces.size():
		assert_bool(pieces[i].visible).is_true()
		assert_vector(pieces[i].position).is_equal_approx(rest[i], Vector3.ONE * 0.001)
	assert_vector(_model.scale).is_equal_approx(Vector3.ONE * TowerModel3D.PX_PER_UNIT, Vector3.ONE * 0.01)


func test_tower_model_play_build_still_shows_everything_and_lands_once() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	var landed: Array[int] = []
	_model.piece_landed.connect(func(i: int) -> void: landed.append(i))
	_model.play_build(true)
	assert_array(landed).contains_exactly([2])
	assert_bool(_model.is_building()).is_false()
	for p: Node3D in _base_shaft_crown():
		assert_bool(p.visible).is_true()


func test_tower_model_play_remove_mid_build_seats_pieces_and_finishes() -> void:
	# Arrange
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.play_build()
	var done: Array[bool] = [false]
	# Act
	_model.play_remove(func() -> void: done[0] = true)
	# Assert: the build stopped and every piece shows, crown lifting first
	assert_bool(_model.is_building()).is_false()
	for p: Node3D in _base_shaft_crown():
		assert_bool(p.visible).is_true()
	await get_tree().create_timer(TowerModel3D.REMOVE_PIECE_SECONDS * 0.9).timeout
	var pieces: Array[Node3D] = _base_shaft_crown()
	assert_float(pieces[2].scale.x).is_less(pieces[0].scale.x)
	await get_tree().create_timer(TowerModel3D.remove_seconds() + 0.1).timeout
	assert_bool(done[0]).is_true()


# --- One draw per moving part (TowerMeshMerger, ADR-0050) ------------------------

func _shown_meshes(model: TowerModel3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).is_visible_in_tree():
			out.append(node as MeshInstance3D)
	return out


func _shown_triangles(model: TowerModel3D) -> int:
	var count: int = 0
	for mesh: MeshInstance3D in _shown_meshes(model):
		for s: int in mesh.mesh.get_surface_count():
			count += (mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return count


func test_painted_tower_draws_every_triangle_in_few_meshes() -> void:
	for tier: int in [1, 4]:
		var model: TowerModel3D = auto_free(TowerModel3D.new())
		add_child(model)
		model.build(&"octagon", &"siege", tier, 1.0, 7)
		var triangles: int = _shown_triangles(model)
		var draws: int = _shown_meshes(model).size()
		model.set_painted_style(true)
		assert_int(_shown_triangles(model)).is_equal(triangles)  # whole while it is being merged
		TowerMeshMerger.finish_pending()
		assert_int(_shown_triangles(model)).is_equal(triangles)
		assert_int(_shown_meshes(model).size()).is_less(draws / 2)


func test_painted_tower_gains_its_tier_details_after_an_upgrade() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_painted_style(true)
	TowerMeshMerger.finish_pending()
	var before: int = _shown_triangles(_model)
	_model.set_tier(4)
	TowerMeshMerger.finish_pending()
	assert_int(_shown_triangles(_model)).is_greater(before)


func test_equal_towers_share_mesh_and_material() -> void:
	var twin: TowerModel3D = auto_free(TowerModel3D.new())
	add_child(twin)
	for model: TowerModel3D in [_model, twin]:
		model.build(&"octagon", &"siege", 2, 1.0, 7)
		model.set_painted_style(true)
	TowerMeshMerger.finish_pending()
	var a: Array[MeshInstance3D] = _shown_meshes(_model)
	var b: Array[MeshInstance3D] = _shown_meshes(twin)
	assert_int(a.size()).is_equal(b.size())
	for i: int in a.size():
		assert_object(a[i].mesh).is_same(b[i].mesh)
		assert_object(a[i].material_override).is_same(b[i].material_override)


func test_every_kit_material_fits_the_merge_table() -> void:
	var pieces: Array[Node3D] = []
	for file: String in ResourceLoader.list_directory(TowerModel3D.PIECE_DIR):
		if file.get_extension() != "gltf":
			continue
		var piece: Node3D = auto_free((load(TowerModel3D.PIECE_DIR + file) as PackedScene).instantiate())
		TowerMeshMerger.merge(piece, TowerModel3D.PIECE_DIR + file, 4, null)
		pieces.append(piece)
	assert_int(TowerMeshMerger._parts.size()).is_less_equal(TowerMeshMerger.MAX_PARTS)
	TowerMeshMerger.finish_pending()
	for piece: Node3D in pieces:
		assert_object(piece.find_child(TowerMeshMerger.NODE_NAME, true, false)).override_failure_message(piece.name).is_not_null()


# --- idle details: gems and cloth (2026-12-30) ----------------------------------

func _gem_transforms() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for gem: Node in _named(_model, "Gem?"):
		out.append((gem as Node3D).transform)
	return out


func test_gems_turn_and_bob_near_where_they_belong() -> void:
	for crown: StringName in [&"arcane", &"frost", &"top_tiered"]:
		_model.build(&"octagon", crown, 1, 1.0, 7)
		var rest: Array[Transform3D] = _gem_transforms()
		assert_int(rest.size()).is_equal(3 if crown == &"arcane" else 1)
		for i: int in 40:
			_model._process(0.1)
			var now: Array[Transform3D] = _gem_transforms()
			for g: int in rest.size():
				assert_float(now[g].origin.distance_to(rest[g].origin)).is_less_equal(TowerModel3D.GEM_BOB_HEIGHT + 0.001)
				assert_vector(now[g].basis.y).is_equal_approx(rest[g].basis.y, Vector3.ONE * 0.001)  # keeps its lean
		assert_bool(_gem_transforms()[0].basis.is_equal_approx(rest[0].basis)).is_false()


func test_gems_rest_with_reduce_motion() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_model.build(&"octagon", &"arcane", 1, 1.0, 7)
	var rest: Array[Transform3D] = _gem_transforms()
	_model._process(0.7)
	var after: Array[Transform3D] = _gem_transforms()
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)
	assert_array(after).is_equal(rest)


## Names of the meshes under `root` that wear the cloth shader.
func _fluttering(root: Node) -> Array[String]:
	var out: Array[String] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var m := (node as MeshInstance3D).get_active_material(0) as ShaderMaterial
		if m != null and m.shader == TowerModel3D.PAINTED_CLOTH_SHADER:
			out.append(String(node.name))
	return out


func test_only_flags_and_banners_flutter() -> void:
	_model.build(&"stump", &"top_stump", 1, 1.0, 7)
	_model.set_painted_style(true)
	_model.set_rank(3, false)
	assert_array(_fluttering(_model)).contains_exactly_in_any_order(["Crown_pennant", "Crown_pennant_red", "Crown_gold", "rank_1_pennant"])


func test_flags_hang_still_with_reduce_motion() -> void:
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, true)
	_model.build(&"stump", &"top_stump", 1, 1.0, 7)
	_model.set_painted_style(true)
	_model.set_rank(1, false)
	var moving: Array[String] = _fluttering(_model)
	ProjectSettings.set_setting(ReduceMotion.SETTING_KEY, false)
	assert_array(moving).is_empty()


## The import settings must leave the cloth its fine mesh: a simplified level of
## detail would turn a flag back into a stiff board. The pole's edge stays put.
func test_flag_is_held_at_the_pole_and_keeps_its_mesh() -> void:
	_model.build(&"octagon", &"siege", 1, 1.0, 7)
	_model.set_rank(1, false)
	var mesh := (_named(_model, "rank_1_pennant")[0] as MeshInstance3D).mesh as ArrayMesh
	var corners: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var swings: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	assert_int(corners.size()).is_greater(100)
	for i: int in corners.size():
		if corners[i].x < 0.001:
			assert_float(swings[i].x).is_equal_approx(0.0, 0.001)
		elif corners[i].x > 0.45:
			assert_float(swings[i].x).is_equal_approx(0.09, 0.002)
	var config := ConfigFile.new()
	for piece: String in ["rank_1", "top_stump", "weapon_standard", "weapon_grandrally"]:
		config.load("res://assets/art/towers3d/%s.gltf.import" % piece)
		assert_bool(config.get_value("params", "meshes/generate_lods")).is_false()


func test_turning_crystals_have_facets_and_other_glows_do_not() -> void:
	_model.build(&"octagon", &"frost", 4, 1.0, 7)
	_model.set_painted_style(true)
	var facets: Array[bool] = []
	for name: String in ["Gem0", "Crown"]:
		var ice := _named(_model, name)[0].find_child(name + "_ice", true, false) as MeshInstance3D
		facets.append((ice.get_active_material(0) as ShaderMaterial).get_shader_parameter(&"facets"))
	assert_array(facets).contains_exactly([true, false])


## Merging (ADR-0050) must not stop the cloth or flatten the crystals.
func test_merged_tower_keeps_its_cloth_and_crystal_facets() -> void:
	_model.build(&"stump", &"top_stump", 1, 1.0, 7)
	_model.set_painted_style(true)
	TowerMeshMerger.finish_pending()
	var shown: Array[String] = []
	for mesh: MeshInstance3D in _shown_meshes(_model):
		shown.append(String(mesh.name))
	assert_array(shown).contains(["Crown_pennant", "Crown_gold", TowerMeshMerger.NODE_NAME])
	var twin: TowerModel3D = auto_free(TowerModel3D.new())
	add_child(twin)
	twin.build(&"octagon", &"frost", 4, 1.0, 7)
	twin.set_painted_style(true)
	TowerMeshMerger.finish_pending()
	assert_int(TowerMeshMerger._crystals.size()).is_greater(0)


# --- a crown of its own for every blueprint (2027-01-02) ------------------------

func test_every_blueprint_has_its_own_crown() -> void:
	var owners: Dictionary[StringName, StringName] = {}
	var all: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	for id: StringName in all:
		var data: TowerBlueprintData = all[id]
		var keys: Array[StringName] = TowerInstance.model_keys(data.foundation.archetype, data.foundation.component_id,
				data.weapon.component_id)
		if keys.is_empty():
			continue
		assert_bool(TowerModel3D.has_models(keys[0], keys[1])).override_failure_message(String(id)).is_true()
		assert_bool(owners.has(keys[1])).override_failure_message("%s looks like %s" % [id, owners.get(keys[1], &"")]).is_false()
		owners[keys[1]] = id


## Flags must face the player, so the towers that carry them never turn.
func test_support_crowns_hold_still() -> void:
	for crown: StringName in [&"top_stump", &"drum", &"lantern", &"top_tiered", &"standard", &"grandrally"]:
		var motion: TowerCrownMotion = TowerCrownMotion.for_crown(crown)
		assert_int(motion.idle_mode).override_failure_message(String(crown)).is_equal(TowerCrownMotion.IdleMode.NONE)
		assert_bool(motion.aims).is_false()


func test_gatehouse_and_headsman_cloth_moves_in_the_wind() -> void:
	for path: String in [GateVisual.MODEL_PATH, "res://assets/art/towers3d/weapon_headsman.gltf",
			"res://assets/art/towers3d/top_round.gltf"]:
		var model: Node = auto_free((load(path) as PackedScene).instantiate())
		var cloths: Array[Node] = model.find_children("*", "MeshInstance3D", true, false).filter(
				func(mesh: Node) -> bool: return TowerModel3D.flutters((mesh as MeshInstance3D).mesh, 0))
		assert_bool(cloths.is_empty()).override_failure_message("no moving cloth in %s" % path).is_false()


func test_only_glowing_flame_materials_flicker() -> void:
	var flame := StandardMaterial3D.new()
	flame.resource_name = "flame"
	assert_bool(TowerModel3D.is_fire(flame)).is_false()
	flame.emission_enabled = true
	assert_bool(TowerModel3D.is_fire(flame)).is_true()
	flame.resource_name = "rune"
	assert_bool(TowerModel3D.is_fire(flame)).is_false()
