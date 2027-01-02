extends GdUnitTestSuite
## The art pipeline's gate (ADR-0049): every shipped model and texture stays inside its
## folder's budget and has the import settings its use needs. A failure names the file.
## Raise a budget only together with the ADR.

const ART: String = "res://assets/art/"
## Models with a flag: a simplified level of detail would make the cloth a stiff board.
const CLOTH_MODELS: Array[String] = ["towers3d/rank_1.gltf", "towers3d/top_stump.gltf",
	"towers3d/weapon_standard.gltf", "towers3d/weapon_grandrally.gltf", "towers3d/weapon_headsman.gltf",
	"towers3d/top_round.gltf", "towers3d/top_triangle.gltf", "props3d/gatehouse.gltf"]
## Folder -> [most triangles in one model, most surfaces (each is a draw call), needs LODs].
## The town is seen from one fixed distance, so its buildings carry no LODs (ADR-0047).
const MODEL_BUDGETS: Dictionary[String, Array] = {
	"hd2d/kit": [500, 4, true],
	"props3d": [12000, 20, true],
	"sanctuary/town3d": [10000, 1, false],
	"towers3d": [12000, 32, true],
	"units3d": [95000, 3, true],
	"units3d/gear": [40000, 1, true],
}
const MAX_TEXTURE_PX: int = 2048
## Older 2D sheets, kept as the fallback for 3D units; nothing new belongs here.
const OVERSIZED_LEGACY: Array[String] = ["monsters/"]
## Textures drawn on 3D surfaces: without mipmaps they shimmer at game size.
const MIPMAPPED: Array[String] = ["hd2d/pbr", "towers3d/textures", "units3d", "units3d/gear"]


func _files(folder: String, extensions: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(ART + folder):
		if file.get_extension() in extensions:
			out.append(folder.path_join(file))
	return out


func _model_json(path: String) -> Dictionary:
	if path.get_extension() == "gltf":
		return JSON.parse_string(FileAccess.get_file_as_string(path))
	# GLB: a 12-byte header, then the JSON chunk's length, type and bytes.
	var file := FileAccess.open(path, FileAccess.READ)
	file.seek(12)
	var length: int = file.get_32()
	file.seek(20)
	return JSON.parse_string(file.get_buffer(length).get_string_from_utf8())


func _import_setting(path: String, key: String) -> Variant:
	var config := ConfigFile.new()
	config.load(path + ".import")
	return config.get_value("params", key, null)


func test_models_stay_inside_their_folder_budget() -> void:
	var problems: Array[String] = []
	for folder: String in MODEL_BUDGETS:
		var budget: Array = MODEL_BUDGETS[folder]
		var files: Array[String] = _files(folder, ["glb", "gltf"])
		assert_array(files).override_failure_message("no models found in " + folder).is_not_empty()
		for file: String in files:
			var json: Dictionary = _model_json(ART + file)
			var triangles: int = 0
			var surfaces: int = 0
			for mesh: Dictionary in json.get("meshes", []):
				for part: Dictionary in mesh["primitives"]:
					var source: int = int(part.get("indices", part["attributes"]["POSITION"]))
					triangles += int(json["accessors"][source]["count"]) / 3
					surfaces += 1
			if triangles > budget[0]:
				problems.append("%s: %d triangles, budget %d" % [file, triangles, budget[0]])
			if surfaces > budget[1]:
				problems.append("%s: %d surfaces, budget %d" % [file, surfaces, budget[1]])
			if budget[2] and not CLOTH_MODELS.has(file) and _import_setting(ART + file, "meshes/generate_lods") != true:
				problems.append("%s: LODs are off" % file)
	assert_array(problems).is_empty()


func test_textures_on_3d_surfaces_have_mipmaps() -> void:
	var problems: Array[String] = []
	for folder: String in MIPMAPPED:
		for file: String in _files(folder, ["png"]):
			if _import_setting(ART + file, "mipmaps/generate") != true:
				problems.append(file)
	assert_array(problems).is_empty()


func test_no_new_texture_is_larger_than_the_limit() -> void:
	var problems: Array[String] = []
	var folders: Array[String] = [""]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(ART + folder):
			folders.append(folder.path_join(sub))
		for file: String in _files(folder, ["png"]):
			if OVERSIZED_LEGACY.any(func(prefix: String) -> bool: return file.begins_with(prefix)):
				continue
			# The size sits at a fixed place in a PNG: width at byte 16, height at 20.
			var png := FileAccess.open(ART + file, FileAccess.READ)
			png.big_endian = true
			png.seek(16)
			var longest: int = maxi(png.get_32(), png.get_32())
			if longest > MAX_TEXTURE_PX:
				problems.append("%s: %d px" % [file, longest])
	assert_array(problems).is_empty()
