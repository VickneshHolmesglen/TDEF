class_name RuneEngraving
extends RefCounted

## Builds the glowing marks that imbued runes leave on worn 3D gear
## (design/quick-specs/rune-marks-2026-12-28.md, equipment-forge.md "The
## rune-imbuing moment"): one amber zigzag line per rune, never a brighter one.
##
## A mark is a thin copy of the gear's own triangles around it, bound to the
## same skeleton. Its place is measured on the gear at rest and stored in the
## copy's UVs, so it stays on the metal while the body moves. Meshes are kept
## per gear model and mark count, since every view of the hero wears the same.
##
## Example:
##     var shell: MeshInstance3D = RuneEngraving.build(sword_mesh, &"iron_sword", 2, true)

const SHADER: Shader = preload("res://src/shaders/rune_marks.gdshader")
## Half the height of a mark and its halo, in metres.
const REACH_M: float = 0.06
## On small gear (a circlet) a mark takes at most this share of its room.
const REACH_SHARE: float = 0.45
## Where the marks sit: shares of the gear's height, or of a weapon's length
## from the grip, which keeps them off the hand.
const WORN_SPAN: Vector2 = Vector2(0.12, 0.88)
const HELD_SPAN: Vector2 = Vector2(0.38, 0.92)
## Boots: up the shaft only, clear of the foot. Gear that starts this close to
## the ground (in metres) counts as boots.
const BOOT_SPAN: Vector2 = Vector2(0.42, 0.96)
const GROUND_M: float = 0.05
## Marks fade out where the surface turns this far toward the mark's axis (0
## upright, 1 flat on top); there a line would smear into a blot.
const FLAT_FROM: float = 0.6
const FLAT_TO: float = 0.88

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _material: ShaderMaterial = null


## A mesh with `count` marks for the gear mesh `source`, to be added beside it
## under the same skeleton; null when there is nothing to draw. `held`: a
## weapon, marked along its length instead of up its height.
static func build(source: MeshInstance3D, gear_id: StringName, count: int, held: bool) -> MeshInstance3D:
	if count <= 0 or source == null or source.mesh == null:
		return null
	var key: String = "%s:%d:%s" % [gear_id, count, held]
	if not _meshes.has(key):
		_meshes[key] = _engrave(source.mesh, count, held)
	if _meshes[key] == null:
		return null
	var shell := MeshInstance3D.new()
	shell.name = "runes_%s" % gear_id
	shell.mesh = _meshes[key]
	shell.skin = source.skin
	shell.transform = source.transform
	shell.layers = source.layers
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.material_override = _shared_material()
	return shell


## Centre of mark `index` of `count` along the span, 0..1.
## Example: `RuneEngraving.mark_share(0, 2, Vector2(0.0, 1.0))` -> 0.25
static func mark_share(index: int, count: int, span: Vector2) -> float:
	return lerpf(span.x, span.y, (float(index) + 0.5) / float(count))


static func _shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	_material.set_shader_parameter(&"motion", 0.0 if ReduceMotion.enabled() else 1.0)
	return _material


static func _engrave(source: Mesh, count: int, held: bool) -> ArrayMesh:
	var out_vertices := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_uv2 := PackedVector2Array()
	var out_colors := PackedColorArray()
	var out_bones := PackedInt32Array()
	var out_weights := PackedFloat32Array()
	for surface: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if vertices.is_empty() or normals.is_empty() or arrays[Mesh.ARRAY_BONES] == null:
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if bones.size() != vertices.size() * 4:
			continue  # every gear export uses four weights per vertex
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		else:
			indices.resize(vertices.size())
			for i: int in vertices.size():
				indices[i] = i
		var axis: Vector3 = _length_axis(vertices) if held else Vector3.UP
		# The line runs across the axis, on every side of the gear.
		var side: Vector3 = axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.UP).normalized()
		var across: Vector3 = side + axis.cross(side)
		var along := PackedFloat32Array()
		along.resize(vertices.size())
		var low: float = INF
		var high: float = -INF
		for i: int in vertices.size():
			along[i] = axis.dot(vertices[i])
			low = minf(low, along[i])
			high = maxf(high, along[i])
		var span: Vector2 = HELD_SPAN if held else (BOOT_SPAN if low < GROUND_M else WORN_SPAN)
		var room: float = (high - low) * (span.y - span.x) / float(count)
		var reach: float = minf(REACH_M, room * REACH_SHARE)
		for mark: int in count:
			var centre: float = lerpf(low, high, mark_share(mark, count, span))
			for t: int in range(0, indices.size() - 2, 3):
				var a: float = along[indices[t]] - centre
				var b: float = along[indices[t + 1]] - centre
				var c: float = along[indices[t + 2]] - centre
				if minf(a, minf(b, c)) > reach or maxf(a, maxf(b, c)) < -reach:
					continue
				for corner: int in 3:
					var i: int = indices[t + corner]
					out_vertices.append(vertices[i])
					out_normals.append(normals[i])
					out_colors.append(Color(1.0, 1.0, 1.0, 1.0 - smoothstep(FLAT_FROM, FLAT_TO, absf(normals[i].dot(axis)))))
					out_uv.append(Vector2(along[i] - centre, across.dot(vertices[i])))
					out_uv2.append(Vector2(float(mark), reach))
					for w: int in 4:
						out_bones.append(bones[i * 4 + w])
						out_weights.append(weights[i * 4 + w])
	if out_vertices.is_empty():
		return null
	var surface_arrays: Array = []
	surface_arrays.resize(Mesh.ARRAY_MAX)
	surface_arrays[Mesh.ARRAY_VERTEX] = out_vertices
	surface_arrays[Mesh.ARRAY_NORMAL] = out_normals
	surface_arrays[Mesh.ARRAY_TEX_UV] = out_uv
	surface_arrays[Mesh.ARRAY_COLOR] = out_colors
	surface_arrays[Mesh.ARRAY_TEX_UV2] = out_uv2
	surface_arrays[Mesh.ARRAY_BONES] = out_bones
	surface_arrays[Mesh.ARRAY_WEIGHTS] = out_weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
	return mesh


## The direction a weapon is longest in, pointing from the grip (the end nearer
## the body) to the tip: the main axis of its points, by power iteration. The
## body faces +X and holds its weapons upright beside it, so what reaches
## sideways (Z) is a crossbow's bow and not its length.
static func _length_axis(vertices: PackedVector3Array) -> Vector3:
	var middle := Vector3.ZERO
	for v: Vector3 in vertices:
		middle += v
	middle /= float(vertices.size())
	var axis := Vector3(1.0, 1.0, 0.0).normalized()
	for step: int in 12:
		var next := Vector3.ZERO
		for v: Vector3 in vertices:
			var d: Vector3 = v - middle
			next += d * d.dot(axis)
		next.z = 0.0
		if next.length_squared() < 0.0000001:
			return Vector3.UP
		axis = next.normalized()
	return axis if axis.x >= 0.0 else -axis
