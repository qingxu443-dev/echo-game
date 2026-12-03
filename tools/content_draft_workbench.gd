extends SceneTree

const DraftEvent = preload("res://tools/draft_event_validation.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_fail("Commands: template-encounter, template-event [id], check-encounter <json>, play-encounter <json>, check-event <json>, probe-event <json> <option> <seed> [id], check-directory <path>")
		return
	match args[0]:
		"template-encounter":
			_print_json(CustomLevelData.demo().to_dict())
		"template-event":
			var id := StringName(args[1]) if args.size() == 2 else &"stranded_caravan"
			var entry := SpringEventCatalog.get_event(id)
			if entry.is_empty():
				_fail("Unknown event: " + String(id))
				return
			var error := DraftEvent.describe_error(entry)
			if not error.is_empty():
				_fail("Event cannot be used as a draft template: " + error)
				return
			_print_json(entry)
		"check-encounter", "play-encounter":
			if args.size() != 2:
				_fail("Supply the encounter JSON path.")
				return
			var design := CustomLevelBridge.load_file(args[1])
			if design == null or not design.error(true).is_empty():
				_fail("Encounter must have a supported schema, legal tiles, and both teams.")
				return
			if args[0] == "check-encounter":
				_print_json({"ok": true, "name": design.data.name, "heroes": design.data.heroes.size(), "enemies": design.data.enemies.size()})
			else:
				SessionSave.path_override = "user://workbench_%d.session" % OS.get_process_id()
				CustomLevelBridge.draft_override = "user://workbench_%d.draft" % OS.get_process_id()
				CustomLevelBridge.design = design
				var code := change_scene_to_file(CustomLevelBridge.BATTLE_PATH)
				if code != OK: _fail("Could not open the sandbox battle scene.")
		"check-event", "probe-event":
			_check_event(args)
		"check-directory":
			if args.size() != 2:
				_fail("Supply the draft directory path.")
				return
			_check_directory(args[1])
		_:
			_fail("Unknown workbench command: " + args[0])


func _check_event(args: PackedStringArray) -> void:
	var probe := args[0] == "probe-event"
	if (probe and args.size() not in [4, 5]) or (not probe and args.size() != 2):
		_fail("Supply an event JSON path and, for probe-event, option index, seed, and optional event ID.")
		return
	var entry: Variant = _read_event(args[1])
	var error := DraftEvent.describe_error(entry)
	if not error.is_empty():
		_fail(error)
		return
	if not probe:
		_print_json({"ok": true, "options": entry.options.size(), "title": entry.title})
		return
	if not args[2].is_valid_int() or not args[3].is_valid_int() or str(args[3].to_int()) != args[3]:
		_fail("Option and seed must be signed integers.")
		return
	var index := args[2].to_int()
	if index < 0 or index >= entry.options.size():
		_fail("Option index is outside the draft.")
		return
	var run := SpringRun.begin(args[3].to_int())
	run.add_coins(100)
	run.add_supplies(5)
	var before := _resources(run)
	var id := StringName(args[4]) if args.size() == 5 else &"content_workbench_draft"
	var result := SpringEventCatalog.resolve_option(run, id, index, entry.options[index])
	_print_json({"event_id": String(id), "option": index, "result": result, "before": before, "after": _resources(run)})


func _check_directory(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		_fail("Could not open draft directory.")
		return
	var checked := 0
	var errors: PackedStringArray = []
	for filename in directory.get_files():
		var file_path := path.path_join(filename)
		if filename.ends_with(".encounter.json"):
			checked += 1
			var design := CustomLevelBridge.load_file(file_path)
			var error := design.error(true) if design != null else "invalid encounter JSON"
			if not error.is_empty(): errors.append("%s: %s" % [filename, error])
		elif filename.ends_with(".event.json"):
			checked += 1
			var error := DraftEvent.describe_error(_read_event(file_path))
			if not error.is_empty(): errors.append("%s: %s" % [filename, error])
	if checked == 0:
		_fail("No .encounter.json or .event.json drafts found.")
		return
	if not errors.is_empty():
		_fail("\n".join(errors))
		return
	_print_json({"ok": true, "checked": checked})


func _read_event(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 1000000:
		return null
	return JSON.parse_string(file.get_as_text())


func _resources(run: SpringRun) -> Dictionary:
	return {"coins": run.coins, "supplies": run.supplies, "health": run.hero_health,
		"pages": run.memory_pages, "items": PackedStringArray(run.items),
		"collectibles": PackedStringArray(run.collectibles), "shop_price": run.shop_price_multiplier}


func _print_json(value: Dictionary) -> void:
	print(JSON.stringify(value))
	quit()


func _fail(error: String) -> void:
	printerr(error)
	quit(2)
