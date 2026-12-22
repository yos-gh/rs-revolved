class_name MultiMeshStream
extends RefCounted

## Streams per-frame instance transforms into a TRANSFORM_3D MultiMesh with a single buffer upload.
## Capacity only grows and the drawn count is set through visible_instance_count, so a changing
## instance count does not reallocate the MultiMesh storage every frame.

const TRANSFORM_FLOATS := 12
const CUSTOM_FLOATS := 4
const MIN_CAPACITY := 16

var instance: MultiMeshInstance3D
var multimesh: MultiMesh
var buffer := PackedFloat32Array()
var count := 0

var _stride := TRANSFORM_FLOATS


func _init(target: MultiMeshInstance3D) -> void:
	instance = target
	multimesh = target.multimesh
	multimesh.instance_count = 0
	multimesh.visible_instance_count = 0
	_stride = TRANSFORM_FLOATS + (CUSTOM_FLOATS if multimesh.use_custom_data else 0)


func begin() -> void:
	count = 0


func add(transform: Transform3D) -> void:
	if count >= multimesh.instance_count:
		_grow()
	var o := count * _stride
	var basis := transform.basis
	var origin := transform.origin
	buffer[o] = basis.x.x
	buffer[o + 1] = basis.y.x
	buffer[o + 2] = basis.z.x
	buffer[o + 3] = origin.x
	buffer[o + 4] = basis.x.y
	buffer[o + 5] = basis.y.y
	buffer[o + 6] = basis.z.y
	buffer[o + 7] = origin.y
	buffer[o + 8] = basis.x.z
	buffer[o + 9] = basis.y.z
	buffer[o + 10] = basis.z.z
	buffer[o + 11] = origin.z
	count += 1


# An instance lying on the playfield: `facing` is the cosine and sine of its turn about the view
# axis. `custom` is only stored by streams whose MultiMesh carries custom data.
func add_planar(pos: Vector2, height: float, facing: Vector2, width_scale := 1.0, length_scale := 1.0, custom := 0.0) -> void:
	if count >= multimesh.instance_count:
		_grow()
	var o := count * _stride
	# The zero terms of the basis stay zero from the resize.
	buffer[o] = facing.x * width_scale
	buffer[o + 2] = facing.y * length_scale
	buffer[o + 3] = pos.x
	buffer[o + 5] = width_scale
	buffer[o + 7] = height
	buffer[o + 8] = -facing.y * width_scale
	buffer[o + 10] = facing.x * length_scale
	buffer[o + 11] = pos.y
	if _stride > TRANSFORM_FLOATS:
		buffer[o + 12] = custom
	count += 1


func commit() -> void:
	_upload(buffer)


# Draws the same instances as another stream, for a kind that needs several draw layers.
func mirror(source: MultiMeshStream) -> void:
	if multimesh.instance_count != source.multimesh.instance_count:
		multimesh.instance_count = source.multimesh.instance_count
	count = source.count
	# The buffer itself is not kept: a second reference would make the source copy it next frame.
	_upload(source.buffer)


func clear() -> void:
	begin()
	commit()


func _upload(data: PackedFloat32Array) -> void:
	multimesh.visible_instance_count = count
	# An empty batch would still cost a draw call, so hide the node instead.
	instance.visible = count > 0
	if count > 0:
		multimesh.buffer = data


func _grow() -> void:
	var capacity := maxi(MIN_CAPACITY, multimesh.instance_count * 2)
	buffer.resize(capacity * _stride)
	multimesh.instance_count = capacity
