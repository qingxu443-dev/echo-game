extends "res://tests/framework/test_case.gd"

## Batch 3 audit regressions: spring exploration, economy, shop ledger, and cross-region settlement.

const SpringShopScript = preload("res://scripts/spring/spring_shop.gd")
const SpringShopLedgerScript = preload("res://scripts/spring/spring_shop_ledger.gd")
const SpringBattleDropsScript = preload("res://scripts/spring/spring_battle_drops.gd")
const SpringBattleBridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const SpringEventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const SpringCollectibleExplorationScript = preload("res://scripts/spring/spring_collectible_exploration.gd")
const SpringCollectibleRulesScript = preload("res://scripts/spring/spring_run_collectible_rules.gd")
const SpringRouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const SpringOverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")
const SpringMapScene = preload("res://scenes/spring/spring_map.tscn")
const SettlementScene = preload("res://scenes/spring/spring_battle_settlement.tscn")
const SpringEventViewScript = preload("res://scripts/spring/spring_event_view.gd")

var pid := OS.get_process_id()


func _run() -> void:
	_test_shop_and_drop_immediate_effects()
	await _test_hard_mode_finished_and_event_pickup_priority()
	await _test_settlement_null_run_and_pick_persistence()
	_test_debt_note_fourth_shop_reentry()
	_test_boss_transition_ashen_ticket_archive_and_winter_summary()
	_test_realm_hidden_layers_single_attempt()
	_test_event_supplies_false_star_and_compass_fixes()


func _test_shop_and_drop_immediate_effects() -> void:
	var run := SpringRun.begin(7001)
	run.coins = 500
	var shop := SpringShopScript.create(7001, 1.0, ["sakura"], [], run)
	shop.stock[0] = {"id": "col_debt_note", "name": "旧债票据", "category": SpringShopScript.CATEGORY_COLLECTIBLE, "price": 110, "remaining": 1, "slot": 0}
	var res := shop.buy(0, run)
	_check(bool(res.get("ok", false)), "buying col_debt_note succeeds")
	# Paid 110, gained +150 immediately -> net +40 (540)
	_check(run.coins == 540, "buying col_debt_note resolves immediate +150 coins effect", "coins=%d" % run.coins)
	_check(int(run.collectible_state.get("debt_note_remaining", 0)) == 180, "buying col_debt_note initializes debt_note_remaining=180")

	# Buying col_memory_lens itself must NOT self-refund 30 coins
	var run2 := SpringRun.begin(7002)
	run2.coins = 200
	var shop2 := SpringShopScript.create(7002, 1.0, ["sakura"], [], run2)
	shop2.stock[0] = {"id": "col_memory_lens", "name": "记忆透镜", "category": SpringShopScript.CATEGORY_COLLECTIBLE, "price": 100, "remaining": 1, "slot": 0}
	var res2 := shop2.buy(0, run2)
	_check(bool(res2.get("ok", false)) and run2.coins == 100, "buying col_memory_lens itself does not trigger its own 30-coin refund", "coins=%d" % run2.coins)

	# Battle drop of an immediate-effect collectible applies its on-acquire effect
	var run3 := SpringRun.begin(7003)
	# Exhaust every normal collectible except col_petal_purse (+45 coins) so _drop_one must drop it
	for cid in SpringCollectibleCatalog.candidates_for("normal"):
		if StringName(cid) != &"col_petal_purse":
			run3.collectibles.append(StringName(cid))
	var coins_before := run3.coins
	var dropped: StringName = SpringBattleDropsScript._drop_one(run3, "normal", 7003)
	_check(dropped == &"col_petal_purse", "battle drop rolls remaining col_petal_purse")
	_check(run3.coins > coins_before, "battle drop of col_petal_purse resolves immediate coin gain", "before=%d after=%d" % [coins_before, run3.coins])


func _test_hard_mode_finished_and_event_pickup_priority() -> void:
	var map_save_path := "user://audit_b3_map_%d.json" % pid
	var map_wallet_path := "user://audit_b3_wallet_%d.json" % pid
	var view: Node = SpringMapScene.instantiate()
	view.save_path = map_save_path
	view.atelier_save_path = map_wallet_path
	root.add_child(view)
	await process_frame

	# Hard mode finished before locking must not swallow RETURN_BTN clicks
	view.run = SpringRun.begin(7010, true)
	view.run.finish_run("ended_by_player")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = view.RETURN_BTN.get_center()
	_check(not SpringRouteOverlayScript.handle_gui_event(view, view.run, click), "hard-mode route overlay yields input once run is finished")

	# event_open has higher input priority than pending_item_pickup so visible Leave button works
	view.run = SpringRun.begin(7011, false)
	var first_node: SpringPlace = view.run.map.nodes_in(0)[0]
	var valid_item: StringName = SpringItemCatalog.all_ids()[0]
	view.event_place = first_node
	view.event_open = true
	view.event_result = {"ok": true, "log": ["翻找出了一件道具。"], "battle": ""}
	view.run.pending_item_pickup = valid_item
	view._handle_pointer_press(SpringEventViewScript.CLOSE_BTN.get_center())
	_check(not view.event_open, "clicking visible event Leave button closes event even when pending_item_pickup is armed")
	_check(view.run.pending_item_pickup == valid_item, "pending_item_pickup stays armed to resolve after event closes")

	view.queue_free()
	await process_frame
	for p in [map_save_path, map_wallet_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_settlement_null_run_and_pick_persistence() -> void:
	# Null run in SpringBattleSettlementView._draw() does not crash
	var missing_view: Node = SettlementScene.instantiate()
	missing_view.run_path = "user://audit_b3_missing_%d.json" % pid
	missing_view.atelier_path = "user://audit_b3_missing_w_%d.json" % pid
	root.add_child(missing_view)
	await process_frame
	_check(missing_view.run == null and not missing_view.status_message.is_empty(), "settlement view handles missing run cleanly without draw crash")
	missing_view.queue_free()
	await process_frame

	# _pick_reward persists chosen collectible to disk immediately
	var run_path := "user://audit_b3_pick_run_%d.json" % pid
	var wallet_path := "user://audit_b3_pick_wallet_%d.json" % pid
	var run := SpringRun.begin(7020)
	var valid_choices: Array[StringName] = []
	for cid in SpringCollectibleCatalog.candidates_for("boss"):
		valid_choices.append(StringName(cid))
		if valid_choices.size() == 3:
			break
	run.reward_choices.assign(valid_choices)
	run.pending_battle_settlement = {
		"id": "b3_pick_01",
		"phase": "prepared",
		"result": {"result": "victory", "encounter": "B001", "place": String(run.map.nodes_in(0)[0].id)},
		"outcome": {"message": "ok", "atelier_shards": 20, "finished_run": false, "needs_revive": false, "region_transition": {}},
	}
	_check(run.save_to_file(run_path), "prepared settlement run saves")
	var view: Node = SettlementScene.instantiate()
	view.run_path = run_path
	view.atelier_path = wallet_path
	root.add_child(view)
	await process_frame
	view._pick_reward(SpringOverlayViewScript.reward_card_rect(0).get_center())
	var reloaded := SpringRun.load_from_file(run_path)
	_check(reloaded != null and reloaded.has_collectible(valid_choices[0]) and reloaded.reward_choices.is_empty(),
		"_pick_reward persists chosen collectible to disk immediately")
	view.queue_free()
	await process_frame
	for p in [run_path, wallet_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_debt_note_fourth_shop_reentry() -> void:
	var run := SpringRun.begin(7030)
	run.grant_collectible(&"col_debt_note")
	run.collectible_acquisition_note(&"col_debt_note")
	var all_nodes: Array = run.map.all_nodes()
	for idx in range(3):
		run.current_node = all_nodes[idx].id
		SpringShopLedgerScript.enter(run)
		SpringShopLedgerScript.leave(run)
	_check(int(run.collectible_state.get("debt_note_shops", 0)) == 3, "debt_note tracks first 3 shops")
	run.current_node = all_nodes[3].id
	var shop4 := SpringShopLedgerScript.enter(run)
	_check(not bool(run.collectible_state.get("debt_note_active_shop", true)), "4th shop does not activate debt note on first visit")
	var base_price := shop4.price_for_entry(shop4.stock[0], run)
	SpringShopLedgerScript.leave(run)
	SpringShopLedgerScript.enter(run)
	_check(not bool(run.collectible_state.get("debt_note_active_shop", true)), "re-entering 4th shop does not re-activate debt note surcharge")
	_check(shop4.price_for_entry(shop4.stock[0], run) == base_price, "4th shop price remains base price on re-entry")


func _test_boss_transition_ashen_ticket_archive_and_winter_summary() -> void:
	# Spring -> Summer boss transition with col_ashen_ticket
	var run := SpringRun.begin(7040)
	run.grant_collectible(&"col_ashen_ticket")
	var boss_place: SpringPlace = run.map.places_of(SpringPlace.Kind.BOSS)[0]
	run.current_node = boss_place.id
	var outcome := SpringBattleBridgeScript.settle_result(
		run,
		{"result": "victory", "kind": "boss", "place": String(boss_place.id), "encounter": String(boss_place.payload), "seed": 7040, "chests": 1, "loot": [], "kills": []},
		[&"spring", &"summer"] as Array[StringName],
		true
	)
	_check(run.region_id == &"summer", "boss victory advances run into summer")
	_check(str(outcome.get("source_region_id", "")) == "spring", "outcome preserves pre-transition source_region_id=spring")
	_check(bool(run.collectible_state.get("ashen_ticket_spring_layer_%d" % boss_place.layer, false)), "col_ashen_ticket records spring boss layer (not summer)")
	var pending := SpringCollectibleRulesScript.take_pending_choices(run)
	_check(not pending.is_empty(), "col_ashen_ticket choice is queued behind boss reward")
	SpringCollectibleRulesScript.resolve_reward_choice(run, pending[0])
	_check(str(run.collectible_state.get("ashen_ticket_enemy_health_bonus_region", "")) == "spring",
		"resolving spring boss ashen_ticket stamps spring (not summer) so summer fight is not buffed")
	var arch := JourneyArchive.project(run, {"version": 1, "items": {}, "enemies": {}, "events": {}, "recent": []}, boss_place.payload, StringName(str(outcome.get("source_region_id", ""))))
	var boss_roster := SpringEncounterCatalog.roster_of(boss_place.payload)
	_check(not boss_roster.is_empty() and str(arch.enemies.get(boss_roster[0], {}).get("region", "")) == "spring",
		"JourneyArchive attributes defeated spring boss to spring even after travel_to_region")

	# Winter Boss with incomplete dew still formats shard summary
	var w_run := SpringRun.begin(7041)
	w_run.travel_to_region(&"winter")
	var w_boss: SpringPlace = w_run.map.places_of(SpringPlace.Kind.BOSS)[0]
	w_run.current_node = w_boss.id
	var w_outcome := SpringBattleBridgeScript.settle_result(
		w_run,
		{"result": "victory", "kind": "boss", "place": String(w_boss.id), "encounter": String(w_boss.payload), "seed": 7041, "chests": 1, "loot": [], "kills": []},
		[&"spring", &"summer", &"autumn", &"winter"] as Array[StringName],
		true
	)
	_check(str(w_outcome.get("message", "")).contains("工坊残晶"), "Winter boss incomplete-dew outcome includes shard summary", str(w_outcome.get("message", "")))


func _test_realm_hidden_layers_single_attempt() -> void:
	for region in [RealmContent.SPRING, RealmContent.SUMMER, RealmContent.AUTUMN, RealmContent.WINTER]:
		var anchors: Array = SpringMapGenerator.anchor_layers(region)
		var hidden_layers: Array = RealmContent.profile(region).get("hidden_layers", [])
		var overlap := false
		for layer in hidden_layers:
			if anchors.has(layer):
				overlap = true
		_check(not overlap, "%s hidden_layers have zero overlap with combat anchor_layers" % String(region))
	var summer_valid := true
	var winter_valid := true
	for s in range(100):
		var sm := SpringMapGenerator.generate(8000 + s, RealmContent.SUMMER)
		if not SpringMapGenerator.validate(sm, RealmContent.SUMMER).is_empty():
			summer_valid = false
		var wm := SpringMapGenerator.generate(9000 + s, RealmContent.WINTER)
		if not SpringMapGenerator.validate(wm, RealmContent.WINTER).is_empty():
			winter_valid = false
	_check(summer_valid, "100 SUMMER maps pass full graph validation without degradation")
	_check(winter_valid, "100 WINTER maps pass full graph validation without degradation")


func _test_event_supplies_false_star_and_compass_fixes() -> void:
	# col_false_star + col_unwritten_route on hidden_hoard do not consume both charges at once
	var frun := SpringRun.begin(7051)
	frun.grant_collectible(&"col_false_star")
	frun.grant_collectible(&"col_unwritten_route")
	var hids: Array = frun.map.places_of(SpringPlace.Kind.HIDDEN)
	if not hids.is_empty():
		frun.current_node = hids[0].id
	SpringEventCatalogScript.resolve(frun, &"hidden_hoard", 0)
	_check(not frun.reward_choices.is_empty(), "hidden_hoard offers 3-pick-1 choices")
	_check(not bool(frun.collectible_state.get("false_star_used", false)), "col_unwritten_route takes priority without also burning col_false_star")

	# reverse_compass_info on SHOP is read-only (does not consume shop_price_multiplier or increment debt_note_shops)
	var crun := SpringRun.begin(7052)
	crun.grant_collectible(&"col_reverse_compass")
	crun.grant_collectible(&"col_debt_note")
	crun.shop_price_multiplier = 0.8
	var shop_node: SpringPlace = null
	for node in crun.map.all_nodes():
		if node.kind == SpringPlace.Kind.SHOP:
			shop_node = node
			break
	_check(shop_node != null, "spring map has a shop node")
	var rinfo := SpringCollectibleExplorationScript.reverse_compass_info(crun, shop_node)
	_check(not rinfo.is_empty(), "reverse_compass_info returns shop collectible rarity")
	_check(not crun.shops.has(shop_node.id) and is_equal_approx(crun.shop_price_multiplier, 0.8) and int(crun.collectible_state.get("debt_note_shops", 0)) == 0,
		"reverse_compass_info does not mutate run.shops, shop_price_multiplier, or debt_note_shops")

	# grave_compass _has_later_shop checks true forward reachability (Summer L2 non-shop has no later shop!)
	var grun := SpringRun.begin(7053)
	grun.travel_to_region(RealmContent.SUMMER)
	grun.grant_collectible(&"col_grave_compass")
	var l2_non_shop: SpringPlace = null
	for node in grun.map.nodes_in(2):
		if node.kind != SpringPlace.Kind.SHOP:
			l2_non_shop = node
			break
	_check(l2_non_shop != null and not SpringCollectibleExplorationScript._has_later_shop(grun, l2_non_shop),
		"grave_compass recognizes Summer L2 non-shop has no reachable later shop")
	var spr_run := SpringRun.begin(7054)
	_check(SpringCollectibleExplorationScript._has_later_shop(spr_run, spr_run.map.nodes_in(0)[0]),
		"grave_compass recognizes Spring L0 node can reach a later shop")
