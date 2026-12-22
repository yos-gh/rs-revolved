class_name MultiMeshBatch
extends RefCounted

## Everything drawn for one kind of thing: a MultiMesh per draw layer, all showing the same
## instances. Only the first layer (`lead`) is written; the others mirror its buffer.

const MultiMeshStreamUtil := preload("res://scripts/core/multimesh_stream.gd")

var layers: Array[MultiMeshStreamUtil] = []
var lead: MultiMeshStreamUtil


func add_layer(layer_name: String, mesh: Mesh, material: Material, use_custom_data := false) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = use_custom_data
	multimesh.mesh = mesh
	var instance := MultiMeshInstance3D.new()
	instance.name = layer_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	layers.append(MultiMeshStreamUtil.new(instance))
	lead = layers[0]
	return instance


func begin() -> void:
	lead.begin()


func commit() -> void:
	# A batch that is already empty on screen needs no upload.
	if lead.count == 0 and not lead.instance.visible:
		return
	lead.commit()
	for index in range(1, layers.size()):
		layers[index].mirror(lead)


func clear() -> void:
	begin()
	commit()
