class_name PauseMenu
extends Control

signal action_requested(action: String)
signal volume_requested(channel: String, volume: int)
var buttons: Dictionary = {}
var heading: Label
var note: Label
var detail: PanelContainer
var detail_text: Label
var sound_settings: VBoxContainer
var sound_note: Label
var levels: Dictionary = {}
var shortcut_settings: VBoxContainer
var display_settings: DisplayOptionsPanel
var shortcut_note: Label
var shortcut_buttons: Dictionary = {}
var binding_action: String = ""
var confirm_exit: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	heading = _label("旅 途 暂 歇", Vector2(408, 123), Vector2(464, 48), 32, UiPalette.GOLD_PALE)
	_label("E C H O   /   I N T E R M I S S I O N", Vector2(408, 103), Vector2(464, 22), 11, UiPalette.GOLD)
	_label("让回声停留片刻，再向未尽之处前行。", Vector2(408, 177), Vector2(464, 26), 14, UiPalette.TEXT_DIM)
	_add_button("resume", "继  续", "RETURN TO THE JOURNEY", Rect2(408, 224, 464, 62), true)
	_add_button("save_exit", "保存并退出", "SAVE & RETURN", Rect2(408, 300, 226, 58))
	_add_button("exit", "退出", "RETURN TO TITLE", Rect2(646, 300, 226, 58))
	_add_button("music", "音乐 · 开", "MUSIC", Rect2(408, 372, 226, 58))
	_add_button("effects", "音效 · 开", "SOUND EFFECTS", Rect2(646, 372, 226, 58))
	_add_button("sound_settings", "声音设置", "AUDIO", Rect2(408, 444, 148, 54))
	_add_button("shortcuts", "快捷键", "SHORTCUTS", Rect2(566, 444, 148, 54))
	_add_button("about", "关于", "ABOUT ECHO", Rect2(724, 444, 148, 54))
	var display_y := 508.0
	for id in ["sound_settings", "shortcuts", "about"]:
		var action: Button = buttons[id]
		display_y = maxf(display_y, action.position.y + maxf(action.size.y, action.get_combined_minimum_size().y) + 8.0)
	_add_button("display", "显示设置", "", Rect2(408, display_y, 464, 44))
	buttons.display.visible = not OS.has_feature("mobile")
	var note_y: float = display_y + maxf(buttons.display.size.y, buttons.display.get_combined_minimum_size().y) + 14.0 if buttons.display.visible else 532.0
	note = _label("Esc 继续  ·  方向键选择  ·  Enter 确认", Vector2(408, note_y), Vector2(464, 50), 13, UiPalette.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail = PanelContainer.new()
	detail.position = Vector2(368, 176)
	detail.size = Vector2(544, 370)
	detail.add_theme_stylebox_override("panel", _style(Color("#171d26"), UiPalette.GOLD, 22))
	add_child(detail)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	detail.add_child(box)
	detail_text = Label.new()
	detail_text.add_theme_color_override("font_color", UiPalette.TEXT)
	detail_text.add_theme_font_size_override("font_size", 17)
	detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_text.custom_minimum_size = Vector2(480, 230)
	box.add_child(detail_text)
	_build_sound_settings(box)
	_build_shortcuts(box)
	display_settings = DisplayOptionsPanel.new()
	box.add_child(display_settings)
	for choice in display_settings.choices.values(): _skin(choice)
	display_settings.hide()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	for id in ["back", "confirm", "sound_reset", "shortcut_reset", "display_reset"]:
		var button := Button.new()
		button.text = "返回" if id == "back" else "返回标题" if id == "confirm" else "恢复默认"
		button.custom_minimum_size = Vector2(176, 44)
		_skin(button)
		button.pressed.connect(_detail_action.bind(id))
		row.add_child(button)
		buttons[id] = button
	detail.hide()
	hide()


func _build_sound_settings(parent: VBoxContainer) -> void:
	sound_settings = VBoxContainer.new()
	sound_settings.custom_minimum_size = Vector2(480, 230)
	sound_settings.add_theme_constant_override("separation", 14)
	parent.add_child(sound_settings)
	var title := Label.new()
	title.text = "声音设置"
	title.add_theme_font_size_override("font_size", 22)
	sound_settings.add_child(title)
	for channel in GameAudio.VOLUME_LABELS:
		var row := HBoxContainer.new()
		sound_settings.add_child(row)
		var label := Label.new()
		label.text = GameAudio.VOLUME_LABELS[channel]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var level := OptionButton.new()
		level.custom_minimum_size = Vector2(142, 42)
		level.tooltip_text = label.text
		_skin(level)
		for value in GameAudio.VOLUME_LEVELS:
			level.add_item("%d%%" % value, value)
		level.item_selected.connect(_request_volume.bind(channel, level))
		row.add_child(level)
		levels[channel] = level
	sound_note = Label.new()
	sound_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sound_settings.add_child(sound_note)
	sound_settings.hide()


func _request_volume(index: int, channel: String, level: OptionButton) -> void:
	volume_requested.emit(channel, level.get_item_id(index))


func _build_shortcuts(parent: VBoxContainer) -> void:
	shortcut_settings = VBoxContainer.new()
	shortcut_settings.custom_minimum_size = Vector2(480, 230)
	parent.add_child(shortcut_settings)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	shortcut_settings.add_child(grid)
	for action in BattleShortcuts.LABELS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(144, 40)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_skin(button)
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_listen_for_key.bind(action))
		grid.add_child(button)
		shortcut_buttons[action] = button
	shortcut_note = Label.new()
	shortcut_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shortcut_settings.add_child(shortcut_note)
	shortcut_settings.hide()


func _listen_for_key(action: String) -> void:
	binding_action = action
	shortcut_note.text = "为「%s」按一个字母或数字键。Esc 取消。" % BattleShortcuts.LABELS[action]


func show_shortcuts() -> void:
	confirm_exit = false
	_enable_main(false)
	_show_detail("shortcuts")
	buttons.confirm.hide()
	refresh_shortcuts()
	detail.show()
	shortcut_buttons.echo_skill_1.grab_focus()


func refresh_shortcuts(error: String = "") -> void:
	binding_action = ""
	for action in shortcut_buttons:
		shortcut_buttons[action].text = "%s  [%s]" % [BattleShortcuts.LABELS[action], BattleShortcuts.label(action)]
	shortcut_note.text = error if not error.is_empty() else "选择操作后按键。Esc 和 F1 保留给暂停、返回与引导。"


func _style(fill: Color, border: Color, margin: int = 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_content_margin_all(margin)
	style.corner_radius_top_left = 3
	style.corner_radius_bottom_right = 3
	return style


func _skin(button: Button, primary: bool = false) -> void:
	button.add_theme_stylebox_override("normal", _style(Color("#2b2c2b") if primary else Color("#1e242b"), Color("#8e794c") if primary else Color("#48505a")))
	button.add_theme_stylebox_override("hover", _style(Color("#323b42"), UiPalette.GOLD_LIGHT))
	button.add_theme_stylebox_override("pressed", _style(Color("#384347"), UiPalette.CYAN))
	button.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), UiPalette.CYAN))
	button.add_theme_color_override("font_color", UiPalette.GOLD_PALE if primary else UiPalette.TEXT)
	button.add_theme_color_override("font_hover_color", UiPalette.GOLD_PALE)
	button.add_theme_font_size_override("font_size", 18)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _add_button(id: String, label: String, sub: String, rect: Rect2, primary: bool = false) -> void:
	var button := Button.new()
	button.text = label if sub.is_empty() else label + "\n" + sub
	button.position = rect.position
	button.size = rect.size
	_skin(button, primary)
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(func(): action_requested.emit(id))
	add_child(button)
	buttons[id] = button


func _label(text: String, pos: Vector2, bounds: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = pos
	label.size = bounds
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func open(context: String, music_on: bool, effects_on: bool) -> void:
	show()
	detail.hide()
	binding_action = ""
	confirm_exit = false
	_enable_main(true)
	note.text = context + "\nEsc 继续  ·  方向键选择  ·  Enter 确认"
	refresh_audio(music_on, effects_on)
	buttons.resume.grab_focus()


func refresh_audio(music_on: bool, effects_on: bool) -> void:
	buttons.music.text = "音乐 · %s\nMUSIC" % ("开" if music_on else "关")
	buttons.effects.text = "音效 · %s\nSOUND EFFECTS" % ("开" if effects_on else "关")


func show_about() -> void:
	confirm_exit = false
	_enable_main(false)
	_show_detail("text")
	detail_text.text = "ECHO · 回声\n\n2.5D 回合制战术 Roguelite\n开发：ECHO 项目贡献者\n引擎：Godot 4.7.2 Standard\n音乐与音效：本项目原创合成音频\n\n有些声音，从未真正消失。"
	buttons.confirm.hide()
	detail.show()
	buttons.back.grab_focus()


func ask_exit() -> void:
	confirm_exit = true
	_enable_main(false)
	_show_detail("text")
	detail_text.text = "返回标题界面？\n\n返回标题不会保存当前暂停位置。\n已有的自动存档与此前保存的旅程会保留。\n\n若希望从这里继续，请返回并选择「保存并退出」。"
	buttons.confirm.show()
	detail.show()
	buttons.back.grab_focus()


func show_sound_settings(audio: GameAudio) -> void:
	confirm_exit = false
	_enable_main(false)
	_show_detail("sound")
	buttons.confirm.hide()
	refresh_volume(audio)
	detail.show()
	levels.music.grab_focus()


func show_display_settings(preferences: DesktopDisplayPreferences) -> void:
	confirm_exit = false
	_enable_main(false)
	_show_detail("display")
	buttons.confirm.hide()
	display_settings.refresh(preferences)
	detail.show()
	display_settings.choices.text.grab_focus()


func refresh_volume(audio: GameAudio, error: String = "") -> void:
	levels.music.select(GameAudio.VOLUME_LEVELS.find(audio.music_volume))
	levels.effects.select(GameAudio.VOLUME_LEVELS.find(audio.effects_volume))
	levels.narration.select(GameAudio.VOLUME_LEVELS.find(audio.narration_volume))
	var muted: PackedStringArray = []
	if not audio.music_enabled: muted.append("音乐")
	if not audio.effects_enabled: muted.append("音效")
	sound_note.text = error
	if error.is_empty() and not muted.is_empty():
		sound_note.text = "%s已在暂停页关闭。" % "和".join(muted)


func _show_detail(content: String) -> void:
	sound_settings.visible = content == "sound"
	shortcut_settings.visible = content == "shortcuts"
	display_settings.visible = content == "display"
	detail_text.visible = content == "text"
	buttons.sound_reset.visible = sound_settings.visible
	buttons.shortcut_reset.visible = shortcut_settings.visible
	buttons.display_reset.visible = display_settings.visible


func dismiss_detail() -> bool:
	if not detail.visible: return false
	detail.hide()
	binding_action = ""
	confirm_exit = false
	_enable_main(true)
	buttons.resume.grab_focus()
	return true


func _enable_main(enabled: bool) -> void:
	for id in ["resume", "save_exit", "exit", "music", "effects", "sound_settings", "shortcuts", "about", "display"]:
		buttons[id].disabled = not enabled


func _detail_action(id: String) -> void:
	if id == "confirm" and confirm_exit: action_requested.emit("confirm_exit")
	elif id in ["sound_reset", "shortcut_reset", "display_reset"]: action_requested.emit(id)
	else: dismiss_detail()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.032, 0.045, 0.82))
	var panel := Rect2(368, 76, 544, maxf(552.0, note.position.y + note.size.y - 64.0))
	draw_rect(panel.grow(8), Color(0.02, 0.025, 0.035, 0.35))
	draw_rect(panel, Color("#171d25"))
	draw_rect(panel, Color(UiPalette.GOLD, 0.55), false, 1.0)
	for point in [panel.position, panel.position + Vector2(panel.size.x, 0), panel.end, panel.position + Vector2(0, panel.size.y)]:
		draw_circle(point, 3.0, UiPalette.GOLD_LIGHT)
	draw_line(Vector2(408, 210), Vector2(872, 210), Color(UiPalette.GOLD, 0.25), 1.0)
	var line_y := note.position.y - 9.0
	draw_line(Vector2(408, line_y), Vector2(872, line_y), Color(UiPalette.GOLD, 0.25), 1.0)
