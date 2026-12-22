extends SceneTree

const MainUtil := preload("res://scripts/prototype/main.gd")


func _init() -> void:
	var main := MainUtil.new()
	root.add_child(main)
	await process_frame

	main.game_state.score = 12345.0
	main.game_state.hi_score = 67890.0
	main.game_state.player_lives = 4
	main.game_state.tension = 180.0
	main.gum_controller.energy = 0.75
	main._update_hud()
	assert(main.hud.score_digits.digits == "000012345")
	assert(main.hud.life_digit.digits == "4")
	assert(is_equal_approx(main.hud.gum_fill.size.x, main.hud.gum_track.size.x * 0.75))
	assert(is_equal_approx(main.hud.tension_fill.size.x, main.hud.tension_track.size.x * 0.5))
	assert(main.hud.gum_fill.color == main.hud.GUM_COLOR)

	main.gum_controller.energy = 0.1
	main._update_hud()
	assert(main.hud.gum_fill.color == main.hud.GUM_LOW_COLOR)

	main.queue_free()
	await process_frame
	await process_frame
	print("hud layout verification passed")
	quit()
