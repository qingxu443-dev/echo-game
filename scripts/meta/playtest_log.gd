class_name PlaytestLog
extends RefCounted

const SCHEMA := 1
const DIRECTORY := "user://playtests"
const BATTLE_META := &"playtest_battle_id"
const EVENTS := [
	"actor_moved", "actor_defeated", "member_downed", "party_switched",
	"skill_resolved", "collectible_effect_resolved", "damage_applied",
	"turn_ended", "battle_victory", "battle_defeat",
]
const EVENT_FIELDS := ["sequence", "turn", "type", "actor_id", "target_id",
	"action_id", "applied", "absorbed", "amount", "steps", "ap_remaining", "automatic"]

static var _enabled := OS.get_cmdline_user_args().has("--echo-playtest")
static var _measure_performance := OS.get_cmdline_user_args().has("--echo-performance")
static var _file: FileAccess
static var _unavailable := false
static var _run_number := 0
static var _battle_number := 0
static var _previous_checkpoint: Dictionary = {}
static var _latest_battle := 0
static var _battle_start_ms: Dictionary = {}


static func enabled() -> bool:
	return _enabled


static func performance_enabled() -> bool:
	return _enabled and _measure_performance and not _unavailable


static func performance_sample(kind: String, data: Dictionary) -> void:
	if performance_enabled(): _write(kind, data)


static func seed_for_new_run(default_seed: int) -> int:
	if not _enabled: return default_seed
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--echo-seed="): continue
		var value := arg.trim_prefix("--echo-seed=")
		if value.is_valid_int() and str(int(value)) == value:
			return int(value)
	return default_seed


static func new_run(run: SpringRun) -> void:
	if not _enabled: return
	_run_number += 1
	_latest_battle = 0
	_battle_start_ms.clear()
	_previous_checkpoint.clear()
	checkpoint(run, "run_started")


static func checkpoint(run: SpringRun, cause: String) -> void:
	if not _enabled or run == null: return
	if _run_number == 0: _run_number = 1
	var record := {
		"seed": str(run.seed_value),
		"region": String(run.region_id),
		"mode": "hard" if run.route_plan != null and run.route_plan.hard_mode else "normal",
		"layer": run.layer_here(),
		"node": String(run.current_node),
		"route": Array(run.visited, TYPE_STRING, &"", null),
		"party": run.party_character_ids.duplicate(),
		"collectibles": Array(run.collectibles, TYPE_STRING, &"", null),
		"coins": run.coins,
		"supplies": run.supplies,
		"finish_reason": run.finish_reason if run.finished else "",
	}
	if record == _previous_checkpoint: return
	_previous_checkpoint = record.duplicate(true)
	record["cause"] = cause
	_write("checkpoint", record)


static func begin_battle(level_id: String, spring: bool, restored: bool, party: Array) -> int:
	if not _enabled: return 0
	_battle_number += 1
	_latest_battle = _battle_number
	_battle_start_ms[_battle_number] = Time.get_ticks_msec()
	_write("battle_opened", {
		"battle": _battle_number, "encounter": level_id, "spring": spring,
		"restored": restored, "party": party,
	})
	return _battle_number


static func battle_id(controller: Node) -> int:
	return int(controller.get_meta(BATTLE_META, 0)) if _enabled else 0


static func attach_battle(controller: Node, id: int) -> void:
	if _enabled: controller.set_meta(BATTLE_META, id)


static func battle_event(controller: Node, event: Dictionary) -> void:
	var battle := battle_id(controller)
	if battle <= 0: return
	var kind := str(event.get("type", ""))
	if kind not in EVENTS: return
	var record := {"battle": battle}
	for field in EVENT_FIELDS:
		if event.has(field): record[field] = event[field]
	if kind == "collectible_effect_resolved":
		var collectible := BattleContribution.collectible_id(event)
		if not collectible.is_empty(): record["collectible"] = collectible
	_write("battle_event", record)


static func ap_spent(controller, amount: int) -> void:
	var battle := battle_id(controller)
	if battle <= 0: return
	_write("ap_spent", {
		"battle": battle, "turn": controller.turn_number,
		"actor_id": controller.active_character_id, "amount": amount,
	})


static func settlement(run: SpringRun, shards: int) -> void:
	if not _enabled: return
	checkpoint(run, "battle_settled")
	_write("settlement", {"battle": _latest_battle, "shards": shards})


static func battle_finished_summary(controller: Node, result: String, encounter: String = "", region: String = "") -> void:
	if not _enabled or controller == null:
		return
	var id := battle_id(controller)
	if id <= 0:
		id = _latest_battle
	var started_ms := int(_battle_start_ms.get(id, Time.get_ticks_msec()))
	var duration_ms := maxi(0, Time.get_ticks_msec() - started_ms)
	var top_collectible := ""
	var top_count := 0
	if controller.ledger != null:
		for raw_id in controller.ledger.collectible_contributions:
			var cnt := int(controller.ledger.collectible_contributions[raw_id])
			if cnt > top_count:
				top_count = cnt
				top_collectible = String(raw_id)
	_write("battle_summary", {
		"battle": id,
		"result": result,
		"encounter": encounter,
		"region": region,
		"turns": int(controller.turn_number),
		"duration_ms": duration_ms,
		"damage_dealt": int(controller.damage_dealt),
		"damage_taken": int(controller.damage_taken),
		"top_collectible": top_collectible,
	})


static func reward_choice(run: SpringRun, offered: Array, picked: String) -> void:
	if not _enabled or run == null:
		return
	var offered_ids: Array[String] = []
	for item in offered:
		offered_ids.append(String(item))
	_write("reward_choice", {
		"seed": str(run.seed_value),
		"region": String(run.region_id),
		"layer": run.layer_here(),
		"offered": offered_ids,
		"picked": picked,
	})


static func run_summary(run: SpringRun, reason: String) -> void:
	if not _enabled or run == null:
		return
	_write("run_summary", {
		"seed": str(run.seed_value),
		"region": String(run.region_id),
		"layers_cleared": maxi(0, run.layer_here() + 1),
		"battles_won": int(run.battles_won),
		"finish_reason": reason,
		"collectible_count": run.collectibles.size(),
	})


static func _write(kind: String, data: Dictionary) -> void:
	if _unavailable: return
	if _file == null and not _open(): return
	var row := {"schema": SCHEMA, "kind": kind, "ms": Time.get_ticks_msec(), "run": _run_number}
	row.merge(data)
	if not _file.store_line(JSON.stringify(row)):
		_disable()
		return
	_file.flush()
	if _file.get_error() != OK: _disable()


static func _open() -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY)) != OK:
		_disable()
		return false
	var path := "%s/%d-%d-%d.jsonl" % [
		DIRECTORY, int(Time.get_unix_time_from_system()), OS.get_process_id(), Time.get_ticks_usec(),
	]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		_disable()
		return false
	var build := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--echo-build="): build = arg.trim_prefix("--echo-build=")
	_write("session", {
		"build": build, "graph_version": SpringMapGenerator.GRAPH_VERSION,
		"content_version": SpringMapContent.CONTENT_VERSION,
	})
	return not _unavailable


static func _disable() -> void:
	_unavailable = true
	_file = null
	push_warning("Playtest recording stopped: could not write local log.")
