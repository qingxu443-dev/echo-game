extends "res://tests/framework/test_case.gd"

const CatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RunScript = preload("res://scripts/spring/spring_run.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const ExplorationScript = preload("res://scripts/spring/spring_collectible_exploration.gd")
const CollectibleExplorationScript = preload("res://scripts/spring/spring_collectible_exploration.gd")

func _run() -> void:
	_test_full_standard_catalog_is_100_and_all_new_entries_are_pool_eligible()
	_test_debt_note_has_immediate_reward_and_capped_shop_surcharge()
	_test_debt_note_consumes_surcharge_on_successful_purchases()
	_test_debt_note_preserves_budget_on_failed_transactions()
	_test_false_star_turns_hidden_hoard_into_a_three_item_choice()
	_test_pending_rewards_are_reserved()
	_test_unwritten_route_modifies_hidden_and_boss_reward_choices_per_layer()
	_test_ashen_ticket_offers_resources_and_consumes_next_battle_bonus()
	_test_mirror_tax_coin_balance_returns_to_the_run_after_battle()
	_test_exploration_collectibles_seed_endless_equation_tag()
	_test_scout_pin_reveals_all_three_intel_variants()
	_test_grave_compass_previews_before_commit_and_charges_once()
	_test_first_expansion_batch_is_registered()
	_test_new_common_effects_use_supported_effect_kinds()
	_test_pool_boundaries_remain_intact()
	_test_shop_and_event_pools_exclude_boss_gated_entries()
	_test_first_batch_numeric_effects_match_the_balance_spec()
	_test_branch_metadata_and_rare_outlier()
	_test_key_of_forgetting_spends_pages_only_when_a_hidden_site_exists()
	_test_route_ledger_pays_once_per_layer_and_survives_save()
	_test_four_season_thread_heals_only_on_new_dew_kinds()
	_test_summer_collectible_set_is_25_and_region_locked()
	_test_reverse_compass_reveals_one_nonspoiler_fact_per_layer()



func _test_full_standard_catalog_is_100_and_all_new_entries_are_pool_eligible() -> void:
	var standard_count := 0
	for raw_id in CatalogScript.all_ids():
		if str(CatalogScript.COLLECTIBLES[raw_id].get("pool", "any")) == "special":
			continue
		standard_count += 1
	_check(standard_count == 149, "the merged non-special collectible set contains 149 entries", str(standard_count))
	var new_ids: Array[String] = [
		"col_warmth_flask", "col_silent_spur", "col_hunters_lens", "col_broken_mask",
		"col_last_petals", "col_scout_pin", "col_debt_note", "col_hungry_blade",
		"col_empty_throne", "col_echo_shell", "col_grave_compass", "col_salt_of_mercy",
		"col_copper_choir", "col_ashen_ticket", "col_false_star", "col_myriad_shard",
		"col_skewed_astrolabe", "col_prisoner_chain", "col_disgraced_will", "col_mirror_tax",
		"col_iron_weather", "col_red_thread_engine", "col_black_sun_fragment", "col_cinder_rebirth",
		"col_burning_contract", "col_chain_of_marks", "col_opening_theatre", "col_predator_line",
		"col_stillwater_formation", "col_shared_pulse", "col_fate_spindle", "col_borrowed_sun",
		"col_gravity_well", "col_second_shadow", "col_outside_mirror", "col_scales_of_worlds",
		"col_final_moment", "col_crown_of_zero", "col_unwritten_route", "col_clockwork_kingdom",
		"col_black_spring", "col_silent_judgment", "col_endless_equation",
	]
	_check(new_ids.size() == 43, "the completion batch enumerates all 43 final-batch collectible definitions")
	for raw_id in new_ids:
		var id := StringName(raw_id)
		_check(CatalogScript.has_collectible(id), "%s exists in the final catalogue" % raw_id)
		_check(not CatalogScript.name_of(id).is_empty() and not CatalogScript.desc_of(id).is_empty(),
			"%s has a visible name and complete effect description" % raw_id)
		_check(CatalogScript.effect_of(id).get("kind", "") == "battle_rule",
			"%s is registered as a runtime battle rule" % raw_id)
	var normal := CatalogScript.candidates_for("normal")
	var elite := CatalogScript.candidates_for("elite")
	var boss := CatalogScript.candidates_for("boss")
	var boss_epic := CatalogScript.candidates_for("boss_epic")
	var legendary := CatalogScript.candidates_for("legendary")
	_check(normal.size() == 30 and elite.size() == 65 and boss.size() == 93,
		"all rarity bands are represented in their intended battle pools",
		"normal=%d elite=%d boss=%d" % [normal.size(), elite.size(), boss.size()])
	_check(boss_epic.size() == 28, "the boss epic draw excludes special mushroom collectibles")
	_check(legendary.size() == 11, "the independent legendary draw contains all eleven legendary collectibles")



func _test_summer_collectible_set_is_25_and_region_locked() -> void:
	var summer_ids: Array[String] = []
	for raw_id in CatalogScript.all_ids():
		if str(CatalogScript.COLLECTIBLES[raw_id].get("region", "")) == "summer":
			summer_ids.append(raw_id)
	_check(summer_ids.size() == 25, "Summer contributes exactly 25 exclusive collectibles")
	var expected_rare := ["col_summer_sun_scythe", "col_summer_cicada_coin", "col_summer_molt_charm", "col_summer_bee_mark", "col_summer_aftershock_shard", "col_summer_vine_finger", "col_summer_ripe_pit", "col_summer_rotleaf_pouch", "col_summer_amber", "col_summer_mantis_bone", "col_summer_mycelium_vial", "col_summer_solar_leaf"]
	for id in expected_rare:
		_check(CatalogScript.candidates_for("elite", &"summer").has(id), "%s is in the Summer rare/elite pool" % id)
	_check(not CatalogScript.candidates_for("elite", &"spring").has("col_summer_sun_scythe"), "Spring elite rewards cannot roll Summer exclusives")
	_check(CatalogScript.has_collectible(&"col_summer_mushroom_heart") and CatalogScript.has_collectible(&"col_summer_thousand_eye_fragment"), "both Summer special rewards are registered")


func _test_debt_note_has_immediate_reward_and_capped_shop_surcharge() -> void:
	var run = RunScript.begin(73110)
	_check(run != null, "debt note fixture can be created")
	if run == null:
		return
	var before: int = run.coins
	_check(run.grant_collectible(&"col_debt_note"), "debt note can be granted")
	var note: String = run.collectible_acquisition_note(&"col_debt_note")
	_check(run.coins == before + 150, "debt note grants 150 coins immediately")
	_check(int(run.collectible_state.get("debt_note_remaining", 0)) == 180,
		"debt note stores the 180-coin surcharge ceiling")
	var shop = run.enter_shop()
	_check(bool(run.collectible_state.get("debt_note_active_shop", false)),
		"debt note marks the first of at most three shops")
	if shop != null and not shop.stock.is_empty():
		var entry: Dictionary = shop.stock[0]
		var base: int = int(entry.get("price", 0))
		_check(shop.price_for_entry(entry, run) >= base,
			"debt note's actual price is never lower than the shelf price")
		run.collectible_state["debt_note_remaining"] = 1
		_check(shop.price_for_entry(entry, run) == base + 1,
			"debt note clips the surcharge to the remaining budget")
		run.leave_shop()
		_check(shop.price_for_entry(entry, run) == base,
			"leaving the shop restores the original displayed price")


func _test_debt_note_consumes_surcharge_on_successful_purchases() -> void:
	var run = RunScript.begin(73118)
	_check(run != null, "debt note purchase fixture can be created")
	if run == null:
		return
	run.add_coins(5000)
	_check(run.grant_collectible(&"col_debt_note"), "debt note is granted for purchase regression")
	run.collectible_acquisition_note(&"col_debt_note")
	var shop = run.enter_shop()
	_check(shop != null and shop.stock.size() >= 3, "debt note purchase fixture has at least three shop entries")
	if shop == null or shop.stock.size() < 3:
		return
	var first_entry: Dictionary = shop.stock[0]
	var first_base: int = int(first_entry.get("price", 0))
	var first_extra: int = mini(180, ceili(float(first_base) * 0.15))
	var first_purchase: Dictionary = shop.buy(0, run)
	_check(bool(first_purchase.get("ok", false)), "first purchase succeeds with debt note")
	_check(int(run.collectible_state.get("debt_note_remaining", -1)) == 180 - first_extra,
		"first successful purchase consumes exactly its surcharge")

	if shop.stock.size() > 1:
		var second_entry: Dictionary = shop.stock[1]
		var second_base: int = int(second_entry.get("price", 0))
		var remaining_before: int = int(run.collectible_state.get("debt_note_remaining", 0))
		var second_extra: int = mini(remaining_before, ceili(float(second_base) * 0.15))
		var second_purchase: Dictionary = shop.buy(1, run)
		_check(bool(second_purchase.get("ok", false)), "second purchase succeeds with debt note")
		_check(int(run.collectible_state.get("debt_note_remaining", -1)) == remaining_before - second_extra,
			"second successful purchase consumes the remaining surcharge budget")

	# A final purchase is clipped to the exact remaining budget, never overspending it.
	if shop.stock.size() > 2:
		run.collectible_state["debt_note_remaining"] = 1
		var third_entry: Dictionary = shop.stock[2]
		var third_base: int = int(third_entry.get("price", 0))
		var third_purchase: Dictionary = shop.buy(2, run)
		_check(bool(third_purchase.get("ok", false)), "purchase succeeds when only one surcharge coin remains")
		_check(int(run.collectible_state.get("debt_note_remaining", -1)) == 0,
			"purchase consumes only the final one-coin surcharge")


func _test_debt_note_preserves_budget_on_failed_transactions() -> void:
	# Insufficient funds must not consume the run-wide surcharge allowance.
	var poor_run = RunScript.begin(73119)
	_check(poor_run != null, "debt note insufficient-funds fixture can be created")
	if poor_run == null:
		return
	_check(poor_run.grant_collectible(&"col_debt_note"), "debt note can be granted for insufficient-funds test")
	poor_run.collectible_acquisition_note(&"col_debt_note")
	var poor_shop = poor_run.enter_shop()
	_check(poor_shop != null and not poor_shop.stock.is_empty(), "insufficient-funds fixture has shop stock")
	if poor_shop == null or poor_shop.stock.is_empty():
		return
	var poor_entry: Dictionary = poor_shop.stock[0]
	poor_entry["price"] = 100
	poor_shop.stock[0] = poor_entry
	poor_run.coins = 0
	var poor_remaining: int = int(poor_entry.get("remaining", 0))
	var poor_purchase: Dictionary = poor_shop.buy(0, poor_run)
	_check(not bool(poor_purchase.get("ok", false)), "purchase is rejected when the player cannot afford the surcharge")
	_check(poor_run.coins == 0, "insufficient-funds purchase does not change the coin balance")
	_check(int(poor_run.collectible_state.get("debt_note_remaining", -1)) == 180,
		"insufficient-funds purchase does not consume debt note surcharge budget")
	_check(int(poor_shop.stock[0].get("remaining", -1)) == poor_remaining,
		"insufficient-funds purchase does not consume shop stock")

	# A delivery failure after payment must roll the entire transaction back.
	var failed_run = RunScript.begin(73120)
	_check(failed_run != null, "debt note delivery-failure fixture can be created")
	if failed_run == null:
		return
	failed_run.add_coins(1000)
	_check(failed_run.grant_collectible(&"col_debt_note"), "debt note can be granted for delivery-failure test")
	failed_run.collectible_acquisition_note(&"col_debt_note")
	var failed_shop = failed_run.enter_shop()
	_check(failed_shop != null and not failed_shop.stock.is_empty(), "delivery-failure fixture has shop stock")
	if failed_shop == null or failed_shop.stock.is_empty():
		return
	failed_shop.stock[0] = {
		"id": "col_nonexistent_test",
		"category": "collectible",
		"name": "测试用无效藏品",
		"price": 100,
		"remaining": 1,
		"slot": 0,
		"item": {},
	}
	var coins_before: int = failed_run.coins
	var failed_purchase: Dictionary = failed_shop.buy(0, failed_run)
	_check(not bool(failed_purchase.get("ok", false)), "invalid collectible delivery is rejected")
	_check(failed_run.coins == coins_before, "failed delivery refunds the complete purchase price")
	_check(int(failed_shop.stock[0].get("remaining", -1)) == 1,
		"failed delivery restores the shop entry's remaining quantity")
	_check(failed_shop.purchases.is_empty(), "failed delivery is not recorded as a completed purchase")
	_check(int(failed_run.collectible_state.get("debt_note_remaining", -1)) == 180,
		"failed delivery does not consume debt note surcharge budget")


func _test_scout_pin_reveals_all_three_intel_variants() -> void:
	for variant in range(3):
		var run = RunScript.begin(73120 + variant)
		_check(run != null, "scout pin variant fixture can be created")
		if run == null:
			continue
		_check(run.grant_collectible(&"col_scout_pin"), "scout pin can be granted for variant %d" % variant)
		var elite_places = run.map.places_of(SpringPlace.Kind.ELITE)
		_check(not elite_places.is_empty(), "scout pin variant fixture has an elite node")
		if elite_places.is_empty():
			continue
		var place: SpringPlace = elite_places[0]
		# The information type is derived from the run seed and layer. Pin the
		# fixture to each branch without changing the generated encounter itself.
		run.seed_value = variant - place.layer
		var info: String = ExplorationScript.scout_pin_preview(run, place)
		var key: String = "scout_pin_%s_layer_%d" % [String(run.region_id), place.layer]
		_check(not bool(run.collectible_state.get(key, false)),
			"scout pin preview does not consume its per-layer trigger")
		match variant:
			0:
				_check(info.contains("敌人数"), "scout pin can reveal the enemy count")
			1:
				_check(info.contains("敌方构成"), "scout pin can reveal named enemy composition")
			2:
				_check(info.contains("首个公开意图"), "scout pin previews the first real enemy intent")
		ExplorationScript.commit_scout_pin(run, place)
		_check(ExplorationScript.scout_pin_preview(run, place).is_empty(),
			"scout pin reveals only one information item per layer")



func _test_grave_compass_previews_before_commit_and_charges_once() -> void:
	var run = RunScript.begin(73130)
	_check(run != null, "grave compass fixture can be created")
	if run == null:
		return
	_check(run.grant_collectible(&"col_grave_compass"), "grave compass can be granted")
	var fork: SpringPlace = null
	for candidate in run.map.all_nodes():
		if run.map.next_of(candidate.id).size() >= 2:
			fork = candidate
			break
	_check(fork != null, "grave compass fixture contains a branching route")
	if fork == null:
		return
	run.current_node = fork.id
	var choices: Array[StringName] = run.available_next()
	var target: SpringPlace = run.map.node(choices[0])
	var key: String = "grave_compass_%s_layer_%d" % [String(run.region_id), target.layer]
	var preview: String = ExplorationScript.grave_compass_preview(run, target)
	_check(preview.contains("墓园罗盘") and preview.contains("另一条可选路线"),
		"grave compass reveals an alternative route category before travel")
	_check(not bool(run.collectible_state.get(key, false)),
		"grave compass preview does not consume the per-layer trigger")
	_check(is_equal_approx(run.shop_price_multiplier, 1.0),
		"grave compass preview does not apply the shop surcharge")
	ExplorationScript.commit_grave_compass(run, target, preview)
	_check(bool(run.collectible_state.get(key, false)),
		"confirmed grave compass route consumes the per-layer trigger")
	var has_later_shop: bool = false
	for candidate in run.map.all_nodes():
		if candidate.kind == SpringPlace.Kind.SHOP and candidate.layer >= target.layer:
			has_later_shop = true
			break
	var expected_multiplier: float = 1.1 if has_later_shop else 1.0
	_check(is_equal_approx(run.shop_price_multiplier, expected_multiplier),
		"confirmed route applies the next-shop surcharge only when a later shop exists")
	_check(ExplorationScript.grave_compass_preview(run, target).is_empty(),
		"grave compass cannot trigger twice on the same layer")


func _test_first_expansion_batch_is_registered() -> void:
	var ids := CatalogScript.all_ids()
	_check(ids.size() == 153, "the catalogue contains 149 standard collectibles plus four Spring/Summer special collectibles", str(ids.size()))
	var counts := {
		CatalogScript.RARITY_COMMON: 0,
		CatalogScript.RARITY_RARE: 0,
		CatalogScript.RARITY_EPIC: 0,
		CatalogScript.RARITY_LEGENDARY: 0,
	}
	for raw_id in ids:
		var id := StringName(raw_id)
		var rarity := CatalogScript.rarity_of(id)
		_check(counts.has(rarity), "%s uses a known rarity" % raw_id, rarity)
		if counts.has(rarity):
			counts[rarity] += 1
	_check(counts[CatalogScript.RARITY_COMMON] == 30, "common pool now has 30 entries", str(counts))
	_check(counts[CatalogScript.RARITY_RARE] == 55, "rare pool contains all 55 registered entries", str(counts))
	_check(counts[CatalogScript.RARITY_EPIC] == 47, "epic pool includes 46 standard entries plus the special Mushroom Heart", str(counts))
	_check(counts[CatalogScript.RARITY_LEGENDARY] == 21, "all twenty-one legendary entries are registered across all seasons, Finale, Synergy, and boss-gated entries", str(counts))


func _test_new_common_effects_use_supported_effect_kinds() -> void:
	var new_ids: Array[String] = [
		"col_spring_coin_knot", "col_wayfarer_map_scrap", "col_dried_pear",
		"col_clean_water_skin", "col_mossy_compass", "col_warm_ash",
		"col_blunt_training_ring", "col_guard_thread", "col_scorched_seed",
		"col_broken_arrowhead", "col_silk_step", "col_stone_button",
		"col_petal_ink", "col_cinder_glove", "col_oath_scrap",
		"col_dull_bell", "col_medicinal_sachet", "col_rain_thread",
		"col_enemy_notebook", "col_bamboo_token", "col_faded_ribbon",
		"col_sakura_seed", "col_black_salt", "col_guardian_chalk",
		"col_empty_vial",
	]
	_check(new_ids.size() == 25, "the batch test enumerates all 25 new ids")
	for raw_id in new_ids:
		var id := StringName(raw_id)
		_check(CatalogScript.has_collectible(id), "%s exists in the catalogue" % raw_id)
		var effect := CatalogScript.effect_of(id)
		_check(["coins", "supplies", "pages", "heal", "dew", "stat", "reveal_hidden"].has(str(effect.get("kind", ""))),
			"%s uses an effect kind handled by SpringRunCollectibleRules" % raw_id, str(effect))
		_check(not CatalogScript.desc_of(id).is_empty(), "%s has a player-facing description" % raw_id)


func _test_pool_boundaries_remain_intact() -> void:
	var normal := CatalogScript.candidates_for("normal")
	var elite := CatalogScript.candidates_for("elite")
	var boss := CatalogScript.candidates_for("boss")
	var legendary := CatalogScript.candidates_for("legendary")
	_check(normal.size() == 30, "normal pool contains only the 30 common entries", str(normal.size()))
	_check(elite.size() == 65, "elite pool contains common and rare entries only", str(elite.size()))
	_check(boss.size() == 93, "boss pool contains common through epic entries", str(boss.size()))
	_check(legendary.size() == 11 and legendary.has("col_eternal_spring") and legendary.has("col_endless_equation") and legendary.has("col_season_convergence"),
		"legendary remains an independent boss-only draw", str(legendary))
	for id in normal:
		_check(CatalogScript.rarity_of(StringName(id)) == CatalogScript.RARITY_COMMON, "%s is common" % id)
	for id in elite:
		_check(not [CatalogScript.RARITY_EPIC, CatalogScript.RARITY_LEGENDARY].has(CatalogScript.rarity_of(StringName(id))),
			"%s is not epic or legendary" % id)



func _test_shop_and_event_pools_exclude_boss_gated_entries() -> void:
	var shop := CatalogScript.candidates_for("shop")
	var event := CatalogScript.candidates_for("event")
	var elite := CatalogScript.candidates_for("elite")
	var normal := CatalogScript.candidates_for("normal")
	var boss := CatalogScript.candidates_for("boss")
	_check(shop.size() == 91, "shop pool contains common, rare and non-boss epic entries", str(shop.size()))
	_check(event.size() == 91, "event pool contains common, rare and non-boss epic entries", str(event.size()))
	for source_pool in [shop, event]:
		_check(not source_pool.has("col_keeper_seal"), "boss-gated keeper seal cannot leak into ordinary pools")
		_check(not source_pool.has("col_petalfall_crown"), "boss-gated petalfall crown cannot leak into ordinary pools")
		_check(not source_pool.has("col_eternal_spring"), "legendary remains outside ordinary pools")
	_check(shop.has("col_empty_vial") and event.has("col_empty_vial"),
		"the new rare collectible is eligible for shop and event acquisition")
	_check(shop.has("col_cracked_porcelain") and event.has("col_cracked_porcelain")
		and elite.has("col_rootbound_stone") and shop.has("col_key_of_forgetting")
		and event.has("col_key_of_forgetting") and shop.has("col_route_ledger")
		and event.has("col_route_ledger") and shop.has("col_memory_lens")
		and event.has("col_memory_lens") and shop.has("col_four_season_thread")
		and event.has("col_four_season_thread") and shop.has("col_blood_contract")
		and event.has("col_blood_contract") and shop.has("col_reverse_compass")
		and event.has("col_reverse_compass"),
		"the implemented defensive, exploration and economy collectibles enter eligible acquisition pools")
	_check(not normal.has("col_cracked_porcelain") and not normal.has("col_rootbound_stone")
		and not normal.has("col_key_of_forgetting"),
		"new rare collectibles do not leak into the common-only normal battle pool")
	_check(shop.has("col_stopped_watch") and event.has("col_stopped_watch") and elite.has("col_stopped_watch")
		and shop.has("col_pierced_coin") and event.has("col_pierced_coin") and elite.has("col_pierced_coin")
		and shop.has("col_shared_cup") and event.has("col_shared_cup") and elite.has("col_shared_cup")
		and shop.has("col_moon_bandage") and event.has("col_moon_bandage") and elite.has("col_moon_bandage"),
		"stopped watch enters shop, event and elite pools after runtime implementation")
	_check(not normal.has("col_stopped_watch") and not normal.has("col_shared_cup"),
		"rare battle collectibles never enter the normal common-only pool")
	_check(shop.has("col_undying_stoneheart") and event.has("col_undying_stoneheart")
		and boss.has("col_undying_stoneheart"),
		"the implemented epic collectible enters ordinary and boss pools")



func _test_first_batch_numeric_effects_match_the_balance_spec() -> void:
	var run = RunScript.begin(73101)
	_check(run != null, "first-batch runtime fixture can be created")
	if run == null:
		return
	run.hero_health = run.effective_max_health() - 200
	_check(run.grant_collectible(&"col_dried_pear"), "dried pear can be granted")
	run.collectible_acquisition_note(&"col_dried_pear")
	_check(run.hero_health == run.effective_max_health() - 40, "dried pear heals 160 HP as specified")

	run.hero_health = run.effective_max_health() - 200
	_check(run.grant_collectible(&"col_medicinal_sachet"), "medicinal sachet can be granted")
	run.collectible_acquisition_note(&"col_medicinal_sachet")
	_check(run.hero_health == run.effective_max_health() - 40, "medicinal sachet heals 160 HP as specified")

	var supplies_before: int = run.supplies
	var coins_before: int = run.coins
	_check(run.grant_collectible(&"col_bamboo_token"), "bamboo token can be granted")
	run.collectible_acquisition_note(&"col_bamboo_token")
	_check(run.supplies == supplies_before + 1, "bamboo token grants exactly one supply")
	_check(run.coins == coins_before + 30, "bamboo token grants exactly 30 coins")

	var no_hidden = RunScript.begin(73102)
	_check(no_hidden != null, "hidden fallback fixture can be created")
	if no_hidden != null:
		no_hidden.hidden_node_id = &""
		var fallback_before: int = no_hidden.coins
		_check(no_hidden.grant_collectible(&"col_mossy_compass"), "mossy compass can be granted without a hidden node")
		var fallback_note := no_hidden.collectible_acquisition_note(&"col_mossy_compass")
		_check(no_hidden.coins == fallback_before + 30, "mossy compass converts to 30 coins when no hidden node exists")
		_check(fallback_note.contains("30"), "mossy compass fallback is clearly reported")

func _test_branch_metadata_and_rare_outlier() -> void:
	_check(CatalogScript.rarity_of(&"col_empty_vial") == CatalogScript.RARITY_RARE,
		"the empty vial remains a registered rare collectible alongside the new battle-rule entries")
	for id in [
		"col_warm_ash", "col_blunt_training_ring", "col_guard_thread",
		"col_scorched_seed", "col_broken_arrowhead", "col_silk_step",
		"col_oath_scrap", "col_cinder_glove", "col_sakura_seed",
		"col_guardian_chalk",
	]:
		var entry: Dictionary = CatalogScript.COLLECTIBLES.get(id, {})
		_check(not str(entry.get("branch", "")).is_empty(),
			"%s carries a build branch tag" % id)


func _test_key_of_forgetting_spends_pages_only_when_a_hidden_site_exists() -> void:
	var run = RunScript.begin(73103)
	_check(run != null, "key of forgetting fixture can be created")
	if run == null:
		return
	run.memory_pages = 1
	run.hidden_node_id = &"hidden_test"
	run.hidden_revealed = false
	run.pending_hidden_reveal = false
	_check(run.grant_collectible(&"col_key_of_forgetting"), "key of forgetting can be granted")
	var note: String = run.collectible_acquisition_note(&"col_key_of_forgetting")
	_check(run.memory_pages == 0 and run.pending_hidden_reveal,
		"key of forgetting spends exactly one page only after confirming a reveal target")
	_check(note.contains("揭示"), "key of forgetting reports its reveal effect")

	var no_target = RunScript.begin(73104)
	no_target.memory_pages = 1
	no_target.hidden_node_id = &""
	_check(no_target.grant_collectible(&"col_key_of_forgetting"), "key of forgetting can be granted without a hidden target")
	no_target.collectible_acquisition_note(&"col_key_of_forgetting")
	_check(no_target.memory_pages == 1, "missing hidden target does not consume a page")

	var no_pages = RunScript.begin(73105)
	no_pages.memory_pages = 0
	no_pages.hidden_node_id = &"hidden_test"
	_check(no_pages.grant_collectible(&"col_key_of_forgetting"), "key of forgetting can be granted with no pages")
	var failed_note: String = no_pages.collectible_acquisition_note(&"col_key_of_forgetting")
	_check(no_pages.memory_pages == 0 and not no_pages.pending_hidden_reveal,
		"insufficient pages neither consume resources nor reveal the hidden site")
	_check(failed_note.contains("残页不足"), "insufficient pages are reported clearly")


func _test_route_ledger_pays_once_per_layer_and_survives_save() -> void:
	var run = RunScript.begin(73106)
	_check(run != null, "route ledger fixture can be created")
	if run == null:
		return
	_check(run.grant_collectible(&"col_route_ledger"), "route ledger can be granted")
	run.collectible_acquisition_note(&"col_route_ledger")
	var first_noncombat = null
	var next_layer_noncombat = null
	for place in run.map.all_nodes():
		if place.kind not in [SpringPlace.Kind.EVENT, SpringPlace.Kind.HIDDEN, SpringPlace.Kind.REST]:
			continue
		if first_noncombat == null:
			first_noncombat = place
		elif place.layer != first_noncombat.layer:
			next_layer_noncombat = place
			break
	_check(first_noncombat != null, "generated map has a noncombat node for route ledger")
	if first_noncombat == null:
		return
	var before: int = run.coins
	run.complete_node(first_noncombat.id)
	_check(run.coins == before + 35, "route ledger grants 35 coins after the first completed noncombat node")
	run.complete_node(first_noncombat.id)
	_check(run.coins == before + 35, "re-completing the same node cannot pay route ledger twice")
	if next_layer_noncombat != null:
		run.complete_node(next_layer_noncombat.id)
		_check(run.coins == before + 70, "route ledger pays once again on a different layer")
	var loaded = RunScript.from_dict(run.to_dict())
	_check(loaded != null, "route ledger state survives a save round trip")
	if loaded != null:
		var key: String = "route_ledger_%s_layer_%d" % [String(run.region_id), first_noncombat.layer]
		_check(bool(loaded.collectible_state.get(key, false)), "completed layer reward remains recorded after loading")


func _test_four_season_thread_heals_only_on_new_dew_kinds() -> void:
	var run = RunScript.begin(73107)
	_check(run != null, "four season thread fixture can be created")
	if run == null:
		return
	run.hero_health = 1000
	run.party_vitals["reserve"] = {"health": 1000, "max_health": 5000, "base_max_health": 5000}
	_check(run.grant_collectible(&"col_four_season_thread"), "four season thread can be granted")
	run.collectible_acquisition_note(&"col_four_season_thread")
	var lead_before: int = run.hero_health
	var reserve_before: int = int(run.party_vitals["reserve"].health)
	_check(run.add_dew("summer", 1), "the first new dew kind can be acquired")
	_check(run.hero_health == lead_before + 84, "four season thread heals the lead for 4% max HP")
	_check(int(run.party_vitals["reserve"].health) == reserve_before + 90,
		"four season thread caps each reserve's 4% healing at 90")
	var after_first: int = run.hero_health
	var reserve_after_first: int = int(run.party_vitals["reserve"].health)
	_check(not run.add_dew("summer", 1), "a duplicate dew kind is refused by the one-per-kind rule")
	_check(run.hero_health == after_first and int(run.party_vitals["reserve"].health) == reserve_after_first,
		"duplicate dew cannot trigger four season thread again")
	_check(run.add_dew("autumn", 1), "a different dew kind can be acquired")
	_check(run.hero_health == after_first + 84 and int(run.party_vitals["reserve"].health) == reserve_after_first + 90,
		"each distinct new dew kind can trigger the capped team heal once")

	var downed = RunScript.begin(73109)
	downed.hero_health = 0
	_check(downed.grant_collectible(&"col_four_season_thread"), "four season thread can be granted to a run with a downed lead")
	downed.collectible_acquisition_note(&"col_four_season_thread")
	_check(downed.add_dew("summer", 1), "downed-lead fixture can still acquire a new dew kind")
	_check(downed.hero_health == 0, "four season thread never revives a downed lead")


func _test_reverse_compass_reveals_one_nonspoiler_fact_per_layer() -> void:
	var run = RunScript.begin(73108)
	_check(run != null, "reverse compass fixture can be created")
	if run == null:
		return
	_check(run.grant_collectible(&"col_reverse_compass"), "reverse compass can be granted")
	run.collectible_acquisition_note(&"col_reverse_compass")
	var battle_places: Array = run.map.places_of(SpringPlace.Kind.BATTLE)
	_check(not battle_places.is_empty(), "map has a battle node for reverse compass")
	if battle_places.is_empty():
		return
	var battle_place = battle_places[0]
	var battle_info: String = CollectibleExplorationScript.reverse_compass_info(run, battle_place)
	_check(battle_info.contains("敌人数"), "battle intel reveals enemy count")
	_check(CollectibleExplorationScript.reverse_compass_info(run, battle_place).is_empty(),
		"reverse compass reveals only once on a layer")

	var event_places: Array = run.map.places_of(SpringPlace.Kind.EVENT)
	_check(not event_places.is_empty(), "map has an event node for reverse compass")
	var event_place = null
	for candidate in event_places:
		if candidate.layer != battle_place.layer:
			event_place = candidate
			break
	if event_place != null:
		var event_info: String = CollectibleExplorationScript.reverse_compass_info(run, event_place)
		_check(event_info.contains("事件风险类别"), "event intel reveals its risk category without its reward")

	var shop_places: Array = run.map.places_of(SpringPlace.Kind.SHOP)
	_check(not shop_places.is_empty(), "map has a shop node for reverse compass")
	var shop_place = null
	for candidate in shop_places:
		if candidate.layer != battle_place.layer and (event_place == null or candidate.layer != event_place.layer):
			shop_place = candidate
			break
	if shop_place != null:
		run.current_node = shop_place.id
		var shop_info: String = CollectibleExplorationScript.reverse_compass_info(run, shop_place)
		_check(shop_info.contains("藏品稀有度"), "shop intel reveals collectible rarity")
		if run.shop != null:
			var collectible_name: String = ""
			for entry in run.shop.stock:
				if str(entry.get("category", "")) == SpringShop.CATEGORY_COLLECTIBLE:
					collectible_name = str(entry.get("name", ""))
					break
			_check(collectible_name.is_empty() or not shop_info.contains(collectible_name),
				"reverse compass does not reveal the specific collectible reward")



func _test_false_star_turns_hidden_hoard_into_a_three_item_choice() -> void:
	var run = RunScript.begin(73111)
	_check(run.grant_collectible(&"col_false_star"), "false star can be granted")
	var before_count: int = run.collectibles.size()
	var result: Dictionary = EventCatalogScript.resolve(run, &"hidden_hoard", 0)
	_check(bool(result.get("ok", false)), "hidden hoard option resolves with false star")
	_check(bool(result.get("false_star_reward", false)), "false star announces a deferred choice reward")
	_check(run.reward_choices.size() == 3, "false star offers three distinct collectible choices")
	var unique: Dictionary = {}
	for id in run.reward_choices:
		unique[id] = true
		_check(not run.has_collectible(id), "%s is not already owned when offered" % String(id))
	_check(unique.size() == 3, "false star does not offer duplicate choices")
	_check(bool(run.collectible_state.get("false_star_used", false)), "false star can only modify one hidden reward per run")
	_check(run.collectibles.size() == before_count + 1,
		"false star defers the ordinary collectible while leaving the event's separate stat collectible intact")



func _test_pending_rewards_are_reserved() -> void:
	# Both hidden-hoard modifiers defer the ordinary pick. The separate
	# automatic stat roll must never invalidate a card that still awaits input.
	for modifier in [&"col_false_star", &"col_unwritten_route"]:
		for seed_value in [73111, 73121, 73152, 73240]:
			var run := RunScript.begin(seed_value)
			run.current_node = run.map.places_of(SpringPlace.Kind.HIDDEN)[0].id
			run.grant_collectible(modifier)
			EventCatalogScript.resolve(run, &"hidden_hoard", 0)
			var live := run.reward_choices.size() == 3 and run.collectibles.size() == 2
			for id in run.reward_choices:
				live = live and not run.has_collectible(id)
			_check(live, "every hidden reward stays claimable after the stat drop", "%s %d" % [modifier, seed_value])

	var nearly_full := RunScript.begin(34)
	var reserved := &"col_cinder_glove"
	for raw_id in CatalogScript.all_ids():
		if StringName(raw_id) != reserved:
			nearly_full.grant_collectible(StringName(raw_id))
	nearly_full.reward_choices.assign([reserved])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_check(nearly_full.grant_random_stat(rng) == &"", "no automatic stat pickup may consume the last reserved card")
	_check(nearly_full.grant_random_collectible(rng) == &"", "ordinary random grants also respect pending rewards")
	_check(nearly_full.grant_collectible(reserved), "the player can still take a reserved card explicitly")


func _test_unwritten_route_modifies_hidden_and_boss_reward_choices_per_layer() -> void:
	var run = RunScript.begin(73112)
	_check(run.grant_collectible(&"col_unwritten_route"), "unwritten route can be granted")
	var hidden_places = run.map.places_of(SpringPlace.Kind.HIDDEN)
	_check(not hidden_places.is_empty(), "generated Spring map contains a hidden node")
	if hidden_places.is_empty():
		return
	run.current_node = hidden_places[0].id
	var hidden_result: Dictionary = EventCatalogScript.resolve(run, &"hidden_hoard", 0)
	_check(bool(hidden_result.get("unwritten_route_reward", false)),
		"unwritten route activates the hidden-node reward choice")
	_check(run.reward_choices.size() == 3,
		"unwritten route offers three hidden reward candidates without increasing reward count")
	var hidden_key: String = "unwritten_route_hidden_%s_layer_%d" % [String(run.region_id), hidden_places[0].layer]
	_check(bool(run.collectible_state.get(hidden_key, false)), "the hidden reward trigger is saved per layer")

	var boss_places = run.map.places_of(SpringPlace.Kind.BOSS)
	_check(not boss_places.is_empty(), "generated Spring map contains a boss node")
	if not boss_places.is_empty():
		run.current_node = boss_places[0].id
		var first_hand: Array[StringName] = BridgeScript.roll_boss_choices(run, 73112)
		var second_hand: Array[StringName] = BridgeScript.roll_boss_choices(run, 73113)
		_check(first_hand.size() == 2, "unwritten route removes one option from this layer's first boss reward")
		_check(second_hand.size() == 3, "later boss reward rolls on the same layer return to the normal choice count")



func _test_ashen_ticket_offers_resources_and_consumes_next_battle_bonus() -> void:
	var run = RunScript.begin(73114)
	_check(run.grant_collectible(&"col_ashen_ticket"), "ashen ticket can be granted")
	var battle_places = run.map.places_of(SpringPlace.Kind.BATTLE)
	_check(not battle_places.is_empty(), "generated Spring map contains a battle node")
	if battle_places.is_empty():
		return
	var place = battle_places[0]
	run.current_node = place.id
	var result: Dictionary = BridgeScript.settle_result(run, {
		"result": "victory",
		"kind": BridgeScript.KIND_BATTLE,
		"place": String(place.id),
		"seed": 73114,
		"kills": [],
		"carry": {},
		"party_vitals": {},
		"hero_health": run.hero_health,
		"hero_max_health": run.effective_max_health(),
	})
	_check(run.reward_choices.size() == 2 and run.reward_choices.has(&"ashen_ticket_coins") and run.reward_choices.has(&"ashen_ticket_supplies"),
		"the first non-boss victory on a layer offers 50 coins or one supply")
	run.collectible_state["ashen_ticket_enemy_health_bonus"] = 0.08
	run.collectible_state["ashen_ticket_enemy_health_bonus_region"] = String(run.region_id)
	_check(is_equal_approx(BridgeScript._pending_ashen_ticket_bonus(run), 0.08),
		"the selected ticket bonus is attached to the next battle in the same region")
	BridgeScript.settle_result(run, {
		"result": "victory",
		"kind": BridgeScript.KIND_BATTLE,
		"place": String(place.id),
		"seed": 73115,
		"kills": [],
		"carry": {},
		"party_vitals": {},
		"hero_health": run.hero_health,
		"hero_max_health": run.effective_max_health(),
		"ashen_ticket_enemy_health_bonus_applied": 0.08,
	})
	_check(not run.collectible_state.has("ashen_ticket_enemy_health_bonus"),
		"the bonus is consumed after the next battle actually starts and settles")



func _test_mirror_tax_coin_balance_returns_to_the_run_after_battle() -> void:
	var run = RunScript.begin(73116)
	run.coins = 30
	BridgeScript.settle_result(run, {
		"result": "defeat",
		"kind": BridgeScript.KIND_BATTLE,
		"place": "",
		"carry": {},
		"hero_health": run.hero_health,
		"hero_max_health": run.effective_max_health(),
		"mirror_tax_coins": 18,
	})
	_check(run.coins == 18, "mirror tax's battle-local coin wallet is written back to the expedition after settlement")



func _test_exploration_collectibles_seed_endless_equation_tag() -> void:
	var run = RunScript.begin(73117)
	_check(run.grant_collectible(&"col_endless_equation"), "endless equation can be granted")
	_check(run.grant_collectible(&"col_scout_pin"), "scout pin can be granted")
	var elite_places = run.map.places_of(SpringPlace.Kind.ELITE)
	_check(not elite_places.is_empty(), "generated Spring map contains an elite node")
	if elite_places.is_empty():
		return
	var info: String = ExplorationScript.scout_pin_info(run, elite_places[0])
	_check(not info.is_empty(), "scout pin reveals the elite roster")
	var tags: Array = run.collectible_state.get("endless_equation_tags", [])
	_check(tags.has("exploration_fate"), "an actual exploration effect records the exploration-fate mechanism tag")
