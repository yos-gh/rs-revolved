extends SceneTree

const MainUtil := preload("res://scripts/prototype/main.gd")


func _init() -> void:
	var main := MainUtil.new()
	root.add_child(main)
	await process_frame

	# Alt+Enter toggles fullscreen and must not confirm, whichever key is released first.
	_key(KEY_ALT, true, true)
	_key(KEY_ENTER, true, true)
	_key(KEY_ALT, false, false)
	_key(KEY_ENTER, true, false, true)
	await process_frame
	await process_frame
	assert(not main.game_state.game_started)
	_key(KEY_ENTER, true, false, true)
	_key(KEY_ENTER, false, false)
	await process_frame
	assert(not main.game_state.game_started)

	# Enter alone starts the selected mode, and leaves the result screen.
	_key(KEY_ENTER, true, false)
	assert(main.game_state.game_started)
	_key(KEY_ENTER, false, false)
	main.title_strip_tween.kill()
	main._show_game_over()
	_key(KEY_ENTER, true, true)
	_key(KEY_ENTER, true, false, true)
	_key(KEY_ENTER, false, false)
	await process_frame
	assert(main.game_state.game_over)
	_key(KEY_ENTER, true, false)
	assert(not main.game_state.game_started)
	_key(KEY_ENTER, false, false)

	main.queue_free()
	await process_frame
	await process_frame
	print("enter accept verification passed")
	quit()


func _key(keycode: Key, pressed: bool, alt: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.alt_pressed = alt
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()
