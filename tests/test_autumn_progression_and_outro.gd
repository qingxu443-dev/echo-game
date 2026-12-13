extends "res://tests/framework/test_case.gd"

## Phase 4 end-to-end integration suite:
## Spring -> Summer -> Autumn same-run handoff (normal & hard mode),
## settlement view unlock persistence, Autumn stop-gate before Winter,
## legacy summer_cleared save backward compatibility, and Autumn save/pause round-trip.

const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const RegionScript = preload("res://scripts/spring/spring_region_progression.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const EndingScript = preload("res://scripts/spring/spring_ending.gd")
const OutroScript = preload("res://scripts/spring/spring_outro.gd")
const SettlementScript = preload("res://scripts/spring/spring_battle_settlement_view.gd")
const RunScript = preload("res://scripts/spring/spring_run.gd")


class SettlementProbe:
	extends "res://scripts/spring/spring_battle_settlement_view.gd"
	var destination: String = ""
	var attempts: int = 0
	func _change_scene(path: String) -> Error:
		attempts += 1
		destination = path
		return OK


var _run_path: String = ""
var _stash_path: String = ""


func _run() -> void:
	var pid := OS.get_process_id()
	_run_path = "user://test_autumn_p4_run_%d.json" % pid
	_stash_path = "user://test_autumn_p4_stash_%d.json" % pid
	_test_full_spring_summer_autumn_same_run_chain()
	_test_hard_mode_carries_across_summer_to_autumn()
	_test_settlement_view_hands_off_summer_to_autumn_scene()
	_test_autumn_save_and_legacy_summer_cleared_compat()
	_cleanup()


func _cleanup() -> void:
	for p in [_run_path, _stash_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _boss_victory(run: SpringRun, encounter_seed: int) -> Dictionary:
	var boss: SpringPlace = run.map.boss()
	return {
		"result": "victory",
		"kind": BridgeScript.KIND_BOSS,
		"place": String(boss.id),
		"encounter": String(boss.payload),
		"hero_health": run.hero_health,
		"hero_max_health": run.hero_max_health,
		"seed": encounter_seed,
		"loot": [],
	}


func _test_full_spring_summer_autumn_same_run_chain() -> void:
	var run := RunScript.begin(20261212, false, RealmScript.SPRING)
	_check(run != null and run.region_id == RealmScript.SPRING, "run begins in Spring")
	run.add_coins(45)
	run.grant_collectible(&"col_traveler_coin")

	# Spring Boss -> Summer
	var o1: Dictionary = BridgeScript.settle_result(
		run, _boss_victory(run, 101), [&"spring", &"summer"], RegionScript.next_scene_available(&"spring")
	)
	_check(run.region_id == RealmScript.SUMMER and not run.finished, "Spring boss victory transitions into Summer", String(run.region_id))
	_check(run.has_collectible(&"col_traveler_coin"), "collectibles persist across Spring -> Summer")
	_check(not bool(o1.get("finished_run", true)), "Spring boss victory does not end the run")

	# Summer Boss -> Autumn
	var o2: Dictionary = BridgeScript.settle_result(
		run, _boss_victory(run, 202), [&"spring", &"summer", &"autumn"], RegionScript.next_scene_available(&"summer")
	)
	_check(run.region_id == RealmScript.AUTUMN and not run.finished, "Summer boss victory transitions into Autumn", String(run.region_id))
	_check(run.map.layer_count() == RealmScript.AUTUMN_LAYER_COUNT, "Autumn map uses 9-layer skeleton", str(run.map.layer_count()))
	_check(run.has_collectible(&"col_traveler_coin"), "collectibles persist across Summer -> Autumn")
	_check(not bool(o2.get("finished_run", true)), "Summer boss victory does not end the run")

	# Autumn Boss -> hands off into Winter; Winter without all 4 dews closes with winter_cleared (Ending 1)
	var o3: Dictionary = BridgeScript.settle_result(
		run, _boss_victory(run, 303), [&"spring", &"summer", &"autumn", &"winter"], RegionScript.next_scene_available(&"autumn")
	)
	_check(run.region_id == RealmScript.WINTER and not run.finished, "Autumn boss victory transitions into Winter", String(run.region_id))
	_check(not bool(o3.get("finished_run", true)), "Autumn boss victory continues the expedition into Winter")

	var o4: Dictionary = BridgeScript.settle_result(
		run, _boss_victory(run, 404), [&"spring", &"summer", &"autumn", &"winter", &"finale"], RegionScript.next_scene_available(&"winter")
	)
	_check(run.finished and run.finish_reason == "winter_cleared", "Winter boss without 4 dews closes run with winter_cleared (Ending 1)", run.finish_reason)
	_check(bool(o4.get("finished_run", false)), "Winter incomplete-dew outcome marks finished_run=true")
	_check(SettlementScript.is_terminal_region_outcome(o4), "settlement view recognizes incomplete-dew Winter clear as terminal outro")
	_check(SettlementScript.post_settlement_scene_path(o4) == OutroScript.SCENE_PATH, "Ending 1 routes to SpringOutro scene")


func _test_hard_mode_carries_across_summer_to_autumn() -> void:
	var run := RunScript.begin(7788, true, RealmScript.SUMMER)
	_check(run.route_plan != null and run.route_plan.hard_mode, "Summer run starts in hard mode")
	var outcome: Dictionary = BridgeScript.settle_result(
		run, _boss_victory(run, 7788), [&"spring", &"summer", &"autumn"], true
	)
	_check(run.region_id == RealmScript.AUTUMN and not run.finished, "hard-mode Summer boss advances into Autumn")
	_check(run.route_plan != null and run.route_plan.hard_mode, "hard-mode flag carries across Summer -> Autumn handoff")
	_check(not bool(outcome.get("finished_run", true)), "hard-mode Summer boss does not end the run")


func _test_settlement_view_hands_off_summer_to_autumn_scene() -> void:
	var run := RunScript.begin(5511, false, RealmScript.SUMMER)
	var result := _boss_victory(run, 5511)
	run.pending_battle_settlement = {
		"id": "summer-to-autumn-%d" % OS.get_process_id(),
		"phase": "pending",
		"result": result,
	}
	_check(run.save_to_file(_run_path), "save pending Summer boss settlement")
	_check(AtelierStash.save_state({"shards": 0, "loadout": []}, _stash_path), "seed isolated atelier wallet")
	var view := SettlementProbe.new()
	view.run_path = _run_path
	view.atelier_path = _stash_path
	root.add_child(view)
	await process_frame
	_check(view.prepared, "settlement view prepares Summer boss outcome")
	var transition: Dictionary = view.outcome.get("region_transition", {})
	_check(String(transition.get("next_region", "")) == "autumn" and bool(transition.get("can_enter", false)),
		"settlement view provisionally unlocks and enables Autumn handoff", str(transition))
	view._confirm_and_return()
	_check(view.leaving and view.destination == "res://scenes/autumn/autumn_map.tscn",
		"confirming Summer boss settlement routes directly to scenes/autumn/autumn_map.tscn", view.destination)
	RegionScript.clear_pending_transition()
	view.queue_free()
	await process_frame


func _test_autumn_save_and_legacy_summer_cleared_compat() -> void:
	var autumn_run := RunScript.begin(9901, false, RealmScript.AUTUMN)
	autumn_run.grant_collectible(&"col_autumn_harvest_crown")
	_check(autumn_run.save_to_file(_run_path), "save active Autumn run to disk")
	var loaded := RunScript.load_from_file(_run_path)
	_check(loaded != null and loaded.region_id == RealmScript.AUTUMN, "Autumn run restores with region_id=autumn")
	if loaded != null:
		_check(loaded.has_collectible(&"col_autumn_harvest_crown"), "Autumn collectible survives disk round-trip")
		_check(loaded.map.layer_count() == RealmScript.AUTUMN_LAYER_COUNT, "restored Autumn map keeps 9 layers")

	# Legacy summer_cleared save remains valid and complete in Outro & Ending.
	var legacy := RunScript.begin(9902, false, RealmScript.SUMMER)
	legacy.finish_run("summer_cleared")
	_check(legacy.save_to_file(_run_path), "save legacy summer_cleared run")
	var restored_legacy := RunScript.load_from_file(_run_path)
	_check(OutroScript.is_complete(restored_legacy), "OutroScript.is_complete accepts legacy summer_cleared saves")
	_check(EndingScript.has_ending("summer_cleared") and EndingScript.has_ending("autumn_cleared"),
		"both summer_cleared and autumn_cleared endings coexist")
