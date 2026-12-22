extends SceneTree

const SpawnerUtil := preload("res://scripts/game/spawner.gd")
const PlayfieldUtil := preload("res://scripts/core/playfield.gd")


func _init() -> void:
	var spawner := SpawnerUtil.new()
	assert(not spawner._kind_unlocked("zako5", 5))
	assert(spawner._kind_unlocked("zako5", 6))
	assert(not spawner._kind_unlocked("zakoM1", 10))
	assert(spawner._kind_unlocked("zakoM1", 11))
	var rank_0_spawns := _count_spawns_for_rank(0)
	var rank_15_spawns := _count_spawns_for_rank(15)
	assert(rank_0_spawns < rank_15_spawns)
	_assert_kinds_can_share_the_last_free_slot()
	quit()


# The enemy limit is checked once per frame, so several kinds may still spawn together.
func _assert_kinds_can_share_the_last_free_slot() -> void:
	var spawner := SpawnerUtil.new()
	spawner.generator_counter = 840
	var enemies: Array[Dictionary] = []
	for i in range(spawner._enemy_limit("arcade", 19) - 1):
		enemies.append({"kind": "filler"})
	for attempt in range(50):
		spawner.spawn_queue.clear()
		seed(13579 + attempt)
		spawner._evaluate_original_spawn_frame("arcade", 19, enemies, PlayfieldUtil.FIELD_W, PlayfieldUtil.FIELD_H, 0.65, Vector2.ZERO)
		if spawner.spawn_queue.size() > 1:
			return
	assert(false)


func _count_spawns_for_rank(rank: int) -> int:
	seed(8675309)
	var spawner := SpawnerUtil.new()
	var enemies: Array[Dictionary] = []
	var count := 0
	for frame in range(3600):
		var request := spawner.update(1.0 / 60.0, "arcade", rank, false, false, enemies, PlayfieldUtil.FIELD_W, PlayfieldUtil.FIELD_H, 0.65, Vector2.ZERO)
		if not request.is_empty():
			count += 1
	return count
