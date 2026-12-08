class_name CustomLevelBridge
extends RefCounted

const EDITOR_PATH := "res://scenes/custom/custom_editor.tscn"
const BATTLE_PATH := "res://scenes/custom/custom_battle.tscn"
const CUSTOM_DIR := "user://custom_levels"
const PROTECTED_USER_FILES := [
	"spring_run.json",
	"atelier_stash.json",
	"suspended_journey.json",
	"squad_loadouts.json",
	"journey_archive.json",
	"communications_mailbox.json",
	"communications_claim.transaction",
	"audio_settings.cfg",
	"battle_shortcuts.cfg",
	"desktop_display.cfg",
	"region_progression.cfg",
]
static var design: CustomLevelData
static var selected: Vector2i = Vector2i(-1, -1)
static var draft_override: String = ""


static func is_safe_path(path: String, require_custom_dir: bool = false) -> bool:
	if path.is_empty() or not path.begins_with("user://"): return false
	var normalized_rel := path.replace("\\", "/")
	for segment in normalized_rel.trim_prefix("user://").split("/"):
		if segment == "..": return false
	var user_root := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	var resolved := ProjectSettings.globalize_path(normalized_rel).replace("\\", "/").simplify_path()
	if not resolved.begins_with(user_root + "/"): return false
	var rel := resolved.trim_prefix(user_root + "/")
	if rel.is_empty() or rel in PROTECTED_USER_FILES or rel.begins_with("save_slots/"): return false
	if require_custom_dir:
		var custom_root := ProjectSettings.globalize_path(CUSTOM_DIR).replace("\\", "/").simplify_path()
		if not resolved.begins_with(custom_root + "/") or not resolved.to_lower().ends_with(".json"):
			return false
	return true


static func save_file(level: CustomLevelData, path: String) -> bool:
	return level != null and is_safe_path(path) and level.error().is_empty() and SaveFile.write_json(path, level.to_dict())


static func load_file(path: String) -> CustomLevelData:
	if not is_safe_path(path) or not FileAccess.file_exists(path): return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 1000000: return null
	var value: Variant = JSON.parse_string(file.get_as_text())
	return CustomLevelData.from_dict(value) if value is Dictionary else null


static func draft_path() -> String:
	if not draft_override.is_empty(): return draft_override
	return "user://custom_draft_%d.json" % OS.get_process_id() if DisplayServer.get_name() == "headless" else "user://custom_level_draft.json"
