class_name BulletManager
extends Node3D

signal hit_effect_requested(pos: Vector2, color: Color, impact_direction: Vector2)
signal bullet_break_effect_requested(pos: Vector2, color: Color, drift_direction: Vector2)

const CollisionUtil := preload("res://scripts/core/collision.gd")
const PlayerUtil := preload("res://scripts/game/player.gd")
const VisualMaterialsUtil := preload("res://scripts/core/visual_materials.gd")
const MultiMeshBatchUtil := preload("res://scripts/core/multimesh_batch.gd")
const ModelBakerUtil := preload("res://scripts/core/model_baker.gd")

const SHOT_SPEED := 24.0
const BULLET0_SPEED := 1.8
const BULLET1_SPEED := 7.5
const BULLET2_SPEED := 4.5
const BOSS_B1_SPEED := 6.0
const BOSS_B2_SPEED := 4.5
const BOSS_B2_HOMING_RATE := PI
const HOSTILE_BULLET_RADIUS := 0.09
const BOSS_B2_RADIUS := 0.075
const BULLET1_VISUAL_LENGTH := 0.552
const BULLET1_VISUAL_HALF_WIDTH := 0.075
const BULLET1_INNER_LENGTH := 0.48
const BULLET1_COLLISION_RADIUS := 0.070
const BULLET1_COLLISION_LENGTH := BULLET1_VISUAL_LENGTH - BULLET1_COLLISION_RADIUS * 2.0
const BULLET2_VISUAL_LENGTH := 0.44
const BULLET2_VISUAL_HALF_WIDTH := 0.065
const BULLET2_COLLISION_RADIUS := 0.060
const BULLET2_COLLISION_LENGTH := BULLET2_VISUAL_LENGTH - BULLET2_COLLISION_RADIUS * 2.0
const BULLET3_VISUAL_HALF_WIDTH := 0.045
const BULLET3_COLLISION_RADIUS := 0.040
const PLAYER_SHOT_RADIUS := 0.055
const PLAYER_SHOT_LENGTH := 0.55
const PLAYER_SHOT_ROLL := deg_to_rad(28.0)
const PLAYER_SHOT_EDGE_WIDTH := 0.007
const PLAYER_SHOT_FACE_INDICES := [
	0, 1, 5, 0, 5, 4,
	1, 2, 6, 1, 6, 5,
	2, 3, 7, 2, 7, 6,
	3, 0, 4, 3, 4, 7,
]
const PLAYER_SHOT_EDGES := [
	[0, 4], [1, 5], [2, 6], [3, 7],
	[0, 1], [1, 2], [2, 3], [3, 0],
	[4, 5], [5, 6], [6, 7], [7, 4],
]
const LINE_BULLET_LENGTH := 1.15
const ZAKO_LINE_BULLET_LENGTH := 0.82
const BOSS_B1_BASE_SCALE := 1.35
const BOSS_B1_CORE_SCALE := 1.30
const BOSS_B1_INITIAL_SCALE := BOSS_B1_BASE_SCALE * BOSS_B1_CORE_SCALE
const BOSS_B1_INITIAL_LENGTH := LINE_BULLET_LENGTH * BOSS_B1_INITIAL_SCALE
const BOSS_B1_VISUAL_HALF_WIDTH := 0.050 * BOSS_B1_CORE_SCALE
const BOSS_B1_COLLISION_RADIUS := 0.048 * BOSS_B1_CORE_SCALE
const BOSS_B1_GROWTH_SCALE := 2.00
const HOSTILE_DIRECTION_LINE_LENGTH := 0.90
const HOSTILE_DIRECTION_LINE_WIDTH := 0.012
const BULLET0_SPIN_SPEED := 2.2
const BULLET0_VISUAL_SCALE := 0.68
const DEFAULT_HOSTILE_BULLET_LIFETIME := INF
# Broad-phase grid for player shots against enemies (world units; about one large zako across).
const ENEMY_GRID_CELL := 1.5
const ENEMY_GRID_MIN_ENEMIES := 24
const EMPTY_CELL := []
const BULLET0_OUTER_COLOR := Color(0.77, 0.04, 0.28)
const BULLET0_INNER_COLOR := Color(0.97, 0.12, 0.40)
const BULLET0_TAIL_DEFAULT_COLOR := Color(0.776, 0.706, 0.706, 0.60)
# Tails never get stronger than the default: past this they stop reading as a faint trail.
const BULLET0_TAIL_MAX_LUMINANCE := 0.72
const BULLET0_TAIL_MAX_ALPHA := 0.60

const BULLET_VISUAL_HEIGHT := 0.25
const RAISED_VISUAL_HEIGHT := 0.28
# Layers of one kind that share a height are drawn in order by nudging their sort depth.
const LAYER_SORT_STEP := 0.0005


var bullets: Array[Dictionary] = []

var _palette := {}
var _bullet0_tail_color := BULLET0_TAIL_DEFAULT_COLOR
var _batch_root: Node3D
var _kind_batches := {}
var _kind_heights := {}
var _tail_material: ShaderMaterial
var _batch_dirty := false


func setup(palette: Dictionary) -> void:
	_palette = palette
	name = "BulletManager"
	_setup_visual_batches()


# One bullet of each kind is modelled out of small meshes; the batches draw those models merged.
func _setup_visual_batches() -> void:
	if _batch_root != null:
		return
	_batch_root = Node3D.new()
	_batch_root.name = "BatchedBulletVisuals"
	add_child(_batch_root)

	_add_bullet0_batch()
	_add_kind_batch("bullet1", _level_priorities(_bullet1_low_prism()), BULLET_VISUAL_HEIGHT)
	_add_kind_batch("bullet2", _level_priorities(_bullet2_low_prism()), BULLET_VISUAL_HEIGHT)
	_add_kind_batch("bullet3", _bullet3_low_rail(1.0), BULLET_VISUAL_HEIGHT)
	_add_kind_batch("boss_b1", _boss_b1_additive_rect(BOSS_B1_INITIAL_LENGTH), RAISED_VISUAL_HEIGHT)
	_add_kind_batch("boss_b2", _boss_b2_low_wedge(), RAISED_VISUAL_HEIGHT)
	_add_kind_batch("player_shot", _player_shot_wireframe(_palette.get("shot", Color(0.80, 0.95, 1.0))), RAISED_VISUAL_HEIGHT, false)


# The spindle spins under a tail that does not, so its layers turn in the vertex shader.
func _add_bullet0_batch() -> void:
	var model := Node3D.new()
	model.add_child(_level_priorities(_bullet0_rugby_spindle()))
	var tail := MeshInstance3D.new()
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(HOSTILE_DIRECTION_LINE_WIDTH * 2.0, HOSTILE_DIRECTION_LINE_WIDTH * 2.0, HOSTILE_DIRECTION_LINE_LENGTH)
	tail.mesh = tail_mesh
	tail.position = Vector3(0.0, 0.040, -HOSTILE_DIRECTION_LINE_LENGTH * 0.5)
	_tail_material = VisualMaterialsUtil.transparent_outline(_bullet0_tail_color, _bullet0_tail_color.a, 0.35)
	tail.material_override = _tail_material
	model.add_child(tail)
	for face in model.get_child(0).get_children():
		((face as MeshInstance3D).material_override as ShaderMaterial).shader = VisualMaterialsUtil.FLAT_SPINNING_SHADER
	_add_kind_batch("bullet0", model, BULLET_VISUAL_HEIGHT, true, true)


func _add_kind_batch(key: String, model: Node3D, height: float, by_height := true, spinning := false) -> void:
	var batch := MultiMeshBatchUtil.new()
	for layer in ModelBakerUtil.material_layers(model, by_height):
		var order := batch.layers.size()
		var instance := batch.add_layer("%s-%d" % [key, order], layer.mesh, layer.material, spinning)
		instance.sorting_offset = LAYER_SORT_STEP * order
		_batch_root.add_child(instance)
	_kind_batches[key] = batch
	_kind_heights[key] = height
	model.free()


# The gallery's bullet models lift their inner face with a render priority; in play, height alone
# decides so bullets stay in order with everything else.
func _level_priorities(model: Node3D) -> Node3D:
	for face in model.get_children():
		(face as MeshInstance3D).material_override.render_priority = 0
	return model


func _refresh_visual_batches() -> void:
	for batch: MultiMeshBatchUtil in _kind_batches.values():
		batch.begin()
	for bullet in bullets:
		if bullet.life <= 0.0:
			continue
		var batch: MultiMeshBatchUtil = bullet.batch
		var height: float = _kind_heights[bullet.visual_key]
		match bullet.visual_key:
			"bullet0":
				batch.lead.add_planar(bullet.pos, height, bullet.facing, 1.0, 1.0, bullet.age * BULLET0_SPIN_SPEED)
			"bullet3":
				batch.lead.add_planar(bullet.pos, height, bullet.facing, 1.0, bullet.visual_length)
			"boss_b1":
				var growth: float = bullet.growth
				batch.lead.add_planar(bullet.pos, height, bullet.facing, growth, growth)
			_:
				batch.lead.add_planar(bullet.pos, height, bullet.facing)
	for batch: MultiMeshBatchUtil in _kind_batches.values():
		batch.commit()
	_batch_dirty = false


# Each tunnel profile picks the tail tint that keeps it off its own floor and wires, within the cap.
func set_bullet0_tail_color(color: Color) -> void:
	var luminance := color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
	var scale := minf(1.0, BULLET0_TAIL_MAX_LUMINANCE / maxf(luminance, 0.001))
	color = Color(color.r * scale, color.g * scale, color.b * scale, minf(color.a, BULLET0_TAIL_MAX_ALPHA))
	_bullet0_tail_color = color
	_tail_material.set_shader_parameter("line_color", color)


func spawn_player_shot(pos: Vector2, angle: float) -> void:
	bullets.append({
		"visual_key": "player_shot",
		"batch": _kind_batches["player_shot"],
		"facing": _facing_for_angle(angle),
		"pos": pos,
		"vel": Vector2.from_angle(angle) * SHOT_SPEED,
		"angle": angle,
		"shape": "capsule",
		"radius": PLAYER_SHOT_RADIUS,
		"length": PLAYER_SHOT_LENGTH,
		"life": 1.0,
		"hostile": false,
		"gum_blockable": true,
	})
	_batch_dirty = true


# `shape` and `speed` pick the kind: circles are bullet0, capsules bullet1 or bullet2 by speed,
# lines bullet3 (or the boss's piercing boss_b1 when the gum cannot block them).
func spawn_hostile_bullet(pos: Vector2, angle: float, speed := BULLET0_SPEED, gum_blockable := true, shape := "circle", life := DEFAULT_HOSTILE_BULLET_LIFETIME, length_override := 0.0) -> void:
	var kind := _kind_for_spawn(speed, gum_blockable, shape)
	var is_boss_b2 := kind == "boss_b2"
	var radius := HOSTILE_BULLET_RADIUS
	var length := 0.0
	var visual_length := 0.0
	var visual_half_width := 0.0
	match kind:
		"bullet1":
			visual_length = BULLET1_VISUAL_LENGTH
			visual_half_width = BULLET1_VISUAL_HALF_WIDTH
			length = BULLET1_COLLISION_LENGTH
			radius = BULLET1_COLLISION_RADIUS
		"bullet2":
			visual_length = BULLET2_VISUAL_LENGTH
			visual_half_width = BULLET2_VISUAL_HALF_WIDTH
			length = BULLET2_COLLISION_LENGTH
			radius = BULLET2_COLLISION_RADIUS
		"bullet3":
			visual_length = length_override if length_override > 0.0 else LINE_BULLET_LENGTH
			visual_half_width = BULLET3_VISUAL_HALF_WIDTH
			radius = BULLET3_COLLISION_RADIUS
			length = maxf(0.01, visual_length - radius * 2.0)
		"boss_b1":
			visual_length = BOSS_B1_INITIAL_LENGTH
			visual_half_width = BOSS_B1_VISUAL_HALF_WIDTH
			radius = BOSS_B1_COLLISION_RADIUS
			length = maxf(0.01, visual_length - radius * 2.0)
		"boss_b2":
			radius = BOSS_B2_RADIUS
	bullets.append({
		"visual_key": kind,
		"batch": _kind_batches[kind],
		"facing": -_facing_for_angle(angle) if is_boss_b2 else _facing_for_angle(angle),
		"pos": pos,
		"vel": Vector2.from_angle(angle) * speed,
		"angle": angle,
		"shape": "circle" if kind == "bullet0" or is_boss_b2 else "capsule",
		"behavior": kind if kind in ["boss_b1", "boss_b2"] else "",
		"radius": radius,
		"length": length,
		"visual_length": visual_length,
		"visual_half_width": visual_half_width,
		"base_radius": radius,
		"base_length": length,
		"base_visual_length": visual_length,
		"growth": 1.0,
		"max_life": life,
		"age": 0.0,
		"life": life,
		"hostile": true,
		"gum_blockable": gum_blockable or is_boss_b2,
		"shot_blockable": is_boss_b2,
		"break_color": _break_color_for_kind(kind),
	})
	_batch_dirty = true


func flush_visual_batches() -> void:
	if _batch_dirty:
		_refresh_visual_batches()


func _kind_for_spawn(speed: float, gum_blockable: bool, shape: String) -> String:
	match shape:
		"boss_b2":
			return "boss_b2"
		"line":
			return "bullet3" if gum_blockable else "boss_b1"
		"capsule":
			return "bullet1" if is_equal_approx(speed, BULLET1_SPEED) else "bullet2"
	return "bullet0"


func update_bullets(delta: float, field_w: float, field_h: float, despawn_margin: float, player_can_be_hit: bool, player_axis: Array[Vector2], enemies: Array[Dictionary]) -> bool:
	var live: Array[Dictionary] = []
	var player_hit := false
	var player_pos := (player_axis[0] + player_axis[1]) * 0.5
	var player_reach := player_axis[0].distance_to(player_axis[1]) * 0.5 + PlayerUtil.HIT_RADIUS + 0.001
	var limit := Vector2(field_w * 0.5 + despawn_margin, field_h * 0.5 + despawn_margin)
	var destructible: Array[Dictionary] = []
	var has_shots := false
	_batch_dirty = _batch_dirty or not bullets.is_empty()
	for bullet in bullets:
		if bullet.hostile:
			bullet.age = bullet.get("age", 0.0) + delta
			var behavior: String = bullet.get("behavior", "")
			if behavior == "boss_b2":
				_steer_boss_b2(bullet, player_pos, delta)
				destructible.append(bullet)
			elif behavior == "boss_b1":
				_update_boss_b1_growth(bullet)
		else:
			has_shots = true
		bullet.pos += bullet.vel * delta
		var life_before: float = bullet.life
		bullet.life = life_before - delta
		if life_before > 0.0 and life_before - delta <= 0.0:
			bullet["expired_by_lifetime"] = true
	if has_shots and not destructible.is_empty():
		_resolve_player_shot_hits_on_destructible_bullets(destructible)
	var enemy_grid := _build_enemy_grid(enemies) if has_shots else {}
	var every_enemy := range(enemies.size())
	for bullet in bullets:
		var pos: Vector2 = bullet.pos
		if bullet.hostile:
			if player_can_be_hit:
				# Cheap bounding-circle reject so the exact test only runs near the player.
				var reach: float = player_reach + bullet.radius + bullet.length * 0.5
				if pos.distance_squared_to(player_pos) <= reach * reach and _hits_player(bullet, player_axis):
					bullet.life = 0.0
					player_hit = true
		elif _hit_enemies_by_shot(bullet, enemies, every_enemy, enemy_grid):
			bullet.life = 0.0
			hit_effect_requested.emit(bullet.hit_effect_pos, _palette.shot, (bullet.vel as Vector2).normalized())

		if bullet.life > 0.0 and pos.x >= -limit.x and pos.x <= limit.x and pos.y >= -limit.y and pos.y <= limit.y:
			live.append(bullet)
		elif bullet.get("expired_by_lifetime", false) and bullet.get("visual_key", "") == "bullet3":
			bullet_break_effect_requested.emit(pos, bullet.break_color, -(bullet.vel as Vector2).normalized())
	# The batches are rebuilt once per frame in flush_visual_batches(), after enemies have fired.
	bullets = live
	return player_hit


func _steer_boss_b2(bullet: Dictionary, player_pos: Vector2, delta: float) -> void:
	var desired_angle := (player_pos - (bullet.pos as Vector2)).angle()
	bullet.angle = _turn_toward_angle(bullet.angle, desired_angle, BOSS_B2_HOMING_RATE * delta)
	bullet.vel = Vector2.from_angle(bullet.angle) * BOSS_B2_SPEED
	bullet.facing = -_facing_for_angle(bullet.angle)


func _resolve_player_shot_hits_on_destructible_bullets(targets: Array[Dictionary]) -> void:
	for shot in bullets:
		if shot.hostile or shot.life <= 0.0:
			continue
		var shot_shape := shape_for(shot)
		var shot_center := CollisionUtil.shape_bound_center(shot_shape)
		var shot_reach := CollisionUtil.shape_bound_radius(shot_shape)
		for target in targets:
			if target.life <= 0.0:
				continue
			var reach: float = shot_reach + target.radius
			if shot_center.distance_squared_to(target.pos) > reach * reach:
				continue
			if CollisionUtil.shape_overlaps_circle(shot_shape, target.pos, target.radius):
				shot.life = 0.0
				target.life = 0.0
				hit_effect_requested.emit(target.pos, _palette.shot, (shot.vel as Vector2).normalized())
				break


func _break_color_for_kind(kind: String) -> Color:
	match kind:
		"bullet1":
			return Color(1.0, 0.78, 0.18)
		"bullet2":
			return Color(1.0, 0.58, 0.12)
		"bullet3":
			return BULLET0_INNER_COLOR
		"boss_b2":
			return Color(0.34, 0.82, 1.0)
		_:
			return BULLET0_INNER_COLOR


func clear() -> void:
	bullets.clear()
	_refresh_visual_batches()


func clear_hostile() -> void:
	bullets = bullets.filter(func(bullet: Dictionary) -> bool: return not bullet.hostile)
	_refresh_visual_batches()


func count() -> int:
	return bullets.size()


func shape_for(bullet: Dictionary) -> Dictionary:
	if bullet.shape == "capsule":
		var dir := Vector2.from_angle(bullet.angle)
		var half_length: float = bullet.length * 0.5
		return {
			"type": "capsule",
			"a": bullet.pos - dir * half_length,
			"b": bullet.pos + dir * half_length,
			"radius": bullet.radius,
		}
	return {
		"type": "circle",
		"pos": bullet.pos,
		"radius": bullet.radius,
	}


func _update_boss_b1_growth(bullet: Dictionary) -> void:
	var growth_t := clampf(bullet.age / maxf(0.001, bullet.max_life), 0.0, 1.0)
	var growth := lerpf(1.0, BOSS_B1_GROWTH_SCALE, growth_t)
	bullet.growth = growth
	bullet.radius = bullet.base_radius * growth
	bullet.length = bullet.base_length * growth
	bullet.visual_length = bullet.base_visual_length * growth


func show_debug_shapes(debug_root: Node, hostile_color: Color, player_color: Color) -> void:
	for bullet in bullets:
		var color := hostile_color if bullet.hostile else player_color
		var bullet_shape := shape_for(bullet)
		if bullet_shape.type == "capsule":
			debug_root.show_capsule(bullet_shape.a, bullet_shape.b, bullet_shape.radius, color)
		else:
			debug_root.show_circle(bullet_shape.pos, bullet_shape.radius, color)


# Buckets enemy indices by the grid cells their bounding circles touch, so each player shot only
# tests the enemies around it instead of the whole field. Small fields skip the grid.
func _build_enemy_grid(enemies: Array[Dictionary]) -> Dictionary:
	var grid := {}
	if enemies.size() < ENEMY_GRID_MIN_ENEMIES:
		return grid
	for index in range(enemies.size()):
		var enemy := enemies[index]
		var pos: Vector2 = enemy.pos
		var reach := CollisionUtil.enemy_bound_radius(enemy)
		var x1 := floori((pos.x + reach) / ENEMY_GRID_CELL)
		var y0 := floori((pos.y - reach) / ENEMY_GRID_CELL)
		var y1 := floori((pos.y + reach) / ENEMY_GRID_CELL)
		for cx in range(floori((pos.x - reach) / ENEMY_GRID_CELL), x1 + 1):
			for cy in range(y0, y1 + 1):
				var key := _enemy_grid_key(cx, cy)
				var cell = grid.get(key)
				if cell == null:
					grid[key] = [index]
				else:
					(cell as Array).append(index)
	return grid


static func _enemy_grid_key(cx: int, cy: int) -> int:
	return (cx + 32768) * 65536 + (cy + 32768)


# Enemy indices whose cells overlap the circle, ascending so hits resolve in the same order as a full scan.
func _enemy_grid_candidates(grid: Dictionary, center: Vector2, reach: float) -> Array:
	var x0 := floori((center.x - reach) / ENEMY_GRID_CELL)
	var x1 := floori((center.x + reach) / ENEMY_GRID_CELL)
	var y0 := floori((center.y - reach) / ENEMY_GRID_CELL)
	var y1 := floori((center.y + reach) / ENEMY_GRID_CELL)
	if x0 == x1 and y0 == y1:
		return grid.get(_enemy_grid_key(x0, y0), EMPTY_CELL)
	var found := []
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			found.append_array(grid.get(_enemy_grid_key(cx, cy), EMPTY_CELL))
	found.sort()
	var unique := []
	for index in found:
		if unique.is_empty() or unique[unique.size() - 1] != index:
			unique.append(index)
	return unique


func _hit_enemies_by_shot(bullet: Dictionary, enemies: Array[Dictionary], every_enemy: Array, enemy_grid: Dictionary) -> bool:
	var center: Vector2 = bullet.pos
	var reach: float = bullet.radius + bullet.length * 0.5
	var candidates: Array = every_enemy if enemy_grid.is_empty() else _enemy_grid_candidates(enemy_grid, center, reach)
	var shape := {}
	for index in candidates:
		var enemy := enemies[index]
		var pair_reach := reach + CollisionUtil.enemy_bound_radius(enemy)
		if center.distance_squared_to(enemy.pos) > pair_reach * pair_reach:
			continue
		if shape.is_empty():
			shape = shape_for(bullet)
		if _hit_enemy_by_shot(bullet, shape, enemy):
			bullet.struck = true
	return bullet.get("struck", false)


func _hit_enemy_by_shot(bullet: Dictionary, bullet_shape: Dictionary, enemy: Dictionary) -> bool:
	if not CollisionUtil.shape_overlaps_enemy(bullet_shape, enemy):
		return false
	var blocks: bool = enemy.get("blocks_shots", false)
	if not blocks and not enemy.get("damageable", true):
		return false
	if not bullet.has("hit_effect_pos"):
		bullet["hit_effect_pos"] = CollisionUtil.contact_point_on_enemy(bullet_shape, enemy, bullet.vel)
	if not blocks:
		enemy.life -= 1
	return true


func _hits_player(bullet: Dictionary, player_axis: Array[Vector2]) -> bool:
	var bullet_shape := shape_for(bullet)
	if bullet_shape.type == "capsule":
		return CollisionUtil.capsules_overlap(bullet_shape.a, bullet_shape.b, bullet_shape.radius, player_axis[0], player_axis[1], PlayerUtil.HIT_RADIUS)
	return CollisionUtil.circle_overlaps_capsule(bullet_shape.pos, bullet_shape.radius, player_axis[0], player_axis[1], PlayerUtil.HIT_RADIUS)


func _player_shot_wireframe(color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "player-shot-wireframe"
	root.rotation.z = PLAYER_SHOT_ROLL
	var points := _player_shot_points()
	root.add_child(_array_mesh(points, PackedInt32Array(PLAYER_SHOT_FACE_INDICES), VisualMaterialsUtil.flat_face(color.lightened(0.08), 0.24, 1.12)))
	var edge_color := color.lightened(0.10)
	for edge in PLAYER_SHOT_EDGES:
		root.add_child(_edge_mesh(points[edge[0]], points[edge[1]], edge_color, PLAYER_SHOT_EDGE_WIDTH))
	return root


func _player_shot_points() -> PackedVector3Array:
	var half_width := 0.036
	var half_height := 0.044
	var half_length := PLAYER_SHOT_LENGTH * 0.5
	return PackedVector3Array([
		Vector3(0.0, half_height, -half_length),
		Vector3(half_width, 0.0, -half_length),
		Vector3(0.0, -half_height, -half_length),
		Vector3(-half_width, 0.0, -half_length),
		Vector3(0.0, half_height, half_length),
		Vector3(half_width, 0.0, half_length),
		Vector3(0.0, -half_height, half_length),
		Vector3(-half_width, 0.0, half_length),
	])


func _bullet0_rugby_spindle() -> Node3D:
	var root := Node3D.new()
	root.name = "bullet0-rugby-spindle"
	root.scale = Vector3.ONE * BULLET0_VISUAL_SCALE
	var outer := PackedVector3Array([
		Vector3(0.0, 0.0, -0.30), Vector3(-0.10, 0.0, -0.20),
		Vector3(-0.14, 0.0, 0.0), Vector3(-0.10, 0.0, 0.20),
		Vector3(0.0, 0.0, 0.30), Vector3(0.10, 0.0, 0.20),
		Vector3(0.14, 0.0, 0.0), Vector3(0.10, 0.0, -0.20),
	])
	var inner := PackedVector3Array([
		Vector3(0.0, 0.018, -0.245), Vector3(-0.078, 0.018, -0.16),
		Vector3(-0.108, 0.018, 0.0), Vector3(-0.078, 0.018, 0.16),
		Vector3(0.0, 0.018, 0.245), Vector3(0.078, 0.018, 0.16),
		Vector3(0.108, 0.018, 0.0), Vector3(0.078, 0.018, -0.16),
	])
	root.add_child(_bullet0_polygon(outer, BULLET0_OUTER_COLOR, 0.94, 0.14, 0))
	root.add_child(_bullet0_polygon(inner, BULLET0_INNER_COLOR, 0.88, 0.58, 1))
	return root


func _bullet0_polygon(perimeter: PackedVector3Array, color: Color, alpha: float, emission: float, priority: int) -> MeshInstance3D:
	var points := PackedVector3Array([Vector3(0.0, perimeter[0].y, 0.0)])
	points.append_array(perimeter)
	var indices := PackedInt32Array()
	for index in perimeter.size():
		indices.append_array(PackedInt32Array([0, index + 1, (index + 1) % perimeter.size() + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var face := MeshInstance3D.new()
	face.mesh = mesh
	var material := VisualMaterialsUtil.flat_face(color, alpha, emission)
	material.render_priority = priority
	face.material_override = material
	return face


func _bullet1_low_prism() -> Node3D:
	var root := Node3D.new()
	root.name = "bullet1-low-prism"
	var outer := PackedVector3Array([
		Vector3(-BULLET1_VISUAL_HALF_WIDTH, 0.0, -BULLET1_VISUAL_LENGTH * 0.5), Vector3(-BULLET1_VISUAL_HALF_WIDTH, 0.0, BULLET1_VISUAL_LENGTH * 0.5),
		Vector3(BULLET1_VISUAL_HALF_WIDTH, 0.0, BULLET1_VISUAL_LENGTH * 0.5), Vector3(BULLET1_VISUAL_HALF_WIDTH, 0.0, -BULLET1_VISUAL_LENGTH * 0.5),
	])
	var inner := PackedVector3Array([
		Vector3(-0.042, 0.063, -BULLET1_INNER_LENGTH * 0.5), Vector3(-0.042, 0.063, BULLET1_INNER_LENGTH * 0.5),
		Vector3(0.042, 0.063, BULLET1_INNER_LENGTH * 0.5), Vector3(0.042, 0.063, -BULLET1_INNER_LENGTH * 0.5),
	])
	root.add_child(_bullet0_polygon(outer, Color(0.72, 0.44, 0.02), 0.94, 0.12, 0))
	root.add_child(_bullet0_polygon(inner, Color(1.0, 0.84, 0.18), 0.92, 0.62, 1))
	return root


func _bullet2_low_prism() -> Node3D:
	var root := Node3D.new()
	root.name = "bullet2-low-prism"
	var outer := PackedVector3Array([
		Vector3(-BULLET2_VISUAL_HALF_WIDTH, 0.0, -BULLET2_VISUAL_LENGTH * 0.5), Vector3(-BULLET2_VISUAL_HALF_WIDTH, 0.0, BULLET2_VISUAL_LENGTH * 0.5),
		Vector3(BULLET2_VISUAL_HALF_WIDTH, 0.0, BULLET2_VISUAL_LENGTH * 0.5), Vector3(BULLET2_VISUAL_HALF_WIDTH, 0.0, -BULLET2_VISUAL_LENGTH * 0.5),
	])
	var inner := PackedVector3Array([
		Vector3(-0.034, 0.056, -0.19), Vector3(-0.034, 0.056, 0.19),
		Vector3(0.034, 0.056, 0.19), Vector3(0.034, 0.056, -0.19),
	])
	root.add_child(_bullet0_polygon(outer, Color(0.70, 0.36, 0.02), 0.94, 0.10, 0))
	root.add_child(_bullet0_polygon(inner, Color(1.0, 0.66, 0.12), 0.92, 0.55, 1))
	return root


func _bullet3_low_rail(length: float) -> Node3D:
	var root := Node3D.new()
	root.name = "bullet3-low-rail"
	var outer := MeshInstance3D.new()
	var outer_mesh := BoxMesh.new()
	outer_mesh.size = Vector3(BULLET3_VISUAL_HALF_WIDTH * 2.0, BULLET3_VISUAL_HALF_WIDTH * 2.0, length)
	outer.mesh = outer_mesh
	outer.material_override = VisualMaterialsUtil.flat_face(BULLET0_OUTER_COLOR, 0.92, 0.24)
	root.add_child(outer)
	var inner := MeshInstance3D.new()
	var inner_mesh := BoxMesh.new()
	inner_mesh.size = Vector3(0.052, 0.052, length * 0.90)
	inner.mesh = inner_mesh
	inner.position.y = 0.052
	var inner_material := VisualMaterialsUtil.flat_face(BULLET0_INNER_COLOR, 0.88, 0.58)
	inner_material.render_priority = 1
	inner.material_override = inner_material
	root.add_child(inner)
	return root


func _boss_b1_additive_rect(length: float) -> Node3D:
	var root := Node3D.new()
	root.name = "boss-b1-additive-rect"
	var face_color := Color(0.94, 0.99, 1.0)
	var edge_color := Color(0.82, 0.96, 1.0)
	var half_width := BOSS_B1_VISUAL_HALF_WIDTH
	var half_height := 0.035 * BOSS_B1_CORE_SCALE
	var points := PackedVector3Array([
		Vector3(-half_width, half_height, -length * 0.5), Vector3(half_width, half_height, -length * 0.5),
		Vector3(half_width, half_height, length * 0.5), Vector3(-half_width, half_height, length * 0.5),
		Vector3(-half_width, -half_height, -length * 0.5), Vector3(half_width, -half_height, -length * 0.5),
		Vector3(half_width, -half_height, length * 0.5), Vector3(-half_width, -half_height, length * 0.5),
	])
	var indices := PackedInt32Array([
		0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6,
		0, 4, 5, 0, 5, 1, 1, 5, 6, 1, 6, 2,
		2, 6, 7, 2, 7, 3, 3, 7, 4, 3, 4, 0,
	])
	root.add_child(_array_mesh(points, indices, VisualMaterialsUtil.flat_face(face_color, 0.62, 2.85)))
	for edge in [
		[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]:
		root.add_child(_edge_mesh(points[edge[0]], points[edge[1]], edge_color, 0.012 * BOSS_B1_CORE_SCALE, 0.80, 2.35))
	root.add_child(_boss_b1_glow_band(length, half_width, half_height))
	return root


func _boss_b1_glow_band(length: float, half_width: float, half_height: float) -> MeshInstance3D:
	var glow_half_width := half_width * 2.15
	var glow_length := length * 1.04
	var glow_y := half_height - 0.004
	var points := PackedVector3Array([
		Vector3(-glow_half_width, glow_y, -glow_length * 0.5),
		Vector3(glow_half_width, glow_y, -glow_length * 0.5),
		Vector3(glow_half_width, glow_y, glow_length * 0.5),
		Vector3(-glow_half_width, glow_y, glow_length * 0.5),
	])
	var material := VisualMaterialsUtil.flat_face(Color(0.88, 0.98, 1.0), 0.18, 2.15)
	material.render_priority = -2
	var glow := _array_mesh(points, PackedInt32Array([0, 1, 2, 0, 2, 3]), material)
	glow.name = "boss-b1-soft-glow"
	return glow


func _boss_b2_low_wedge() -> Node3D:
	var root := Node3D.new()
	root.name = "boss-b2-homing-wedge"
	var color: Color = (_palette.get("zako3p", Color(0.34, 0.82, 1.0)) as Color).lightened(0.12)
	var points := PackedVector3Array([
		Vector3(0.0, 0.14, -0.24), Vector3(-0.15, 0.0, 0.18),
		Vector3(0.15, 0.0, 0.18), Vector3(0.0, -0.11, 0.09),
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 3, 1, 0, 2, 3, 1, 3, 2])
	root.add_child(_array_mesh(points, indices, VisualMaterialsUtil.flat_face(color, 0.54, 1.00)))
	for edge in [[0, 1], [1, 2], [2, 0], [0, 3], [1, 3], [2, 3]]:
		root.add_child(_edge_mesh(points[edge[0]], points[edge[1]], color.lightened(0.24), 0.012))
	return root


func _array_mesh(points: PackedVector3Array, indices: PackedInt32Array, material: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance


func _edge_mesh(a: Vector3, b: Vector3, color: Color, width: float, alpha := 0.72, emission := 0.72) -> MeshInstance3D:
	var edge := MeshInstance3D.new()
	var direction := b - a
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, width, direction.length())
	edge.mesh = mesh
	edge.position = (a + b) * 0.5
	edge.quaternion = Quaternion(Vector3.FORWARD, direction.normalized())
	edge.material_override = VisualMaterialsUtil.transparent_outline(color, alpha, emission)
	return edge


func _turn_toward_angle(current: float, target: float, max_delta: float) -> float:
	return current + clampf(angle_difference(current, target), -max_delta, max_delta)


# Cosine and sine of the turn that points a model's -Z rear along the flight angle.
static func _facing_for_angle(angle: float) -> Vector2:
	return Vector2(sin(angle), cos(angle))
