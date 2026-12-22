class_name ShaderWarmup
extends Node3D

## Draws every gameplay shader once while the game starts. The renderer compiles a shader the first
## time it is drawn, which would otherwise freeze the action whenever something new appears. The
## stand-in is a triangle with all corners on one point, so nothing shows.

const AfterimagesUtil := preload("res://scripts/core/afterimages.gd")

const FRAMES := 2
# Any height between the floor and the camera does.
const HEIGHT := 0.4

var _mesh: ArrayMesh
var _frames_left := FRAMES


func _init() -> void:
	name = "ShaderWarmup"
	position.y = HEIGHT
	var point := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = point
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _process(_delta: float) -> void:
	_frames_left -= 1
	if _frames_left < 0:
		queue_free()


func add_single(material: Material, afterimage := false) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	_add(instance, material, afterimage)


# Instanced drawing compiles separately from single meshes.
func add_instanced(material: Material, afterimage := false) -> void:
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = MultiMesh.new()
	instance.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	instance.multimesh.mesh = _mesh
	instance.multimesh.instance_count = 1
	instance.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	_add(instance, material, afterimage)


func _add(instance: GeometryInstance3D, material: Material, afterimage: bool) -> void:
	instance.material_override = material
	instance.custom_aabb = AABB(Vector3.ONE * -0.5, Vector3.ONE)
	if afterimage:
		AfterimagesUtil.prepare(instance)
	else:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
