extends "res://tests/framework/test_case.gd"


func _run() -> void:
	_test_window_geometry()
	_test_text_legend()
	await _test_pause_route()


func _test_window_geometry() -> void:
	var work := Rect2i(-2560, 40, 2560, 1390)
	var trim := Vector2i(16, 39)
	var target := DesktopDisplayPreferences.window_target(work, trim, 125)
	_check(target.size == Vector2i(1600, 900), "125 percent enlarges the designed client area")
	_check(work.encloses(Rect2i(target.position, target.size + trim)), "the decorated window stays on the current display")
	var small := Rect2i(30, 40, 1360, 711)
	var fitted := DesktopDisplayPreferences.window_target(small, trim, 150)
	_check(fitted.size.x * 9 == fitted.size.y * 16 and fitted.size.x < 1280,
		"small displays cap the preset without changing the grid aspect")
	_check(small.encloses(Rect2i(fitted.position, fitted.size + trim)), "small-display sizing keeps the title bar and border visible")
	_check(DesktopDisplayPreferences.window_target(Rect2i(0, 0, 0, 0), trim, 150).size == Vector2i.ZERO,
		"a missing work area does not resize the window")


func _test_text_legend() -> void:
	_check(BoardView.overlay_legend(true, true, false) == "悬停格 · 可移动 · 敌方攻击范围",
		"a traversable danger tile gives both meanings in words")
	_check(BoardView.overlay_legend(false, true, true) == "悬停格 · 敌方攻击范围 · 可选技能目标",
		"skill targeting does not hide the overlapping danger label")
	_check(BoardView.overlay_legend(false, false, false).contains("白箭头：敌方移动"),
		"the permanent legend is restored off highlighted cells")


func _test_pause_route() -> void:
	var shell := root.get_node("GameShell")
	var opened := SceneTravel.change(self, "res://scenes/main/main.tscn") == OK
	_check(opened, "battle opens through normal scene travel")
	if not opened: return
	await scene_changed
	shell.open_pause()
	await process_frame
	var menu: PauseMenu = shell.menu
	var control: Button = menu.buttons.display
	var about: Button = menu.buttons.about
	_check(control.visible and not control.get_global_rect().intersects(about.get_global_rect())
		and not control.get_global_rect().intersects(menu.note.get_global_rect()), "display settings fit between existing actions and status text",
		"%s, %s, %s" % [control.get_global_rect(), about.get_global_rect(), menu.note.get_global_rect()])
	control.pressed.emit()
	var panel := menu.display_settings
	_check(paused and panel.is_visible_in_tree() and panel.choices.text.has_focus(),
		"the actual menu opens a keyboard-focused settings panel")
	panel.choices.text.item_selected.emit(1)
	panel.choices.window.item_selected.emit(1)
	var font := ThemeDB.fallback_font
	_check(DesktopDisplayPreferences.line_size(font, "AP 3/3", 100, 12) == 14,
		"large text increases the size of a short tactical prompt")
	var value := "ASSET OPTION 12"
	var standard_width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	_check(DesktopDisplayPreferences.line_size(font, value, standard_width, 12) == 12,
		"long prompts keep their old size when the larger font would clip")
	_check(DesktopDisplayPreferences.block_size(font, value, 1000, 14, 2) == 16
		and DesktopDisplayPreferences.block_size(font, value.repeat(10), 40, 14, 2) == 14,
		"wrapped text enlarges only when the same row budget can contain it")
	var path: String = shell.display_preferences.path
	shell.display_preferences = DesktopDisplayPreferences.new(path)
	_check(shell.display_preferences.window_scale == 125 and DesktopDisplayPreferences.large_type,
		"both actual choices survive loading a new preferences service")
	shell.display_preferences.path = "user://missing_display_folder/layout.cfg"
	panel.choices.window.item_selected.emit(2)
	_check(shell.display_preferences.window_scale == 125 and panel.choices.window.selected == 1
		and panel.note.text.contains("保存失败"), "a failed save keeps the current window preset and restores the control")
	shell.display_preferences.path = path
	menu.buttons.display_reset.pressed.emit()
	_check(shell.display_preferences.window_scale == 100 and not DesktopDisplayPreferences.large_type,
		"restore defaults saves standard text and size")
	menu.buttons.back.pressed.emit()
	_check(paused and not panel.is_visible_in_tree() and not menu.buttons.display.disabled,
		"leaving settings restores the pause actions")
	shell.resume()
	for voice in shell.audio.voices: voice.stop()
	await create_timer(0.12, true).timeout
