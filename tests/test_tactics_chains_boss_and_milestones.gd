extends "res://tests/framework/test_case.gd"

const KnockbackScript = preload("res://scripts/battle/knockback_service.gd")
const BossDialogueScript = preload("res://scripts/spring/boss_dialogue_catalog.gd")
const FxStateScript = preload("res://scripts/ui/battle_fx_state.gd")

var _battles: Array = []


func _run() -> void:
	_test_tactical_pillar_knockback_shatter_and_chest_exclusion()
	_test_cross_region_letter_and_shrine_chains()
	_test_boss_phase_dialogue_and_fx_tint()
	_test_journey_archive_milestones_and_claim_idempotency()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _make_battle(player_cell: Vector2i, enemy_cell: Vector2i, enemy_id: String = "autumn_reaper") -> BattleController:
	var battle := BattleController.new()
	var run_state := RunState.new()
	run_state.reset()
	battle.run_state = run_state
	root.add_child(battle)
	_battles.append(battle)
	battle.start_encounter(player_cell, [enemy_cell], [] as Array[Vector2i], [enemy_id], ["sevrin"], [])
	battle.beacons.clear()
	return battle


func _test_tactical_pillar_knockback_shatter_and_chest_exclusion() -> void:
	var battle := _make_battle(Vector2i(2, 5), Vector2i(3, 5), "autumn_reaper")
	var hero = battle.get_active_character()
	var enemy = battle.actors["autumn_reaper_00"]
	_check(KnockbackScript.spawn_tactical_pillar(battle, Vector2i(4, 5)), "tactical pillar spawns on free tile")
	_check(not KnockbackScript.spawn_tactical_pillar(battle, Vector2i(3, 5)), "tactical pillar refuses occupied tile")
	_check(BattleLootService.chest_counts(battle) == Vector2i.ZERO, "tactical pillar is never counted as a relic chest")

	var intent := BattleIntent.new("i_pillar", enemy.actor_id, "frost_reap", BattleIntent.TargetMode.AREA_LOCKED, "", hero.cell, [hero.cell], 300, 0, "physical")
	intent.interruptible = true
	battle.intents.assign([intent])
	var hp_before: int = enemy.health
	KnockbackScript.apply(battle, hero, enemy, Vector2i(1, 0), 200)
	_check(int(battle.beacons[Vector2i(4, 5)].get("health", 1)) == 0, "slamming enemy into tactical pillar shatters it")
	_check(hp_before - enemy.health >= 350, "shattering tactical pillar deals collision + 150 bonus shatter damage", str(hp_before - enemy.health))
	_check(enemy.defense_penalty >= 100, "shattering tactical pillar inflicts defense down", str(enemy.defense_penalty))
	_check(intent.state == BattleIntent.IntentState.CANCELED, "pillar slam interrupts enemy charge")


func _test_cross_region_letter_and_shrine_chains() -> void:
	# Chain 2: unsent_letter option 0 -> autumn_lantern bonus
	var run := SpringRun.begin(6101)
	run.event_log["unsent_letter"] = {"option": 0, "log": []}
	var coins_before := run.coins
	var pages_before := run.memory_pages
	var res := SpringEventCatalog.resolve(run, &"autumn_lantern", 2)
	_check(bool(res.get("ok", false)) and run.coins == coins_before + 20 and run.memory_pages >= pages_before + 2,
		"spring unsent_letter chains into +20 coins and +2 pages in autumn_lantern")
	var again := SpringEventCatalog.resolve(run, &"summer_well", 0)
	_check(bool(again.get("ok", false)) and run.coins == coins_before + 20, "letter chain pays at most once")

	# Chain 3: unworshipped_shrine option 1 -> autumn_maple_shrine heal + supply
	var run2 := SpringRun.begin(6102)
	run2.event_log["unworshipped_shrine"] = {"option": 1, "log": []}
	run2.hero_health = maxi(1, run2.effective_max_health() / 2)
	var hp_before := run2.hero_health
	var sup_before := run2.supplies
	var res2 := SpringEventCatalog.resolve(run2, &"autumn_maple_shrine", 0)
	_check(bool(res2.get("ok", false)) and run2.supplies == sup_before + 1 and run2.hero_health > hp_before,
		"spring unworshipped_shrine chains into heal and +1 supply at autumn_maple_shrine")
	var chain_text := "\n".join(PackedStringArray(res2.get("log", [])))
	_check(chain_text.contains("神龛"), "shrine chain logs narrative callback")


func _test_boss_phase_dialogue_and_fx_tint() -> void:
	for boss_id in [&"boss_petalfall", &"boss_thousand_eyes_crown", &"boss_autumn_reaping_scale"]:
		_check(not BossDialogueScript.phase_line(boss_id, 2).is_empty(), "boss %s has phase 2 dialogue" % String(boss_id))
	_check(not BossDialogueScript.phase_line(&"boss_autumn_reaping_scale", 3).is_empty(), "autumn boss has phase 3 dialogue")

	var battle := _make_battle(Vector2i(1, 5), Vector2i(5, 5), "boss_petalfall")
	var fx := FxStateScript.new()
	fx.reset_for_encounter(battle)
	var out_status: Array = []
	var out_skill: Array = []
	fx.on_event("boss_enraged", {"actor_id": "boss_petalfall_00"}, battle, out_status, out_skill)
	_check(fx.phase_banner_text.contains("落樱剑主"), "boss_enraged banner uses boss signature phase dialogue", fx.phase_banner_text)
	_check(fx.phase_tint_left > 0.0 and fx.shake_strength >= 7.0, "boss phase transition triggers screen tint pulse and shake")
	fx.advance(0.6, battle)
	_check(is_equal_approx(fx.phase_tint_left, 0.0), "phase tint decays back to zero smoothly")


func _test_journey_archive_milestones_and_claim_idempotency() -> void:
	var archive_path := "user://milestone_archive_test_%d.json" % OS.get_process_id()
	var stash_path := "user://milestone_stash_test_%d.json" % OS.get_process_id()
	AtelierStash.save_state({"shards": 100, "loadout": []}, stash_path)
	var win_run := SpringRun.begin(7777)
	win_run.journey_id = "bb112233445566778899aabbccddeeff"
	win_run.finish_run("cleared")
	_check(JourneyArchive.record(win_run, &"boss_petalfall", archive_path), "cleared run saved to archive")

	var archive := JourneyArchive.read(archive_path)
	var rows := JourneyArchive.milestone_progress(archive)
	_check(rows.size() == JourneyArchive.MILESTONE_DEFS.size(), "progress reports all defined milestones")
	var spring_row := {}
	for r in rows:
		if str(r["id"]) == "first_clear_spring":
			spring_row = r
	_check(bool(spring_row.get("unlocked", false)) and not bool(spring_row.get("claimed", true)), "first_clear_spring unlocked and unclaimed")

	var claim1 := JourneyArchive.claim_milestone("first_clear_spring", archive_path, stash_path)
	_check(bool(claim1.get("ok", false)) and int(claim1.get("shards", 0)) == 80, "claiming unlocked milestone awards 80 atelier shards")
	_check(int(AtelierStash.read_state(stash_path).get("shards", 0)) == 180, "atelier stash receives milestone shards")

	var claim2 := JourneyArchive.claim_milestone("first_clear_spring", archive_path, stash_path)
	_check(not bool(claim2.get("ok", false)), "claiming the same milestone twice is refused")
	_check(int(AtelierStash.read_state(stash_path).get("shards", 0)) == 180, "refused duplicate claim leaves shards untouched")

	var locked := JourneyArchive.claim_milestone("first_clear_autumn", archive_path, stash_path)
	_check(not bool(locked.get("ok", false)), "locked milestone cannot be claimed")

	DirAccess.remove_absolute(archive_path)
	DirAccess.remove_absolute(stash_path)
