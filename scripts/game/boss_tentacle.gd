class_name BossTentacle
extends Node3D

## The soft translucent cable between the boss core and a turret. The script only advances the
## waveform that runs through it; tentacle.gdshaderinc bends two static meshes into shape.

const FACE_SHADER := preload("res://assets/shaders/tentacle_face.gdshader")
const GLOW_SHADER := preload("res://assets/shaders/tentacle_glow.gdshader")

# SAMPLES and KNOTS match the constants in tentacle.gdshaderinc.
const SAMPLES := 72
# The waveform: each knot is a random peak, and knots travel from the core to the turret.
const KNOTS := 22
const KNOT_SPEED := 3.0
const KICK_RATE := 2.6
const KNOT_RESPONSE := 16.0
const SPIKE_CHANCE := 0.20
const SAME_SIGN_CHANCE := 0.22
const RIM_RATIO := 0.08
const FACE_PRIORITY := 7
const PULSES := 3
const PULSE_SIZE := Vector3(0.11, 0.006, 0.11)
# The meshes hold indices, not positions, so culling and sorting get a box around the whole field.
const BOUNDS := AABB(Vector3(-40.0, 0.0, -40.0), Vector3(80.0, 0.47, 80.0))

static var _face_mesh: ArrayMesh
static var _glow_mesh: ArrayMesh

# While the boss assembles, the tentacle reaches out from the core and only shows its grown part.
var grow := 1.0
# After the core falls, each tentacle crumbles away from its root toward the turret.
var cut := 0.0

var _time := 0.0
var _scroll := 0.0
var _values := PackedFloat32Array()
var _targets := PackedFloat32Array()
var _materials: Array[ShaderMaterial] = []


func setup(wave_seed: int) -> void:
	name = "BossCoreConnection"
	if _face_mesh == null:
		_face_mesh = _make_face_mesh()
		_glow_mesh = _make_glow_mesh()
	_add_part("Ribbon", _face_mesh, FACE_SHADER).render_priority = FACE_PRIORITY
	_add_part("Glow", _glow_mesh, GLOW_SHADER)
	for material in _materials:
		material.set_shader_parameter("seed", float(wave_seed))


func update_shape(start: Vector2, finish: Vector2, delta: float) -> void:
	_time += delta
	_advance_wave(delta)
	var last := SAMPLES - 1
	var shown := Vector2(0.0, last)
	if cut > 0.0:
		shown.x = mini(last - 1, floori(clampf(cut, 0.0, 1.0) * last))
	elif grow < 1.0:
		shown.y = maxi(1, ceili(clampf(grow, 0.0, 1.0) * last))
	for material in _materials:
		material.set_shader_parameter("start", start)
		material.set_shader_parameter("finish", finish)
		material.set_shader_parameter("time", _time)
		material.set_shader_parameter("scroll", _scroll)
		material.set_shader_parameter("wave", _values)
		material.set_shader_parameter("shown", shown)


func _advance_wave(delta: float) -> void:
	if _values.is_empty():
		for index in range(KNOTS):
			_targets.append(_random_peak(1.0 if index % 2 == 0 else -1.0))
		_values = _targets.duplicate()
	_scroll += delta * KNOT_SPEED
	while _scroll >= 1.0:
		_scroll -= 1.0
		# A fresh peak is born at the core end; the rest move one knot outward.
		var born := _random_peak(-signf(_targets[0]) if _targets[0] != 0.0 else 1.0)
		_targets.remove_at(KNOTS - 1)
		_values.remove_at(KNOTS - 1)
		_targets.insert(0, born)
		_values.insert(0, born)
	var response := 1.0 - exp(-KNOT_RESPONSE * delta)
	var kick_chance := KICK_RATE * delta
	for index in range(KNOTS):
		if randf() < kick_chance:
			_targets[index] = _random_peak(signf(_targets[index]) if _targets[index] != 0.0 else 1.0)
		_values[index] = lerpf(_values[index], _targets[index], response)


func _random_peak(sign_value: float) -> float:
	# Mostly modest peaks with the occasional tall spike, like a music waveform.
	var magnitude := 0.04 + pow(randf(), 2.2) * 0.85
	if randf() < SPIKE_CHANCE:
		magnitude += randf_range(0.6, 1.2)
	# Now and then two peaks lean the same way, breaking the zigzag into a broader swell.
	if randf() < SAME_SIGN_CHANCE:
		sign_value = -sign_value
	return magnitude * sign_value


func _add_part(part_name: String, mesh: Mesh, shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.custom_aabb = BOUNDS
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	_materials.append(material)
	return material


static func _make_face_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_strip(tool, 0, -0.5, 0.5)
	return tool.commit()


static func _make_glow_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_strip(tool, 0, 0.5 - RIM_RATIO, 0.5)
	_add_strip(tool, SAMPLES * 2, -0.5, -0.5 + RIM_RATIO)
	var box := BoxMesh.new()
	box.size = PULSE_SIZE
	var arrays := box.get_mesh_arrays()
	var turn := Basis(Vector3.UP, PI * 0.25)
	for pulse in range(PULSES):
		var first := SAMPLES * 4 + pulse * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		tool.set_uv2(Vector2(float(pulse) / PULSES, 0.0))
		for vertex in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			tool.add_vertex(turn * vertex)
		for index in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
			tool.add_index(first + index)
	return tool.commit()


# A zero-thickness strip between two lanes of the ribbon.
static func _add_strip(tool: SurfaceTool, first: int, from_lane: float, to_lane: float) -> void:
	tool.set_uv2(Vector2(-1.0, 0.0))
	for index in range(SAMPLES):
		tool.add_vertex(Vector3(index, from_lane, 0.0))
		tool.add_vertex(Vector3(index, to_lane, 0.0))
		if index < SAMPLES - 1:
			var base := first + index * 2
			for corner in [0, 1, 2, 1, 3, 2]:
				tool.add_index(base + corner)
