extends "res://tests/framework/test_case.gd"

const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const SynergyRuntimeScript = preload("res://scripts/battle/collectible_synergy_runtime.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const ShopViewScript = preload("res://scripts/spring/spring_shop_view.gd")

var _battles: Array = []


class MapProbe extends "res://scripts/spring/spring_map_view.gd":
	func _ready() -> void:
		set_process(false)


func _run() -> void:
	_test_synergy_catalog_and_convergence_preview()
	_test_synergy_battle_start_and_damage()
	_test_new_collectibles_in_battle()
	_test_shop_reforge_service_and_scale_coins()
	_test_choose_reforge_and_reload()
	_test_reforge_capacity_and_delivery()
	_test_reforge_safety_and_preview()
	_test_reforge_keeps_a_link_and_reveals_hidden()
	_test_reforge_region_boundaries()
	_test_shop_link_receipt()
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


func _stocked_run() -> SpringRun:
	var run := SpringRun.begin(7)
	run.current_node = run.map.places_of(SpringPlace.Kind.SHOP)[0].id
	run.add_coins(500)
	for raw in ["col_spring_coin_knot", "col_clean_water_skin", "col_guard_thread", "col_dried_ration", "col_cinder_glove"]:
		run.grant_collectible(StringName(raw))
	return run


func _test_choose_reforge_and_reload() -> void:
	for index in [1, 2]:
		var run := _stocked_run()
		var view := MapProbe.new()
		view.run = run
		view.save_path = "user://echo_reforge_%d_%d.json" % [OS.get_process_id(), index]
		view._open_shop()
		view.shop_tab = ShopViewScript.TAB_SERVICE
		var shop: SpringShop = run.shop
		var before := run.to_dict().duplicate(true)
		var hand := shop.reforge_offers(run)
		_check(hand.size() == 3 and hand[0].old != hand[1].old and hand[1].old != hand[2].old and hand[2].old != hand[0].old,
			"three distinct sacrifices are available")
		_check(run.to_dict() == before and shop.reforge_offers(run) == hand, "drawing the same panel neither rolls nor mutates")
		var selected: Dictionary = hand[index].duplicate()
		hand[index].new = &""
		_check(shop.reforge_offers(run)[index] == selected, "preview callers cannot mutate future choices")
		_check(view._save(), "unpaid offers allow saving")
		var again := SpringRun.load_from_file(view.save_path)
		_check(again != null and again.enter_shop().reforge_offers(again)[index] == selected, "loading before spending preserves the offered trade")
		var point := ShopViewScript.reforge_button(index).get_center()
		var price := shop.service_price_for(SpringShop.SERVICE_REFORGE, run)
		var coins_before := run.coins
		var instant := 150 if selected.new == &"col_debt_note" else 0
		view._handle_shop_tap(point)
		_check(run.has_collectible(selected.new) and not run.has_collectible(selected.old) and run.collectibles.size() == 5,
			"the selected row alone is exchanged", view.shop_message)
		_check(run.coins == coins_before - price + instant, "chosen row charges one displayed price")
		_check(view.shop_message.contains(SpringCollectibleCatalog.name_of(selected.new)), "receipt names the chosen item")
		_check(shop.last_reforge.old == selected.old and shop.last_reforge.new == selected.new
			and shop.last_reforge.price == price and shop.last_reforge.bonus == selected.bonus, "paid card and preview agree on the price and bonus")
		var after := run.to_dict().duplicate(true)
		view._handle_shop_tap(point)
		_check(run.to_dict() == after and shop.reforge_offers(run).is_empty(), "second click cannot charge or deliver again")
		var loaded := SpringRun.load_from_file(view.save_path)
		_check(loaded != null and loaded.enter_shop().reforge_offers(loaded).is_empty() and loaded.has_collectible(selected.new)
			and not loaded.has_collectible(selected.old) and loaded.coins == run.coins, "per-shop use and trade persist after load", SpringRun.last_load_error)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(view.save_path))
		view.free()


func _test_reforge_capacity_and_delivery() -> void:
	var run := SpringRun.begin(7)
	run.add_coins(500)
	run.dew_cap = 3
	run.grant_collectible(&"col_dried_ration")
	var shop := run.enter_shop()
	shop.seed_value = 2
	_check(shop.reforge_offers(run)[0].new == &"col_empty_vial", "original seeded first draw remains when deliverable")
	run.add_dew("autumn", 1)
	_check(shop.reforge_offers(run)[0].new != &"col_empty_vial", "a second autumn dew is never promised")
	run.dew["autumn"] = 0
	_check(shop.use_service(SpringShop.SERVICE_REFORGE, run).ok and run.dew["autumn"] == 1, "reforged vial delivers one autumn dew")
	shop.use_service(SpringShop.SERVICE_REFORGE, run)
	_check(run.dew_total() == 1, "repeat service cannot replay the pickup")

	run = SpringRun.begin(7)
	run.add_coins(500)
	run.grant_collectible(&"col_dried_ration")
	shop = run.enter_shop()
	shop.seed_value = 24
	run.memory_pages = run.effective_page_cap() - 2
	_check(shop.reforge_offers(run)[0].new != &"col_ink_stone", "no trade promising three pages when only two fit")
	run.memory_pages = 0
	var receipt := shop.use_service(SpringShop.SERVICE_REFORGE, run)
	_check(receipt.ok and run.has_collectible(&"col_ink_stone") and run.memory_pages == 3, "all three pages delivered once", receipt.message)
	run.grant_collectible(&"relic_gathering_basket")
	run.memory_pages = run.effective_page_cap()
	_check(not SpringReforge.deliverable(run, &"relic_gathering_basket", &"col_stone_button"), "surrender cannot silently trim held pages")
	_check(SpringReforge.deliverable(run, &"relic_gathering_basket", &"relic_homeward_bell"), "capacity replacement remains available")
	run.memory_pages = 0
	_check(not SpringReforge.deliverable(run, &"col_ink_stone", &"col_key_of_forgetting"), "no reveal offer without a page")


func _test_reforge_safety_and_preview() -> void:
	var owned := [&"col_spring_coin_knot", &"col_clean_water_skin", &"col_guard_thread"]
	var report := SpringReforge.impact(owned, {"old": owned[0], "new": &"col_stone_button"})
	var change: String = report.change
	_check(report.loss and report.bonus.contains("80"), "mixed changes warn about the lost tier and show the new bonus")
	var loss := SpringReforge.impact(owned, {"old": owned[0], "new": &"col_cinder_glove"})
	_check(loss.loss and loss.bonus.contains("失去") and loss.bonus.contains("15%"), "lost chest income is named before paying")
	_check(change.contains("权衡 2→0") and change.contains("磐守 0→2"), "both lost and gained tiers appear together", change)
	var run := _stocked_run()
	var shop := run.enter_shop()
	var before := run.to_dict().duplicate(true)
	var bad := shop.reforge_offers(run)[0]
	bad.new = &""
	_check(not shop.use_service(SpringShop.SERVICE_REFORGE, run, 0, bad).ok and run.to_dict() == before, "stale offers fail without spending")
	for index in [-1, 3]:
		_check(not shop.use_service(SpringShop.SERVICE_REFORGE, run, index).ok and run.to_dict() == before, "invalid row fails without spending")
	run.coins = 0
	before = run.to_dict().duplicate(true)
	_check(not shop.can_use_service(SpringShop.SERVICE_REFORGE, run) and not shop.use_service(SpringShop.SERVICE_REFORGE, run, 1).ok
		and run.to_dict() == before, "cannot exchange on credit")


func _test_reforge_keeps_a_link_and_reveals_hidden() -> void:
	var run := _stocked_run()
	var shop := run.enter_shop()
	shop.seed_value = 24
	var offers := shop.reforge_offers(run)
	_check(offers[0].old == &"col_dried_ration" and offers[0].new == &"col_last_petals", "same original first choice when eligible")
	_check(offers[1].new != offers[0].new and offers[2].new != offers[0].new and offers[1].new != offers[2].new, "different results when the pool permits")
	var found := false
	for pair in offers:
		if not pair.loss and pair.change.contains("0→2"): found = true
	_check(found, "a later row can activate a tier while retaining the existing scale tier")
	_check(offers[2].loss, "an optional tradeoff is still available")
	_check(ShopViewScript.reforge_button(2).end.y < ShopViewScript.MESSAGE_Y, "all trades fit above the receipt")
	for i in range(2):
		_check(not ShopViewScript.reforge_button(i).intersects(ShopViewScript.reforge_button(i + 1)), "one click can hit only one trade")

	var view := MapProbe.new()
	view.run = SpringRun.begin(7)
	view.run.current_node = view.run.map.places_of(SpringPlace.Kind.SHOP)[0].id
	view.run.add_coins(500)
	view.run.add_memory_pages(1)
	view.run.grant_collectible(&"col_dried_ration")
	view.save_path = "user://echo_reforge_reveal_%d.json" % OS.get_process_id()
	view._open_shop()
	view.run.shop.seed_value = 10
	view.shop_tab = ShopViewScript.TAB_SERVICE
	_check(view.run.shop.reforge_offers(view.run)[0].new == &"col_key_of_forgetting", "key is eligible with one page and a hidden node")
	view._handle_shop_tap(ShopViewScript.reforge_button(0).get_center())
	_check(view.run.hidden_revealed and not view.run.pending_hidden_reveal and view.run.memory_pages == 0, "reforged key spends the page and reveals the hidden node now")
	var loaded := SpringRun.load_from_file(view.save_path)
	_check(loaded != null and loaded.hidden_revealed and loaded.memory_pages == 0, "revealed node and cost survive reload", SpringRun.last_load_error)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(view.save_path))
	view.free()


func _test_reforge_region_boundaries() -> void:
	for region in RealmContent.implemented_regions():
		var run := SpringRun.begin(7, false, region)
		run.current_node = run.map.places_of(SpringPlace.Kind.SHOP)[0].id
		var shop := run.enter_shop()
		for id in [&"col_guard_thread", &"col_cinder_glove", &"col_dried_ration"]:
			run.grant_collectible(id)
		var pool := SpringCollectibleCatalog.candidates_for("event", region)
		var valid := true
		for seed_value in range(12):
			shop.seed_value = seed_value
			var hand := shop.reforge_offers(run)
			var seen := {}
			for pair in hand:
				valid = valid and pool.has(String(pair.new)) and not run.has_collectible(pair.new)
				seen[pair.new] = true
			valid = valid and hand.size() == 3 and seen.size() == 3
		_check(valid, "distinct ordinary upgrades obey regional eligibility in " + String(region))


func _test_shop_link_receipt() -> void:
	var run := SpringRun.begin(7)
	run.add_coins(500)
	run.grant_collectible(&"col_spring_coin_knot")
	var shop := run.enter_shop()
	shop.stock[0] = {"id": "col_clean_water_skin", "name": "清水皮囊", "category": SpringShop.CATEGORY_COLLECTIBLE, "price": 45, "remaining": 1}
	var supplies := run.supplies
	var result := shop.buy(0, run)
	_check(result.ok and result.message.contains("权衡") and result.message.contains("+15%"), "purchase tells the player which bonus is live", result.message)
	_check(run.supplies == supplies + 1 and not shop.buy(0, run).ok and run.supplies == supplies + 1, "link preview does not replay an instant pickup")
	for room in [0, 1]:
		var capped := SpringRun.begin(7)
		capped.memory_pages = capped.effective_page_cap() - room
		capped.add_coins(100)
		var counter := capped.enter_shop()
		counter.stock[0] = {"id": "col_ink_stone", "name": "残砚", "category": SpringShop.CATEGORY_COLLECTIBLE, "price": 45, "remaining": 1}
		var paid := counter.buy(0, capped)
		var expected := "实际获得 1 页" if room > 0 else "未增加残页"
		_check(paid.ok and capped.memory_pages == capped.effective_page_cap() and paid.message.contains(expected),
			"shop receipt reports only pages that fit", paid.message)


func _test_contribution_numeric_summary() -> void:
	var ledger := BattleLedger.new()
	BattleContribution.observe_collectible(ledger, {"detail": "collectible=col_echo_breaker_seal effect=interrupt", "amount": 120})
	BattleContribution.observe_collectible(ledger, {"detail": "collectible=col_echo_breaker_seal effect=interrupt", "amount": 120})
	_check(BattleContribution.valid_snapshot({"party_damage_dealt": {}, "party_damage_taken": {}, "collectible_contributions": ledger.collectible_contributions}), "snapshot validator remains clean")
	var lines := BattleContribution.top_summary_lines(ledger, 3)
	_check(lines.size() == 1 and lines[0].contains("×2") and lines[0].contains("240"), "numeric summary formats trigger count and cumulative value", str(lines))
