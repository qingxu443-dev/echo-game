class_name FragmentModuleBadge
extends Button

const Catalog = preload("res://scripts/fragments/fragment_catalog.gd")

signal uninstall_requested

var module_data: Dictionary = {}
var allow_uninstall: bool = false

const STAT_ICONS := {
	"attack": "⚔",
	"health": "♥",
	"defense": "⬟",
	"crit_rate": "◎",
	"crit_damage": "✦",
	"magic_resistance": "◇",
	"healing_efficiency": "+"
}
const SIZE_MARKS := {"small": "·", "medium": "••", "large": "•••"}
const SIZE_LABELS := {"small": "小", "medium": "中", "large": "大"}


func configure(module: Dictionary, can_uninstall: bool = false) -> void:
	module_data = module.duplicate(true)
	allow_uninstall = can_uninstall
	# Inventory badges are selectable; equipped badges are detail/uninstall
	# controls and must not visually toggle off when opened.
	toggle_mode = not can_uninstall
	text = icon_text(module_data)
	tooltip_text = detail_text(module_data)
	custom_minimum_size = Vector2(104, 54)
	alignment = HORIZONTAL_ALIGNMENT_CENTER


func _ready() -> void:
	pressed.connect(_show_details)


func _primary_stat(module: Dictionary) -> String:
	var main := str(module.get("main_stat", ""))
	if not main.is_empty():
		return main
	var attrs: Dictionary = module.get("attributes", {})
	for stat in Catalog.STAT_KEYS:
		if attrs.has(stat):
			return stat
	return ""


static func icon_text(module: Dictionary) -> String:
	var stat := str(module.get("main_stat", ""))
	if stat.is_empty():
		var attrs: Dictionary = module.get("attributes", {})
		for key in Catalog.STAT_KEYS:
			if attrs.has(key):
				stat = key
				break
	var size := str(module.get("size", "small"))
	return "%s  %s%s" % [str(STAT_ICONS.get(stat, "◆")), str(SIZE_LABELS.get(size, "模")), str(SIZE_MARKS.get(size, "·"))]


static func detail_text(module: Dictionary) -> String:
	var size := str(Catalog.SIZE_NAMES.get(str(module.get("size", "")), "模块"))
	var attrs: Dictionary = module.get("attributes", {})
	var lines: Array[String] = ["%s模块 · 容量 %d" % [size, int(module.get("capacity", 0))]]
	for stat in Catalog.STAT_KEYS:
		if attrs.has(stat):
			lines.append("%s  %s" % [Catalog.stat_name(stat), Catalog.format_bonus(stat, float(attrs[stat]))])
	return "\n".join(lines)


func _show_details() -> void:
	if allow_uninstall:
		var dialog := ConfirmationDialog.new()
		dialog.title = "模块详情"
		dialog.dialog_text = detail_text(module_data) + "\n\n确认按钮可卸下此模块。"
		dialog.ok_button_text = "卸下模块"
		dialog.cancel_button_text = "保留"
		add_child(dialog)
		dialog.confirmed.connect(func():
			uninstall_requested.emit()
			dialog.queue_free()
		)
		dialog.canceled.connect(dialog.queue_free)
		dialog.close_requested.connect(dialog.queue_free)
		dialog.popup_centered(Vector2i(340, 240))
	else:
		var dialog := AcceptDialog.new()
		dialog.title = "模块详情"
		dialog.dialog_text = detail_text(module_data)
		dialog.ok_button_text = "知道了"
		add_child(dialog)
		dialog.popup_centered(Vector2i(340, 220))
		dialog.confirmed.connect(dialog.queue_free)
		dialog.close_requested.connect(dialog.queue_free)
