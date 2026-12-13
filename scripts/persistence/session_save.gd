class_name SessionSave
extends RefCounted

const VERSION := 1
const BATTLE_PATH := "res://scenes/main/main.tscn"
const MAP_PATH := "res://scenes/spring/spring_map.tscn"
static var pending: Dictionary = {}
static var path_override: String = ""
static var last_read_error: String = ""
static var last_write_error: String = ""


static func path() -> String:
	if not path_override.is_empty(): return path_override
	if DisplayServer.get_name() == "headless":
		return "user://session_test_%d.json" % OS.get_process_id()
	return "user://suspended_journey.json"


static func write(data: Dictionary) -> bool:
	last_write_error = ""
	if not valid(data):
		var detail := _write_validation_detail(data)
		last_write_error = "暂停数据校验未通过，当前旅程仍保留，请更新游戏后重试。"
		push_warning("SessionSave.write: validation failed: " + (detail if not detail.is_empty() else "battle rules"))
		return false
	if SaveFile.write_json(path(), {"version": VERSION, "data": SessionCodec.encode(data)}): return true
	last_write_error = "无法写入暂停存档，当前旅程仍保留，请检查存档目录后重试。"
	push_warning("SessionSave.write: file write failed: " + path())
	return false


static func _write_validation_detail(data: Dictionary) -> String:
	if data.get("scene") != "battle": return "snapshot structure"
	if not data.get("controller") is Dictionary: return "controller: expected Dictionary"
	for field in ["controller", "run_state", "ap", "ledger", "fx", "view"]:
		if not data.get(field, {}) is Dictionary: return field + ": expected Dictionary"
	for field in ["actors", "intents", "statuses"]:
		if not data.get(field, []) is Array: return field + ": expected Array"
	return SessionValidation.battle_fields_error(data)


static func read() -> Dictionary:
	last_read_error = ""
	if not FileAccess.file_exists(path()): return {}
	var file := FileAccess.open(path(), FileAccess.READ)
	if file == null: return _read_failure("暂停存档暂时无法读取")
	if file.get_length() > 8000000: return _read_failure("暂停存档超过可读取大小")
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary: return _read_failure("暂停存档格式损坏")
	if parsed.get("version", 0) != VERSION: return _read_failure("暂停存档来自不支持的版本")
	var decoded := SessionCodec.decode_checked(parsed.get("data"))
	if not decoded.ok: return _read_failure("暂停存档包含无效编码数据")
	var data: Variant = decoded.value
	if not data is Dictionary or not valid(data): return _read_failure("暂停存档校验未通过")
	return data


static func _read_failure(message: String) -> Dictionary:
	last_read_error = message + "，原文件已保留。"
	return {}


static func valid(data: Dictionary) -> bool:
	if data.get("scene", "") == "map":
		if not data.get("run") is Dictionary: return false
		var run := SpringRun.from_dict(data.run)
		return run != null and SessionValidation.map_ui_error(data.get("ui", {}), run).is_empty()
	if data.get("scene", "") != "battle": return false
	for key in ["controller", "run_state", "ap", "ledger", "fx", "view", "bridge", "pressure_refunds"]:
		if not data.get(key, {}) is Dictionary: return false
	if not data.get("statuses", []) is Array: return false
	if not data.get("controller") is Dictionary or not data.get("ap") is Dictionary or not data.get("actors") is Array: return false
	if not data.get("intents") is Array or not data.get("run_state") is Dictionary: return false
	if data.actors.is_empty() or data.actors.size() > 64 or data.intents.size() > 256: return false
	if not SessionValidation.battle_fields_error(data).is_empty(): return false
	var state: Dictionary = data.controller
	var overrides: Variant = state.get("law_overrides", {})
	if not overrides is Dictionary: return false
	var base_ap: Variant = state.get("team_ap", 3)
	if not base_ap is int or base_ap < 1: return false
	var laws := EncounterLaws.resolve(overrides, base_ap)
	var active_k: Variant = state.get("attenuation_k", CombatMath.ATTENUATION_K)
	if laws.is_empty() or not active_k is int or active_k != laws.attenuation_k: return false
	var expected_ap_max: int = _expected_ap_maximum(data, laws)
	if not overrides.is_empty():
		var maximum_ap: Variant = data.ap.get("maximum", 0)
		if not maximum_ap is int or maximum_ap != expected_ap_max: return false
	var scaling: Variant = state.get("enemy_stat_multiplier", 1.0)
	if not (scaling is float or scaling is int): return false
	if not is_finite(float(scaling)) or float(scaling) <= 0.0: return false
	if not state.get("grid_size") is Vector2i: return false
	if state.grid_size.x < 1 or state.grid_size.y < 1 or state.grid_size.x > 32 or state.grid_size.y > 32: return false
	if state.get("phase", -1) not in [0, 1, 2, 3]: return false
	if not data.ap.get("maximum") is int or not data.ap.get("current") is int: return false
	var food_bonus: Variant = data.ap.get("food_bonus", 0)
	if not food_bonus is int or food_bonus < 0 or food_bonus % 5 != 0 or food_bonus > data.actors.size() * 5: return false
	if data.ap.maximum != expected_ap_max or data.ap.current < 0 or data.ap.current > APBudget.temporary_limit(data.ap.maximum) + food_bonus: return false
	var ids: Dictionary = {}
	var player_ids := {}
	var granted_food_bonus := 0
	for actor in data.actors:
		if not actor is Dictionary or not actor.get("cell") is Vector2i: return false
		var id := str(actor.get("actor_id", ""))
		if id.is_empty() or ids.has(id) or actor.get("team", "") not in ["player", "enemy"]: return false
		if int(actor.get("max_health", 0)) <= 0 or int(actor.get("health", -1)) < 0: return false
		if int(actor.health) > int(actor.max_health) or not GridRules.is_inside_bounds(actor.cell, state.grid_size): return false
		for key in ["attack", "defense", "magic_resistance"]:
			if not actor.get(key) is int or actor[key] < 0: return false
		for key in ["crit_rate", "crit_damage", "healing_efficiency"]:
			var attribute: Variant = actor.get(key, 0.0 if key != "crit_damage" else 150.0)
			if not (attribute is int or attribute is float) or not is_finite(float(attribute)) or float(attribute) < 0.0: return false
		if float(actor.get("crit_rate", 0.0)) > 100.0 or float(actor.get("crit_damage", 150.0)) < 100.0: return false
		for key in ["angry_mushroom_turns", "enchanted_rice_turns"]:
			var turns: Variant = actor.get(key, 0)
			if not turns is int or turns < 0 or turns > 5: return false
		var grant_turn: Variant = actor.get("mushroom_ap_turn", -1)
		if not grant_turn is int or grant_turn < -1 or grant_turn > int(state.get("turn_number", 0)): return false
		var actor_k: Variant = actor.get("attenuation_k", CombatMath.ATTENUATION_K)
		if not actor_k is int or actor_k != laws.attenuation_k: return false
		if actor.team == "player":
			if not CharacterCatalog.has_definition(String(actor.get("character_id", ""))): return false
			player_ids[id] = true
			if grant_turn == int(state.get("turn_number", 0)): granted_food_bonus += 5
		elif not EnemyCatalog.has_definition(str(actor.get("archetype", ""))): return false
		ids[id] = str(actor.get("archetype", "")) if actor.team == "enemy" else ""
	if food_bonus != granted_food_bonus: return false
	if not player_ids.has(state.get("active_character_id", "")): return false
	var intent_ids := {}
	for intent in data.intents:
		if not intent is Dictionary or not ids.has(str(intent.get("source_actor_id", ""))): return false
		for key in ["intent_id", "action_id"]:
			if not intent.get(key) is String or str(intent[key]).is_empty(): return false
		var source: String = ids[str(intent.source_actor_id)]
		if intent_ids.has(intent.intent_id) or source.is_empty() or not EnemySkillCatalog.valid_source(StringName(intent.action_id), source): return false
		intent_ids[intent.intent_id] = true
		if intent.get("state", 0) not in [0, 1, 2]: return false
		if int(intent.get("target_mode", -1)) not in [0, 1, 2, 3]: return false
		for key in ["affected_cells", "move_path", "hazard_cells"]:
			if not intent.get(key, []) is Array: return false
			for cell in intent.get(key, []):
				if not cell is Vector2i: return false
	for status in data.get("statuses", []):
		if not status is Dictionary or str(status.get("status_id", "")).is_empty(): return false
		var target_id := str(status.get("target_actor_id", ""))
		if target_id.is_empty(): return false
		var stacks: Variant = status.get("stacks", 1)
		var max_stacks: Variant = status.get("max_stacks", 1)
		var triggers: Variant = status.get("remaining_triggers", -1)
		if not stacks is int or not max_stacks is int or not triggers is int: return false
		if stacks <= 0 or max_stacks <= 0 or stacks > max_stacks or triggers < -1: return false
	var selected_skill: Variant = data.get("view", {}).get("selected_skill", -1)
	if not selected_skill is int or selected_skill < -1: return false
	if data.has("custom_level"):
		if not data.custom_level is Dictionary or bool(data.get("spring_mode", false)): return false
		var design := CustomLevelData.from_dict(data.custom_level)
		return design != null and design.error(true).is_empty() and int(data.get("level", -1)) == 0
	if bool(data.get("spring_mode", false)):
		var bridge: Dictionary = data.get("bridge", {})
		if bridge.has("character_ids"):
			var char_ids: Variant = bridge.get("character_ids")
			if not char_ids is Array or char_ids.is_empty(): return false
			for raw_id in char_ids:
				if not (raw_id is String or raw_id is StringName) or not CharacterCatalog.has_definition(String(raw_id)): return false
		return data.get("parent_run") is Dictionary and SpringRun.from_dict(data.parent_run) != null and SpringEncounterCatalog.has_encounter(StringName(str(bridge.get("encounter", ""))))
	var override_id: Variant = data.get("encounter_override_id", "")
	if not override_id is String: return false
	if not override_id.is_empty():
		return LevelCatalog.optional_encounter(StringName(override_id)) != null and int(data.get("level", -1)) == 0
	return int(data.get("level", -1)) >= 0 and int(data.get("level", -1)) < LevelCatalog.create_prototype_levels().size()


static func stage() -> String:
	pending = read()
	if pending.is_empty(): return ""
	if pending.has("custom_level"): return CustomLevelBridge.BATTLE_PATH
	if pending.scene == "battle": return BATTLE_PATH
	return map_scene_for(pending.get("run", {}))


## 地图暂停要回到**本局所在区域**的场景：四季各有一份场景文件，写死春之境会让
## 夏/秋/冬的局"回到春之境"。现在四份场景挂同一个脚本，看不出差别；等场景真的
## 分化（各自的画布、素材）时，这一句就是分水岭。
static func map_scene_for(run_image) -> String:
	if not run_image is Dictionary:
		return MAP_PATH
	var region := StringName(str(run_image.get("region", "spring")))
	var scene_path := SpringRegionProgression.scene_path_for(region)
	return scene_path if not scene_path.is_empty() and ResourceLoader.exists(scene_path) else MAP_PATH


static func consume(scene: String) -> Dictionary:
	if pending.get("scene", "") != scene: return {}
	var data := pending
	pending = {}
	return data


static func clear() -> void:
	pending = {}
	last_read_error = ""
	if FileAccess.file_exists(path()):
		var err := DirAccess.remove_absolute(path())
		if err != OK: push_warning("SessionSave.clear: failed to remove %s (err=%d)" % [path(), err])


static func _expected_ap_maximum(data: Dictionary, laws: Dictionary) -> int:
	var expected: int = int(laws.ap_pool)
	var flags: Variant = data.get("ledger", {}).get("collectible_flags", {})
	if not flags is Dictionary: return expected
	var restore_turn: Variant = flags.get("final_moment_ap_restore_turn", -1)
	var restore_max: Variant = flags.get("final_moment_ap_restore_max", -1)
	if not restore_turn is int or not restore_max is int: return expected
	if restore_turn != int(data.controller.get("turn_number", -2)) or restore_max != expected: return expected
	var collectibles: Variant = data.get("run_state", {}).get("collectible_ids", [])
	if collectibles is Array:
		for raw_id in collectibles:
			if StringName(str(raw_id)) == &"col_final_moment":
				return maxi(0, expected - 1)
	return expected
