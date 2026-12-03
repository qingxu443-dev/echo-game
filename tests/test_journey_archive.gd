extends "res://tests/framework/test_case.gd"

func _run() -> void:
	var path := "user://journey_archive_test_%d.json" % OS.get_process_id()
	var run := SpringRun.begin(10424, true)
	run.journey_id = "00112233445566778899aabbccddeeff"
	run.grant_collectible(&"col_spring_coin_knot")
	run.add_item(&"item_traveler_tea")
	run.event_log["unsent_letter"] = {"option": 0, "log": []}
	run.finish_run("defeat")
	_check(JourneyArchive.read(path).items.is_empty(), "reading a fresh profile has no discoveries")
	_check(not FileAccess.file_exists(path), "opening the catalogue does not write a profile")
	_check(JourneyArchive.record(run, &"B001", path), "confirmed travel records are written")
	var archive := JourneyArchive.read(path)
	_check(archive.items.has("col_spring_coin_knot") and archive.items.has("item_traveler_tea"),
		"real held item and collectible IDs share the profile index")
	var roster := SpringEncounterCatalog.roster_of(&"B001")
	_check(not roster.is_empty() and archive.enemies.has(roster[0]), "settled encounter roster is discoverable")
	_check(archive.events.get("unsent_letter", {}).get("source") == SpringEventCatalog.option_label(&"unsent_letter", 0),
		"event archive uses the completed choice label")
	_check(archive.recent.size() == 1 and archive.recent[0].reason == "defeat" and archive.recent[0].mode == "hard",
		"defeat remains in history with its actual mode")
	var restored := SpringRun.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	_check(restored != null and restored.journey_id == run.journey_id, "map JSON preserves the journey identity")
	_check(JourneyArchive.record(restored, &"B001", path) and JourneyArchive.read(path) == archive,
		"restoring and replaying the same settlement is idempotent")
	var next := SpringRun.begin(run.seed_value)
	next.journey_id = "ff112233445566778899aabbccddeeff"
	next.finish_run("ended_by_player")
	_check(JourneyArchive.record(next, &"", path), "a later run writes into the same permanent archive")
	archive = JourneyArchive.read(path)
	_check(archive.recent.size() == 2 and archive.recent[0].mode == "normal" and archive.items.has("item_traveler_tea"),
		"new journeys keep earlier discoveries and have independent history identities")
	var legacy_image := next.to_dict()
	legacy_image.erase("journey_id")
	var legacy := SpringRun.from_dict(legacy_image)
	_check(legacy != null and legacy.journey_id.is_empty(), "old playthroughs load without inferred discoveries")
	_check(SaveFile.write_text(path, "{\"version\":99}"), "fixture writes an unsupported future archive")
	_check(not JourneyArchive.record(run, &"B001", path) and FileAccess.get_file_as_string(path) == "{\"version\":99}",
		"an unsupported archive survives an attempted update")
	DirAccess.remove_absolute(path)
