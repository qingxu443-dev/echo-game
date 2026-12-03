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
	return parsed


static func record(run: SpringRun, encounter: StringName = &"", path: String = PATH) -> bool:
	if run == null: return false
	var archive := read(path)
	if archive.is_empty(): return false
	var projected := project(run, archive, encounter)
	return projected == archive or SaveFile.write_json(path, projected)


static func project(run: SpringRun, saved: Dictionary, encounter: StringName = &"") -> Dictionary:
	if saved.is_empty() or run == null: return saved
	var archive := saved.duplicate(true)
	var region := String(run.region_id)
	var current_place := run.node_here()
	var source := run.title_of(current_place) if current_place != null else "出发"
	for id in run.collectibles:
		_discover(archive.items, String(id), region, source)
	for id in run.items:
		_discover(archive.items, String(id), region, source)
	for id in run.event_log:
		var event_id := StringName(id)
		if not SpringEventCatalog.has_event(event_id): continue
		var event: Variant = run.event_log[id]
		if not event is Dictionary: continue
		var raw_option: Variant = event.get("option")
		if not (raw_option is int or raw_option is float) or raw_option != int(raw_option): continue
		var option := int(raw_option)
		if option >= 0 and option < SpringEventCatalog.option_count(event_id):
			_discover(archive.events, String(id), region, SpringEventCatalog.option_label(event_id, option))
	if run.map != null:
		for node_id in run.completed:
			var node := run.map.node(StringName(node_id))
			if node != null and node.kind in [SpringPlace.Kind.BATTLE, SpringPlace.Kind.ELITE, SpringPlace.Kind.BOSS]:
				_record_encounter(archive, node.payload, region)
	if not encounter.is_empty():
		_record_encounter(archive, encounter, region)
	if run.finished:
		_record_finished(archive.recent, run)
	return archive


static func _record_encounter(archive: Dictionary, encounter: StringName, region: String) -> void:
	for id in SpringEncounterCatalog.roster_of(encounter):
		_discover(archive.enemies, id, region, SpringEncounterCatalog.title_of(encounter))


static func _discover(section: Dictionary, id: String, region: String, source: String) -> void:
	if not section.has(id):
		section[id] = {"region": region, "source": source}


static func _record_finished(recent: Array, run: SpringRun) -> void:
	var id := run.journey_id
	var mode := "hard" if run.route_plan != null and run.route_plan.hard_mode else "normal"
	if id.is_empty(): id = "legacy:%d:%s" % [run.seed_value, mode]
	id += ":" + String(run.region_id)
	for old in recent:
		if old.id == id: return
	recent.push_front({
		"id": id, "region": String(run.region_id), "reason": run.finish_reason,
		"mode": mode, "layer": run.layer_here(),
	})
	if recent.size() > MAX_HISTORY: recent.pop_back()


static func source_label(entry: Dictionary) -> String:
	if entry.is_empty(): return "未发现"
	return "已发现 · %s · %s" % [SpringRegionProgression.display_name_for(StringName(entry.region)), str(entry.source)]
