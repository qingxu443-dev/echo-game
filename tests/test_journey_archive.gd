extends "res://tests/framework/test_case.gd"

func _run() -> void:
	var path := "user://journey_archive_test_%d.json" % OS.get_process_id()
	var run := SpringRun.begin(10424, true)
	run.journey_id = "00112233445566778899aabbccddeeff"
	run.grant_collectible(&"col_spring_coin_knot")
	run.add_item(&"item_traveler_tea")
	run.event_log["unsent_letter"] = {"option": 0, "log": []}
	run.event_log["lost_traveler"] = {"option": 0, "log": []}
	run.event_log["unworshipped_shrine"] = {"option": "0", "log": []}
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
	_check(SpringMemoryThread.count(archive.recent[0].memory_choices) == 2
		and not archive.recent[0].memory_choices.has("unworshipped_shrine"),
		"the journey retains only validated memory event choices, even on defeat")
	var restored := SpringRun.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	_check(restored != null and restored.journey_id == run.journey_id, "map JSON preserves the journey identity")
	_check(JourneyArchive.record(restored, &"B001", path) and JourneyArchive.read(path) == archive,
		"restoring and replaying the same settlement is idempotent")
	var next := SpringRun.begin(run.seed_value)
	next.journey_id = "ff112233445566778899aabbccddeeff"
	next.event_log["unsent_letter"] = {"option": 1, "log": []}
	next.finish_run("ended_by_player")
	_check(JourneyArchive.record(next, &"", path), "a later run writes into the same permanent archive")
	archive = JourneyArchive.read(path)
	_check(archive.recent.size() == 2 and archive.recent[0].mode == "normal" and archive.items.has("item_traveler_tea"),
		"new journeys keep earlier discoveries and have independent history identities")
	_check(int(archive.recent[0].memory_choices.unsent_letter.option) == 1
		and int(archive.recent[1].memory_choices.unsent_letter.option) == 0
		and SpringMemoryThread.count(archive.recent[0].memory_choices) == 0,
		"same-seed journeys keep their separate choices, including a choice without a fragment")
	_check(archive.events.unsent_letter.source == SpringEventCatalog.option_label(&"unsent_letter", 0),
		"the global catalogue still shows the first discovery")
	archive.recent[1].erase("memory_choices")
	_check(SaveFile.write_json(path, archive) and not JourneyArchive.read(path).recent[1].has("memory_choices"),
		"pre-replay history remains readable with missing choices")
	var projection := JourneyArchive.project(restored, JourneyArchive.read(path))
	_check(SpringMemoryThread.count(projection.recent[1].memory_choices) == 2
		and not JourneyArchive.read(path).recent[1].has("memory_choices"),
		"the matching old checkpoint can project choices without writing on view")
	_check(JourneyArchive.record(restored, &"", path) and JourneyArchive.read(path).recent.size() == 2
		and SpringMemoryThread.count(JourneyArchive.read(path).recent[1].memory_choices) == 2,
		"the missing snapshot is backfilled on the next durable record without duplicating the run")
	var legacy_image := next.to_dict()
	legacy_image.erase("journey_id")
	var legacy := SpringRun.from_dict(legacy_image)
	_check(legacy != null and legacy.journey_id.is_empty(), "old playthroughs load without inferred discoveries")
	legacy.event_log = {"unsent_letter": {"option": 0}}
	var old_archive := JourneyArchive.project(legacy, JourneyArchive.read(path))
	old_archive.recent[0].erase("memory_choices")
	_check(not JourneyArchive.project(legacy, old_archive).recent[0].has("memory_choices"),
		"old summaries cannot be backfilled from an ambiguous legacy seed")
	var invalid := JourneyArchive.read(path)
	invalid.recent[0].memory_choices.unsent_letter.option = "1"
	_check(SaveFile.write_json(path, invalid), "fixture writes malformed archived memory")
	var invalid_source := FileAccess.get_file_as_string(path)
	_check(JourneyArchive.read(path).is_empty() and not JourneyArchive.record(restored, &"", path)
		and FileAccess.get_file_as_string(path) == invalid_source, "invalid archives are preserved for recovery")
	_check(SaveFile.write_text(path, "{\"version\":99}"), "fixture writes an unsupported future archive")
	_check(not JourneyArchive.record(run, &"B001", path) and FileAccess.get_file_as_string(path) == "{\"version\":99}",
		"an unsupported archive survives an attempted update")
	DirAccess.remove_absolute(path)
