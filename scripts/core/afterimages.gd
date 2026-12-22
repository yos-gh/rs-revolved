class_name Afterimages
extends RefCounted

## Afterimages on the tunnel, after the original's shadow(): a 0.4x copy at half alpha, pulled a
## third of the way toward the vanishing point and drawn on the background layer. Every copy is a
## child of its source and the shader maps it, so nothing has to be kept in sync by script.

const BackgroundDofUtil := preload("res://scripts/core/background_depth_of_field.gd")
const ModelBakerUtil := preload("res://scripts/core/model_baker.gd")
const VisualMaterialsUtil := preload("res://scripts/core/visual_materials.gd")
const MIX_SHADER := preload("res://assets/shaders/afterimage_mix.gdshader")
const ADD_SHADER := preload("res://assets/shaders/afterimage_add.gdshader")
const BAKED_SHADER := preload("res://assets/shaders/afterimage_baked.gdshader")

const SCALE := 0.4
const PULL := 1.0 / 3.0
const ALPHA := 0.5
# World height of the mapped copies; set to the background layer's shadow height.
const HEIGHT := 0.035 - 6.0
const CULL_MARGIN := 40.0
const NODE_NAME := "Afterimage"


## The afterimage of one jointed model: its parts shrink together around the model's origin.
class ModelAfterimage extends RefCounted:
	var copies: Array[MeshInstance3D] = []
	var materials: Array[ShaderMaterial] = []

	func set_origin(origin: Vector2) -> void:
		for material in materials:
			material.set_shader_parameter("model_origin", origin)

	func set_visible(value: bool) -> void:
		for copy in copies:
			if is_instance_valid(copy):
				copy.visible = value


static func attach_to_model(root: Node3D, origin: Vector2) -> ModelAfterimage:
	var afterimage := ModelAfterimage.new()
	var baked_material: ShaderMaterial = null
	for source in _model_meshes(root):
		var material: ShaderMaterial
		if ModelBakerUtil.is_baked(source):
			if baked_material == null:
				baked_material = baked()
				afterimage.materials.append(baked_material)
			material = baked_material
		else:
			material = flat_copy_of(source.material_override)
			afterimage.materials.append(material)
		var copy := copy_of(source.mesh, material)
		copy.sorting_offset = source.sorting_offset
		copy.sorting_use_aabb_center = source.sorting_use_aabb_center
		source.add_child(copy)
		afterimage.copies.append(copy)
	for material in afterimage.materials:
		material.set_shader_parameter("use_model_origin", true)
	afterimage.set_origin(origin)
	return afterimage


static func _model_meshes(node: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for child in node.get_children():
		if bool(child.get_meta(ModelBakerUtil.META_NO_AFTERIMAGE, false)):
			continue
		var mesh := child as MeshInstance3D
		if mesh != null and (mesh.mesh != null or ModelBakerUtil.is_baked(mesh)):
			meshes.append(mesh)
		meshes.append_array(_model_meshes(child))
	return meshes


static func copy_of(mesh: Mesh, material: Material) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.name = NODE_NAME
	copy.mesh = mesh
	copy.material_override = material
	prepare(copy)
	return copy


static func prepare(copy: GeometryInstance3D) -> void:
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves the copy toward the vanishing point, away from the source's bounds.
	copy.extra_cull_margin = CULL_MARGIN
	BackgroundDofUtil.assign_layer(copy, BackgroundDofUtil.AFTERIMAGE_LAYER)


# The mapping material for a source that is not baked: its flat colour at reduced alpha.
static func flat_copy_of(source: Material) -> ShaderMaterial:
	var color := Color.TRANSPARENT
	var additive := false
	var shader_mat := source as ShaderMaterial
	if shader_mat != null:
		for param in ["face_color", "line_color"]:
			var value = shader_mat.get_shader_parameter(param)
			if value is Color:
				color = value
		additive = shader_mat.shader == VisualMaterialsUtil.EMISSIVE_OUTLINE_SHADER
	var std_mat := source as BaseMaterial3D
	if std_mat != null:
		color = std_mat.albedo_color
		additive = std_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
	return flat(color, additive)


static func flat(color: Color, additive: bool) -> ShaderMaterial:
	var material := mapping_material(ADD_SHADER if additive else MIX_SHADER)
	set_flat_color(material, color)
	return material


static func set_flat_color(material: ShaderMaterial, color: Color) -> void:
	color.a *= ALPHA
	material.set_shader_parameter("color", color)


static func baked() -> ShaderMaterial:
	var material := mapping_material(BAKED_SHADER)
	material.set_shader_parameter("opacity", ALPHA)
	return material


static func mapping_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("pull", PULL)
	material.set_shader_parameter("shrink", SCALE)
	material.set_shader_parameter("height", HEIGHT)
	return material
