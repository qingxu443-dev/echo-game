extends "res://tests/framework/test_case.gd"

const DIRECTORY := "user://playtests"


func _run() -> void:
	if OS.get_cmdline_user_args().has("--recording-fixture"):
		_run_fixture()
		return
	var previous := _recording_names()
	var without := _invoke_fixture(false)
	_check(without.exit_code == 0, "fixture runs without recording")
	_check(_recording_names() == previous, "recording is off by default")
	var with_log := _invoke_fixture(true)
	_check(with_log.exit_code == 0, "fixture runs with recording")
	_check(without.state == with_log.state and not without.state.is_empty(),
		"recording leaves graph, AP and battle phase unchanged")
	var generated: Array[String] = []
	for name in _recording_names():
		if not previous.has(name): generated.append(name)
	_check(generated.size() == 1, "one JSONL trace is created for the process")
	if generated.size() != 1: return
	var path := DIRECTORY.path_join(generated[0])
	var events: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		events.append(JSON.parse_string(line))
	DirAccess.remove_absolute(path)
	_check(events.all(func(row): return row is Dictionary and row.get("schema") == 1),
		"each line independently parses under the versioned schema")
	var types: Array = events.map(func(row): return row.get("kind"))
	_check(types.count("checkpoint") == 2, "duplicate checkpoint is skipped and changed balance is captured")
	_check(types.has("performance_setup"), "explicit performance opt-in records the device setup")
	_check(events.any(func(row): return row.kind == "frame_batch" and row.scene == "fixture" and row.frame_us == [20000.0, 30000.0]),
		"frame samples exclude unfocused time and flush a short final batch")
	_check(events.any(func(row): return row.kind == "scene_load" and row.scene == "fixture" and int(row.elapsed_us) == 5000),
		"load time uses scene request to scene-ready markers")
	_check(events.any(func(row): return row.kind == "scene_load" and row.scene == "res://scenes/menu/main_menu.tscn" and int(row.elapsed_us) > 0),
		"the real scene travel path records a completed load")
	_check(types.has("battle_opened"), "the regular battle scene records its encounter")
	_check(events.any(func(row): return row.kind == "ap_spent" and int(row.amount) == 1),
		"actual AP spend is captured through the battle controller")
	_check(events.any(func(row): return row.kind == "battle_event" and row.type == "actor_moved"),
		"successful move uses the existing event stream")
	_check(events.any(func(row): return row.kind == "checkpoint" and row.seed == "9223372036854775807"),
		"signed 64-bit seed is serialized without JSON rounding")


func _recording_names() -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(DIRECTORY): return PackedStringArray()
	return DirAccess.get_files_at(DIRECTORY)


func _invoke_fixture(record: bool) -> Dictionary:
	var output: Array = []
	var args := ["--headless", "--path", ".", "--script", get_script().resource_path, "--", "--recording-fixture"]
	args.append("--echo-performance")
	if record: args.append("--echo-playtest")
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var state := ""
	for line in String(output[0] if not output.is_empty() else "").split("\n"):
		if line.begins_with("FIXTURE_STATE "): state = line.strip_edges()
	return {"exit_code": code, "state": state}


func _run_fixture() -> void:
	if PlaytestLog.performance_enabled():
		var recorder := PlaytestPerformance.new()
		recorder.start_load("fixture", 0)
		recorder.scene_changed("fixture", "", 5000)
		recorder.observe_frame(10000, true)
		recorder.observe_frame(30000, true)
		recorder.observe_frame(100000, false)
		recorder.observe_frame(300000, true)
		recorder.observe_frame(330000, true)
		recorder.finish()
	var run := SpringRun.begin(9223372036854775807)
	PlaytestLog.new_run(run)
	PlaytestLog.checkpoint(run, "duplicate")
	run.add_coins(7)
	PlaytestLog.checkpoint(run, "changed")
	var view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(view)
	var battle: BattleController = view.controller
	var hero = battle.get_active_character()
	var moved := false
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var path: Array[Vector2i] = [hero.cell + direction]
		if battle.request_player_move(path):
			moved = true
			break
	_check(moved, "regular battle fixture can move")
	print("FIXTURE_STATE ", JSON.stringify({
		"ap": battle.ap.current, "cell": str(hero.cell), "phase": battle.phase,
		"nodes": run.map.node_count(), "edges": run.map.edge_count(),
	}))
	view.free()
	var loaded := SceneTravel.change(self, "res://scenes/menu/main_menu.tscn") == OK
	_check(loaded, "fixture can load the title through the normal scene travel path")
	if loaded: await scene_changed
