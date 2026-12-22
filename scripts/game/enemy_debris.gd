class_name EnemyDebris
extends MultiMeshInstance3D

## The burst of plates and shards an enemy breaks into. The boxes' flights are fixed at spawn and
## played back by debris.gdshader from the shared effect clock, so a burst costs one draw (plus
## one for its afterimage) and no work per frame.

const AfterimagesUtil := preload("res://scripts/core/afterimages.gd")
const DEBRIS_SHADER := preload("res://assets/shaders/debris.gdshader")
const AFTERIMAGE_SHADER := preload("res://assets/shaders/debris_afterimage.gdshader")

# Height the burst is sorted at among other translucent things.
const SORT_HEIGHT := 0.36
enum Look { PLATE, SHARD, ACCENT_PLATE, ACCENT_SHARD }

static var _box: BoxMesh


# `clock` is the effect clock at the start of this frame.
func setup(pos: Vector2, color: Color, radius: float, accent_color: Color, accent_ratio: float, clock: float) -> void:
	name = "EnemyDestroyEffect"
	var size_factor := clampf(radius / 0.36, 0.75, 3.0)
	var piece_count := clampi(4 + int(ceil(size_factor * 4.0)), 6, 18)
	var accent_step := maxi(1, roundi(1.0 / accent_ratio)) if accent_ratio > 0.0 else 0
	var data := PackedFloat32Array()
	for i in range(piece_count):
		var is_plate := i % 2 == 0
		var look := Look.PLATE if is_plate else Look.SHARD
		if accent_step > 0 and i % accent_step == 0:
			look = Look.ACCENT_PLATE if is_plate else Look.ACCENT_SHARD
		_append_piece(data, pos, TAU * float(i) / float(piece_count), size_factor, is_plate, look)

	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _box
	multimesh.instance_count = piece_count
	multimesh.buffer = data
	var reach := 3.0 * size_factor
	multimesh.custom_aabb = AABB(Vector3(pos.x - reach, 0.0, pos.y - reach), Vector3(reach * 2.0, SORT_HEIGHT, reach * 2.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var fade_time := 0.76 * clampf(sqrt(size_factor), 0.85, 1.45)
	var looks := [
		_look(color, clampf(0.30 + size_factor * 0.09, 0.34, 0.66)),
		_look(color, clampf(0.38 + size_factor * 0.10, 0.42, 0.76)),
		_look(accent_color, 0.50),
		_look(accent_color, 0.64),
	]
	var material := ShaderMaterial.new()
	material.shader = DEBRIS_SHADER
	material.set_shader_parameter("glow", PackedFloat32Array([0.86 + size_factor * 0.18, 0.95 + size_factor * 0.22, 1.02, 1.16]))
	material_override = material
	var afterimage := MultiMeshInstance3D.new()
	afterimage.name = AfterimagesUtil.NODE_NAME
	afterimage.multimesh = multimesh
	afterimage.material_override = AfterimagesUtil.mapping_material(AFTERIMAGE_SHADER)
	AfterimagesUtil.prepare(afterimage)
	add_child(afterimage)
	for target: ShaderMaterial in [material, afterimage.material_override]:
		target.set_shader_parameter("spawn_time", clock)
		target.set_shader_parameter("fade_time", fade_time)
		target.set_shader_parameter("looks", looks)

	tree_entered.connect(func() -> void:
		var life := create_tween()
		life.tween_interval(fade_time)
		life.tween_callback(queue_free), CONNECT_ONE_SHOT)


# One instance as laid out in debris.gdshaderinc: the four matrix columns, colour, custom data.
func _append_piece(data: PackedFloat32Array, pos: Vector2, base_angle: float, size_factor: float, is_plate: bool, look: Look) -> void:
	var size: Vector3
	if is_plate:
		var plate_size := randf_range(0.24, 0.42) * sqrt(size_factor)
		size = Vector3(plate_size, 0.010, plate_size)
	else:
		var long_side := randf_range(0.24, 0.48) * size_factor
		var short_side := randf_range(0.08, 0.16) * sqrt(size_factor)
		size = Vector3(short_side, randf_range(0.025, 0.055), long_side)
	var angle := base_angle + randf_range(-0.22, 0.22)
	var direction := Vector2.from_angle(angle)
	var start_offset := direction * randf_range(0.04, 0.20) * size_factor
	var start := Vector3(pos.x + start_offset.x, 0.36 + randf_range(-0.10, 0.14), pos.y + start_offset.y)
	var rotation_start := Vector3(randf_range(-0.35, 0.35), angle + randf_range(-0.45, 0.45), randf_range(-0.30, 0.30))
	var end_offset := direction * randf_range(1.10, 2.30) * size_factor
	var duration := randf_range(0.38, 0.62) * clampf(sqrt(size_factor), 0.85, 1.40)
	var end := Vector3(pos.x + end_offset.x, randf_range(0.16, 0.36), pos.y + end_offset.y)
	var turn := Vector3(randf_range(-2.2, 2.2), randf_range(1.6, 4.4), randf_range(-2.2, 2.2))
	var end_scale := Vector2(randf_range(0.45, 0.85), randf_range(0.45, 0.85))
	data.append_array([
		start.x, end.x, rotation_start.x, turn.x,
		start.y, end.y, rotation_start.y, turn.y,
		start.z, end.z, rotation_start.z, turn.z,
		end_scale.x, end_scale.y, float(look), 0.0,
		size.x, size.y, size.z, duration,
	])


static func _look(color: Color, alpha: float) -> Vector4:
	return Vector4(color.r, color.g, color.b, alpha)
