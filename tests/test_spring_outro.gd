extends "res://tests/framework/test_case.gd"

const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const OUTRO_PATH := "res://scenes/spring/spring_outro.tscn"
var run_path := "user://outro_run_%d.json" % OS.get_process_id()
var stash_path := "user://outro_wallet_%d.json" % OS.get_process_id()

class MapProbe extends "res://scripts/spring/spring_map_view.gd":
	var destination := ""
	func _ready() -> void:
		flow.scene_change = _travel
		super._ready()
	func _travel(_tree: SceneTree, path: String, _label: String = "") -> Error:
		destination = path
		return OK

class SettlementProbe extends "res://scripts/spring/spring_battle_settlement_view.gd":
	var destination := ""
	var fail_next := false
	func _change_scene(path: String) -> Error:
		if fail_next:
			fail_next = false
			return ERR_CANT_OPEN
		destination = path
		return OK

class OutroProbe extends "res://scripts/spring/spring_outro.gd":
	var destination := ""
	var attempts := 0
	var fail_next := false
	func _change_scene(path: String) -> Error:
		attempts += 1
		if fail_next:
			fail_next = false
			return ERR_CANT_OPEN
		destination = path
		return OK


func _run() -> void:
	var shell = root.get_node("GameShell")
	shell.animations_enabled = false
	await _test_completed_map_does_not_restart()
	await _test_boss_confirmation_route()
	await _test_outro_animation_and_exit()
	await _test_summer_completion_uses_its_own_outro()
	await _test_spring_boss_unlocks_and_enters_summer()
	await _test_redirect_waits_for_entry()
	for path in [run_path, stash_path, SpringSaveTransaction.journal_path(stash_path)]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	SpringBattleBridge.clear_pending()
	SpringBattleBridge.last_result = {}
	SpringBattleBridge.requested_mode = ""
	for voice in shell.audio.voices: voice.stop()
	await create_timer(0.05, true).timeout


func _test_completed_map_does_not_restart() -> void:
	SpringBattleBridge.clear_pending()
	SpringBattleBridge.restore_map = false
	SpringBattleBridge.last_result = {}
	SpringBattleBridge.requested_mode = ""
	var run := SpringRun.begin(3)
	run.finish_run("cleared")
	run.settled_battle_ids.assign(["completed-boss"])
	_check(run.save_to_file(run_path) and AtelierStash.save_state({"shards": 80, "loadout": ["item_dusk_potion"]}, stash_path), "seed a durably completed expedition and untouched packed supplies")
	var before_run := FileAccess.get_file_as_string(run_path)
	var before_wallet := FileAccess.get_file_as_string(stash_path)
	var map := MapProbe.new()
	map.save_path = run_path
	map.atelier_save_path = stash_path
	root.add_child(map)
	_check(map.run != null and map.run.finished and map.run.seed_value == 3, "reopening a completed map retains its finish flag and original seed")
	_check(map.destination == OUTRO_PATH, "completed Spring routes to the explicit outro rather than a new expedition")
	_check(FileAccess.get_file_as_string(run_path) == before_run and FileAccess.get_file_as_string(stash_path) == before_wallet, "automatic return never replaces completed progress or consumes packed supplies")
	map.queue_free()
	await process_frame
	# Only the player's explicit new-expedition action may replace a finished run.
	SpringBattleBridge.requested_mode = "normal"
	map = MapProbe.new()
	map.save_path = run_path
	map.atelier_save_path = stash_path
	root.add_child(map)
	_check(not map.run.finished and map.destination.is_empty(), "explicit new expedition still starts normally")
	_check(AtelierStash.read_state(stash_path).loadout.is_empty(), "only explicit departure transfers the next packed supplies")
	map.queue_free()
	await process_frame
	run.finish_run("defeat")
	run.save_to_file(run_path)
	before_run = FileAccess.get_file_as_string(run_path)
	map = MapProbe.new()
	map.save_path = run_path
	map.atelier_save_path = stash_path
	root.add_child(map)
	_check(map.run.finished and map.run.finish_reason == "defeat" and map.destination.is_empty(), "finished defeat keeps the existing end panel rather than silently restarting")
	_check(FileAccess.get_file_as_string(run_path) == before_run, "reading a finished defeat never replaces its checkpoint")
	map.queue_free()
	await process_frame


func _test_boss_confirmation_route() -> void:
	# The dedicated outro confirmation fixture must use the current terminal
	# region. Spring hands into Summer, and Summer hands into Autumn.
	var run := SpringRun.begin(7, false, &"autumn")
	var boss: SpringPlace
	for place in run.map.all_nodes():
		if place.kind == SpringPlace.Kind.BOSS: boss = place
	var result := {"result": "victory", "kind": "boss", "place": str(boss.id), "hero_health": run.hero_health, "hero_max_health": run.hero_max_health, "seed": 7, "loot": []}
	run.pending_battle_settlement = {"id": "outro-boss-once", "phase": "pending", "result": result}
	_check(run.save_to_file(run_path) and AtelierStash.save_state({"shards": 80, "loadout": ["item_dusk_potion"]}, stash_path), "seed real pending Boss result and isolated wallet")
	var view := SettlementProbe.new()
	view.run_path = run_path
	view.atelier_path = stash_path
	root.add_child(view)
	_check(view.prepared and view.run.finished and view.run.finish_reason == "autumn_cleared", "actual settlement prepares Boss clear as a finished run")
	var pending_map := MapProbe.new()
	pending_map.save_path = run_path
	pending_map.atelier_save_path = stash_path
	root.add_child(pending_map)
	_check(pending_map.destination == "res://scenes/spring/spring_battle_settlement.tscn", "pending prepared reward takes priority over the ending presentation")
	pending_map.queue_free()
	await process_frame
	var shards: int = int(view.outcome.get("atelier_shards", 0))
	# 首领的三选一只能在结算页上挑：打赢首领的同时本局已经 `cleared`，返回目标是
	# 收尾演出而不是地图。不挑就走，等于把终局奖励丢掉。
	_check(not view.run.reward_choices.is_empty(), "a Boss win hands the player a choice to take first")
	var card_click := InputEventMouseButton.new()
	card_click.button_index = MOUSE_BUTTON_LEFT
	card_click.pressed = true
	card_click.position = view.OverlayViewScript.reward_card_rect(0).get_center()
	view._gui_input(card_click)
	_check(view.run.reward_choices.is_empty(), "taking a card clears the hand before the player may leave")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = view.RETURN_BUTTON.get_center()
	view.fail_next = true
	view._gui_input(click)
	_check(not view.leaving and not view.status_message.is_empty(), "failed outro navigation keeps the settlement retryable")
	_check(AtelierStash.read_state(stash_path).shards == 80 + shards, "navigation failure occurs after durable reward commit")
	view._gui_input(click)
	_check(view.destination == OUTRO_PATH, "actual Boss confirmation goes directly to closing presentation")
	var restored := SpringRun.load_from_file(run_path)
	_check(restored != null and restored.pending_battle_settlement.is_empty() and restored.settled_battle_ids.has("outro-boss-once"), "outro navigation follows durable receipt and pending-record cleanup")
	view._gui_input(click)
	_check(AtelierStash.read_state(stash_path).shards == 80 + shards and AtelierStash.read_state(stash_path).loadout == ["item_dusk_potion"], "repeated confirmation neither duplicates shards nor consumes next expedition supplies")
	view.queue_free()
	await process_frame


func _test_outro_animation_and_exit() -> void:
	var old_slot := SessionSave.path_override
	SessionSave.path_override = "user://outro_suspend_%d.json" % OS.get_process_id()
	var completed := SpringRun.load_from_file(run_path)
	_check(SessionSave.write({"scene": "map", "run": completed.to_dict(), "ui": {}}), "seed a completed map suspend checkpoint for explicit exit cleanup")
	var before_run := FileAccess.get_file_as_string(run_path)
	var before_wallet := FileAccess.get_file_as_string(stash_path)
	var view := OutroProbe.new()
	view.run_path = run_path
	root.add_child(view)
	current_scene = view
	view.size = Vector2(1280, 800)
	var shell = root.get_node("GameShell")
	shell._scene_changed()
	_check(view.status_message.is_empty() and not view.ready_to_exit(), "closing scene starts its reveal animation from the confirmed Boss clear")
	_check(view.NOTICE.contains("夏之境") and view.NOTICE.contains("尚未开放") and not view.NOTICE.contains("尚未制作"),
		"the notice says the region is closed, not unbuilt", view.NOTICE)
	_check(view.EXIT_NOTICE.contains("返回标题"), "the exit is stated explicitly")
	view._process(view.DURATION + 1)
	_check(view.ready_to_exit() and view.destination.is_empty() and not view.leaving, "finished animation waits for player acknowledgement instead of starting another run")
	view.elapsed = 0.1
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	view._input(key)
	_check(view.ready_to_exit() and view.destination.is_empty(), "first skip input only reveals the ending and does not leave immediately")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = GameplayHudLayout.map_fit(view.size) * view.EXIT_BUTTON.get_center()
	view.elapsed = 0.1
	view._gui_input(touch)
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = touch.position
	view._gui_input(emulated)
	_check(view.ready_to_exit() and view.attempts == 0 and not view.leaving, "touch skip plus its emulated mouse cannot also acknowledge the ending")
	view.fail_next = true
	view._gui_input(touch)
	_check(not view.leaving and view.attempts == 1 and not view.status_message.is_empty(), "failed return to title keeps a readable retry state")
	_check(FileAccess.file_exists(SessionSave.path()) and FileAccess.get_file_as_string(run_path) == before_run and FileAccess.get_file_as_string(stash_path) == before_wallet, "failed navigation preserves checkpoint, rewards and suspend data")
	view._gui_input(touch)
	_check(view.leaving and view.destination == view.TITLE_PATH and view.attempts == 2, "fitted touch exit returns to title only after acknowledgement")
	_check(not FileAccess.file_exists(SessionSave.path()) and FileAccess.get_file_as_string(run_path) == before_run and FileAccess.get_file_as_string(stash_path) == before_wallet, "successful exit clears stale suspend state while keeping completed run and wallet intact")
	view._gui_input(touch)
	_check(view.attempts == 2, "repeated exit input cannot schedule a second scene change")
	view.queue_free()
	await process_frame
	var invalid := OutroProbe.new()
	invalid.run_path = run_path + ".missing"
	root.add_child(invalid)
	_check(not invalid.status_message.is_empty() and invalid.ready_to_exit(), "missing completion data shows an error without creating another expedition")
	invalid.queue_free()
	await process_frame
	SessionSave.clear()
	SessionSave.path_override = old_slot




func _test_summer_completion_uses_its_own_outro() -> void:
	# 1. Backward compatibility: legacy saves already finished with "summer_cleared" still render cleanly.
	var legacy := SpringRun.begin(19, false, &"summer")
	legacy.finish_run("summer_cleared")
	_check(legacy.save_to_file(run_path), "save a legacy completed Summer expedition")
	var legacy_view := OutroProbe.new()
	legacy_view.run_path = run_path
	root.add_child(legacy_view)
	_check(legacy_view.run != null and legacy_view.is_complete(legacy_view.run), "the outro still accepts a legacy summer_cleared run")
	_check(str(legacy_view.NOTICE_BY_REASON.get("summer_cleared", "")).contains("秋之境暂未开放"),
		"the legacy Summer outro notice remains preserved")
	_check(str(SpringEnding.ending_for("summer_cleared").get("title", "")).contains("夏境"),
		"the legacy Summer ending title remains preserved")
	legacy_view.queue_free()
	await process_frame

	# 2. Current release: defeating the Summer boss hands off into Autumn; defeating the Autumn boss closes with autumn_cleared.
	var run := SpringRun.begin(19, false, &"summer")
	var summer_boss: SpringPlace = run.map.boss()
	var summer_result := {
		"result": "victory",
		"kind": "boss",
		"place": String(summer_boss.id),
		"hero_health": run.hero_health,
		"hero_max_health": run.hero_max_health,
		"seed": 19,
		"loot": [],
	}
	var summer_outcome: Dictionary = BridgeScript.settle_result(run, summer_result, [&"spring", &"summer", &"autumn"], true)
	_check(String(run.region_id) == "autumn" and not run.finished,
		"defeating the Summer boss hands off cleanly into Autumn in the same run", String(run.region_id))
	_check(not bool(summer_outcome.get("finished_run", true)), "Summer boss clear continues the run into Autumn")

	var autumn_boss: SpringPlace = run.map.boss()
	var autumn_result := {
		"result": "victory",
		"kind": "boss",
		"place": String(autumn_boss.id),
		"hero_health": run.hero_health,
		"hero_max_health": run.hero_max_health,
		"seed": 19,
		"loot": [],
	}
	var autumn_outcome: Dictionary = BridgeScript.settle_result(run, autumn_result, [&"spring", &"summer", &"autumn", &"winter"], true)
	_check(String(run.region_id) == "autumn",
		"even an already-unlocked Winter cannot be entered in this release")
	_check(run.finished and run.finish_reason == "autumn_cleared",
		"defeating the Autumn boss ends the run with autumn_cleared")
	_check(bool(autumn_outcome.get("finished_run", false))
		and str(autumn_outcome.get("message", "")).contains("冬之境暂未开放")
		and str(autumn_outcome.get("message", "")).contains("本局未尽之春结束"),
		"the Autumn boss settlement explicitly closes this run and names the unavailable Winter")
	_check(run.save_to_file(run_path), "save a completed Autumn expedition")
	var view := OutroProbe.new()
	view.run_path = run_path
	root.add_child(view)
	_check(view.run != null and view.is_complete(view.run), "the outro accepts a completed Autumn run")
	_check(str(view.NOTICE_BY_REASON.get("autumn_cleared", "")).contains("冬之境暂未开放"),
		"the Autumn outro says Winter is not open")
	_check(str(SpringEnding.ending_for("autumn_cleared").get("title", "")).contains("秋境"),
		"the ending title identifies the Autumn chapter")
	view.queue_free()
	await process_frame

func _test_spring_boss_unlocks_and_enters_summer() -> void:
	var run := SpringRun.begin(23)
	var boss: SpringPlace = run.map.boss()
	var result := {
		"result": "victory",
		"kind": "boss",
		"place": String(boss.id),
		"hero_health": run.hero_health,
		"hero_max_health": run.hero_max_health,
		"seed": 23,
		"loot": [],
	}
	run.pending_battle_settlement = {"id": "spring-to-summer-%d" % OS.get_process_id(), "phase": "pending", "result": result}
	_check(run.save_to_file(run_path), "save the Spring boss victory before preparing its settlement")
	_check(AtelierStash.save_state({"shards": 0, "loadout": []}, stash_path), "seed an isolated atelier wallet")
	var view := SettlementProbe.new()
	view.run_path = run_path
	view.atelier_path = stash_path
	root.add_child(view)
	var transition: Dictionary = view.outcome.get("region_transition", {})
	_check(view.prepared and bool(transition.get("can_enter", false)),
		"the actual Spring boss settlement unlocks the Summer handoff")
	_check(String(view.run.region_id) == "summer" and not view.run.finished,
		"the same expedition continues in Summer instead of ending after Spring")
	_check(str(transition.get("scene_path", "")).ends_with("summer_map.tscn"),
		"the settlement points to the real Summer map scene")
	if not view.run.reward_choices.is_empty():
		view._pick_reward(view.OverlayViewScript.reward_card_rect(0).get_center())
	view._confirm_and_return()
	_check(view.destination.ends_with("summer_map.tscn") and view.leaving,
		"confirming Spring settlement enters the Summer map")
	_check(SpringRegionProgression.get_unlocked_region_ids().has(&"summer"),
		"confirming the handoff persists the Summer unlock")
	view.queue_free()
	await process_frame


func _test_redirect_waits_for_entry() -> void:
	var run := SpringRun.begin(3)
	run.save_to_file(run_path)
	var map := MapProbe.new()
	map.save_path = run_path
	map.atelier_save_path = stash_path
	root.add_child(map)
	current_scene = map
	map.flow.scene_change = Callable()
	var shell = root.get_node("GameShell")
	shell.stage = "waiting"
	var before_message := map.status_message
	map.flow._redirect_after_entry(map, SpringOutro.TITLE_PATH, "测试安全回流")
	await process_frame
	_check(current_scene == map and map.status_message == before_message, "entry-time redirect waits for the existing shell transition instead of failing busy")
	shell.stage = ""
	shell.animations_enabled = false
	for _i in range(4): await process_frame
	_check(current_scene != map and current_scene.scene_file_path == SpringOutro.TITLE_PATH, "deferred redirect reaches its scene once the opening handoff is idle")
	current_scene.queue_free()
	await process_frame
