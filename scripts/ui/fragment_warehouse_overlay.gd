class_name FragmentWarehouseOverlay
extends Control

signal close_requested

const StoreScript = preload("res://scripts/fragments/fragment_store.gd")
const Catalog = preload("res://scripts/fragments/fragment_catalog.gd")
const FilterBarScript = preload("res://scripts/ui/fragment_filter_bar.gd")
const BadgeScript = preload("res://scripts/ui/fragment_module_badge.gd")

var store: FragmentStore
var list_root: VBoxContainer
var count_label: Label
var filter_bar: FragmentFilterBar
var notice_label: Label
var sort_option: OptionButton
var sort_mode := "default"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func open() -> void:
	store = StoreScript.load_store()
	visible = true
	_refresh_list()


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color("#d90b1018")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 14
	panel.offset_top = 14
	panel.offset_right = -14
	panel.offset_bottom = -14
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#171d25")
	style.border_color = Color("#cdb27d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "残片仓库"
	title.add_theme_color_override("font_color", Color("#e6d2a5"))
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "返回"
	close.custom_minimum_size = Vector2(68, 38)
	close.pressed.connect(func(): hide(); close_requested.emit())
	header.add_child(close)
	var hint := Label.new()
	hint.text = "整理、筛选与删除库存残片。已装备的残片不可删除，请先在角色总览中卸下。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color("#a9b5c2"))
	layout.add_child(hint)
	filter_bar = FilterBarScript.new()
	filter_bar.collapsed_by_default = true
	filter_bar.filters_changed.connect(_refresh_list)
	layout.add_child(filter_bar)
	var sort_row := HBoxContainer.new()
	layout.add_child(sort_row)
	var sort_label := Label.new()
	sort_label.text = "排序方式"
	sort_row.add_child(sort_label)
	sort_option = OptionButton.new()
	sort_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sort_option.add_item("默认顺序")
	sort_option.set_item_metadata(0, "default")
	sort_option.add_item("按尺寸")
	sort_option.set_item_metadata(1, "size")
	sort_option.add_item("按主属性")
	sort_option.set_item_metadata(2, "attribute")
	sort_option.add_item("按容量（从高到低）")
	sort_option.set_item_metadata(3, "capacity")
	sort_option.item_selected.connect(_on_sort_selected)
	sort_row.add_child(sort_option)
	count_label = Label.new()
	layout.add_child(count_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 8
	layout.add_child(scroll)
	list_root = VBoxContainer.new()
	list_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_root.add_theme_constant_override("separation", 6)
	scroll.add_child(list_root)
	notice_label = Label.new()
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice_label.add_theme_color_override("font_color", Color("#8fc7dc"))
	layout.add_child(notice_label)


func _refresh_list() -> void:
	if list_root == null or not is_instance_valid(list_root):
		return
	for child in list_root.get_children():
		list_root.remove_child(child)
		child.queue_free()
	if store == null:
		store = StoreScript.load_store()
	if store == null:
		count_label.text = "残片存档无法读取；为保护数据，仓库已停止写入。"
		return
	var filtered: Array[Dictionary] = []
	for module in store.modules:
		if filter_bar.matches(module):
			filtered.append(module)
	if sort_mode != "default":
		filtered.sort_custom(_sort_modules)
	for module in filtered:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.text = "%s\n%s" % [BadgeScript.icon_text(module), Catalog.display_name(module)]
		row.add_child(info)
		var delete := Button.new()
		delete.text = "删除"
		delete.custom_minimum_size = Vector2(64, 40)
		delete.pressed.connect(_confirm_delete.bind(str(module.get("instance_id", ""))))
		row.add_child(delete)
		list_root.add_child(row)
	var visible_count := filtered.size()
	count_label.text = "显示 %d / %d 件 · 可按尺寸、双属性组合及大型主副属性筛选" % [visible_count, store.modules.size()]
	if visible_count == 0:
		var empty := Label.new()
		empty.text = "没有符合当前筛选条件的残片。"
		list_root.add_child(empty)


func _on_sort_selected(index: int) -> void:
	sort_mode = str(sort_option.get_item_metadata(index))
	_refresh_list()


func _sort_modules(a: Dictionary, b: Dictionary) -> bool:
	match sort_mode:
		"size":
			var rank := {"small": 0, "medium": 1, "large": 2}
			return int(rank.get(str(a.get("size", "")), 99)) < int(rank.get(str(b.get("size", "")), 99))
		"attribute":
			return _primary_attribute(a) < _primary_attribute(b)
		"capacity":
			return int(a.get("capacity", 0)) > int(b.get("capacity", 0))
	return false


func _primary_attribute(module: Dictionary) -> String:
	var main := str(module.get("main_stat", ""))
	if not main.is_empty():
		return main
	var attrs: Dictionary = module.get("attributes", {})
	for stat in Catalog.STAT_KEYS:
		if attrs.has(stat):
			return stat
	return ""


func _confirm_delete(instance_id: String) -> void:
	if store == null:
		return
	var module := store.module_by_id(instance_id)
	if module.is_empty():
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "删除残片"
	dialog.dialog_text = "%s\n\n删除后无法恢复，确定继续吗？" % Catalog.display_name(module)
	dialog.ok_button_text = "确认删除"
	dialog.cancel_button_text = "取消"
	add_child(dialog)
	dialog.confirmed.connect(func():
		var result := store.remove_module(instance_id)
		notice_label.text = str(result.get("message", ""))
		if bool(result.get("ok", false)) and not store.save():
			notice_label.text = "存档写入失败，删除未能保存。"
			store = StoreScript.load_store()
		_refresh_list()
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(360, 220))
