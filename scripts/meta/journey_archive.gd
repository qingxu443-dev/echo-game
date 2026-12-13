class_name JourneyArchive
extends RefCounted

const PATH := "user://journey_archive.json"
const VERSION := 1
const MAX_HISTORY := 12
const SECTIONS := ["items", "enemies", "events"]


static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"version": VERSION, "items": {}, "enemies": {}, "events": {}, "recent": []}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or parsed.get("version") != VERSION:
		return {}
	for section in SECTIONS:
		var discoveries: Variant = parsed.get(section)
		if not discoveries is Dictionary: return {}
		for id in discoveries:
			var source: Variant = discoveries[id]
			if not id is String or not source is Dictionary or not source.get("region") is String:
				return {}
			if not source.get("source") is String:
				return {}
	var recent: Variant = parsed.get("recent")
	if not recent is Array or recent.size() > MAX_HISTORY:
		return {}
	for entry in recent:
		if not entry is Dictionary: return {}
		for key in ["id", "region", "reason", "mode"]:
			if not entry.get(key) is String: return {}
		if not entry.get("layer") is float and not entry.get("layer") is int: return {}
		if entry.has("memory_choices") and not _valid_memory_choices(entry.memory_choices): return {}
	if parsed.has("milestones"):
		var milestones: Variant = parsed.get("milestones")
		if not milestones is Dictionary: return {}
		for m_key in milestones:
			if not m_key is String or not milestones[m_key] is bool: return {}
	if parsed.has("claimed_milestones"):
		var claimed: Variant = parsed.get("claimed_milestones")
		if not claimed is Dictionary: return {}
		for c_key in claimed:
			if not c_key is String or not claimed[c_key] is bool: return {}
	if parsed.has("witnessed_endings"):
		var witnessed: Variant = parsed.get("witnessed_endings")
		if not witnessed is Dictionary: return {}
		for w_key in witnessed:
			if not w_key is String or not witnessed[w_key] is bool: return {}
	return parsed


static func _option_index(value: Variant) -> int:
	if not (value is int or value is float) or not is_finite(float(value)): return -1
	var index := int(value)
	return index if index >= 0 and value == index else -1


static func _valid_memory_choices(choices: Variant) -> bool:
	if not choices is Dictionary: return false
	for id in choices:
		var choice: Variant = choices[id]
		if not id is String or not choice is Dictionary or _option_index(choice.get("option")) < 0:
			return false
	return true


static func record(run: SpringRun, encounter: StringName = &"", path: String = PATH, region_override: StringName = &"") -> bool:
	if run == null: return false
	var archive := read(path)
	if archive.is_empty(): return false
	var projected := project(run, archive, encounter, region_override)
	return projected == archive or SaveFile.write_json(path, projected)


static func project(run: SpringRun, saved: Dictionary, encounter: StringName = &"", region_override: StringName = &"") -> Dictionary:
	if saved.is_empty() or run == null: return saved
	var archive := saved.duplicate(true)
	var region := String(region_override) if not String(region_override).is_empty() else String(run.region_id)
	var current_place := run.node_here()
	var source := run.title_of(current_place) if current_place != null else "出发"
	for id in run.collectibles:
		_discover(archive.items, String(id), region, source)
	for id in run.items:
		_discover(archive.items, String(id), region, source)
	var memory_choices := {}
	for id in run.event_log:
		var event_id := StringName(id)
		if not SpringEventCatalog.has_event(event_id): continue
		var event: Variant = run.event_log[id]
		if not event is Dictionary: continue
		var option := _option_index(event.get("option"))
		if option >= 0 and option < SpringEventCatalog.option_count(event_id):
			_discover(archive.events, String(id), region, SpringEventCatalog.option_label(event_id, option))
			if run.region_id == RealmContent.SPRING and SpringMemoryThread.THREAD.has(String(id)):
				memory_choices[String(id)] = {"option": option}
	if run.map != null:
		for node_id in run.completed:
			var node := run.map.node(StringName(node_id))
			if node != null and node.kind in [SpringPlace.Kind.BATTLE, SpringPlace.Kind.ELITE, SpringPlace.Kind.BOSS]:
				_record_encounter(archive, node.payload, region)
	if not encounter.is_empty():
		_record_encounter(archive, encounter, region)
	var milestones: Dictionary = archive.get("milestones", {}).duplicate() if archive.get("milestones") is Dictionary else {}
	var milestones_changed: bool = false
	if not encounter.is_empty() and SpringEncounterCatalog.status_of(encounter) == "boss" and (not run.finished or run.finish_reason in ["cleared", "summer_cleared", "autumn_cleared", "winter_cleared", "finale"]):
		var boss_clear_key := "first_clear_%s" % region
		if not milestones.has(boss_clear_key):
			milestones[boss_clear_key] = true
			milestones_changed = true
	if run.finished:
		_record_finished(archive.recent, run, memory_choices)
		if run.finish_reason in ["cleared", "summer_cleared", "autumn_cleared", "winter_cleared", "finale"]:
			var key := "first_clear_%s" % String(run.region_id)
			if not milestones.has(key):
				milestones[key] = true
				milestones_changed = true
		if run.finish_reason == "winter_cleared" and not milestones.has("ending_1_winter"):
			milestones["ending_1_winter"] = true
			milestones_changed = true
		if run.finish_reason == "finale" and not milestones.has("ending_2_finale"):
			milestones["ending_2_finale"] = true
			milestones_changed = true
	if milestones_changed or archive.has("milestones"):
		archive["milestones"] = milestones
	return archive


static func _record_encounter(archive: Dictionary, encounter: StringName, region: String) -> void:
	for id in SpringEncounterCatalog.roster_of(encounter):
		_discover(archive.enemies, id, region, SpringEncounterCatalog.title_of(encounter))


static func _discover(section: Dictionary, id: String, region: String, source: String) -> void:
	if not section.has(id):
		section[id] = {"region": region, "source": source}


static func _record_finished(recent: Array, run: SpringRun, memory_choices: Dictionary) -> void:
	var id := run.journey_id
	var mode := "hard" if run.route_plan != null and run.route_plan.hard_mode else "normal"
	if id.is_empty(): id = "legacy:%d:%s" % [run.seed_value, mode]
	id += ":" + String(run.region_id)
	for old in recent:
		if old.id != id: continue
		if run.region_id == RealmContent.SPRING and not run.journey_id.is_empty() and not old.has("memory_choices"):
			old["memory_choices"] = memory_choices
		return
	var entry := {
		"id": id, "region": String(run.region_id), "reason": run.finish_reason,
		"mode": mode, "layer": run.layer_here(),
	}
	if run.region_id == RealmContent.SPRING: entry["memory_choices"] = memory_choices
	recent.push_front(entry)
	if recent.size() > MAX_HISTORY: recent.pop_back()


static func source_label(entry: Dictionary) -> String:
	if entry.is_empty(): return "未发现"
	return "已发现 · %s · %s" % [SpringRegionProgression.display_name_for(StringName(entry.region)), str(entry.source)]


const MILESTONE_DEFS: Array[Dictionary] = [
	{"id": "discover_items_15", "title": "藏品见闻 · 发现 15 件藏品或道具", "section": "items", "target": 15, "reward_shards": 60},
	{"id": "discover_enemies_10", "title": "强敌录 · 遭遇 10 种敌人", "section": "enemies", "target": 10, "reward_shards": 60},
	{"id": "discover_events_8", "title": "旅途异闻 · 经历 8 条事件", "section": "events", "target": 8, "reward_shards": 50},
	{"id": "first_clear_spring", "title": "初平春境 · 通关春之境", "milestone": "first_clear_spring", "target": 1, "reward_shards": 80},
	{"id": "first_clear_summer", "title": "盛夏越岭 · 通关夏之境", "milestone": "first_clear_summer", "target": 1, "reward_shards": 100},
	{"id": "first_clear_autumn", "title": "秋实归秤 · 通关秋之境", "milestone": "first_clear_autumn", "target": 1, "reward_shards": 120},
	{"id": "first_clear_winter", "title": "凛冬破关 · 通关冬之境", "milestone": "first_clear_winter", "target": 1, "reward_shards": 150},
	{"id": "ending_1_winter", "title": "结局一 · 止步冬末（未齐四露通关冬之境）", "milestone": "ending_1_winter", "target": 1, "reward_shards": 120},
	{"id": "ending_2_finale", "title": "结局二 · 四时归流（集齐四露通关终焉之境）", "milestone": "ending_2_finale", "target": 1, "reward_shards": 220},
]


static func record_witness_choice(choice_id: String, path: String = PATH) -> bool:
	if choice_id.is_empty():
		return false
	var archive := read(path)
	if archive.is_empty():
		return false
	var updated := archive.duplicate(true)
	var witnessed: Dictionary = updated.get("witnessed_endings", {}).duplicate() if updated.get("witnessed_endings") is Dictionary else {}
	witnessed[choice_id] = true
	updated["witnessed_endings"] = witnessed
	return updated == archive or SaveFile.write_json(path, updated)


static func milestone_progress(archive: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var milestones: Dictionary = archive.get("milestones", {}) if archive.get("milestones") is Dictionary else {}
	var claimed: Dictionary = archive.get("claimed_milestones", {}) if archive.get("claimed_milestones") is Dictionary else {}
	for def in MILESTONE_DEFS:
		var mid := str(def["id"])
		var target: int = int(def["target"])
		var current: int = 0
		if def.has("section"):
			var sec: Variant = archive.get(str(def["section"]), {})
			current = (sec as Dictionary).size() if sec is Dictionary else 0
		elif def.has("milestone"):
			current = 1 if bool(milestones.get(str(def["milestone"]), false)) else 0
		rows.append({
			"id": mid,
			"title": str(def["title"]),
			"current": mini(current, target),
			"target": target,
			"unlocked": current >= target,
			"claimed": bool(claimed.get(mid, false)),
			"reward_shards": int(def["reward_shards"]),
		})
	return rows


static func claim_milestone(milestone_id: String, archive_path: String = PATH, stash_path: String = AtelierStash.SAVE_PATH) -> Dictionary:
	var archive := read(archive_path)
	if archive.is_empty():
		return {"ok": false, "message": "旅程档案不可读，未发放奖励。"}
	var target_row := {}
	for row in milestone_progress(archive):
		if str(row["id"]) == milestone_id:
			target_row = row
			break
	if target_row.is_empty():
		return {"ok": false, "message": "未知里程碑编号。"}
	if not bool(target_row["unlocked"]):
		return {"ok": false, "message": "该里程碑尚未达成。"}
	if bool(target_row["claimed"]):
		return {"ok": false, "message": "该里程碑奖励已经领取过了。"}
	var reward: int = int(target_row["reward_shards"])
	var wallet: Dictionary = AtelierStash.read_state(stash_path)
	if wallet.is_empty():
		return {"ok": false, "message": "工坊档案不可读，未发放奖励。"}
	var updated_wallet := wallet.duplicate(true)
	updated_wallet["shards"] = int(updated_wallet.get("shards", 0)) + reward
	var updated_archive := archive.duplicate(true)
	var claimed_map: Dictionary = updated_archive.get("claimed_milestones", {}).duplicate() if updated_archive.get("claimed_milestones") is Dictionary else {}
	claimed_map[milestone_id] = true
	updated_archive["claimed_milestones"] = claimed_map
	if not SaveFile.write_json(archive_path, updated_archive):
		return {"ok": false, "message": "里程碑领取记录保存失败。"}
	if not AtelierStash.save_state(updated_wallet, stash_path):
		SaveFile.write_json(archive_path, archive)
		return {"ok": false, "message": "工坊残晶写入失败，已回滚领取记录。"}
	return {"ok": true, "shards": reward, "message": "领取里程碑「%s」：获得 %d 工坊残晶。" % [str(target_row["title"]), reward]}
