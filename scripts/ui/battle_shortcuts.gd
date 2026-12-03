class_name BattleShortcuts
extends RefCounted

const LABELS := {
	"echo_skill_1": "技能 1", "echo_skill_2": "技能 2", "echo_skill_3": "技能 3",
	"echo_skill_4": "技能 4", "echo_skill_5": "技能 5", "echo_skill_6": "技能 6",
	"echo_rotate_left": "逆时针视角", "echo_rotate_right": "顺时针视角",
	"echo_inventory": "装备 / 背包", "echo_switch": "轮换队员", "echo_end_turn": "结束回合",
}
const SECTION := "battle_shortcuts"

var path: String
var _overrides: Dictionary = {}


func _init(save_path: String) -> void:
	path = save_path
	var config := ConfigFile.new()
	if config.load(path) == OK and config.has_section(SECTION):
		var saved := {}
		for action in config.get_section_keys(SECTION):
			saved[action] = config.get_value(SECTION, action)
		if _validate(saved).is_empty(): _overrides = saved
	_apply()


func rebind(action: String, key: Key) -> String:
	var next := _overrides.duplicate()
	next[action] = key
	return _save(next)


func reset() -> String:
	return _save({})


static func label(action: String) -> String:
	if not InputMap.has_action(action): return ""
	var names: PackedStringArray = []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			names.append("空格" if event.keycode == KEY_SPACE else event.as_text_keycode())
	return " / ".join(names)


func _save(next: Dictionary) -> String:
	var error := _validate(next)
	if not error.is_empty(): return error
	var config := ConfigFile.new()
	for action in next:
		config.set_value(SECTION, action, next[action])
	if not SaveFile.write_config(path, config): return "快捷键保存失败，原设置已保留。"
	_overrides = next
	_apply()
	return ""


func _validate(overrides: Dictionary) -> String:
	for action in overrides:
		var key: Variant = overrides[action]
		if not LABELS.has(action) or not key is int or not _is_supported(key):
			return "请选择一个字母或数字键。"
	var assigned := {}
	for action in LABELS:
		var keys: Array = []
		if overrides.has(action):
			keys.append(overrides[action])
		else:
			for event in _defaults(action):
				if event is InputEventKey: keys.append(event.keycode)
		for key in keys:
			if assigned.has(key): return "该按键已分配给「%s」。" % LABELS[assigned[key]]
			assigned[key] = action
	return ""


func _apply() -> void:
	for action in LABELS:
		InputMap.action_erase_events(action)
		var events := _defaults(action)
		if _overrides.has(action):
			events = events.filter(func(event): return not event is InputEventKey)
			var key := InputEventKey.new()
			key.keycode = _overrides[action]
			events.append(key)
		for event in events:
			InputMap.action_add_event(action, event)


static func _defaults(action: String) -> Array:
	return ProjectSettings.get_setting("input/" + action).get("events", []).duplicate()


static func _is_supported(key: int) -> bool:
	return (key >= KEY_A and key <= KEY_Z) or (key >= KEY_0 and key <= KEY_9)
