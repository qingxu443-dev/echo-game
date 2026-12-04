extends "res://tests/framework/test_case.gd"

const Bank = preload("res://assets/audio/tutorial/tutorial_voice.tres")


func _run() -> void:
	_check(Bank.lines.size() == 5, "two tutorial encounters provide five narrated steps")
	for id in Bank.lines:
		var line: Dictionary = Bank.lines[id]
		_check(not Bank.caption(id).is_empty() and line.voice in ["guide", "sevrin"]
			and Bank.stream_for(id).get_length() > 0.0, "%s resolves to a written line and real voice asset" % id)
	var shell := root.get_node("GameShell")
	var loaded := SceneTravel.change(self, "res://scenes/main/main.tscn") == OK
	_check(loaded, "normal tutorial battle opens")
	if not loaded: return
	await scene_changed
	var view := current_scene
	shell._process(0.0)
	_check(shell.audio.narration_line == &"charge_dodge"
		and view._effective_banner_message().contains(Bank.caption(&"charge_dodge")),
		"the actual first step supplies the visible subtitle and the playing voice")
	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	view._input(key)
	shell._process(0.0)
	_check(shell.audio.narration_line == &"" and not view._effective_banner_message().contains(Bank.caption(&"charge_dodge")),
		"skipping guidance clears the player and restores the ordinary banner")
	view._input(key)
	shell._process(0.0)
	_check(shell.audio.narration_line == &"charge_dodge" and shell.audio.narration.stream == Bank.stream_for(&"charge_dodge"),
		"reopening the guide replays the current step")

	var hero = view.controller.get_active_character()
	var moved := false
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var destination: Vector2i = hero.cell + direction
		if view._is_cell_in_active_telegraph(destination): continue
		var path: Array[Vector2i] = [destination]
		if view.controller.request_player_move(path):
			moved = true
			break
	shell._process(0.0)
	_check(moved and shell.audio.narration_line == &"charge_counter"
		and shell.audio.narration.stream == Bank.stream_for(&"charge_counter"),
		"a real dodge replaces the old audio instead of queuing stale lines")

	shell.open_pause()
	_check(shell.audio.narration.stream_paused, "pausing the game pauses the current tutorial line")
	shell.menu.buttons.sound_settings.pressed.emit()
	shell.menu.levels.narration.item_selected.emit(0)
	_check(shell.audio.narration_volume == 0 and shell.audio.narration_line == &""
		and AudioServer.is_bus_mute(AudioServer.get_bus_index("Narration"))
		and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")),
		"voice mute goes through its own bus and leaves cues available")
	shell.resume()
	shell._process(0.0)
	_check(view._effective_banner_message().contains(Bank.caption(&"charge_counter")) and shell.audio.narration_line == &"",
		"muted guidance keeps the appropriate subtitle visible")
	var copy := GameAudio.new()
	copy.settings_path = shell.audio.settings_path
	root.add_child(copy)
	_check(copy.narration_volume == 0, "the volume is retained in a new audio service")
	copy.queue_free()
	_check(shell.audio.reset_settings(), "restoring defaults also restores narration")
	shell._process(0.0)
	_check(shell.audio.narration_line == &"charge_counter", "audible guidance restarts with the current line")
	view._start_level(1)
	shell._process(0.0)
	var lane_line: StringName = shell.audio.narration_line
	_check(lane_line in [&"lane_dodge", &"lane_counter"] and Bank.lines[String(lane_line)].voice == "sevrin",
		"the second lesson switches to its own voice in the same battle scene")
	_check(SceneTravel.change(self, "res://scenes/menu/main_menu.tscn") == OK, "exit the tutorial through normal scene travel")
	await scene_changed
	_check(shell.audio.narration_line == &"" and shell.audio.narration.stream == null, "changing scenes releases the tutorial audio")
	for voice in shell.audio.voices: voice.stop()
	await create_timer(0.12, true).timeout
