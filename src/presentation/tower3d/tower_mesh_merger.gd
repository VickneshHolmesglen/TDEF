class_name TowerMeshMerger
extends RefCounted

## Draws each moving part of a painted tower as one mesh (ADR-0050). A kit tower is 10
## to 22 meshes, one per material; every one was a draw call, and one more in the shadow
## map. Here the meshes under a pivot (piece root, `Crown`, `Spin`, `Egg3`...) become one
## surface that carries its material's row in UV2.x, and one material per tower look
## holds the table. Equal parts of two towers share mesh and material, so the renderer
## can draw them together.
##
## The kit's own meshes stay in the tree, hidden: they are still its bounds and the
## source for the next tier. Merging takes up to 0.3 s the first time, so a worker thread
## does it: the tower draws its kit meshes until the merged ones are there. It keeps
## drawing them if merging is impossible (textures not readable, table full). Flags and
## banners always stay kit meshes: their cloth moves (painted_tower_cloth.gdshader).
##
## Example: TowerMeshMerger.merge(piece, PIECE_PATH, tier, skin)

const MERGED_SHADER: Shader = preload("res://src/shaders/painted_tower_merged.gdshader")
const TEXTURE_DIR: String = "res://assets/art/towers3d/textures/"
const NODE_NAME: String = "MergedPart"
## MAX_PARTS in painted_tower_body.gdshaderinc.
const MAX_PARTS: int = 64
const SURFACE_KINDS: Array[String] = ["", "metal", "rock", "wood"]
## Surface number of a turning crystal (painted_tower_body.gdshaderinc).
const CRYSTAL_KIND: int = 4
## Surface number of a flame, which flickers.
const FIRE_KIND: int = 5
## Meta on a piece: the [path, tier, look] it wants to be merged as.
const WISH: StringName = &"merge_wish"
## Time per frame for reading kit meshes and textures back, and the mark of a key in
## `_tasks` whose reads are still queued.
const READ_BUDGET_USEC: int = 7000
const READING: int = -1
const TIER_PREFIX: String = "Tier"

static var _textures: Texture2DArray = null
static var _layers: Dictionary[String, int] = {}  # texture path ("" = white) -> layer
static var _parts: Array[BaseMaterial3D] = []  # row -> one kit material that looks like it
static var _crystals: Dictionary[int, bool] = {}  # rows of turning crystals
static var _rows: Dictionary[String, int] = {}  # what a material looks like -> row
static var _meshes: Dictionary[String, ArrayMesh] = {}  # piece path | tier | pivot -> mesh
static var _materials: Dictionary[String, ShaderMaterial] = {}  # look id | still -> material
static var _looks: Dictionary[String, TowerSkinResource] = {}
static var _tasks: Dictionary[String, int] = {}  # what is being built -> worker task
static var _waiting: Array[WeakRef] = []  # pieces to merge once a task is done
static var _failed: bool = false
static var _reads: Array[Callable] = []
static var _results: Dictionary = {}
static var _results_lock := Mutex.new()


## Merges the meshes of `piece`, an instance of the kit file `path`, that show at `tier`.
## True if it is drawn merged now; false while that is still being built, or impossible.
## `path` names the look: pieces with other meshes need another one (GateVisual).
static func merge(piece: Node3D, path: String, tier: int, look: TowerSkinResource) -> bool:
	piece.set_meta(WISH, [path, tier, look])
	if _failed:
		return false
	if _textures == null:
		if not _tasks.has("textures"):
			_queue_textures()
	var pivots: Array[Node3D] = [piece]
	for node: Node in piece.find_children("*", "Node3D", true, false):
		if not (node is VisualInstance3D) and not String(node.name).begins_with(TIER_PREFIX):
			pivots.append(node as Node3D)
	var built: Dictionary[Node3D, ArrayMesh] = {}
	for pivot: Node3D in pivots:
		var key: String = "%s|%d|%s" % [path, tier, piece.get_path_to(pivot)]
		if _meshes.has(key):
			built[pivot] = _meshes[key]
		elif not _tasks.has(key):
			# Workers only calculate: engine reads from several threads at once came back empty.
			var sources: Array[Dictionary] = []
			_collect(pivot, Transform3D.IDENTITY, tier, sources)
			if sources.is_empty():
				_meshes[key] = null
				built[pivot] = null
			else:
				_tasks[key] = READING
				for source: Dictionary in sources:
					_queue_read(func() -> void:
						source["arrays"] = (source["mesh"] as Mesh).surface_get_arrays(source["surface"])
						source.erase("mesh"))
				_queue_read(_start.bind(key, _build.bind(sources)))
	_failed = _failed or _parts.size() > MAX_PARTS
	var ready: bool = not _failed and _textures != null and built.size() == pivots.size()
	for mesh_node: MeshInstance3D in _kit_meshes(piece):
		mesh_node.visible = not ready or _is_cloth(mesh_node)
	var material: ShaderMaterial = _material_for(look) if ready else null
	for pivot: Node3D in pivots:
		var shown: MeshInstance3D = pivot.get_node_or_null(NODE_NAME) as MeshInstance3D
		if shown == null and ready and built[pivot] != null:
			shown = MeshInstance3D.new()
			shown.name = NODE_NAME
			shown.layers = Hd2dScenery.RENDER_LAYER
			pivot.add_child(shown)
			# A jam, hit flash or cracks (GateVisual) that began on the kit meshes go on.
			var kit: MeshInstance3D = _kit_meshes(piece)[0]
			shown.material_overlay = kit.material_overlay
			var cracks: Variant = kit.get_instance_shader_parameter(&"cracks")
			if cracks != null:
				shown.set_instance_shader_parameter(&"cracks", cracks)
		if shown != null:
			shown.visible = ready
			if ready:
				shown.mesh = built[pivot]
				shown.material_override = material
	if not ready and not _failed:
		_waiting.append(weakref(piece))
	return ready


## Waits for everything being built and shows it (tests, screenshots).
static func finish_pending() -> void:
	while not _tasks.is_empty():
		while not _reads.is_empty():
			(_reads.pop_front() as Callable).call()
		if _tasks.is_empty():
			return
		var key: String = _tasks.keys()[0]
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_done(key)


## Reading a mesh or texture back from the graphics card is slow and only safe on the main
## thread, so queued reads run a few per frame.
static func _queue_read(step: Callable) -> void:
	_reads.append(step)
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.process_frame.is_connected(_run_reads):
		tree.process_frame.connect(_run_reads)


static func _run_reads() -> void:
	var until: int = Time.get_ticks_usec() + READ_BUDGET_USEC
	while not _reads.is_empty() and Time.get_ticks_usec() < until:
		(_reads.pop_front() as Callable).call()
	if _reads.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_run_reads)


## `work` must not touch nodes, meshes, textures or the tables here, only its arguments.
static func _start(key: String, work: Callable) -> void:
	_tasks[key] = WorkerThreadPool.add_task(func() -> void:
		var result: Variant = work.call()
		_results_lock.lock()
		_results[key] = result
		_results_lock.unlock()
		_collect_finished.call_deferred(key))


static func _collect_finished(key: String) -> void:
	if _tasks.has(key):  # finish_pending() may have been faster
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_done(key)


static func _done(key: String) -> void:
	_tasks.erase(key)
	_results_lock.lock()
	var result: Variant = _results[key]
	_results.erase(key)
	_results_lock.unlock()
	if key == "textures":
		var array := Texture2DArray.new()
		if array.create_from_images(result) == OK:
			_textures = array
		else:
			_failed = true
	else:
		_meshes[key] = (result as ImporterMesh).get_mesh()
	if not _tasks.is_empty():
		return
	var pieces: Array[WeakRef] = _waiting
	_waiting = []
	for ref: WeakRef in pieces:
		var piece: Node3D = ref.get_ref() as Node3D
		if piece != null and not piece.is_queued_for_deletion():
			var wish: Array = piece.get_meta(WISH)
			merge(piece, wish[0], wish[1], wish[2])


## True for a flag or banner, which is never merged.
static func _is_cloth(mesh_node: MeshInstance3D) -> bool:
	return TowerModel3D.flutters(mesh_node.mesh, 0)


static func _kit_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if node.name != NODE_NAME:
			out.append(node as MeshInstance3D)
	return out


## The meshes of `sources` as one surface with LODs. Runs on a worker thread.
static func _build(sources: Array[Dictionary]) -> ImporterMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var rows := PackedVector2Array()
	var indices := PackedInt32Array()
	for source: Dictionary in sources:
		var at: Transform3D = source["at"]
		var turn: Basis = at.basis.inverse().transposed()
		var arrays: Array = source["arrays"]
		var part_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var part_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var row := Vector2(source["row"], 0.0)
		var first: int = verts.size()
		for i: int in part_verts.size():
			verts.append(at * part_verts[i])
			normals.append((turn * part_normals[i]).normalized())
			rows.append(row)
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			indices.append(first + i)
	var merged := []
	merged.resize(Mesh.ARRAY_MAX)
	merged[Mesh.ARRAY_VERTEX] = verts
	merged[Mesh.ARRAY_NORMAL] = normals
	merged[Mesh.ARRAY_TEX_UV] = uvs
	merged[Mesh.ARRAY_TEX_UV2] = rows
	merged[Mesh.ARRAY_INDEX] = indices
	# Through ImporterMesh, so the part keeps LODs like the kit's imported meshes.
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, merged)
	importer.generate_lods(25.0, 60.0, [])
	return importer


## Lists the surfaces that move with `node` (none of a pivot below it).
static func _collect(node: Node, to_pivot: Transform3D, tier: int, into: Array[Dictionary]) -> void:
	for child: Node in node.get_children():
		if not (child is Node3D) or child.name == NODE_NAME:
			continue
		var at: Transform3D = to_pivot * (child as Node3D).transform
		if child is MeshInstance3D:
			var mesh: Mesh = (child as MeshInstance3D).mesh
			var crystal: bool = TowerModel3D.is_turning_crystal(child as MeshInstance3D)
			for s: int in 0 if _is_cloth(child as MeshInstance3D) else mesh.get_surface_count():
				into.append({"mesh": mesh, "surface": s, "at": at, "row": _row_for(mesh.surface_get_material(s) as BaseMaterial3D, crystal)})
			_collect(child, at, tier, into)
		elif String(child.name).begins_with(TIER_PREFIX) and String(child.name).trim_prefix(TIER_PREFIX).to_int() <= tier:
			_collect(child, at, tier, into)


## The table row of a kit material; equal materials of different files share one.
static func _row_for(material: BaseMaterial3D, crystal: bool) -> int:
	var facets: bool = crystal and material.emission_enabled
	var key: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [material.resource_name, _path_of(material.albedo_texture),
			material.albedo_color, material.metallic, material.roughness, material.emission_enabled,
			material.emission, material.emission_energy_multiplier, _path_of(material.emission_texture), facets]
	if not _rows.has(key):
		_rows[key] = _parts.size()
		if facets:
			_crystals[_parts.size()] = true
		_parts.append(material)
		for look_key: String in _materials:
			_fill(_materials[look_key], _looks[look_key], look_key.ends_with("|still"))
	return _rows[key]


static func _path_of(texture: Texture2D) -> String:
	return texture.resource_path if texture != null else ""


static func _material_for(look: TowerSkinResource) -> ShaderMaterial:
	var still: bool = ReduceMotion.enabled()
	var key: String = "%s|%s" % [look.skin_id if look != null else &"", "still" if still else "moving"]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = MERGED_SHADER
		material.set_shader_parameter(&"kit_tex", _textures)
		for kind: String in SURFACE_KINDS.slice(1):
			material.set_shader_parameter(StringName("surface_" + kind), Hd2dScenery.surface_texture(kind))
		if look != null:
			material.set_shader_parameter(&"skin_cover", look.cover)
		_materials[key] = material
		_looks[key] = look
		_fill(material, look, still)
	return _materials[key]


## Same rules as TowerModel3D._painted_for(), one row per kit material.
static func _fill(material: ShaderMaterial, look: TowerSkinResource, still: bool) -> void:
	var colors := PackedColorArray()
	var glows := PackedColorArray()
	var tints := PackedColorArray()
	var surfaces := PackedVector4Array()
	var layers := PackedVector4Array()
	for list: Variant in [colors, glows, tints, surfaces, layers]:
		list.resize(MAX_PARTS)
	for row: int in mini(_parts.size(), MAX_PARTS):
		var source: BaseMaterial3D = _parts[row]
		var surface: String = TowerModel3D.surface_for(source)
		var glint: float = 0.0
		colors[row] = source.albedo_color
		tints[row] = Color(0.0, 0.0, 0.0, 0.0)
		if source.emission_enabled:
			glows[row] = source.emission
		elif look != null:
			tints[row] = look.tint_for("cloth" if source.resource_name.contains("pennant") else surface)
			glint = look.glint if surface == "metal" and not still else 0.0
		var kind: int = SURFACE_KINDS.find(surface)
		if _crystals.has(row):
			kind = CRYSTAL_KIND
		elif TowerModel3D.is_fire(source) and not still:
			kind = FIRE_KIND
		surfaces[row] = Vector4(source.metallic, source.roughness, 1.0 if surface != "" else 0.0, kind)
		layers[row] = Vector4(_layers.get(_path_of(source.albedo_texture), 0), _layers.get(_path_of(source.emission_texture), 0),
				source.emission_energy_multiplier if source.emission_enabled else 0.0, glint)
	material.set_shader_parameter(&"part_color", colors)
	material.set_shader_parameter(&"part_glow", glows)
	material.set_shader_parameter(&"part_tint", tints)
	material.set_shader_parameter(&"part_surface", surfaces)
	material.set_shader_parameter(&"part_layers", layers)


## Queues reading the kit's textures, which must all be one size. Fills `_layers` (layer 0
## is white, for materials without a texture).
static func _queue_textures() -> void:
	_tasks["textures"] = READING
	_layers[""] = 0
	var images: Array[Image] = []
	for file: String in ResourceLoader.list_directory(TEXTURE_DIR):
		if file.get_extension() != "png":
			continue
		_queue_read(func() -> void:
			var image: Image = (load(TEXTURE_DIR + file) as Texture2D).get_image()
			if image == null or (not images.is_empty() and image.get_size() != images[0].get_size()):
				push_warning("[TowerMeshMerger] %s is unreadable or not the size of the other kit textures; towers stay unmerged" % file)
				_failed = true
				return
			images.append(image)
			_layers[TEXTURE_DIR + file] = images.size())
	_queue_read(func() -> void:
		if _failed or images.is_empty():
			_failed = true
			_tasks.erase("textures")
			return
		_start("textures", _prepare_textures.bind(images)))


## Brings `images` to one format with mipmaps and puts the white layer first. Runs on a
## worker thread.
static func _prepare_textures(images: Array[Image]) -> Array[Image]:
	for image: Image in images:
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		if not image.has_mipmaps():
			image.generate_mipmaps()
	var white := Image.create(images[0].get_width(), images[0].get_height(), true, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	white.generate_mipmaps()
	images.push_front(white)
	return images
