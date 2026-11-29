class_name SpringRegionProgression
extends RefCounted

## Region order, persistent unlocks and the handoff between seasonal regions.
## A region is enterable only when it is unlocked and its scene exists.

const REGION_SPRING: StringName = &"spring"
const REGION_SUMMER: StringName = &"summer"
const UNLOCK_SAVE_PATH: String = "user://region_progression.cfg"

## 这张表同时是「哪些区域算区域」的名单：`has_region()`、存档校验、解锁读写都
## 走它。秋/冬落地时忘了加在这里，代价不是显示名难看——`has_region(&"autumn")`
## 为假会让**秋/冬的存档直接被校验拒绝**（`SpringSaveValidation` 返回 "region"），
## 也就是进了秋之境就再也存不了档。加区域时必须同时加名字。
const REGION_NAMES := {
	"spring": "春之境",
	"summer": "夏之境",
	"autumn": "秋之境",
	"winter": "冬之境",
}

## 终章不是区域：没有地图、不能解锁、不会成为 `run.region_id`。但交接消息要说
## 它的名字，否则冬季尽头会读出 "finale"。
const FINALE_NAME: String = "终章"

## 四季顺序固定，冬季之后是终章。终章不是普通区域，见 `resolve_next` 的闸。
const NEXT_REGION := {
	"spring": "summer",
	"summer": "autumn",
	"autumn": "winter",
	"winter": "finale",
}

## 场景路径先登记、场景文件后补：`scene_available` 由 `ResourceLoader.exists`
## 实测，所以缺场景时交接会如实降级成 content_unavailable，而不是走进一张空图。
const REGION_SCENE_PATHS := {
	"spring": "res://scenes/spring/spring_map.tscn",
	"summer": "res://scenes/summer/summer_map.tscn",
	"autumn": "res://scenes/autumn/autumn_map.tscn",
	"winter": "res://scenes/winter/winter_map.tscn",
}

## Static handoff survives change_scene_to_file, just like the battle bridge.
static var pending_transition: Dictionary = {}


static func scene_path_for(region_id: StringName) -> String:
	return str(REGION_SCENE_PATHS.get(String(region_id), ""))


static func has_region(region_id: StringName) -> bool:
	return REGION_NAMES.has(String(region_id))


## 界面显示用的区域名。未知 id 回落到 id 本身，而不是空字符串——空标签会让
## 顶栏和结算页看起来"缺了一块"。
static func display_name_for(region_id: StringName) -> String:
	if region_id == RealmContent.FINALE:
		return FINALE_NAME
	return str(REGION_NAMES.get(String(region_id), String(region_id)))


## 春之境 is available in a fresh profile. Further unlocks persist separately
## from the per-run spring save and therefore survive ending or deleting a run.
static func get_unlocked_region_ids(save_path: String = UNLOCK_SAVE_PATH) -> Array[StringName]:
	var unlocked: Array[StringName] = [REGION_SPRING]
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return unlocked
	var saved: Variant = config.get_value("progression", "unlocked_regions", [])
	if saved is Array:
		for value in saved:
			var region_id := StringName(str(value))
			if REGION_NAMES.has(String(region_id)) and not unlocked.has(region_id):
				unlocked.append(region_id)
	return unlocked


## Called by the account/progression reward that unlocks a region. Unknown ids
## are rejected; an already-unlocked region is an idempotent success.
static func unlock_region(region_id: StringName, save_path: String = UNLOCK_SAVE_PATH) -> bool:
	if not REGION_NAMES.has(String(region_id)):
		return false
	var config := ConfigFile.new()
	var load_error := config.load(save_path)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		return false
	var saved: Variant = config.get_value("progression", "unlocked_regions", [String(REGION_SPRING)])
	if not saved is Array: return false
	var stored: Array[String] = [String(REGION_SPRING)]
	for unlocked_id in saved:
		if not (unlocked_id is String or unlocked_id is StringName): return false
		if not stored.has(String(unlocked_id)): stored.append(String(unlocked_id))
	if not stored.has(String(region_id)): stored.append(String(region_id))
	config.set_value("progression", "unlocked_regions", stored)
	return SaveFile.write_config(save_path, config)


## The caller supplies current unlock data and the result of checking the scene.
## Keeping these separate prevents an unlocked-but-unimplemented region from
## producing a broken scene change.
static func resolve_next(
	region_id: StringName,
	unlocked_region_ids: Array = [],
	scene_available: bool = false,
	run = null
) -> Dictionary:
	var next_id := StringName(str(NEXT_REGION.get(String(region_id), "")))
	if next_id == &"":
		return {
			"from_region": region_id,
			"next_region": &"",
			"next_region_name": "",
			"status": "complete",
			"is_unlocked": false,
			"scene_available": false,
			"can_enter": false,
			"scene_path": "",
		}

	# 终章的闸：四时花露没集齐就进不去（用户 2026-11-29 定）。这一条要排在
	# "场景在不在"之前——否则玩家会被告知"内容尚未开放"，而真正的原因是差两滴露。
	if next_id == RealmContent.FINALE and run != null and not run.has_all_four_dew():
		return {
			"from_region": region_id,
			"next_region": next_id,
			"next_region_name": display_name_for(next_id),
			"status": "dew_incomplete",
			"is_unlocked": unlocked_region_ids.has(next_id),
			"scene_available": scene_available,
			"can_enter": false,
			"scene_path": scene_path_for(next_id),
			"missing_dew": run.missing_dew_kinds(),
		}
	var unlocked: bool = unlocked_region_ids.has(next_id)
	var status := "locked"
	if unlocked:
		status = "available" if scene_available else "content_unavailable"
	return {
		"from_region": region_id,
		"next_region": next_id,
		"next_region_name": display_name_for(next_id),
		"status": status,
		"is_unlocked": unlocked,
		"scene_available": scene_available,
		"can_enter": unlocked and scene_available,
		"scene_path": scene_path_for(next_id),
	}


## 当前区域的下一站。空表示这一局没有下一站（终章由 `settle_result` 特判收尾）。
static func next_region_of(region_id: StringName) -> StringName:
	return StringName(str(NEXT_REGION.get(String(region_id), "")))


## 下一站的地图场景是否真的存在。**必须按本局所在区域往后推**：写死某个区域，
## 在别的区域里就会去查一张不相干的场景，把"缺场景"这类问题掩盖成"可进"。
static func next_scene_available(region_id: StringName) -> bool:
	var next_path := scene_path_for(next_region_of(region_id))
	return not next_path.is_empty() and ResourceLoader.exists(next_path)


static func set_pending_transition(run, transition: Dictionary) -> void:
	pending_transition = {
		"run": run,
		"region_transition": transition.duplicate(true),
	}


static func consume_pending_transition() -> Dictionary:
	var result: Dictionary = pending_transition
	pending_transition = {}
	return result


static func clear_pending_transition() -> void:
	pending_transition = {}
