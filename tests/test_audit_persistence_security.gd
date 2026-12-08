extends "res://tests/framework/test_case.gd"

## Batch 1 audit regressions: persistence integrity, save validation, and security isolation.

const CustomEditorScene = preload("res://scenes/custom/custom_editor.tscn")
const BattleScene = preload("res://scenes/main/main.tscn")
const SpringMapScene = preload("res://scenes/spring/spring_map.tscn")
const SpringMapFlowScript = preload("res://scripts/spring/spring_map_flow.gd")
const SpringRunStorageScript = preload("res://scripts/spring/spring_run_storage.gd")
const SpringSaveTransactionScript = preload("res://scripts/persistence/spring_save_transaction.gd")
const SpringSaveValidationScript = preload("res://scripts/spring/spring_save_validation.gd")
const SpringRunCarryScript = preload("res://scripts/spring/spring_run_carry.gd")
const CommunicationsMailServiceScript = preload("res://scripts/meta/communications_mail_service.gd")
const CollectibleRulesAdvancedScript = preload("res://scripts/battle/spring_collectible_rules_advanced.gd")

var pid := OS.get_process_id()


func _run() -> void:
	await _test_custom_level_path_confinement()
	await _test_custom_level_validation_and_mushroom_isolation()
	await _test_final_moment_ap_penalty_pause_and_session_validation()
	await _test_stale_session_vs_transaction_recovery()
	_test_fragment_store_mail_journal_and_locked_mail()
	_test_spring_save_validation_and_restore_order()


func _test_custom_level_path_confinement() -> void:
	var level := CustomLevelData.demo()
	var official_stash := "user://atelier_stash.json"
	var stash_before := FileAccess.get_file_as_string(official_stash) if FileAccess.file_exists(official_stash) else ""
	_check(not CustomLevelBridge.is_safe_path("user://custom_levels/../atelier_stash.json"), "traversal out of custom_levels is rejected")
	_check(not CustomLevelBridge.is_safe_path("user://spring_run.json"), "direct official spring_run.json is rejected")
	_check(not CustomLevelBridge.is_safe_path("user://save_slots/default/fragments.json"), "save_slots/ path is rejected")
	_check(not CustomLevelBridge.save_file(level, "user://custom_levels/../atelier_stash.json"), "save_file blocks traversal overwrite")
	_check(not CustomLevelBridge.save_file(level, "user://spring_run.json"), "save_file blocks official spring_run.json")
	var stash_after := FileAccess.get_file_as_string(official_stash) if FileAccess.file_exists(official_stash) else ""
	_check(stash_after == stash_before, "blocked traversal leaves official stash untouched")
	var good_path := "user://custom_levels/audit_safe_%d.json" % pid
	DirAccess.make_dir_recursive_absolute("user://custom_levels")
	_check(CustomLevelBridge.is_safe_path(good_path, true), "valid path inside custom_levels is allowed")
	_check(CustomLevelBridge.save_file(level, good_path), "valid custom level saves inside custom_levels")
	_check(CustomLevelBridge.load_file(good_path) != null, "valid custom level loads from custom_levels")
	var editor: Node = CustomEditorScene.instantiate()
	root.add_child(editor)
	await process_frame
	_check(editor.file_dialog.root_subfolder == "custom_levels", "editor FileDialog confines root_subfolder to custom_levels")
	editor.save_dialog = true
	editor._file_selected("user://custom_levels/../spring_run.json")
	_check(editor.status.text.contains("custom_levels"), "editor rejects traversal path with clear notice")
	editor.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(good_path))


func _test_custom_level_validation_and_mushroom_isolation() -> void:
	var level := CustomLevelData.demo()
	var bad_big := level.to_dict()
	bad_big.walls.append([4294967296.0, 0])
	_check(CustomLevelData.from_dict(bad_big) == null, "2^32 coordinate cannot bypass _valid_cell via int32 truncation")
	var bad_huge := level.to_dict()
	bad_huge.walls.append([1e30, 0])
	_check(CustomLevelData.from_dict(bad_huge) == null, "1e30 coordinate cannot bypass _valid_cell")
	var bad_neg := level.to_dict()
	bad_neg.chests.append([-4294967296.0, 0])
	_check(CustomLevelData.from_dict(bad_neg) == null, "-2^32 coordinate is rejected")

	var edge_boss := CustomLevelData.new()
	edge_boss.place_unit("hero", "sevrin", Vector2i(2, 6))
	edge_boss.place_unit("enemy", "mushroom_boss", Vector2i(0, 0))
	_check(not edge_boss.error(true).is_empty(), "3x3 mushroom_boss on board edge fails playable validation")

	var overlap_chest := CustomLevelData.new()
	overlap_chest.place_unit("hero", "sevrin", Vector2i(2, 7))
	overlap_chest.place_unit("enemy", "mushroom_boss", Vector2i(4, 3))
	overlap_chest.data.chests.append([3, 2])
	_check(not overlap_chest.error(true).is_empty(), "chest inside 3x3 mushroom_boss footprint fails playable validation")

	var clean_boss := CustomLevelData.new()
	clean_boss.place_unit("hero", "sevrin", Vector2i(2, 7))
	clean_boss.data.heroes[0].health = 2500
	clean_boss.place_unit("enemy", "mushroom_boss", Vector2i(4, 3))
	_check(clean_boss.error(true).is_empty(), "valid 3x3 mushroom_boss layout passes playable validation")

	var frag_path := "user://audit_custom_frags_%d.json" % pid
	var prev_frag_override := FragmentStore.default_path_override
	FragmentStore.default_path_override = frag_path
	var store := FragmentStore.load_store(frag_path)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var mod := FragmentCatalog.create_large("health", rng)
	store.add_modules([mod])
	store.install("sevrin", 0, str(mod.instance_id))
	store.save()

	CustomLevelBridge.design = clean_boss
	var view: Node = load(CustomLevelBridge.BATTLE_PATH).instantiate()
	root.add_child(view)
	await process_frame
	var base_map: Dictionary = view.controller.mushroom_boss_state.get("base_max_health", {})
	_check(int(base_map.get("sevrin", 0)) == 2500, "custom mushroom_boss snapshots authored hero HP without lobby fragment leak", str(base_map))
	view.queue_free()
	await process_frame
	FragmentStore.default_path_override = prev_frag_override
	DirAccess.remove_absolute(ProjectSettings.globalize_path(frag_path))


func _test_final_moment_ap_penalty_pause_and_session_validation() -> void:
	var prev_override := SessionSave.path_override
	SessionSave.path_override = "user://audit_session_%d.json" % pid
	var view: Node = BattleScene.instantiate()
	root.add_child(view)
	await process_frame
	view.run_state.collectible_ids.assign([&"col_final_moment"])
	view.controller.ledger.collectible_flags["final_moment_ap_penalty_pending"] = true
	CollectibleRulesAdvancedScript._apply_final_moment_ap_penalty(view.controller)
	_check(view.controller.ap.maximum == 2, "col_final_moment lowers AP maximum by 1 on penalty turn")
	var snap := BattleSession.capture(view)
	_check(SessionSave.valid(snap), "SessionSave.valid accepts legitimate col_final_moment AP-penalty turn")
	_check(SessionSave.write(snap), "SessionSave.write succeeds during col_final_moment AP-penalty turn")

	var tampered := snap.duplicate(true)
	tampered.run_state.collectible_ids = []
	_check(not SessionSave.valid(tampered), "tampered lowered ap.maximum without col_final_moment is rejected")

	var bad_skill := snap.duplicate(true)
	bad_skill.view.selected_skill = -5
	_check(not SessionSave.valid(bad_skill), "selected_skill < -1 is rejected")

	var bad_status := snap.duplicate(true)
	bad_status.statuses = [{"status_id": &"demo", "source_actor_id": "sevrin", "target_actor_id": "", "stacks": 1, "max_stacks": 1, "remaining_triggers": -1}]
	_check(not SessionSave.valid(bad_status), "status with empty target_actor_id is rejected")

	var bad_stacks := snap.duplicate(true)
	bad_stacks.statuses = [{"status_id": &"demo", "source_actor_id": "sevrin", "target_actor_id": "sevrin", "stacks": 5, "max_stacks": 1, "remaining_triggers": -1}]
	_check(not SessionSave.valid(bad_stacks), "status with stacks > max_stacks is rejected")

	var bad_spring := snap.duplicate(true)
	bad_spring.spring_mode = true
	bad_spring.parent_run = SpringRun.begin(1234).to_dict()
	bad_spring.bridge = {"encounter": "B001", "character_ids": 123}
	_check(not SessionSave.valid(bad_spring), "non-Array bridge.character_ids is rejected")

	var high_skill := snap.duplicate(true)
	high_skill.view.selected_skill = 99
	var restored_view: Node = BattleScene.instantiate()
	root.add_child(restored_view)
	await process_frame
	_check(BattleSession.restore(restored_view, high_skill), "out-of-range selected_skill restores safely")
	_check(restored_view.selected_skill == -1, "out-of-range selected_skill is reset to -1 on restore")
	restored_view.queue_free()
	view.queue_free()
	await process_frame
	SessionSave.clear()
	SessionSave.path_override = prev_override


func _test_stale_session_vs_transaction_recovery() -> void:
	var prev_override := SessionSave.path_override
	SessionSave.path_override = "user://audit_stale_session_%d.json" % pid
	var run_path := "user://audit_tx_run_%d.json" % pid
	var wallet_path := "user://audit_tx_wallet_%d.json" % pid

	var old_run := SpringRun.begin(1111)
	old_run.coins = 10
	var new_run := SpringRun.begin(2222)
	new_run.coins = 777
	AtelierStash.save_state({"shards": 50, "loadout": []}, wallet_path)
	var journal := {
		"version": 1,
		"run_path": run_path,
		"run": new_run.to_dict(),
		"atelier": {"shards": 80, "loadout": []},
	}
	SaveFile.write_json(SpringSaveTransactionScript.journal_path(wallet_path), journal)
	SessionSave.pending = {"scene": "map", "run": old_run.to_dict(), "ui": {}}

	var view: Node = SpringMapScene.instantiate()
	view.save_path = run_path
	view.atelier_save_path = wallet_path
	var flow := SpringMapFlowScript.new()
	flow.initialize(view)
	_check(view.run != null and view.run.coins == 777, "pending transaction recovery wins over stale suspended map session", str(view.run.coins if view.run != null else -1))
	view.queue_free()
	await process_frame

	SessionSave.clear()
	SessionSave.path_override = prev_override
	for p in [run_path, wallet_path, SpringSaveTransactionScript.journal_path(wallet_path)]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_fragment_store_mail_journal_and_locked_mail() -> void:
	var store_path := "user://audit_mail_frags_%d.json" % pid
	var mail_path := "user://audit_mail_box_%d.json" % pid
	var journal_path := "user://audit_mail_tx_%d.json" % pid
	var prev_frag := CommunicationsMailServiceScript.fragment_path_override
	var prev_journal := CommunicationsMailServiceScript.journal_path_override
	var prev_slots := CommunicationsMailServiceScript.save_slots_override
	CommunicationsMailServiceScript.fragment_path_override = store_path
	CommunicationsMailServiceScript.journal_path_override = journal_path
	CommunicationsMailServiceScript.save_slots_override = [{"id": "default", "name": "test", "valid": true}]

	# Corrupt pending mail journal targeting store_path must block FragmentStore.save()
	SaveFile.write_text(journal_path, "{corrupt json")
	var fresh_store := FragmentStore.new()
	fresh_store.path_override = store_path
	_check(not fresh_store.save(), "FragmentStore.save refuses write when corrupt mail journal is pending")
	_check(FileAccess.file_exists(journal_path), "corrupt mail journal is preserved for diagnosis")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(journal_path))

	# Corrupt fragments.json must not be overwritten by FragmentStore.save()
	SaveFile.write_text(store_path, "{bad json")
	_check(not fresh_store.save(), "FragmentStore.save refuses to overwrite corrupt fragments.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store_path))

	# Locked mail cannot be deleted
	var mailbox := CommunicationsMailServiceScript.load_mailbox(mail_path)
	var mail_id := str(mailbox.mails[0].id)
	for att in mailbox.mails[0].attachments:
		att["claimed"] = true
	mailbox.mails[0]["locked"] = true
	CommunicationsMailServiceScript.save_mailbox(mailbox, mail_path)
	var del_res := CommunicationsMailServiceScript.delete_mail(mailbox, mail_id, mail_path)
	_check(not bool(del_res.get("ok", true)), "delete_mail rejects locked mail even when attachments are claimed")

	CommunicationsMailServiceScript.fragment_path_override = prev_frag
	CommunicationsMailServiceScript.journal_path_override = prev_journal
	CommunicationsMailServiceScript.save_slots_override = prev_slots
	for p in [store_path, mail_path, journal_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_spring_save_validation_and_restore_order() -> void:
	# Legacy save without dew_cap but holding dew still loads cleanly
	var base_run := SpringRun.begin(3333)
	var legacy_no_cap := base_run.to_dict()
	legacy_no_cap["resources"].erase("dew_cap")
	legacy_no_cap["resources"]["dew"]["spring"] = 1
	var restored_no_cap := SpringRun.from_dict(legacy_no_cap)
	_check(restored_no_cap != null and restored_no_cap.dew["spring"] == 1 and restored_no_cap.dew_cap == SpringRun.DEW_BASE_CAP,
		"legacy save with dew and missing dew_cap loads cleanly")

	# Legacy v8 multi-dew save (5 drops of spring) loads and clamps to PER_KIND_CAP
	var legacy_multi := base_run.to_dict()
	legacy_multi["version"] = 8
	legacy_multi["resources"]["dew_cap"] = 4
	legacy_multi["resources"]["dew"]["spring"] = 5
	var restored_multi := SpringRun.from_dict(legacy_multi)
	_check(restored_multi != null and restored_multi.dew["spring"] == 1, "legacy v8 multi-dew save loads and clamps to 1 per kind")

	# Non-Array resources.relics returns error string without crashing
	var bad_relics := base_run.to_dict()
	bad_relics["resources"]["relics"] = "not_an_array"
	_check(not SpringSaveValidationScript.invalid_field(bad_relics).is_empty(), "non-Array resources.relics rejected cleanly without crash")

	# Malformed v9 shops entry rejected cleanly
	var bad_shops := base_run.to_dict()
	bad_shops["shops"] = {"": {"stock": [123], "sales": [], "purchases": [], "price_multiplier": 1.0}}
	_check(not SpringSaveValidationScript.invalid_field(bad_shops).is_empty(), "malformed v9 shops stock is rejected")

	# Invalid v7 legacy collectible_consumables value rejected cleanly
	var bad_legacy_cons := base_run.to_dict()
	bad_legacy_cons["resources"]["collectible_consumables"] = {"item_a": {"nested": true}}
	_check(not SpringSaveValidationScript.invalid_field(bad_legacy_cons).is_empty(), "non-numeric legacy collectible_consumables rejected")

	# Pre-battle stat collectible max HP is not truncated on save/restore
	var relic_run := SpringRun.begin(4444)
	var base_max := relic_run.effective_max_health()
	relic_run.grant_collectible(&"relic_spring_charm")
	var boosted_max := relic_run.effective_max_health()
	relic_run.heal_hero(boosted_max)
	_check(boosted_max > base_max and relic_run.hero_health == boosted_max, "pre-battle stat collectible raises max HP and heals")
	var reloaded_relic := SpringRun.from_dict(relic_run.to_dict())
	_check(reloaded_relic != null and reloaded_relic.hero_health == boosted_max,
		"reloading pre-battle run preserves boosted hero_health above base max",
		"got=%d want=%d" % [reloaded_relic.hero_health if reloaded_relic != null else -1, boosted_max])

	# Zero HP defeated hero is not revived to 1 by SpringRunCarry or SpringRunSave
	var dead_run := SpringRun.begin(5555)
	SpringRunCarryScript.apply_payload(dead_run, {"hero_health": 0, "hero_max_health": dead_run.effective_max_health()})
	_check(dead_run.hero_health == 0, "SpringRunCarry.apply_payload preserves defeated 0 HP")
	var dead_dict := dead_run.to_dict()
	dead_dict["party_vitals"] = {}
	dead_dict["hero"]["health"] = 0
	var reloaded_dead := SpringRun.from_dict(dead_dict)
	_check(reloaded_dead != null and reloaded_dead.hero_health == 0, "SpringRunSave.restore preserves defeated 0 HP")
