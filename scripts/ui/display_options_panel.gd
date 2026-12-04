class_name DisplayOptionsPanel
extends VBoxContainer

signal preference_requested(kind: String, value: int)
var choices: Dictionary = {}
var note: Label


func _ready() -> void:
	custom_minimum_size = Vector2(480, 230)
	add_theme_constant_override("separation", 14)
	var heading := Label.new()
	heading.text = "显示设置"
	heading.add_theme_font_size_override("font_size", 22)
	add_child(heading)
	_add_choice("text", "战术提示字号", {0: "标准", 1: "大字"})
	_add_choice("window", "窗口比例", {100: "100% · 1280 × 720", 125: "125% · 1600 × 900", 150: "150% · 1920 × 1080"})
	note = Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)


func _add_choice(kind: String, title: String, labels: Dictionary) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var caption := Label.new()
	caption.text = title
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var choice := OptionButton.new()
	choice.custom_minimum_size = Vector2(208, 42)
	choice.tooltip_text = title
	for value in labels:
		choice.add_item(labels[value], value)
	choice.item_selected.connect(_request.bind(kind, choice))
	row.add_child(choice)
	choices[kind] = choice


func _request(index: int, kind: String, choice: OptionButton) -> void:
	preference_requested.emit(kind, choice.get_item_id(index))


func refresh(preferences: DesktopDisplayPreferences, error: String = "") -> void:
	choices.text.select(int(DesktopDisplayPreferences.large_type))
	choices.window.select(choices.window.get_item_index(preferences.window_scale))
	note.text = error if not error.is_empty() else "大字用于战斗与地图的要点提示。窗口尺寸按屏幕可用区域适配。"
