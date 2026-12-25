class_name ModelBaker
extends RefCounted

## Models are built from many small meshes (a face or a glowing edge each) with a material per
## piece, which is easy to edit but costs a draw call and a node per piece. The baker merges every
## piece that moves together into one mesh that carries colour, alpha and blend mode per vertex,
## drawn by baked_model.gdshader in a single call.

const VisualMaterialsUtil := preload("res://scripts/core/visual_materials.gd")
const BAKED_SHADER := preload("res://assets/shaders/baked_model.gdshader")

const VERTEX_FORMAT := (
	(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
)
const BAKED_NAME := "Baked"
# Meta keys understood on source pieces.
const META_KEEP := "bake_keep"
const META_LINE_INDEX := "bake_line_index"
const META_NO_AFTERIMAGE := "skip_model_shadow"
# Meta on the baked meshes of a leaning part: [mesh, sorting offset] for each lean direction.
const META_LEAN_VIEWS := "lean_views"
const LEAN_DIRECTIONS := 24

static var _shared_material: ShaderMaterial
static var _unit_box: Array


# Merges the pieces under `root` in place. Nodes in `moving` keep their identity (scripts animate
# them), so each gets its own mesh; every other node is folded into the closest one above it.
# `leaning` describes nodes that lean over, see _bake_leaning.
static func bake(root: Node3D, moving: Array = [], leaning := {}) -> void:
	var owners := {root: true}
	for node in moving:
		owners[node] = true
	var pieces := {}
	_collect(root, root, Transform3D.IDENTITY, owners, pieces, false)
	for owner_node in pieces:
		if leaning.has(owner_node):
			_bake_leaning(owner_node, pieces[owner_node], leaning[owner_node])
		else:
			_add_baked(owner_node, BAKED_NAME).mesh = _mesh_from_pieces(_back_to_front(pieces[owner_node]))
	_prune(root, owners)


# Which piece of a leaning part lies on top depends on the way it leans, so it gets a mesh per
# direction (see lean_toward). It is also cut in two at the height of the parts standing in it,
# which then show between the halves. `lean` is {angle, cut height in the part's units, scale to
# world units}.
static func _bake_leaning(node: Node3D, pieces: Array, lean: Dictionary) -> void:
	var lower_views := []
	var upper_views := []
	for direction in range(LEAN_DIRECTIONS):
		var side := Vector2.from_angle(TAU * direction / LEAN_DIRECTIONS) * sin(lean.angle)
		var up := Vector3(side.x, cos(lean.angle), side.y)
		var ordered := _back_to_front(pieces, up)
		var cut := 0
		while cut < ordered.size() and _top(ordered[cut].bounds, up) < lean.cut:
			cut += 1
		lower_views.append(_lean_view(ordered.slice(0, cut), up, lean.scale))
		upper_views.append(_lean_view(ordered.slice(cut), up, lean.scale))
	for half in [[BAKED_NAME, lower_views], [BAKED_NAME + "Upper", upper_views]]:
		var baked := _add_baked(node, half[0])
		# The box around a whole tilted half reaches higher than any piece in it.
		baked.sorting_use_aabb_center = false
		baked.set_meta(META_LEAN_VIEWS, half[1])
	lean_toward(node, Basis.IDENTITY)


# The mesh with the height it sorts at: the top of its highest piece above the node, in world units.
static func _lean_view(pieces: Array, up: Vector3, scale: float) -> Array:
	if pieces.is_empty():
		return [null, 0.0]
	var highest: float = pieces.map(func(piece: Dictionary) -> float: return _top(piece.bounds, up)).max()
	return [_mesh_from_pieces(pieces), highest * scale]


static func _add_baked(node: Node3D, baked_name: String) -> MeshInstance3D:
	var baked := MeshInstance3D.new()
	baked.name = baked_name
	baked.material_override = shared_material()
	baked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(baked)
	return baked


# Shows the meshes sorted for the way a leaning part currently faces.
static func lean_toward(node: Node3D, world_basis: Basis) -> void:
	# The camera's up axis as seen by the part.
	var direction := posmod(roundi(atan2(world_basis.z.y, world_basis.x.y) / TAU * LEAN_DIRECTIONS), LEAN_DIRECTIONS)
	for baked in baked_meshes(node):
		if not baked.has_meta(META_LEAN_VIEWS):
			continue
		var view: Array = baked.get_meta(META_LEAN_VIEWS)[direction]
		if baked.mesh == view[0]:
			continue
		_show_view(baked, view)
		for copy in baked.get_children():
			_show_view(copy as MeshInstance3D, view)


static func _show_view(instance: MeshInstance3D, view: Array) -> void:
	instance.mesh = view[0]
	instance.sorting_offset = view[1]


# The merged meshes of a whole model for MultiMesh batches, one per look. The model is left
# untouched. Batched models bank and overlap, so there is no fixed height order inside one mesh;
# with a batch per look, the engine keeps the faces of a crowd under its edges.
static func batch_meshes(model: Node3D) -> Array[ArrayMesh]:
	var pieces := {}
	_collect(model, model, model.transform, {model: true}, pieces, false, false)
	var looks := {}
	for piece in pieces.get(model, []):
		var look := [piece.color, piece.additive, piece.extra]
		if not looks.has(look):
			looks[look] = []
		looks[look].append(piece)
	var meshes: Array[ArrayMesh] = []
	for group in looks.values():
		meshes.append(_mesh_from_pieces(group))
	return meshes


# Splits a model into as few draw layers as its materials allow, back to front, keeping the
# original materials. For models that stay level, so one instance buffer can serve every layer.
# Unless `by_height`, pieces of one look are gathered whatever their height.
static func material_layers(model: Node3D, by_height := true) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	_collect_layer_pieces(model, model.transform, pieces)
	var ordered: Array = _back_to_front(pieces) if by_height else pieces
	var layers: Array[Dictionary] = []
	for piece in ordered:
		if layers.is_empty() or layers.back().look != piece.look:
			layers.append({"look": piece.look, "material": piece.material, "pieces": []})
		layers.back().pieces.append(piece)
	for layer in layers:
		layer.mesh = merged_mesh(layer.pieces)
	return layers


static func _collect_layer_pieces(node: Node3D, to_root: Transform3D, pieces: Array[Dictionary]) -> void:
	for piece in mesh_pieces(node, to_root):
		var material := (piece.node as MeshInstance3D).material_override as ShaderMaterial
		piece.material = material
		piece.bounds = _bounds(piece.mesh, piece.transform)
		piece.look = [material.shader, material.render_priority, material.get_shader_parameter("face_color"), material.get_shader_parameter("line_color")]
		pieces.append(piece)


# Every mesh under `node`, children before their parent, as [{node, mesh, transform}].
static func mesh_pieces(node: Node3D, to_root := Transform3D.IDENTITY) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for child in node.get_children():
		var child_3d := child as Node3D
		if child_3d == null:
			continue
		var transform := to_root * child_3d.transform
		pieces.append_array(mesh_pieces(child_3d, transform))
		var mesh := child as MeshInstance3D
		if mesh != null and mesh.mesh != null:
			pieces.append({"node": mesh, "mesh": mesh.mesh, "transform": transform})
	return pieces


# Merges plain geometry (positions only) of [{mesh, transform}] pieces.
static func merged_mesh(pieces: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for piece in pieces:
		var arrays := _surfaces(piece.mesh)[0]
		var offset := vertices.size()
		vertices.append_array((piece.transform as Transform3D) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		for index in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
			indices.append(offset + index)
	var merged := []
	merged.resize(Mesh.ARRAY_MAX)
	merged[Mesh.ARRAY_VERTEX] = vertices
	merged[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	return mesh


static func shared_material() -> ShaderMaterial:
	if _shared_material == null:
		_shared_material = new_material()
	return _shared_material


static func new_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BAKED_SHADER
	return material


static func baked_meshes(node: Node3D) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for child in node.get_children():
		var mesh := child as MeshInstance3D
		if mesh != null and is_baked(mesh):
			meshes.append(mesh)
	return meshes


static func set_baked_material(node: Node3D, material: Material) -> void:
	for mesh in baked_meshes(node):
		mesh.material_override = material


static func is_baked(mesh: MeshInstance3D) -> bool:
	return mesh.name.begins_with(BAKED_NAME)


static func _collect(node: Node, owner_node: Node, to_owner: Transform3D, owners: Dictionary, pieces: Dictionary, no_afterimage: bool, detach := true) -> void:
	for child in node.get_children():
		var child_3d := child as Node3D
		if child_3d == null:
			continue
		var child_owner := owner_node
		var child_transform := to_owner * child_3d.transform
		if owners.has(child):
			child_owner = child
			child_transform = Transform3D.IDENTITY
		var child_skips := no_afterimage or bool(child_3d.get_meta(META_NO_AFTERIMAGE, false))
		_collect(child, child_owner, child_transform, owners, pieces, child_skips, detach)
		var mesh := child as MeshInstance3D
		if mesh == null or not _is_bakeable(mesh):
			continue
		if not pieces.has(child_owner):
			pieces[child_owner] = []
		pieces[child_owner].append(_piece(mesh, child_transform, child_skips))
		if not detach:
			continue
		if owners.has(child):
			# An animated piece stays as the joint its own baked mesh hangs from.
			mesh.mesh = null
		else:
			mesh.set_meta("baked_piece", true)


static func _is_bakeable(mesh: MeshInstance3D) -> bool:
	if mesh.mesh == null or mesh.has_meta(META_KEEP):
		return false
	var material := mesh.material_override as ShaderMaterial
	return material != null and material.render_priority == 0 and material.shader in [
		VisualMaterialsUtil.FLAT_TRANSPARENT_SHADER,
		VisualMaterialsUtil.EMISSIVE_OUTLINE_SHADER,
		VisualMaterialsUtil.TRANSPARENT_OUTLINE_SHADER,
	]


static func _piece(mesh: MeshInstance3D, transform: Transform3D, no_afterimage: bool) -> Dictionary:
	var material := mesh.material_override as ShaderMaterial
	var is_face := material.shader == VisualMaterialsUtil.FLAT_TRANSPARENT_SHADER
	var color: Color = material.get_shader_parameter("face_color" if is_face else "line_color")
	var hit_alpha := -1.0
	if mesh.has_meta("hit_alpha_gain"):
		hit_alpha = minf(0.72, color.a + float(mesh.get_meta("hit_alpha_gain")))
	return {
		"surfaces": _surfaces(mesh.mesh),
		"transform": transform,
		"bounds": _bounds(mesh.mesh, transform),
		"color": color,
		"additive": material.shader == VisualMaterialsUtil.EMISSIVE_OUTLINE_SHADER,
		"hit_whiten": float(mesh.get_meta("hit_whiten", 0.0)),
		"hit_alpha": hit_alpha,
		"extra": -1.0 if no_afterimage else float(mesh.get_meta(META_LINE_INDEX, 0)),
	}


# The camera looks straight down and the engine sorts translucent meshes by the top of their
# bounding box, so merged pieces are put in that order too.
static func _back_to_front(pieces: Array, up := Vector3.UP) -> Array:
	var tops := pieces.map(func(piece: Dictionary) -> float:
		return snappedf(_top(piece.bounds, up), 0.00001))
	var order := range(pieces.size())
	order.sort_custom(func(a: int, b: int) -> bool: return a < b if tops[a] == tops[b] else tops[a] < tops[b])
	return order.map(func(index: int) -> Dictionary: return pieces[index])


static func _top(bounds: PackedVector3Array, up: Vector3) -> float:
	return up.dot(bounds[0]) + absf(up.dot(bounds[1])) + absf(up.dot(bounds[2])) + absf(up.dot(bounds[3]))


# Centre and the three half extents of a mesh's bounding box after `transform`.
static func _bounds(mesh: Mesh, transform: Transform3D) -> PackedVector3Array:
	var box := mesh.get_aabb()
	return PackedVector3Array([
		transform * box.get_center(),
		transform.basis.x * box.size.x * 0.5,
		transform.basis.y * box.size.y * 0.5,
		transform.basis.z * box.size.z * 0.5,
	])


static func _mesh_from_pieces(pieces: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedFloat32Array()
	var traits := PackedFloat32Array()
	var indices := PackedInt32Array()
	for piece in pieces:
		var transform: Transform3D = piece.transform
		var color: Color = piece.color
		for arrays: Array in piece.surfaces:
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var offset := vertices.size()
			vertices.append_array(transform * points)
			for _index in range(points.size()):
				colors.append_array([color.r, color.g, color.b, color.a])
				traits.append_array([1.0 if piece.additive else 0.0, piece.hit_whiten, piece.hit_alpha, piece.extra])
			for index in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
				indices.append(offset + index)
	var baked := []
	baked.resize(Mesh.ARRAY_MAX)
	baked[Mesh.ARRAY_VERTEX] = vertices
	baked[Mesh.ARRAY_CUSTOM0] = colors
	baked[Mesh.ARRAY_CUSTOM1] = traits
	baked[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, baked, [], {}, VERTEX_FORMAT)
	return mesh


# The arrays of every surface. The engine reads them back from the GPU, which is slow in browsers, so
# each piece is read once and boxes, by far the most common, are scaled from a single one.
static func _surfaces(mesh: Mesh) -> Array[Array]:
	var box := mesh as BoxMesh
	if box != null:
		if _unit_box.is_empty():
			_unit_box = BoxMesh.new().get_mesh_arrays()
		var arrays := _unit_box.duplicate()
		arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.from_scale(box.size), Vector3.ZERO) * (_unit_box[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		return [arrays]
	var surfaces: Array[Array] = []
	for surface in range(mesh.get_surface_count()):
		surfaces.append(mesh.surface_get_arrays(surface))
	return surfaces


# Drops the merged pieces and the grouping nodes they leave empty.
static func _prune(node: Node, owners: Dictionary) -> void:
	for child in node.get_children():
		_prune(child, owners)
		var is_piece := child.has_meta("baked_piece")
		var is_empty_group := child.get_class() == "Node3D" and child.get_child_count() == 0
		if not owners.has(child) and (is_piece or is_empty_group) and child.get_child_count() == 0:
			node.remove_child(child)
			child.free()
