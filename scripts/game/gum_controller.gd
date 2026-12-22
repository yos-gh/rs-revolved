class_name GumController
extends Node3D

signal hit_effect_requested(pos: Vector2, color: Color, impact_direction: Vector2)
signal bullet_break_effect_requested(pos: Vector2, color: Color, drift_direction: Vector2)
signal opened
signal launched

const CollisionUtil := preload("res://scripts/core/collision.gd")
const ModelBakerUtil := preload("res://scripts/core/model_baker.gd")

const MIN_ENERGY := 0.18
const ENEMY_RADIUS := 0.42
const BULLET_RADIUS := ENEMY_RADIUS
const ORBIT_TARGET_RADIUS := 1.125
const ORBIT_SPEED := 13.0
const ATTACK_SPEED := 15.0
const TURN_RATE := TAU * 20.0
const CURSOR_ARRIVE_RADIUS := 0.40
const PLAYER_ARRIVE_RADIUS := 0.50
const RADIUS_CHANGE_SPEED := 4.5
# Slack for the cheap bounding-circle rejects, so rounding never drops an exact hit.
const REACH_MARGIN := 0.01
const TRAIL_INTERVAL := 2.0 / 60.0
const TRAIL_LIFETIME := 13.0 / 60.0
const INPUT_BUFFER_TIME := 0.12
# Out of energy the orb turns red but keeps its frame at full strength, and its core shrinks
# to a small, hotter point, so it still reads on a red tunnel.
const EMPTY_FRAME_COLOR := Color(1.00, 0.58, 0.66)
const EMPTY_CORE_COLOR := Color(1.00, 0.84, 0.86)
const EMPTY_CORE_SCALE := 0.55
# A faint glow the size of the full core softens the small hot point; hidden while energy lasts.
const EMPTY_CORE_GLOW_COLOR := Color(1.00, 0.62, 0.70)
const EMPTY_CORE_GLOW_SCALE := 1.45
const EMPTY_TRAIL_ALPHA := 0.24

var state := 0
var energy := 1.0
var center := Vector2.ZERO

var _orbs: Array[Node3D] = []
var _visuals: Array[Dictionary] = []
var _rotating_visuals: Array[Node3D] = []
var _angle := 0.0
var _travel_angle := 0.0
var _radius := 0.0
var _trail_timer := 0.0
var _input_buffer_timer := 0.0
var _palette := {}
var _shows_low_energy := false
var _trail_mesh: ArrayMesh


func setup(palette: Dictionary) -> void:
	_palette = palette
	name = "GumController"
	for i in range(3):
		var orb := Node3D.new()
		orb.name = "GumOrb"
		_add_layered_orb_visual(orb)
		add_child(orb, true)
		_orbs.append(orb)
	_trail_mesh = _make_trail_mesh()
	visible = false


func reset(player_pos: Vector2) -> void:
	state = 0
	energy = 1.0
	center = player_pos
	_radius = 0.0
	_trail_timer = 0.0
	_input_buffer_timer = 0.0
	visible = false


func request_input() -> void:
	_input_buffer_timer = INPUT_BUFFER_TIME


func update_controller(delta: float, player_pos: Vector2, player_angle: float, aim_pos: Vector2, bullets: Array[Dictionary], enemies: Array[Dictionary], bullet_shape: Callable, launch_bounds: Rect2 = Rect2()) -> void:
	if Input.is_action_just_pressed("gum"):
		request_input()
	if _input_buffer_timer > 0.0 and _try_consume_input(player_pos, player_angle, aim_pos, launch_bounds.has_area()):
		_input_buffer_timer = 0.0
	else:
		_input_buffer_timer = maxf(0.0, _input_buffer_timer - delta)

	if state == 0:
		energy = minf(1.0, energy + delta * 0.28)
		center = player_pos
		_radius = lerpf(_radius, 0.0, minf(1.0, delta * 8.0))
	else:
		energy -= delta * 0.13
		if energy <= 0.0:
			energy = 0.0
			state = 3

	if state == 1:
		center = player_pos
		_radius = _approach(_radius, ORBIT_TARGET_RADIUS, RADIUS_CHANGE_SPEED * delta)
	elif state == 2:
		_radius = _approach(_radius, ORBIT_TARGET_RADIUS, RADIUS_CHANGE_SPEED * delta)
		if launch_bounds.has_area():
			_advance_launch_to_edge(delta, launch_bounds, aim_pos)
		else:
			_advance_launch_to_cursor(delta, aim_pos)
	elif state == 3:
		_travel_angle = _turn_toward(_travel_angle, (player_pos - center).angle(), TURN_RATE * delta)
		var to_player: Vector2 = player_pos - center
		if to_player.length() > PLAYER_ARRIVE_RADIUS:
			center += Vector2.from_angle(_travel_angle) * ATTACK_SPEED * delta
			_radius = _approach(_radius, ORBIT_TARGET_RADIUS, RADIUS_CHANGE_SPEED * delta)
		else:
			center = player_pos
			_radius = _approach(_radius, 0.0, RADIUS_CHANGE_SPEED * delta)
		if _radius <= 0.01:
			_finish_closing()

	var low_energy := energy <= MIN_ENERGY
	if low_energy != _shows_low_energy:
		_show_energy_state(low_energy)
	_update_rotating_visuals(delta)

	_angle += delta * ORBIT_SPEED
	visible = state != 0 or _radius > 0.05
	if state == 0:
		return

	_trail_timer -= delta
	var spawn_trail := _trail_timer <= 0.0
	if spawn_trail:
		_trail_timer += TRAIL_INTERVAL
	var orb_positions := PackedVector2Array()
	var near_enemies := _enemies_in_reach(enemies)
	var trails: Array[MeshInstance3D] = []
	for i in range(_orbs.size()):
		var a := _angle + TAU * float(i) / 3.0
		var orb_pos := center + Vector2(cos(a), sin(a)) * _radius
		var orb_velocity := Vector2.from_angle(a + PI * 0.5) * ORBIT_SPEED * _radius
		if state == 2 or state == 3:
			orb_velocity += Vector2.from_angle(_travel_angle) * ATTACK_SPEED
		_orbs[i].position = _to_world(orb_pos, 0.38)
		_orbs[i].rotation.y = -a
		orb_positions.append(orb_pos)
		_hit_enemies_at(near_enemies, orb_pos, ENEMY_RADIUS, 3, orb_velocity.normalized())
		if spawn_trail:
			trails.append(_make_trail(orb_pos))
	if spawn_trail:
		_fade_trails(trails, low_energy)

	for bullet in bullets:
		if not bullet.hostile or not bullet.gum_blockable or bullet.life <= 0.0:
			continue
		var reach: float = _radius + BULLET_RADIUS + REACH_MARGIN + bullet.radius + bullet.get("length", 0.0) * 0.5
		if center.distance_squared_to(bullet.pos) > reach * reach:
			continue
		if _catches_bullet(orb_positions, bullet_shape.call(bullet)):
			var velocity: Vector2 = bullet.get("vel", Vector2.ZERO)
			bullet_break_effect_requested.emit(
				bullet.pos,
				bullet.get("break_color", Color(0.97, 0.12, 0.40)),
				-velocity.normalized()
			)
			bullet.life = 0.0


func state_name() -> String:
	return ["idle", "guard", "launch", "return"][min(state, 3)]


func _try_consume_input(player_pos: Vector2, player_angle: float, aim_pos: Vector2, directional_launch: bool = false) -> bool:
	if state == 0 and energy > MIN_ENERGY:
		_begin_opening(player_pos, player_angle)
		return true
	if state == 1:
		if directional_launch:
			_begin_directional_launch(player_angle)
		else:
			_begin_launch(aim_pos)
		return true
	if state == 2:
		state = 3
		return true
	if state >= 3 and energy > MIN_ENERGY:
		if directional_launch:
			_begin_directional_launch(player_angle)
		else:
			_begin_launch(aim_pos)
		return true
	return false


func _begin_opening(player_pos: Vector2, player_angle: float) -> void:
	state = 1
	center = player_pos
	_travel_angle = player_angle
	_radius = 0.0
	opened.emit()


func _begin_launch(aim_pos: Vector2) -> void:
	state = 2
	_travel_angle = (aim_pos - center).angle()
	launched.emit()


func _begin_directional_launch(direction: float) -> void:
	state = 2
	_travel_angle = direction
	launched.emit()


func _advance_launch_to_cursor(delta: float, aim_pos: Vector2) -> void:
	_travel_angle = _turn_toward(_travel_angle, (aim_pos - center).angle(), TURN_RATE * delta)
	var to_cursor: Vector2 = aim_pos - center
	if to_cursor.length() > CURSOR_ARRIVE_RADIUS:
		center += Vector2.from_angle(_travel_angle) * ATTACK_SPEED * delta
	else:
		center = aim_pos
		state = 3


func _advance_launch_to_edge(delta: float, launch_bounds: Rect2, aim_pos: Vector2) -> void:
	var to_aim := aim_pos - center
	if to_aim.length_squared() > 0.0001:
		_travel_angle = _turn_toward(_travel_angle, to_aim.angle(), TURN_RATE * delta)
	center += Vector2.from_angle(_travel_angle) * ATTACK_SPEED * delta
	if not launch_bounds.has_point(center):
		state = 3


func _finish_closing() -> void:
	state = 0
	_radius = 0.0


func debug_orb_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	if state == 0:
		return positions
	for orb in _orbs:
		positions.append(_from_world(orb.position))
	return positions


func duplicate_orb_visual() -> Node3D:
	if _orbs.is_empty():
		return null
	return _orbs[0].duplicate() as Node3D


# A free-standing orb in its normal look, for display only.
func build_orb_model() -> Node3D:
	var orb := Node3D.new()
	var visuals := _visuals.size()
	var rotating_visuals := _rotating_visuals.size()
	_add_layered_orb_visual(orb)
	_visuals.resize(visuals)
	_rotating_visuals.resize(rotating_visuals)
	return orb


func _hit_enemies_at(enemies: Array[Dictionary], pos: Vector2, radius: float, damage: int, impact_direction := Vector2.RIGHT) -> bool:
	var hit := false
	for enemy in enemies:
		if not enemy.get("gum_vulnerable", true):
			continue
		if enemy.get("damageable", true) and CollisionUtil.circle_overlaps_enemy(pos, radius, enemy):
			enemy.life -= damage
			hit = true
	if hit:
		hit_effect_requested.emit(pos, _palette.gum, impact_direction)
	return hit


func _catches_bullet(orb_positions: PackedVector2Array, shape: Dictionary) -> bool:
	for orb_pos in orb_positions:
		if CollisionUtil.shape_overlaps_circle(shape, orb_pos, BULLET_RADIUS):
			return true
	return false


# The enemies any of the orbs could touch, in their original order.
func _enemies_in_reach(enemies: Array[Dictionary]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for enemy in enemies:
		var reach := _radius + ENEMY_RADIUS + REACH_MARGIN + CollisionUtil.enemy_bound_radius(enemy)
		if center.distance_squared_to(enemy.pos) <= reach * reach:
			found.append(enemy)
	return found


func _show_energy_state(low_energy: bool) -> void:
	_shows_low_energy = low_energy
	for visual in _visuals:
		var look: Dictionary = visual.low if low_energy else visual.normal
		var mesh: MeshInstance3D = visual.mesh
		mesh.material_override = look.material
		mesh.scale = Vector3.ONE * look.scale
		mesh.visible = look.visible


func _update_rotating_visuals(delta: float) -> void:
	for visual in _rotating_visuals:
		visual.rotate_y(delta * 18.0)
		visual.rotate_x(delta * 11.0)
		visual.rotate_z(delta * 7.0)


func _make_trail(pos: Vector2) -> MeshInstance3D:
	var trail := MeshInstance3D.new()
	trail.name = "GumTrail"
	trail.mesh = _trail_mesh
	trail.position = _to_world(pos, 0.30)
	trail.rotation.y = randf() * TAU
	trail.scale = Vector3(1.22, 0.30, 1.22)
	get_parent().add_child(trail)
	return trail


# Trails dropped together fade together, on one material.
func _fade_trails(trails: Array[MeshInstance3D], low_energy: bool) -> void:
	var base_color: Color = _palette.gum_empty if low_energy else _palette.gum
	var alpha := EMPTY_TRAIL_ALPHA if low_energy else 0.34
	var material := _material(Color(base_color, alpha), base_color, 0.70)
	var tween := get_parent().create_tween()
	tween.tween_property(material, "albedo_color", Color(base_color, 0.0), TRAIL_LIFETIME)
	for trail in trails:
		trail.material_override = material
		tween.parallel().tween_property(trail, "scale", Vector3.ZERO, TRAIL_LIFETIME)
	for trail in trails:
		tween.tween_callback(trail.queue_free)


func _turn_toward(current: float, target: float, max_step: float) -> float:
	return current + clampf(angle_difference(current, target), -max_step, max_step)


func _approach(current: float, target: float, step: float) -> float:
	if current < target:
		return minf(current + step, target)
	return maxf(current - step, target)


func _add_layered_orb_visual(orb: Node3D) -> void:
	var gum_color: Color = _palette.gum
	var empty_color: Color = _palette.gum_empty if _palette.has("gum_empty") else Color(1.0, 0.22, 0.16)

	var outer := _sphere_mesh(0.29, "gum-layer-outer")
	orb.add_child(outer)
	_register_gum_visual(outer, gum_color.lightened(0.22), empty_color.darkened(0.10), 0.28, 0.16, 1.20, 0.62)

	var inner := _sphere_mesh(0.21, "gum-layer-inner")
	orb.add_child(inner)
	_register_gum_visual(inner, gum_color, empty_color, 0.40, 0.22, 1.48, 0.86)

	var core := _sphere_mesh(0.12, "gum-layer-core")
	core.position = Vector3(0.040, 0.050, -0.025)
	orb.add_child(core)
	_register_gum_visual(core, Color(1.0, 0.86, 0.98), EMPTY_CORE_COLOR, 0.68, 0.62, 1.90, 1.55, EMPTY_CORE_SCALE)

	var core_glow := _sphere_mesh(0.12, "gum-layer-core-glow")
	core_glow.position = core.position
	orb.add_child(core_glow)
	_register_gum_visual(core_glow, EMPTY_CORE_GLOW_COLOR, EMPTY_CORE_GLOW_COLOR, 0.0, 0.20, 0.0, 1.10, EMPTY_CORE_GLOW_SCALE)

	var rotating_frame := Node3D.new()
	rotating_frame.name = "GumRotatingFrame"
	orb.add_child(rotating_frame)
	_rotating_visuals.append(rotating_frame)

	var square_points := [
		Vector3(-0.19, 0.055, -0.19),
		Vector3(0.19, 0.055, -0.19),
		Vector3(0.19, 0.055, 0.19),
		Vector3(-0.19, 0.055, 0.19),
	]
	for edge in [[0, 1], [1, 2], [2, 3], [3, 0]]:
		var line := _gum_line_mesh(square_points[edge[0]], square_points[edge[1]], 0.018, "gum-inner-square-outline")
		rotating_frame.add_child(line)
		_register_gum_visual(line, gum_color.lightened(0.36), EMPTY_FRAME_COLOR, 0.72, 0.58, 1.35, 0.74)

	var primary_ring := _ring_mesh(0.34, 0.014, "gum-shell-ring-primary")
	primary_ring.rotation = Vector3(deg_to_rad(70.0), 0.0, deg_to_rad(16.0))
	rotating_frame.add_child(primary_ring)
	_register_gum_visual(primary_ring, gum_color.lightened(0.10), EMPTY_FRAME_COLOR, 0.60, 0.48, 1.16, 0.68)

	var secondary_ring := _ring_mesh(0.26, 0.010, "gum-shell-ring-secondary")
	secondary_ring.rotation = Vector3(deg_to_rad(22.0), 0.0, deg_to_rad(-38.0))
	rotating_frame.add_child(secondary_ring)
	_register_gum_visual(secondary_ring, gum_color.lightened(0.28), EMPTY_FRAME_COLOR, 0.34, 0.28, 0.85, 0.55)

	var outer_outline := _ring_mesh(0.385, 0.012, "gum-outer-outline")
	outer_outline.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	rotating_frame.add_child(outer_outline)
	_register_gum_visual(outer_outline, gum_color.lightened(0.42), EMPTY_FRAME_COLOR, 0.78, 0.62, 1.28, 0.76)


func _sphere_mesh(radius: float, mesh_name: String) -> MeshInstance3D:
	var sphere_node := MeshInstance3D.new()
	sphere_node.name = mesh_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	sphere_node.mesh = mesh
	return sphere_node


func _ring_mesh(radius: float, tube: float, mesh_name: String) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = mesh_name
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.02, radius - tube)
	mesh.outer_radius = radius
	mesh.ring_segments = 16
	mesh.rings = 4
	ring.mesh = mesh
	return ring


# Two offset squares of one colour.
func _make_trail_mesh() -> ArrayMesh:
	var rear := Transform3D(Basis(Vector3.UP, deg_to_rad(22.0)), Vector3(-0.09, 0.006, 0.06))
	return ModelBakerUtil.merged_mesh([
		{"mesh": _square_mesh(0.46), "transform": Transform3D.IDENTITY},
		{"mesh": _square_mesh(0.30), "transform": rear},
	])


func _square_mesh(size: float) -> ArrayMesh:
	var half := size * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-half, 0.0, -half),
		Vector3(half, 0.0, -half),
		Vector3(half, 0.0, half),
		Vector3(-half, 0.0, half),
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _gum_line_mesh(a: Vector3, b: Vector3, width: float, mesh_name: String) -> MeshInstance3D:
	var direction := b - a
	var line := MeshInstance3D.new()
	line.name = mesh_name
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, width, direction.length())
	line.mesh = mesh
	line.position = (a + b) * 0.5
	line.quaternion = Quaternion(Vector3.FORWARD, direction.normalized())
	return line


func _register_gum_visual(visual: MeshInstance3D, color: Color, low_color: Color, alpha: float, low_alpha: float, emission: float, low_emission: float, low_scale := 1.0) -> void:
	var entry := {
		"mesh": visual,
		"normal": _gum_look(color, alpha, emission, 1.0),
		"low": _gum_look(low_color, low_alpha, low_emission, low_scale),
	}
	_visuals.append(entry)
	visual.material_override = entry.normal.material
	visual.visible = entry.normal.visible


func _gum_look(color: Color, alpha: float, emission: float, scale_factor: float) -> Dictionary:
	return {"material": _material(Color(color, alpha), color, emission), "scale": scale_factor, "visible": alpha > 0.0}


func _material(albedo: Color, emission: Color, emission_energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	if albedo.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = emission_energy
	mat.roughness = 0.42
	return mat


func _to_world(v: Vector2, height: float) -> Vector3:
	return Vector3(v.x, height, v.y)


func _from_world(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
