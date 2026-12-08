extends CanvasLayer

const TITLE_PATH := "res://scenes/menu/main_menu.tscn"
const PauseScript = preload("res://scripts/ui/pause_menu.gd")
const TransitionScript = preload("res://scripts/ui/scene_transition.gd")
const AudioScript = preload("res://scripts/ui/game_audio.gd")
var audio: GameAudio
var shortcuts: BattleShortcuts
var display_preferences: DesktopDisplayPreferences
var menu: PauseMenu
var transition: SceneTransition
var pause_button: Button
var animations_enabled: bool = true
var is_paused: bool = false
var stage: String = ""
var phase_time: float = 0.0
var destination: String = ""
var _pause_rect := Rect2()
var _performance: PlaytestPerformance


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	animations_enabled = DisplayServer.get_name() != "headless"
	audio = AudioScript.new()
	add_child(audio)
	var shortcut_path := "user://battle_shortcuts.cfg"
	if DisplayServer.get_name() == "headless":
		shortcut_path = "user://battle_shortcuts_test_%d.cfg" % OS.get_process_id()
	shortcuts = BattleShortcuts.new(shortcut_path)
	var display_path := "user://desktop_display.cfg"
	if DisplayServer.get_name() == "headless":
		display_path = "user://desktop_display_test_%d.cfg" % OS.get_process_id()
	display_preferences = DesktopDisplayPreferences.new(display_path)
	if FileAccess.file_exists(display_path):
		display_preferences.apply_window.call_deferred(get_tree().root)
	pause_button = Button.new()
	pause_button.text = "Ⅱ  暂停"
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	pause_button.position = Vector2(1154, 14)
	pause_button.size = Vector2(102, 38)
	pause_button.add_theme_font_size_override("font_size", 15)
	pause_button.pressed.connect(open_pause)
	add_child(pause_button)
	menu = PauseScript.new()
	add_child(menu)
	menu._skin(pause_button)
	get_viewport().size_changed.connect(_refresh_pause_button)
	menu.action_requested.connect(_on_action)
	menu.volume_requested.connect(_on_volume_requested)
	menu.display_settings.preference_requested.connect(_on_display_requested)
	transition = TransitionScript.new()
	add_child(transition)
	transition.hide()
	get_tree().scene_changed.connect(_scene_changed)
	pause_button.hide()
	if PlaytestLog.performance_enabled():
		_performance = PlaytestPerformance.new()
		_performance.begin(get_tree().root)


func _is_gameplay() -> bool:
	var scene := get_tree().current_scene
	return scene != null and (scene.has_method("_current_level") or scene.has_method("_start_battle"))


func _input(event: InputEvent) -> void:
	intercept(event)
	if not is_paused and stage.is_empty() and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _is_gameplay():
		audio.play_cue("ui")


func intercept(event: InputEvent) -> bool:
	if not stage.is_empty():
		get_viewport().set_input_as_handled()
		return true
	if is_paused and not menu.binding_action.is_empty() and event is InputEventKey:
		if event.pressed and not event.echo:
			var error := ""
			if event.keycode != KEY_ESCAPE:
				if event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed:
					error = "请按单个字母或数字键。"
				else:
					error = shortcuts.rebind(menu.binding_action, event.keycode)
			menu.refresh_shortcuts(error)
		get_viewport().set_input_as_handled()
		return true
	if not is_paused and pause_button.visible:
		var point := Vector2.ZERO
		var pressed := false
		if event is InputEventMouseButton:
			point = event.position
			pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		elif event is InputEventScreenTouch:
			point = event.position
			pressed = event.pressed
		if pressed and pause_button.get_global_rect().has_point(point):
			open_pause()
			get_viewport().set_input_as_handled()
			return true
	if event is InputEventKey and event.pressed and not event.echo and event.is_action_pressed("echo_pause") and _is_gameplay():
		if is_paused:
			if not menu.dismiss_detail(): resume()
			get_viewport().set_input_as_handled()
			return true
		# A scene with a dismissible sub-screen owns Esc: closing the bag or a
		# shop is what the player asked for, not opening the pause menu on top.
		if _scene_has_dismissible_overlay(get_tree().current_scene):
			return false
		open_pause()
		get_viewport().set_input_as_handled()
		return true
	return is_paused


## Whether the active scene has something Esc should close first. Read through
## `get()` on purpose: the shell must not grow a dependency on every scene's
## script just to ask this question.
func _scene_has_dismissible_overlay(scene: Node) -> bool:
	if scene == null:
		return false
	if scene.get("inventory_open") == true:
		return true
	var sel = scene.get("selected_skill")
	if sel is int and sel >= 0:
		return true
	var fx_state = scene.get("fx")
	if fx_state != null and not str(fx_state.get("move_actor_id")).is_empty():
		return true
	if scene.get("shop_open") == true or scene.get("collectible_open") == true or scene.get("items_open") == true or scene.get("rest_open") == true or scene.get("confirm_end") == true:
		return true
	var ev_res = scene.get("event_result")
	if scene.get("event_open") == true and ev_res is Dictionary and not ev_res.is_empty():
		return true
	var run_obj = scene.get("run")
	if run_obj != null:
		var pending = run_obj.get("pending_item_pickup")
		if pending != null and not str(pending).is_empty():
			return true
	return false


func open_pause() -> void:
	if not _is_gameplay() or not stage.is_empty() or is_paused: return
	is_paused = true
	get_tree().paused = true
	audio.narration.stream_paused = true
	pause_button.hide()
	var scene := get_tree().current_scene
	var context := "春之境 · 地图探索"
	if scene.has_method("_current_level"):
		var level: EncounterDefinition = scene._current_level()
		context = "%s · 第 %d 回合" % [str(level.display_name_zh) if level != null else "遗迹战场", scene.controller.turn_number]
	menu.open(context, audio.music_enabled, audio.effects_enabled)
	audio.play_cue("pause")


func resume() -> void:
	menu.hide()
	is_paused = false
	get_tree().paused = false
	audio.narration.stream_paused = false
	_refresh_pause_button()
	audio.play_cue("pause")


func _on_action(action: String) -> void:
	match action:
		"resume": resume()
		"about": menu.show_about()
		"shortcuts": menu.show_shortcuts()
		"shortcut_reset": menu.refresh_shortcuts(shortcuts.reset())
		"display": menu.show_display_settings(display_preferences)
		"display_reset": _save_display(false, 100, true)
		"sound_settings": menu.show_sound_settings(audio)
		"sound_reset":
			var saved := audio.reset_settings()
			menu.refresh_audio(audio.music_enabled, audio.effects_enabled)
			menu.refresh_volume(audio, "" if saved else "声音设置保存失败，原设置已保留。")
		"exit": menu.ask_exit()
		"confirm_exit": _return_to_title()
		"save_exit":
			if PlaySession.save(get_tree().current_scene): _return_to_title()
			else: menu.note.text = "保存失败：" + PlaySession.last_error
		"music", "effects":
			var enabled := not audio.music_enabled if action == "music" else not audio.effects_enabled
			if not audio.set_enabled(action, enabled): menu.note.text = "声音设置保存失败，原设置已保留。"
			menu.refresh_audio(audio.music_enabled, audio.effects_enabled)
			audio.play_cue("ui")


func _on_volume_requested(channel: String, volume: int) -> void:
	var saved := audio.set_volume(channel, volume)
	menu.refresh_volume(audio, "" if saved else "声音设置保存失败，原设置已保留。")


func _on_display_requested(kind: String, value: int) -> void:
	match kind:
		"text": _save_display(value == 1, display_preferences.window_scale, false)
		"window": _save_display(DesktopDisplayPreferences.large_type, value, true)


func _save_display(large_type: bool, scale_percent: int, resize: bool) -> void:
	var saved := display_preferences.save(large_type, scale_percent)
	if saved:
		if resize: display_preferences.apply_window(get_tree().root)
		var scene := get_tree().current_scene
		if scene is CanvasItem: scene.queue_redraw()
	menu.display_settings.refresh(display_preferences, "" if saved else "显示设置保存失败，原设置已保留。")


func _return_to_title() -> void:
	resume()
	var error := SceneTravel.change(get_tree(), TITLE_PATH, "返回标题")
	if error != OK:
		open_pause()
		menu.note.text = "无法返回标题，当前旅程仍然保留。请稍后重试。"
		return
	# Returning to title keeps the process alive, so discard the scene handoffs
	# that a desktop quit used to clear automatically. Never delete disk saves.
	SpringBattleBridge.clear_pending()
	SpringBattleBridge.last_result = {}
	SpringBattleBridge.requested_mode = ""
	SpringBattleBridge.tutorial_loadout_requested = false
	SpringBattleBridge.starting_loadout.clear()
	SpringBattleBridge.suspended_map = {}
	SpringBattleBridge.restore_map = false
	SpringBattleBridge.last_transition_message = ""
	SpringRegionProgression.clear_pending_transition()
	SessionSave.pending = {}


func travel(path: String, title: String) -> Error:
	if not stage.is_empty(): return ERR_BUSY
	if not ResourceLoader.exists(path): return ERR_FILE_NOT_FOUND
	if is_paused: resume()
	destination = path
	transition.title = title
	transition.coverage = 0.0
	transition.show()
	stage = "closing"
	phase_time = 0.0
	get_tree().paused = true
	pause_button.hide()
	return OK


func reveal(title: String) -> void:
	if not animations_enabled or not stage.is_empty(): return
	transition.title = title
	transition.coverage = 1.0
	transition.show()
	stage = "opening"
	phase_time = 0.0
	get_tree().paused = true
	pause_button.hide()


func _scene_changed() -> void:
	audio.speak_lesson(&"")
	if _performance != null:
		var scene := get_tree().current_scene
		var level: EncounterDefinition = scene._current_level() if scene != null and scene.has_method("_current_level") else null
		_performance.scene_changed(scene.scene_file_path if scene != null else "",
			String(level.level_id) if level != null else "", Time.get_ticks_usec())
	if stage == "waiting":
		stage = "opening"
		phase_time = 0.0
		transition.coverage = 1.0
	elif stage.is_empty():
		reveal("有些声音，从未真正消失。")
	_refresh_pause_button()


func _position_pause_button() -> void:
	var scene := get_tree().current_scene
	if scene == null: return
	var rect := GameplayHudLayout.pause_rect(scene)
	if rect == _pause_rect: return
	_pause_rect = rect
	var factor := rect.size.y / 38.0
	pause_button.add_theme_font_size_override("font_size", maxi(1, roundi(15.0 * factor)))
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := pause_button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.set_content_margin(SIDE_LEFT, 12.0 * factor)
		style.set_content_margin(SIDE_RIGHT, 12.0 * factor)
		style.set_content_margin(SIDE_TOP, 6.0 * factor)
		style.set_content_margin(SIDE_BOTTOM, 6.0 * factor)
		pause_button.add_theme_stylebox_override(state, style)
	pause_button.position = rect.position
	pause_button.size = rect.size


func _refresh_pause_button() -> void:
	var scene := get_tree().current_scene
	var scene_visible := GameplayHudLayout.pause_visible(scene)
	pause_button.visible = _is_gameplay() and stage.is_empty() and not is_paused and scene_visible
	if pause_button.visible: _position_pause_button()


func _process(delta: float) -> void:
	if _performance != null and PlaytestLog.performance_enabled():
		var focused := DisplayServer.get_name() == "headless" or get_tree().root.has_focus()
		_performance.observe_frame(Time.get_ticks_usec(), focused and not get_tree().paused)
	_refresh_pause_button()
	if stage.is_empty():
		if not get_tree().paused:
			var scene := get_tree().current_scene
			var line: StringName = scene.tutorial_voice_line() if scene != null and scene.has_method("tutorial_voice_line") else &""
			audio.speak_lesson(line)
		return
	audio.speak_lesson(&"")
	phase_time += delta
	if stage == "closing":
		transition.coverage = smoothstep(0.0, 1.0, minf(phase_time / 0.30, 1.0))
		if phase_time >= 0.30:
			stage = "waiting"
			var error := load_scene(destination)
			if error != OK:
				transition.title = "未能抵达目的地，请稍后重试。"
				stage = "opening"
				phase_time = 0.0
	elif stage == "opening":
		transition.coverage = 1.0 - smoothstep(0.0, 1.0, minf(phase_time / 0.60, 1.0))
		if phase_time >= 0.60:
			stage = ""
			transition.hide()
			get_tree().paused = false
			_refresh_pause_button()


func load_scene(path: String) -> Error:
	if _performance != null:
		_performance.start_load(path, Time.get_ticks_usec())
	var error := get_tree().change_scene_to_file(path)
	if error != OK and _performance != null: _performance.cancel_load()
	return error


func _exit_tree() -> void:
	if _performance != null: _performance.finish()
