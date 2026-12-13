extends "res://tests/framework/test_case.gd"

const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const SynergyRuntimeScript = preload("res://scripts/battle/collectible_synergy_runtime.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const ShopViewScript = preload("res://scripts/spring/spring_shop_view.gd")

var _battles: Array = []


func _run() -> void:
	_test_synergy_catalog_and_convergence_preview()
	_test_synergy_battle_start_and_damage()
	_test_new_collectibles_in_battle()
	_test_shop_reforge_service_and_scale_coins()
	_test_contribution_numeric_summary()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _make_battle(collectibles: Array[StringName], roster: Array[String], player_cell: Vector2i, enemy_cell: Vector2i, enemy_id: String, single_active: bool = false) -> BattleController:
	var battle := BattleController.new()
	battle.single_active_party = single_active
	var run_state := RunState.new()
	run_state.reset()
	run_state.collectible_ids.assign(collectibles)
	battle.run_state = run_state
	root.add_child(battle)
	_battles.append(battle)
	var allies: Array[Vector2i] = []
	for i in range(1, roster.size()):
		allies.append(Vector2i(i, 7))
	var ok := battle.start_encounter(player_cell, [enemy_cell], [] as Array[Vector2i], [enemy_id], roster, allies)
	_check(ok, "battle start_encounter succeeds for %s" % enemy_id)
	battle.beacons.clear()
	return battle


func _test_synergy_catalog_and_convergence_preview() -> void:
	_check(SynergyCatalogScript.family_of(&"col_echo_breaker_seal") == SynergyCatalogScript.SYN_CONTROL, "echo breaker maps to control synergy")
	_check(SynergyCatalogScript.family_of(&"col_hazard_walker_boots") == SynergyCatalogScript.SYN_TEMPO, "hazard boots map to tempo synergy")
	_check(SynergyCatalogScript.family_of(&"col_relay_catalyst_bell") == SynergyCatalogScript.SYN_TEMPO, "relay bell maps to tempo synergy")
	_check(SynergyCatalogScript.family_of(&"col_season_convergence") == SynergyCatalogScript.SYN_ECHO, "convergence maps to echo synergy")

	var tiers := SynergyCatalogScript.active_tiers([&"col_echo_breaker_seal", &"col_season_convergence"])
	_check(int(tiers.get(SynergyCatalogScript.SYN_CONTROL, 0)) == 2, "season convergence pushes control from 1 to tier 2")
	var preview := SynergyCatalogScript.preview_tag_for([&"col_relay_catalyst_bell"], &"col_hazard_walker_boots")
	_check(preview.contains("2"), "preview tag announces activating tier 2", preview)


func _test_synergy_battle_start_and_damage() -> void:
	var battle := _make_battle([&"col_warm_ash", &"col_scorched_seed", &"col_dried_pear", &"col_stone_button", &"col_season_convergence"], ["sakura"], Vector2i(1, 5), Vector2i(2, 5), "vanguard")
	var hero = battle.get_active_character()
	_check(hero.shield >= 80, "bastion synergy grants opening shield on battle start", str(hero.shield))

	var enemy = battle.actors["vanguard_00"]
	var extras := SynergyRuntimeScript.outgoing_extras(battle, hero, enemy, "basic_attack")
	var sum_extra := 0.0
	for entry in extras:
		sum_extra += float(entry.get("extra", 0.0))
	_check(sum_extra >= 0.08, "ember + convergence outgoing multipliers apply to direct attacks", str(sum_extra))


func _test_new_collectibles_in_battle() -> void:
	var battle := _make_battle([&"col_hazard_walker_boots", &"col_echo_breaker_seal", &"col_relay_catalyst_bell"], ["sakura", "sevrin"], Vector2i(1, 5), Vector2i(3, 5), "crimson_sword_guard", true)
	var hero = battle.get_active_character()
	HazardFieldScript.spawn(battle, [Vector2i(1, 5)], "frost_rime", 120, "crimson_sword_guard_00", 2)
	var hp_before: int = hero.health
	var dealt := HazardFieldScript.trigger_for(battle, hero)
	_check(dealt == 0 and hero.health == hp_before, "hazard walker boots immune first hazard trigger")
	var extras := SynergyRuntimeScript.outgoing_extras(battle, hero, battle.actors["crimson_sword_guard_00"], "basic_attack")
	var has_walker := false
	for e in extras:
		if is_equal_approx(float(e.get("extra", 0.0)), 0.15):
			has_walker = true
	_check(has_walker, "hazard immunity arms +15% next attack buff")

	var enemy = battle.actors["crimson_sword_guard_00"]
	var intent := BattleIntent.new("i_seal", "crimson_sword_guard_00", "sakura_charged_slash", BattleIntent.TargetMode.AREA_LOCKED, "", hero.cell, [hero.cell], 100, 0, "physical")
	intent.interruptible = true
	battle.intents.assign([intent])
	var ehp_before: int = enemy.health
	var en_before: int = hero.ultimate_energy
	_check(battle.interrupt_enemy_charge("crimson_sword_guard_00", "test_interrupt"), "interrupt succeeds")
	_check(enemy.health < ehp_before, "echo breaker seal deals bonus interrupt damage")
	_check(hero.ultimate_energy >= mini(hero.ultimate_energy_max, en_before + 1), "echo breaker seal grants 1 ultimate energy")

	battle.ap.current = 1
	_check(PartyRotation.request_switch(battle, "sevrin"), "first manual switch succeeds with 1 AP")
	_check(battle.ap.current == 1, "single manual switch refunds at most 1 AP (never net profit)", str(battle.ap.current))
	_check(PartyRotation.request_switch(battle, "sakura"), "second manual switch uses deferred syn_tempo 2pc refund")
	_check(battle.ap.current == 1, "second manual switch also refunds 1 AP cleanly", str(battle.ap.current))


func _test_shop_reforge_service_and_scale_coins() -> void:
	var run := SpringRun.begin(4096)
	run.add_coins(500)
	run.grant_collectible(&"col_dried_ration")
	var shop: SpringShop = run.enter_shop()
	_check(shop.can_use_service(SpringShop.SERVICE_REFORGE, run), "reforge service is enabled when owning an exchangeable collectible")
	var hit: Dictionary = ShopViewScript.hit(ShopViewScript.row_action_rect(1).get_center(), shop, run, ShopViewScript.TAB_SERVICE, 0)
	_check(str(hit.get("action", "")) == ShopViewScript.ACTION_SERVICE and int(hit.get("index", -1)) == 1, "shop UI hits reforge button on service row 1")
	var coins_before := run.coins
	var res: Dictionary = shop.use_service(SpringShop.SERVICE_REFORGE, run)
	_check(bool(res.get("ok", false)), "reforge trade succeeds")
	_check(not run.has_collectible(&"col_dried_ration") and run.collectibles.size() == 1, "old collectible replaced 1-for-1")
	_check(run.coins == coins_before - SpringShop.SERVICE_REFORGE_COST, "reforge charges exact service fee")
	_check(not shop.can_use_service(SpringShop.SERVICE_REFORGE, run), "reforge service is one-shot per shop")

	var scale_run := SpringRun.begin(4097)
	scale_run.grant_collectible(&"col_spring_coin_knot")
	scale_run.grant_collectible(&"col_clean_water_skin")
	var bonus := SynergyRuntimeScript.post_battle_coin_bonus(scale_run, 20)
	_check(bonus == 3, "syn_scale tier 2 adds 15% coin bonus (+3 on 20)", str(bonus))


func _test_contribution_numeric_summary() -> void:
	var ledger := BattleLedger.new()
	BattleContribution.observe_collectible(ledger, {"detail": "collectible=col_echo_breaker_seal effect=interrupt", "amount": 120})
	BattleContribution.observe_collectible(ledger, {"detail": "collectible=col_echo_breaker_seal effect=interrupt", "amount": 120})
	_check(BattleContribution.valid_snapshot({"party_damage_dealt": {}, "party_damage_taken": {}, "collectible_contributions": ledger.collectible_contributions}), "snapshot validator remains clean")
	var lines := BattleContribution.top_summary_lines(ledger, 3)
	_check(lines.size() == 1 and lines[0].contains("×2") and lines[0].contains("240"), "numeric summary formats trigger count and cumulative value", str(lines))
