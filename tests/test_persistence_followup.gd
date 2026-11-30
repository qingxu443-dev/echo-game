extends "res://tests/framework/test_case.gd"

const Mail = preload("res://scripts/meta/communications_mail_service.gd")
const SessionSaveScript = preload("res://scripts/persistence/session_save.gd")
var prefix := "user://persistence_followup_%d" % OS.get_process_id()
var files: Array[String] = []


func _run() -> void:
	_test_stale_mail_edits()
	_test_failed_mail_edits()
	await _test_config_updates()
	_test_resume_returns_to_the_runs_own_region()
	for path in files:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)


func _path(suffix: String) -> String:
	var path := prefix + suffix
	files.append(path)
	return path


func _test_stale_mail_edits() -> void:
	var mail_path := _path("_mail.json")
	var store_path := _path("_fragments.json")
	Mail.fragment_path_override = store_path
	Mail.journal_path_override = _path("_claim.transaction")
	Mail.save_slots_override = [{"id": "default", "name": "test", "valid": true}]
	for action in ["read", "archive", "notice", "delete"]:
		for path in [mail_path, store_path]:
			if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
		var mailbox := Mail.load_mailbox(mail_path)
		var stale := mailbox.duplicate(true)
		var id: String = mailbox.mails[0].id
		if action == "delete":
			var choices: Array[String] = []
			for _i in range(10): choices.append("attack")
			_check(Mail.claim_all(mailbox, id, "default", choices, mail_path, 300).ok, "seed fully claimed mail before stale delete")
		else:
			_check(Mail.claim_attachment(mailbox, id, "fragment_small_10", "default", [], mail_path, 200).ok, "seed real receipt before stale " + action)
		var durable := FileAccess.get_file_as_string(mail_path)
		_check(not Mail.save_mailbox(stale, mail_path) and FileAccess.get_file_as_string(mail_path) == durable, "generic stale save cannot erase a durable claim receipt: " + action)
		# Restore a known image so each edit assertion diagnoses its own defect.
		SaveFile.write_json(mail_path, mailbox)
		var count := FragmentStore.load_store(store_path).modules.size()
		match action:
			"read": _check(Mail.mark_read(stale, id, mail_path), "stale read edits the current durable mailbox")
			"archive": _check(Mail.archive_mail(stale, id, mail_path), "stale archive edits the current durable mailbox")
			"notice": _check(Mail.consume_new_mail_notice(stale, mail_path).count == 1, "stale notice is recorded once")
			"delete": _check(Mail.delete_mail(stale, id, mail_path).ok, "stale delete sees the completed claims")
		var loaded := Mail.load_mailbox(mail_path)
		var expected_ledger: Dictionary = JSON.parse_string(JSON.stringify(mailbox.claim_ledger))
		_check(loaded.claim_ledger == expected_ledger, "non-reward edits retain all claim history: " + action)
		match action:
			"read": _check(loaded.mails[0].read, "read flag survives disk reload")
			"archive": _check(loaded.mails[0].archived, "archive flag survives disk reload")
			"notice": _check(Mail.consume_new_mail_notice(loaded, mail_path).count == 0, "persisted notice is not shown twice")
			"delete": _check(loaded.mails.is_empty(), "fully claimed mail is durably deleted without deleting receipts")
		_check(not Mail.claim_attachment(loaded, id, "fragment_small_10", "default", [], mail_path, 501).ok and FragmentStore.load_store(store_path).modules.size() == count, "editing stale mail cannot enable a second reward: " + action)
	var current := Mail.load_mailbox(mail_path)
	for receipt in current.claim_ledger.values(): receipt.claimed_at = int(receipt.claimed_at)
	_check(Mail.save_mailbox(current, mail_path), "valid native integer receipts survive comparison with plain JSON numbers")
	var durable := FileAccess.get_file_as_string(mail_path)
	var altered := Mail.load_mailbox(mail_path)
	altered.claim_ledger.values()[0].claimed_at += 1
	_check(not Mail.save_mailbox(altered, mail_path) and FileAccess.get_file_as_string(mail_path) == durable, "generic edit cannot change an existing receipt")
	var live := Mail.load_mailbox(mail_path)
	var before := JSON.stringify(live)
	SaveFile.write_json(Mail.journal_path(), {"version": 99})
	_check(not Mail.save_mailbox(live, mail_path) and not Mail.mark_read(live, "absent", mail_path), "incomplete reward transaction blocks other mailbox writes")
	_check(FileAccess.get_file_as_string(mail_path) == durable and JSON.stringify(live) == before and FileAccess.file_exists(Mail.journal_path()), "blocked edit preserves mailbox, memory and recovery journal")
	DirAccess.remove_absolute(Mail.journal_path())
	Mail.fragment_path_override = ""
	Mail.journal_path_override = ""
	Mail.save_slots_override = []


func _test_failed_mail_edits() -> void:
	var blocked := prefix + "_blocked"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(blocked))
	var marker := blocked + "/original.json"
	SaveFile.write_json(marker, {"keep": true})
	for action in ["read", "archive", "notice", "delete"]:
		var mailbox := Mail._default_mailbox()
		mailbox.mails[0].expires_at = 1
		var original := JSON.stringify(mailbox)
		var id: String = mailbox.mails[0].id
		match action:
			"read": _check(not Mail.mark_read(mailbox, id, blocked), "read reports a failed replacement")
			"archive": _check(not Mail.archive_mail(mailbox, id, blocked), "archive reports a failed replacement")
			"notice": _check(Mail.consume_new_mail_notice(mailbox, blocked).count == 0, "failed notice remains available for retry")
			"delete":
				var result := Mail.delete_mail(mailbox, id, blocked)
				_check(not result.ok and not result.message.contains("已删除"), "failed delete never displays success")
		_check(JSON.stringify(mailbox) == original, "failed edit retains live mailbox: " + action)
		_check(FileAccess.get_file_as_string(marker) == JSON.stringify({"keep": true}, "\t"), "failed replacement preserves destination contents: " + action)
		var leftovers := DirAccess.get_files_at("user://")
		_check(not Array(leftovers).any(func(name): return str(name).begins_with(blocked.get_file() + ".") and str(name).ends_with(".tmp")), "failed write cleans only its temporary file: " + action)
	DirAccess.remove_absolute(marker)
	DirAccess.remove_absolute(blocked)
	Mail.journal_path_override = _path("_ui.transaction")
	SaveFile.write_json(Mail.journal_path(), {"version": 99})
	var terminal = load("res://scripts/ui/communications_terminal.gd").new()
	terminal.mailbox = Mail._default_mailbox()
	terminal.selected_mail_id = str(terminal.mailbox.mails[0].id)
	var before_ui := JSON.stringify(terminal.mailbox)
	terminal._open_selected_mail()
	_check(terminal.notice.contains("未能保存") and JSON.stringify(terminal.mailbox) == before_ui, "actual terminal keeps its displayed mail and reports a failed read update")
	terminal.free()
	DirAccess.remove_absolute(Mail.journal_path())
	Mail.journal_path_override = ""


func _test_config_updates() -> void:
	var audio_path := _path("_audio.cfg")
	var config := ConfigFile.new()
	config.set_value("audio", "music", true)
	config.set_value("audio", "effects", true)
	config.set_value("other", "scale", 1.25)
	config.save(audio_path)
	var audio := GameAudio.new()
	audio.settings_path = audio_path
	root.add_child(audio)
	_check(audio.set_enabled("music", false), "valid audio setting persists")
	config = ConfigFile.new()
	config.load(audio_path)
	_check(config.get_value("other", "scale", 0) == 1.25 and not config.get_value("audio", "music", true), "audio update preserves unrelated config data")
	config.set_value("audio", "music", "false")
	config.save(audio_path)
	var original := FileAccess.get_file_as_string(audio_path)
	_check(not audio.set_enabled("effects", false) and audio.effects_enabled and FileAccess.get_file_as_string(audio_path) == original, "invalid audio fields preserve disk and live settings")
	var blocked := prefix + "_config_blocked"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(blocked))
	var marker := blocked + "/original.json"
	SaveFile.write_json(marker, {"keep": true})
	audio.settings_path = blocked
	_check(not audio.set_enabled("effects", false) and audio.effects_enabled, "audio replacement failure keeps the live mixer preference")
	_check(not SaveFile.write_config(blocked, config) and FileAccess.get_file_as_string(marker) == JSON.stringify({"keep": true}, "\t"), "atomic config replacement failure preserves the destination")
	var leftovers := DirAccess.get_files_at("user://")
	_check(not Array(leftovers).any(func(name): return str(name).begins_with(blocked.get_file() + ".") and str(name).ends_with(".tmp")), "failed config replacement cleans its temporary file")
	DirAccess.remove_absolute(marker)
	DirAccess.remove_absolute(blocked)
	audio.queue_free()
	await process_frame
	await create_timer(0.05, true).timeout
	var region_path := _path("_region.cfg")
	config = ConfigFile.new()
	config.set_value("progression", "unlocked_regions", ["spring", "future_region"])
	config.set_value("other", "keep", 7)
	config.save(region_path)
	_check(SpringRegionProgression.unlock_region(&"summer", region_path), "known region can be unlocked")
	config = ConfigFile.new()
	config.load(region_path)
	_check(config.get_value("progression", "unlocked_regions", []).has("future_region") and config.get_value("other", "keep", 0) == 7, "unlock retains future IDs and unrelated config sections")
	_check(not SpringRegionProgression.get_unlocked_region_ids(region_path).has(&"future_region"), "retained unknown region does not become playable")
	config.set_value("progression", "unlocked_regions", "broken")
	config.save(region_path)
	original = FileAccess.get_file_as_string(region_path)
	_check(not SpringRegionProgression.unlock_region(&"summer", region_path) and FileAccess.get_file_as_string(region_path) == original, "malformed unlock list is never silently replaced")


## 地图暂停要回到本局所在区域的场景。写死春之境时，夏/秋/冬的局会"回到春之境"——
## 现在四份场景挂同一个脚本看不出差别，等场景分化就是真错。
func _test_resume_returns_to_the_runs_own_region() -> void:
	_check(SessionSaveScript.map_scene_for({"region": "summer"}).ends_with("summer_map.tscn"),
		"a summer run resumes into the summer scene")
	_check(SessionSaveScript.map_scene_for({"region": "winter"}).ends_with("winter_map.tscn"),
		"a winter run resumes into the winter scene")
	_check(SessionSaveScript.map_scene_for({}).ends_with("spring_map.tscn"),
		"a save without a region falls back to spring")
	_check(SessionSaveScript.map_scene_for({"region": "nowhere"}).ends_with("spring_map.tscn"),
		"an unknown region falls back to spring")
