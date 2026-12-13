extends "res://tests/framework/test_case.gd"

const Guard = preload("res://scripts/spring/spring_chest_guard.gd")
const Handoff = preload("res://scripts/spring/spring_battle_settlement_handoff.gd")
const Overlay = preload("res://scripts/spring/spring_collectible_overlay_view.gd")
const Catalog = preload("res://scripts/spring/spring_collectible_catalog.gd")
const Bridge = preload("res://scripts/spring/spring_battle_bridge.gd")
const PATH := "user://guard_test_run.json"
const WALLET := "user://guard_test_stash.json"

class Settlement extends "res://scripts/spring/spring_battle_settlement_view.gd":
	var destination := ""
	func _change_scene(path: String) -> Error:
		destination = path
		return OK


func _run() -> void:
	_test_pools_and_layout()
	_test_synergy_completion()
	_test_synergy_preview()
	_test_card_readability()
	await _test_claimed_bonuses()
	_test_eligibility()
	_test_guard_position()
	await _test_battle_handoff()
	await _test_save_choose_and_return()
	for path in [PATH, WALLET]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_pools_and_layout() -> void:
	var font := ThemeDB.fallback_font
	for count in [1, 2, 3]:
		var first := Overlay.reward_card_rect(0, count)
		var last := Overlay.reward_card_rect(count - 1, count)
		_check(first.position.x + last.end.x == 1280 and first.position.x >= 190, "all hand sizes are centered inside the panel")
		_check(last.end.y < Settlement.RETURN_BUTTON.position.y, "no card can also hit return")
	for full in [false, true]:
		var groups := Guard.RARE if full else Guard.COMMON
		var seen := {}
		var rarity := Catalog.RARITY_RARE if full else Catalog.RARITY_COMMON
		for group in groups:
			for raw_id in group:
				var id := StringName(raw_id)
				_check(not seen.has(id) and Catalog.has_collectible(id) and Catalog.rarity_of(id) == rarity, "unique guard reward of the right tier " + raw_id)
				seen[id] = true
				_check(Catalog.candidates_for("elite" if full else "normal").has(raw_id) and not Catalog.is_consumable(id), "eligible passive " + raw_id)
				var lines := WrappedText.split(font, Catalog.desc_of(id), Overlay.reward_card_rect(0).size.x - 36, 15, 99)
				_check(lines.size() <= 8, "complete guard description fits " + raw_id)
		for region in RealmContent.implemented_regions():
			var run := SpringRun.begin(12, false, region)
			var node: SpringPlace = run.map.places_of(SpringPlace.Kind.BATTLE)[0]
			var cards := Guard.hand(run, full, node.id)
			_check(cards.size() == 3 and cards == Guard.hand(run, full, node.id), "stable hand for " + String(region))
			for index in range(3):
				_check(groups[index].has(String(cards[index])), "distinct choice for each build direction")
			for raw_id in groups[0]: run.grant_collectible(StringName(raw_id))
			cards = Guard.hand(run, full, node.id)
			var unique := {}
			for id in cards: unique[id] = not run.has_collectible(id)
			_check(unique.size() == 3 and not unique.values().has(false), "exhausted lane refills without duplicate passives")
			for id in seen: run.grant_collectible(id)
			var before := run.coins
			var note := Guard.offer(run, node, _result(node, 2 if full else 1))
			_check(not note.is_empty() and run.reward_choices.is_empty() and run.coins == before + Guard.FALLBACK_COINS, "exhausted pool pays once instead of opening empty cards")
			_check(Guard.offer(run, node, _result(node, 2)).is_empty() and run.coins == before + Guard.FALLBACK_COINS, "no second conversion")
	for x in range(3):
		var label := HudView.chest_label(Vector2i(x, 2), true)
		_check(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= 168, "objective fits the existing header")
		_check(label.contains(["再试", "普通", "稀有"][x]), "live progress describes the actual reward tier")
	_check(not HudView.chest_label(Vector2i(2, 2), false).contains("稀有"), "no challenge in other modes")


func _test_synergy_completion() -> void:
	for region in RealmContent.implemented_regions():
		var run := SpringRun.begin(12, false, region)
		var place: SpringPlace = run.map.places_of(SpringPlace.Kind.BATTLE)[0]
		if region == &"spring":
			_check(Guard.hand(run, false, place.id) == [&"col_broken_arrowhead", &"col_guard_thread", &"col_dried_ration"], "first hand without a build is unchanged")
		for rare in [false, true]:
			var groups := Guard.RARE if rare else Guard.COMMON
			run.collectibles.assign([&"col_spring_coin_knot"])
			var all_match := true
			var stable := true
			var diversity := {}
			for seed_value in range(40):
				run.seed_value = seed_value
				var cards := Guard.hand(run, rare, place.id)
				stable = stable and cards == Guard.hand(run, rare, place.id)
				if cards.size() != 3:
					all_match = false
					continue
				diversity[cards[0]] = true
				for index in 3:
					all_match = all_match and groups[index].has(String(cards[index])) and not run.has_collectible(cards[index])
				var expected := &"col_route_ledger" if rare else &"col_bamboo_token"
				all_match = all_match and cards[2] == expected
			var label := "%s %s" % [region, "rare" if rare else "normal"]
			_check(all_match, label + " offers the only eligible scale completion without changing lanes")
			_check(stable and diversity.size() > 1, label + " still has deterministic variety")
			_check(run.collectibles == [&"col_spring_coin_knot"] and run.reward_choices.is_empty(), label + " dealing never grants a card")
			run.collectibles.clear()
			run.seed_value = 12
	var veteran := SpringRun.begin(12)
	veteran.collectibles.assign([&"col_blunt_training_ring", &"col_cinder_glove", &"col_broken_arrowhead"])
	var location: SpringPlace = veteran.map.places_of(SpringPlace.Kind.BATTLE)[0]
	var hand := Guard.hand(veteran, false, location.id)
	_check(hand[0] == &"col_sakura_seed" and CollectibleSynergyCatalog.upgrades_for(veteran.collectibles, hand[0]).get("syn_ember") == 4, "a 4-piece upgrade also counts")


func _test_synergy_preview() -> void:
	var halfway := CollectibleSynergyCatalog.reward_preview([], &"col_spring_coin_knot")
	_check(not halfway.active and halfway.tag.contains("再集 1 件") and halfway.bonus.contains("15%"), "progress states the next benefit without claiming it")
	var next := CollectibleSynergyCatalog.reward_preview([&"col_cinder_glove", &"col_sakura_seed"], &"col_broken_arrowhead")
	_check(not next.active and next.tag.contains("3/4") and next.bonus.contains("16%"), "a third item previews the next tier")
	var single := CollectibleSynergyCatalog.reward_preview([&"col_season_convergence"], &"col_warm_ash")
	_check(single.active and single.tag.contains("焚锋") and single.bonus.contains("+8%"), "a new family gets the convergence count before preview")
	var owned := [&"col_warm_ash", &"col_dried_pear", &"col_echo_breaker_seal"]
	var multiple := CollectibleSynergyCatalog.reward_preview(owned, &"col_season_convergence")
	_check(multiple.active and multiple.bonus.contains("焚锋2") and multiple.bonus.contains("磐守2") and multiple.bonus.contains("镇律2"), "convergence reports every new family")
	_check(owned.size() == 3 and CollectibleSynergyCatalog.active_tiers(owned).is_empty(), "preview never mutates the owned build")
	_check(not CollectibleSynergyCatalog.reward_preview(owned, &"col_warm_ash").active, "duplicate cannot grant another tier")
	var run := SpringRun.begin(14)
	run.grant_collectible(&"col_spring_coin_knot")
	run.reward_choices.assign([&"col_bamboo_token"])
	var rules = preload("res://scripts/spring/spring_run_collectible_rules.gd")
	var result: Dictionary = rules.resolve_reward_choice(run, &"col_bamboo_token")
	_check(result.ok and result.message.contains("权衡") and result.synergy.contains("15%"), "map and settlement replies name the new bonus")
	var rejected: Dictionary = rules.resolve_reward_choice(run, &"col_bamboo_token")
	_check(not rejected.ok and not rejected.has("synergy"), "a duplicate pick cannot reannounce activation")


func _test_card_readability() -> void:
	var width := Overlay.reward_card_rect(0).size.x - 36
	var font := ThemeDB.fallback_font
	var clipped: Array[String] = []
	var numeric := RegEx.create_from_string(r"\d\n[\d%％]")
	var sliced: Array[String] = []
	for raw in Catalog.all_ids():
		var id := StringName(raw)
		for active in [true, false]:
			var body := Overlay.reward_body(font, id, width, active)
			var text := "".join(body.lines)
			if numeric.search("\n".join(body.lines)) != null: sliced.append(String(id))
			var bottom: int = 116 + (body.lines.size() - 1) * (body.size_px + 5)
			if text != Catalog.desc_of(id).replace("\n", "") or bottom > (236 if active else 262):
				clipped.append(String(id))
	_check(clipped.is_empty(), "full descriptions fit above the bonus strip", str(clipped))
	_check(sliced.is_empty(), "values and percentage signs remain together", str(sliced))
	for family in CollectibleSynergyCatalog.FAMILIES.values():
		for tier in ["tier2", "tier4"]:
			_check(font.get_string_size(family[tier], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= width, "bonus fits on a reward card: " + family[tier])


func _result(place, saved: int) -> Dictionary:
	return {"result": "victory", "kind": "battle", "place": String(place.id), "chests_saved": saved, "chests_total": 2, "guarded_chest": true, "seed": 53}


func _test_eligibility() -> void:
	var run := SpringRun.begin(53)
	var place: SpringPlace = run.map.places_of(SpringPlace.Kind.BATTLE)[0]
	var legacy := _result(place, 2)
	legacy.erase("chests_total")
	_check(Guard.offer(run, place, legacy).is_empty(), "pre-change pending result lacks a verified chest count")
	for invalid in [{"result": "defeat"}, {"chests_saved": 0}, {"chests_saved": 3}, {"kind": "elite"}, {"kind": "boss"}]:
		var result := _result(place, 2)
		result.merge(invalid, true)
		_check(Guard.offer(run, place, result).is_empty(), "ineligible result never consumes the opportunity")
	_check(not Guard.available(run, run.map.places_of(SpringPlace.Kind.EVENT)[0], "battle"), "event battle remains outside the challenge")
	_check(Guard.available(run, place, "battle"), "a later ordinary victory may still qualify")
	run.reward_choices.assign([&"col_herb_bundle"])
	_check(Guard.offer(run, place, _result(place, 1)).is_empty() and run.reward_choices == [&"col_herb_bundle"], "no hand is overwritten")
	run.reward_choices.clear()
	var unguarded := _result(place, 2)
	unguarded.guarded_chest = false
	Bridge.settle_result(run, unguarded)
	_check(run.reward_choices.size() == 3 and Overlay.reward_heading(run).contains("普通藏品"), "a passive full clear receives the ordinary reward")


func _test_guard_position() -> void:
	var b := BattleController.new()
	root.add_child(b)
	b.run_state = RunState.new()
	b.run_state.reset()
	b.single_active_party = true
	_check(b.start_encounter(Vector2i(3, 5), [Vector2i(3, 1)], [], ["petal_warrior"], ["sakura"]), "start guard position fixture")
	b.beacons.clear()
	b.beacons[Vector2i(4, 6)] = {"health": 2, "id": "diagonal"}
	b.beacons[Vector2i(4, 5)] = {"health": 2, "kind": "summer_flower_node", "id": "flower"}
	b.beacons[Vector2i(3, 4)] = {"health": 0, "id": "gone"}
	_check(not BattleLootService.beside_chest(b), "diagonals, devices and destroyed chests do not qualify")
	b.beacons[Vector2i(3, 4)].health = 1
	_check(BattleLootService.beside_chest(b) and not b.ledger.guarded_chest, "adjacency previews without paying out")
	b.intents.clear()
	_check(b.start_enemy_phase_stepped() and b.ledger.guarded_chest, "ending beside a damaged chest records guard")
	var saved := SessionCodec.fields(b.ledger)
	var restored := BattleLedger.new()
	SessionCodec.apply_fields(restored, saved)
	_check(restored.guarded_chest, "suspended ledger keeps the objective")
	b.finish_enemy_phase_stepped()
	_check(b.ledger.guarded_chest, "new turn retains the earned upgrade")
	b.ledger.reset_for_encounter()
	_check(not b.ledger.guarded_chest, "new fight starts with a fresh challenge")
	b.intents.clear()
	_check(b.end_player_turn() and b.ledger.guarded_chest, "synchronous turns use the same guard check")
	b.ledger.reset_for_encounter()
	BattleFlow.finish_battle(b, "victory")
	_check(b.ledger.guarded_chest, "a killing blow beside a chest counts without passing the turn")
	b.free()


func _test_battle_handoff() -> void:
	var run := SpringRun.begin(53)
	var place: SpringPlace = run.map.places_of(SpringPlace.Kind.BATTLE)[0]
	run.party_character_ids.assign(["sakura"])
	_check(Bridge.prepare(run, place.payload, place.id) and Bridge.pending.chest_guard, "real deployment carries the objective")
	var view = load(Bridge.BATTLE_SCENE_PATH).instantiate()
	root.add_child(view)
	var battle: BattleController = view.controller
	var cells := battle.beacons.keys()
	_check(BattleLootService.chest_counts(battle) == Vector2i(2, 2), "fixture has two actual chests")
	var device := {"kind": "summer_flower_node", "health": 140, "id": "flower", "cell": Vector2i.ZERO, "label": "花眼"}
	battle.beacons[Vector2i.ZERO] = device
	view.fx.trigger_beacon_fx({"target_id": "flower", "applied": 19}, battle)
	_check(view.fx.floating_popups.back().text == "花眼 -19", "seasonal device damage uses its own label")
	battle.beacons[Vector2i(7, 7)] = {"kind": "ward_node", "health": 300, "id": "ward"}
	battle.beacons[cells[0]].health = 0
	battle.beacons[cells[1]].health = 1
	battle.dropped_loot[cells[0]] = [battle.beacons[cells[0]].loot]
	_check(SettlementView.chest_counts(battle) == Vector2i(1, 2), "one damaged chest, one smashed chest, no devices")
	BattleFlow.finish_battle(battle, "victory")
	var result := Handoff.battle_result(view)
	_check(device.health == 140 and not device.has("opened"), "collection leaves summer devices intact")
	_check(result.loot.size() == 2 and result.chests_saved == 1 and result.chests_total == 2, "loose gear is loot and does not award a second chest")
	_check(view.status_message.contains("保住 1") and view.status_message.contains("收获 2"), "victory text matches handoff")
	_check(battle.collect_remaining_chests().is_empty(), "no second collection")
	result.seed = 53
	var outcome := Bridge.settle_result(run, result)
	_check(outcome.message.contains("保住 1 个宝箱 · +10 花钿"), "coins paid for the one chest only")
	_check(run.reward_choices.size() == 3 and Overlay.reward_heading(run).contains("普通藏品"), "partial defense pays a common hand")
	for card in run.reward_choices: _check(Catalog.rarity_of(card) == Catalog.RARITY_COMMON, "all partial choices are common")
	view.queue_free()
	await process_frame
	Bridge.clear_pending()
	Bridge.suspended_map = {}


func _test_claimed_bonuses() -> void:
	var run := SpringRun.begin(53)
	var place: SpringPlace = run.map.places_of(SpringPlace.Kind.BATTLE)[0]
	run.current_node = place.id
	run.grant_collectible(&"col_spring_coin_knot")
	run.pending_battle_settlement = {"id": "scale-hand", "phase": "pending", "result": _result(place, 1)}
	_check(run.save_to_file(PATH), "begin with one scale item")
	var view := _open()
	var index: int = view.run.reward_choices.find(&"col_bamboo_token")
	_check(index >= 0, "a real settlement offers the missing piece")
	if index < 0:
		view.queue_free()
		await process_frame
		return
	var coins: int = view.run.coins
	view._pick_reward(Overlay.reward_card_rect(index, view.run.reward_choices.size()).get_center())
	_check(view.run.coins == coins + 30 and str(view.outcome.receipt).contains("权衡"), "choice applies the item once and confirms its new synergy")
	view.queue_free()
	await process_frame
	view = _open()
	_check(view.run.reward_choices.is_empty() and view.run.coins == coins + 30 and str(view.outcome.receipt).contains("15%"), "reopening a claimed build neither rerolls nor pays twice")
	view.queue_free()
	await process_frame
	run = SpringRun.begin(53)
	run.grant_collectible(&"col_spring_coin_knot")
	run.grant_collectible(&"col_bamboo_token")
	run.current_node = place.id
	var outcome := Bridge.settle_result(run, _result(place, 2))
	_check(outcome.synergy_coins == 3 and str(outcome.story).contains("权衡额外获得 3 花钿") and str(outcome.message).contains("权衡额外获得 3 花钿"), "actual scale payout appears on both receipt paths")


func _open() -> Settlement:
	var view := Settlement.new()
	view.run_path = PATH
	view.atelier_path = WALLET
	root.add_child(view)
	return view


func _test_save_choose_and_return() -> void:
	var run := SpringRun.begin(53)
	var place: SpringPlace = run.map.places_of(SpringPlace.Kind.BATTLE)[0]
	run.current_node = place.id
	run.grant_collectible(&"col_ashen_ticket")
	run.pending_battle_settlement = {"id": "guard-once", "phase": "pending", "result": _result(place, 2)}
	_check(run.save_to_file(PATH) and AtelierStash.save_state({"shards": 80, "loadout": []}, WALLET), "write unprepared result")
	var view := _open()
	var cards := view.run.reward_choices.duplicate()
	_check(cards.size() == 3 and Overlay.reward_heading(view.run).contains("稀有藏品"), "perfect defense precedes the ticket")
	view._handle_confirm(view.RETURN_BUTTON.get_center())
	_check(view.destination.is_empty() and not view.leaving, "return cannot skip the choice")
	view.queue_free()
	await process_frame
	view = _open()
	_check(view.run.reward_choices == cards and view.run.battles_won == 1, "reloading preserves exact cards without reroll")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = Overlay.reward_card_rect(0, 3).intersection(Overlay.reward_card_rect(0, 2)).get_center()
	view._gui_input(tap)
	_check(view.run.has_collectible(cards[0]) and not view.run.has_collectible(cards[1]), "touch claims only the selected passive")
	_check(Overlay.reward_heading(view.run).contains("灰烬车票") and view.run.reward_choices.size() == 2, "ticket follows the guard choice")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.double_click = true
	click.position = tap.position
	view._gui_input(click)
	_check(view.run.reward_choices.size() == 2, "double click does not silently spend the ticket")
	var before := view.run.coins
	click.double_click = false
	click.position = Overlay.reward_card_rect(view.run.reward_choices.find(&"ashen_ticket_coins"), 2).get_center()
	view._gui_input(click)
	view._gui_input(click)
	_check(view.run.coins == before + 50 and view.run.reward_choices.is_empty(), "ticket resolves exactly once")
	view.queue_free()
	await process_frame
	view = _open()
	_check(str(view.outcome.receipt).contains(Catalog.name_of(cards[0])) and str(view.outcome.receipt).contains("50 花钿"), "receipt survives a restart")
	view._handle_confirm(view.RETURN_BUTTON.get_center())
	_check(view.destination == Bridge.MAP_SCENE_PATH and AtelierStash.read_state(WALLET).shards == 115, "normal settlement returns and credits one victory")
	var restored := SpringRun.load_from_file(PATH)
	_check(restored.has_collectible(cards[0]) and not Guard.available(restored, place, "battle"), "same season cannot claim twice")
	_check(restored.travel_to_region(&"summer") and Guard.available(restored, restored.map.places_of(SpringPlace.Kind.BATTLE)[0], "battle"), "new season earns a new attempt")
	view.queue_free()
	await process_frame
