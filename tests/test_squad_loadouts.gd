extends "res://tests/framework/test_case.gd"

const SquadStoreScript = preload("res://scripts/meta/squad_loadout_store.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const SpringEncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const SpringRunScript = preload("res://scripts/spring/spring_run.gd")
const SpringRunMigrationScript = preload("res://scripts/spring/spring_run_migration.gd")
const SpringBattleBridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const LevelCatalogScript = preload("res://scripts/battle/level_catalog.gd")

const TEST_SAVE_PATH := "user://squad_loadouts_test.json"

func _run() -> void:
	_test_three_persistent_teams()
	_test_party_constraints()
	_test_spring_encounters_use_the_selected_party()
	_test_tutorial_roster_remains_fixed()
	_test_v3_saves_migrate_without_losing_progress()
	_test_spring_snapshots_selected_party_and_health()
	await _test_party_vitals_enter_the_battle_scene()
	await _test_fragment_health_bonus_stacks_on_saved_vitals()
	_test_continue_uses_scaled_member_maximum()
	await _test_fresh_run_uses_the_scaled_ceiling()
	_test_legacy_scaled_snapshot_is_not_double_scaled()
	_cleanup()

func _test_three_persistent_teams() -> void:
	var state := SquadStoreScript.load_state(TEST_SAVE_PATH)
	_check(state.teams.size() == 3, "the hub creates exactly three named squads")
	_check(state.teams[0].members == ["sakura"], "the first squad preserves the existing Spring lead")
	_check(state.active_team == 0, "the first squad is selected by default")
	_check(SquadStoreScript.set_team_name(1, "春日远征", TEST_SAVE_PATH), "a squad can be renamed")
	_check(SquadStoreScript.team_name(1, TEST_SAVE_PATH) == "春日远征", "renamed squad persists")
	_check(SquadStoreScript.set_team_members(1, ["sevrin", "sakura"], TEST_SAVE_PATH), "a squad can save two distinct characters")
	_check(SquadStoreScript.set_active_team(1, TEST_SAVE_PATH), "a populated squad can become active")
	_check(not SquadStoreScript.set_team_members(1, [], TEST_SAVE_PATH), "the active squad cannot be emptied")
	_check(SquadStoreScript.active_character_ids(TEST_SAVE_PATH) == ["sevrin", "sakura"], "active squad order is preserved after reload")
	_check(not SquadStoreScript.set_active_team(2, TEST_SAVE_PATH), "an empty squad cannot become the active formation")

func _test_party_constraints() -> void:
	_check(not SquadStoreScript.set_team_members(0, ["sakura", "sakura"], TEST_SAVE_PATH), "duplicate characters are rejected")
	_check(not SquadStoreScript.set_team_members(0, ["sakura", "sevrin", "sakura", "sevrin"], TEST_SAVE_PATH), "party size above three is rejected")
	_check(not SquadStoreScript.set_team_name(0, "   ", TEST_SAVE_PATH), "blank squad names are rejected")
	_check(SquadStoreScript.set_team_name(0, "12345678901234567890", TEST_SAVE_PATH), "long names are safely accepted and shortened")
	_check(SquadStoreScript.team_name(0, TEST_SAVE_PATH).length() <= 12, "squad names are capped at twelve characters")

func _test_spring_encounters_use_the_selected_party() -> void:
	var party: Array[String] = ["sevrin", "sakura"]
	var encounter = SpringEncounterCatalogScript.build(&"B001", party)
	_check(encounter != null, "Spring encounter accepts a two-character squad")
	_check(encounter.character_ids == party, "Spring encounter preserves squad order")
	_check(encounter.ally_cells.size() == 1, "a second character receives a distinct deployment cell")
	var expanded = SpringEncounterCatalogScript.build(&"B001", party)
	_check(expanded.ally_cells[0] == Vector2i(2, 6), "second member uses the left deployment slot")
	var invalid: Array[String] = ["sakura", "sakura"]
	_check(SpringEncounterCatalogScript.build(&"B001", invalid) == null, "duplicate party members cannot enter an encounter")
	var unknown_party: Array[String] = ["sakura", "sevrin", "missing"]
	_check(SpringEncounterCatalogScript.build(&"B001", unknown_party) == null, "unknown party members cannot enter an encounter")

func _test_tutorial_roster_remains_fixed() -> void:
	var levels := LevelCatalogScript.create_prototype_levels()
	_check(not levels.is_empty(), "tutorial levels remain registered")
	_check(levels[0].character_ids == ["sevrin"], "tutorial chapter keeps its authored Sevrin roster")

func _test_v3_saves_migrate_without_losing_progress() -> void:
	var legacy := {"version": 3, "seed": 17, "template_id": 1, "hero": {"health": 1500}}
	var defaults := {
		"hero_character_id": SpringRunScript.HERO_CHARACTER_ID,
		"base_max_health": SpringRunScript.HERO_BASE_MAX_HEALTH,
		"base_attack": SpringRunScript.HERO_BASE_ATTACK,
		"base_defense": SpringRunScript.HERO_BASE_DEFENSE,
		"base_magic_resistance": SpringRunScript.HERO_BASE_MAGIC_RESISTANCE,
	}
	# v5 is the last version the migration chain reaches: v6 changed the map from
	# a 5x5 template to a generated graph, and a v5 file has no node ids to move
	# its position onto. Stopping at 5 here is the honest expectation.
	var error := SpringRunMigrationScript.migrate_to_current(legacy, 5, defaults)
	_check(error.is_empty(), "Spring version 3 save migrates to version 5")
	_check(int(legacy.get("version", 0)) == 5, "migration advances the save version")
	_check(legacy.get("party_character_ids", []) == [], "legacy run has no forced new squad snapshot")
	_check(legacy.get("hero", {}).get("character_id", "") == "sakura", "legacy Spring lead remains Sakura")
	_check(int(legacy.get("hero", {}).get("health", 0)) == 1500, "migration preserves existing hero health")
	# And v5 -> v6 is refused on purpose, so nobody "fixes" the gap later without
	# realising it is a decision.
	var refused := SpringRunMigrationScript.migrate_to_current(legacy.duplicate(true), SpringRunScript.SAVE_VERSION, defaults)
	_check(refused.contains("no migration from version 5"), "v5 is refused at the v6 boundary", refused)

func _test_spring_snapshots_selected_party_and_health() -> void:
	var run = SpringRunScript.begin(29)
	run.hero_health = 1050
	var selected_party: Array[String] = ["sevrin", "sakura"]
	run.party_character_ids.assign(selected_party)
	_check(SpringBattleBridgeScript.prepare(run, &"B001", &"test_place"), "a Spring fight accepts the selected party snapshot")
	_check(run.hero_character_id == "sevrin", "the first selected member becomes the expedition lead")
	_check(run.hero_base_max_health == 3200 and run.hero_health == 1600, "changing lead preserves the previous health ratio")
	_check(SpringBattleBridgeScript.pending.get("character_ids", []) == ["sevrin", "sakura"], "battle bridge carries the ordered party")
	run.party_vitals = {
		"sevrin": {"health": 1600, "max_health": 3200},
		"sakura": {"health": 1050, "max_health": 2100},
	}
	var restored = SpringRunScript.from_dict(run.to_dict())
	_check(restored != null, "the updated Spring save round-trips")
	_check(restored.party_character_ids == ["sevrin", "sakura"], "the selected party survives save and reload")
	_check(int(restored.party_vitals.sakura.health) == 1050, "individual member health survives save and reload")
	SpringBattleBridgeScript.clear_pending()

func _test_party_vitals_enter_the_battle_scene() -> void:
	var run := SpringRunScript.begin(29)
	run.party_character_ids.assign(["sevrin", "sakura", "dest_lee"])
	run.party_vitals = {
		"sevrin": {"health": 1600, "max_health": 3200},
		"sakura": {"health": 0, "max_health": 2100},
		"dest_lee": {"health": 800, "max_health": 1650},
	}
	_check(SpringBattleBridgeScript.prepare(run, &"B001", &"battle_1"), "prepare a wounded three-member party")
	var view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(view)
	_check(view.spring_mode and view.controller.phase == BattleController.BattlePhase.DEPLOY, "normal battle scene enters deployment with the prepared party")
	_check(view.controller.actors.sevrin.health == 1600 and view.controller.actors.sevrin.max_health == 3200, "lead retains wounded health on entry")
	_check(view.controller.actors.sakura.health == 0 and view.controller.actors.sakura.is_defeated(), "a zero-health legacy member is retired, never revived by scene setup")
	_check(view.controller.actors.dest_lee.health == 800 and view.controller.actors.dest_lee.max_health == 1650, "the new character retains individual vitality")
	view.queue_free()
	SpringBattleBridgeScript.clear_pending()
	await process_frame


func _test_fragment_health_bonus_stacks_on_saved_vitals() -> void:
	var path := "user://squad_fragment_vitality_test.json"
	FragmentStore.default_path_override = path
	var store := FragmentStore.load_store(path)
	_check(store.add_modules([{
		"instance_id": "squad_hp_probe",
		"size": "small",
		"capacity": 1,
		"main_stat": "health",
		"sub_stat": "",
		"attributes": {"health": 5.0},
		"created_seed": 0,
	}]), "the vitality probe installs a valid 5% health module")
	_check(store.install("sakura", 0, "squad_hp_probe").get("ok", false), "the module equips to Sakura")
	_check(store.save(), "the module store persists before the encounter")
	var run := SpringRunScript.begin(31)
	run.party_character_ids.assign(["sakura"])
	run.hero_health = 1050
	run.party_vitals = {"sakura": {"health": 1050, "max_health": 2100}}
	run.sync_lead_vitals()
	_check(run.hero_max_health == 2205, "map vitals expose the module-scaled maximum for healing")
	run.hero_health = 100
	_check(run.heal_fraction(0.5) == 1103, "map healing restores a fraction of the scaled maximum")
	run.hero_health = 1103
	run.sync_lead_vitals()
	_check(SpringBattleBridgeScript.prepare(run, &"B001", &"battle_1"), "prepare a wounded Sakura with a health module")
	var view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(view)
	_check(view.controller.actors.sakura.max_health == 2205, "the saved 2100 cap is scaled once by the equipped 5% module")
	_check(view.controller.actors.sakura.health == 1103, "wounded health keeps its ratio instead of growing for free")
	var carried := SpringBattleBridgeScript.pack_carry(view.run_state)
	var saved := {}
	for actor_id in view.controller.actors:
		var actor = view.controller.actors[actor_id]
		if actor.team == "player":
			saved[str(actor_id)] = {
				"health": actor.health,
				"max_health": actor.max_health,
				"base_max_health": PartyLoadout.unscaled_max_health(actor),
			}
	view.queue_free()
	SpringBattleBridgeScript.clear_pending()
	await process_frame

	_check(store.uninstall("sakura", 0).get("ok", false) and store.save(), "the module can be unequipped between encounters")
	run.party_vitals = saved
	run.battle_carry = carried
	_check(SpringBattleBridgeScript.prepare(run, &"B001", &"battle_1"), "prepare the same party after unequipping")
	var next_view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(next_view)
	_check(next_view.controller.actors.sakura.max_health == 2100, "unequipping reclaims exactly the 5% maximum")
	_check(next_view.controller.actors.sakura.health == 1050, "unequipping reclaims the proportional health too")
	next_view.queue_free()
	SpringBattleBridgeScript.clear_pending()
	FragmentStore.default_path_override = ""
	var absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	await process_frame


func _test_continue_uses_scaled_member_maximum() -> void:
	var run := SpringRunScript.begin(37)
	run.hero_character_id = "sakura"
	run.supplies = 5
	run.party_vitals = {"sakura": {"health": 0, "max_health": 2205, "base_max_health": 2100}}
	var outcome: Dictionary = SpringBattleBridgeScript.continue_run(run)
	_check(bool(outcome.get("ok", false)), "a lost legacy run can spend supplies to continue")
	_check(run.hero_health == 662, "continue heals 30% of the module-scaled maximum, not the unscaled one")
	_check(str(outcome.get("message", "")).contains("662 / 2205"), "continue reports the same scaled maximum the map will use")


func _test_fresh_run_uses_the_scaled_ceiling() -> void:
	var path := "user://fresh_run_vitals_test.json"
	FragmentStore.default_path_override = path
	var store := FragmentStore.load_store(path)
	_check(store.add_modules([{
		"instance_id": "fresh_hp_probe",
		"size": "small",
		"capacity": 1,
		"main_stat": "health",
		"sub_stat": "",
		"attributes": {"health": 5.0},
		"created_seed": 0,
	}]) and store.install("sakura", 0, "fresh_hp_probe").get("ok", false) and store.save(),
		"the fresh-run probe installs a 5% health module")
	var run := SpringRunScript.begin(39)
	var base_max: int = CharacterCatalogScript.get_definition("sakura").max_health
	var expected: int = roundi(float(base_max) * 1.05)
	_check(run.party_vitals.is_empty(), "a fresh run has no vitality snapshot yet")
	_check(run.effective_max_health() == expected, "a fresh run already counts the equipped health module")
	var shop := SpringShop.create(99)
	run.coins = SpringShop.SERVICE_REST_COST
	_check(shop.can_use_service(SpringShop.SERVICE_REST, run), "the shop offers a rest while the lead is short of the scaled ceiling")
	run.sync_lead_vitals()
	_check(run.hero_max_health == expected and run.hero_health == expected, "the first sync lifts a full-health lead to the scaled ceiling")
	run.hero_health = 100
	_check(run.heal_fraction(0.5) == roundi(float(expected) * 0.5), "map healing before the first battle reaches the scaled ceiling")
	run.party_character_ids.assign(["sakura"])
	run.hero_health = run.hero_max_health
	_check(SpringBattleBridgeScript.prepare(run, &"B001", &"battle_1"), "a fresh run with a module enters its first battle")
	var view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(view)
	_check(view.controller.actors.sakura.max_health == expected, "the first battle shows the same scaled ceiling the map uses")
	_check(view.controller.actors.sakura.health == expected, "a full-health lead enters the first battle full, not short by the module")
	view.queue_free()
	SpringBattleBridgeScript.clear_pending()
	await process_frame
	var relic_run := SpringRunScript.begin(40)
	relic_run.grant_collectible(&"relic_spring_charm")
	_check(relic_run.hero_health == base_max, "a relic on a fresh run raises the ceiling without healing")
	_check(relic_run.hero_max_health == relic_run.effective_max_health(), "the cached ceiling follows the effective one after a relic")
	FragmentStore.default_path_override = ""
	var absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)


func _test_legacy_scaled_snapshot_is_not_double_scaled() -> void:
	var path := "user://legacy_scaled_vitals_test.json"
	FragmentStore.default_path_override = path
	var store := FragmentStore.load_store(path)
	_check(store.add_modules([{
		"instance_id": "legacy_hp_probe",
		"size": "small",
		"capacity": 1,
		"main_stat": "health",
		"sub_stat": "",
		"attributes": {"health": 5.0},
		"created_seed": 0,
	}]) and store.install("sakura", 0, "legacy_hp_probe").get("ok", false) and store.save(),
		"the legacy probe installs a 5% health module")
	var run := SpringRunScript.begin(41)
	run.party_character_ids.assign(["sakura"])
	run.hero_character_id = "sakura"
	run.hero_base_max_health = 1800
	run.carry_max_health = 1890
	run.hero_health = 900
	# No base_max_health: this is the old snapshot shape that already contains
	# the module bonus. Scaling it again would silently inflate the cap.
	run.party_vitals = {"sakura": {"health": 900, "max_health": 1890}}
	run.sync_lead_vitals()
	_check(run.hero_max_health == 1890, "a legacy scaled snapshot is not scaled a second time")
	run.add_bonus_max_health(200)
	_check(run.hero_max_health == 2100, "a legacy snapshot still accepts an explicit max-health gain")

	var uncarried := SpringRunScript.begin(42)
	uncarried.party_character_ids.assign(["sakura"])
	uncarried.hero_character_id = "sakura"
	uncarried.hero_base_max_health = 1800
	uncarried.hero_health = 900
	# Old scaled cap without carry provenance: preserving it is the only safe
	# choice, and recording the derived core keeps later syncs stable.
	uncarried.party_vitals = {"sakura": {"health": 900, "max_health": 1890}}
	uncarried.sync_lead_vitals()
	_check(uncarried.hero_max_health == 1890, "a legacy scaled snapshot without carry keeps its cap")
	_check(int(uncarried.party_vitals.sakura.get("base_max_health", 0)) == 1800, "the derived core is recorded once")

	var split := SpringRunScript.begin(43)
	split.party_character_ids.assign(["sakura"])
	split.hero_character_id = "sakura"
	split.hero_base_max_health = 1800
	split.carry_max_health = 1800
	split.hero_health = 945
	# Carry is the raw base here, while the displayed cap already includes the
	# module: the bonus must extend the base, not divide it a second time.
	split.party_vitals = {"sakura": {"health": 945, "max_health": 1890}}
	split.sync_lead_vitals()
	split.add_bonus_max_health(200)
	_check(split.hero_max_health == 2100, "a raw carry is not divided again when adding max health")
	FragmentStore.default_path_override = ""
	var absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)


func _cleanup() -> void:
	var absolute := ProjectSettings.globalize_path(TEST_SAVE_PATH)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
