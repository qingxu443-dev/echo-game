extends SceneTree

## Standalone diagnostic for the remaining cross-encounter health issue.
## It uses only a process-specific fragment file, never the real module store.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "user://fragment_vitality_probe_%d.json" % OS.get_process_id()
	FragmentStore.default_path_override = path
	var store := FragmentStore.load_store(path)
	store.add_modules([{"instance_id": "probe_hp", "size": "small", "capacity": 1, "main_stat": "health", "sub_stat": "", "attributes": {"health": 5.0}, "created_seed": 0}])
	store.install("sakura", 0, "probe_hp")
	if not store.save(): quit(2); return
	var base_max: int = CharacterCatalog.get_definition("sakura").max_health
	var expected_max: int = roundi(float(base_max) * 1.05)
	var run := SpringRun.begin(3)
	run.party_character_ids.assign(["sakura"])
	run.hero_health = roundi(float(base_max) / 2.0)
	run.party_vitals = {"sakura": {"health": run.hero_health, "max_health": base_max}}
	SpringBattleBridge.prepare(run, &"B001", &"battle_1")
	var view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(view)
	var actual: int = view.controller.actors.sakura.max_health
	print(JSON.stringify({"scenario": "install 5% health fragment before the next Spring encounter", "expected_maximum": expected_max, "actual_maximum": actual}))
	view.queue_free()
	SpringBattleBridge.clear_pending()
	FragmentStore.default_path_override = ""
	DirAccess.remove_absolute(path)
	await process_frame
	quit(0 if actual == expected_max else 1)
