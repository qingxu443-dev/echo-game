class_name FragmentFilterBar
extends VBoxContainer

signal filters_changed

const Catalog = preload("res://scripts/fragments/fragment_catalog.gd")

var controls: Dictionary = {}
var collapsed_by_default: bool = false
var filter_body: VBoxContainer
var toggle_button: Button

const FILTERS := [
	{"key": "size", "label": "尺寸", "options": [["不限", ""], ["小型", "small"], ["中型", "medium"], ["大型", "large"]]},
	{"key": "attribute_a", "label": "属性 A", "options": [["不限", ""], ["攻击力", "attack"], ["生命值", "health"], ["防御力", "defense"], ["暴击率", "crit_rate"], ["暴击伤害", "crit_damage"], ["魔法抗性", "magic_resistance"], ["治疗效率", "healing_efficiency"]]},
	{"key": "attribute_b", "label": "属性 B", "options": [["不限", ""], ["攻击力", "attack"], ["生命值", "health"], ["防御力", "defense"], ["暴击率", "crit_rate"], ["暴击伤害", "crit_damage"], ["魔法抗性", "magic_resistance"], ["治疗效率", "healing_efficiency"]]},
	{"key": "main_stat", "label": "主属性", "options": [["不限", ""], ["攻击力", "attack"], ["生命值", "health"], ["防御力", "defense"], ["暴击率", "crit_rate"], ["暴击伤害", "crit_damage"], ["魔法抗性", "magic_resistance"], ["治疗效率", "healing_efficiency"]]},
	{"key": "sub_stat", "label": "大型副属性", "options": [["不限", ""], ["攻击力", "attack"], ["生命值", "health"], ["防御力", "defense"], ["暴击率", "crit_rate"], ["暴击伤害", "crit_damage"], ["魔法抗性", "magic_resistance"], ["治疗效率", "healing_efficiency"]]},
]


func _ready() -> void:
	_build()


func _build() -> void:
	add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	add_child(header)
	var title := Label.new()
	title.text = "筛选残片"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	toggle_button = Button.new()
	toggle_button.custom_minimum_size = Vector2(104, 36)
	toggle_button.pressed.connect(_toggle_filter_body)
	header.add_child(toggle_button)
	filter_body = VBoxContainer.new()
	filter_body.add_theme_constant_override("separation", 6)
	filter_body.visible = not collapsed_by_default
	add_child(filter_body)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	filter_body.add_child(grid)
	for definition in FILTERS:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := Label.new()
		label.text = str(definition.label)
		cell.add_child(label)
		var option := OptionButton.new()
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.custom_minimum_size = Vector2(0, 38)
		for item in definition.options:
			option.add_item(str(item[0]))
			option.set_item_metadata(option.item_count - 1, str(item[1]))
		option.select(0)
		option.item_selected.connect(_on_filter_changed.bind(str(definition.key)))
		cell.add_child(option)
		grid.add_child(cell)
		controls[str(definition.key)] = option
	var reset := Button.new()
	reset.text = "清除筛选"
	reset.custom_minimum_size.y = 38
	reset.pressed.connect(clear_filters)
	filter_body.add_child(reset)
	_update_toggle_label()


func _toggle_filter_body() -> void:
	filter_body.visible = not filter_body.visible
	_update_toggle_label()


func _update_toggle_label() -> void:
	toggle_button.text = "收起筛选" if filter_body.visible else "展开筛选"


func _on_filter_changed(_index: int, _key: String) -> void:
	filters_changed.emit()


func clear_filters() -> void:
	for option in controls.values():
		(option as OptionButton).select(0)
	filters_changed.emit()


func selected_filters() -> Dictionary:
	var result := {}
	for key in controls:
		var option := controls[key] as OptionButton
		result[key] = str(option.get_item_metadata(option.selected))
	return result


func matches(module: Dictionary) -> bool:
	var filters := selected_filters()
	var size := str(module.get("size", ""))
	if not str(filters.size).is_empty() and size != str(filters.size):
		return false
	var attrs: Dictionary = module.get("attributes", {})
	var attribute_a := str(filters.attribute_a)
	var attribute_b := str(filters.attribute_b)
	if not attribute_a.is_empty() and attribute_a == attribute_b:
		return false
	for key in ["attribute_a", "attribute_b"]:
		var stat := str(filters[key])
		if not stat.is_empty() and not attrs.has(stat):
			return false
	var main_stat := str(filters.main_stat)
	if not main_stat.is_empty() and (size != Catalog.SIZE_LARGE or str(module.get("main_stat", "")) != main_stat):
		return false
	var sub_stat := str(filters.sub_stat)
	if not sub_stat.is_empty() and (size != Catalog.SIZE_LARGE or str(module.get("sub_stat", "")) != sub_stat):
		return false
	return true
