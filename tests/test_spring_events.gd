extends "res://tests/framework/test_case.gd"

## 春之境 events (设计汇总 2026-11-26 §10.2, §10.4).
##
## The document fixes the ten events, their options and the direction of each
## option's effect; the amounts are drafts. So these assertions pin behaviour, not
## numbers: an option the player cannot pay for is refused without touching
## anything, a chosen option resolves exactly once, risk is seeded (the same
## choice on the same run always lands the same way), an economic event prices the
## next shop, and no event can take the run down to zero health.

const CatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const MapFlowScript = preload("res://scripts/spring/spring_map_flow.gd")
const SpringItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const DraftValidation = preload("res://tools/draft_event_validation.gd")

class MockEventPlace:
	extends RefCounted
	var id: StringName = &"mushroom_test_place"


class MockEventView:
	extends RefCounted
	var run
	var event_place = MockEventPlace.new()
	var event_result: Dictionary = {}
	var event_open: bool = true
	var status_message: String = ""
	var save_success: bool = true
	func _save() -> bool:
		return save_success



func _run() -> void:
	_test_pool_shape()
	_test_every_option_resolves_when_affordable()
	_test_unaffordable_option_touches_nothing()
	_test_unknown_effect_refuses_the_whole_option()
	_test_logs_report_actual_changes()
	_test_traded_collectible_is_named()
	_test_named_effects_land_where_the_document_says()
	_test_economic_events_price_the_next_shop()
	_test_health_floor_is_one()
	_test_repeat_resolution_is_identical()
	_test_battles_are_real_encounters()
	_test_collectibles_never_duplicate()
	_test_reveal_is_reported()
	_test_feast_of_hidden_hoard()
	_test_a_full_bag_keeps_the_pending_pickup()
	_test_a_duplicate_item_never_asks_to_swap()
	_test_an_owned_stat_collectible_pays_coins_instead()
	_test_the_hoard_fallback_speaks_of_collectibles()
	_test_false_star_turns_one_hidden_hoard_collectible_into_three_choices()
	_test_seasonal_event_tables_are_sound()
	_test_event_draft_uses_live_resolution()
	_test_summer_event_pool_has_ten_ordinary_and_two_special_nodes()
	_test_mushroom_secret_has_three_independent_exploration_actions()
	_test_unknown_nested_effect_rejects_the_whole_event_option()



func _test_summer_event_pool_has_ten_ordinary_and_two_special_nodes() -> void:
	var table := CatalogScript.seasonal_events("summer")
	_check(table.size() == 12, "Summer registers twelve event definitions")
	_check(table.has("summer_exchange") and table.has("mushroom_secret_realm"), "both guaranteed special events are registered")
	var ordinary_count := 0
	for event_id in table:
		if str(event_id) not in ["summer_exchange", "mushroom_secret_realm"]:
			ordinary_count += 1
	_check(ordinary_count == 10, "the Summer event pool has exactly ten ordinary events", str(ordinary_count))
	for event_id in table:
		var key := StringName(str(event_id))
		if key == &"summer_exchange":
			continue
		_check(CatalogScript.option_count(key) >= 3, "%s offers at least three meaningful choices" % event_id)


func _test_mushroom_secret_has_three_independent_exploration_actions() -> void:
	var run := SpringRun.begin(7, false, &"summer")
	run.supplies = 2
	var view := MockEventView.new()
	view.run = run
	var map_flow = MapFlowScript.new()
	map_flow.choose_event_option(view, &"mushroom_secret_realm", 2)
	var state: Dictionary = run.collectible_state.get("summer_mushroom_exploration", {})
	_check(state.get("actions_left", 0) == 2 and view.event_result.is_empty(), "the first investigation spends one separate exploration action and keeps the event open")
	_check(run.has_collectible(&"col_summer_mushroom_heart"), "investigating the sleeping mother grants the unique Mushroom Heart")
	_check(not CatalogScript.can_afford(run, &"mushroom_secret_realm", 2), "an investigated location cannot be selected twice")
	var coins_after_mother: int = run.coins
	map_flow.choose_event_option(view, &"mushroom_secret_realm", 2)
	_check(run.coins == coins_after_mother and int(state.get("actions_left", 0)) == 2, "reselecting an investigated location cannot spend resources or exploration actions")
	_check(CatalogScript.option_label_for(run, &"mushroom_secret_realm", 2).begins_with("已调查"), "the event UI marks visited locations")
	map_flow.choose_event_option(view, &"mushroom_secret_realm", 0)
	state = run.collectible_state.get("summer_mushroom_exploration", {})
	_check(state.get("actions_left", 0) == 1 and view.event_result.is_empty(), "the second investigation also leaves the exploration open")
	map_flow.choose_event_option(view, &"mushroom_secret_realm", 1)
	state = run.collectible_state.get("summer_mushroom_exploration", {})
	_check(state.get("actions_left", 0) == 0 and bool(state.get("completed", false)), "the third investigation completes the three-action exploration")
	_check(not view.event_result.is_empty() and view.event_result.get("log", []).size() >= 3, "the completed exploration shows its accumulated findings")
	_check(run.event_log.has("mushroom_secret_realm"), "the exploration decisions are persisted in the run event log")
	var failed_run = SpringRun.begin(8, false, &"summer")
	CatalogScript.ensure_mushroom_exploration(failed_run)
	var failed_view := MockEventView.new()
	failed_view.run = failed_run
	failed_view.save_success = false
	var coins_before: int = failed_run.coins
	map_flow.choose_event_option(failed_view, &"mushroom_secret_realm", 0)
	var restored_state: Dictionary = failed_view.run.collectible_state.get("summer_mushroom_exploration", {})
	_check(failed_view.run.coins == coins_before and int(restored_state.get("actions_left", 0)) == 3, "a failed save rolls back the exploration action and its resource changes")


func _test_unknown_nested_effect_rejects_the_whole_event_option() -> void:
	var run := SpringRun.begin(901, false, &"summer")
	var coins_before: int = run.coins
	var option := {
		"effects": [
			{"kind": CatalogScript.EFFECT_COINS, "amount": -30},
			{"kind": CatalogScript.EFFECT_RISK, "chance": 1.0, "effects": [
				{"kind": "unknown_effect_typo"},
			]},
		],
	}
	var result: Dictionary = CatalogScript.resolve_option(run, &"summer_night_market", 0, option)
	_check(not bool(result.get("ok", false)), "unknown nested event effects reject the entire branch")
	_check(run.coins == coins_before, "invalid nested effects cannot partially spend player currency")


func _test_event_draft_uses_live_resolution() -> void:
	var id := &"stranded_caravan"
	var draft: Dictionary = JSON.parse_string(JSON.stringify(CatalogScript.get_event(id)))
	_check(DraftValidation.describe_error(draft).is_empty(), "a JSON round trip yields a valid caravan draft")
	var official_run := _fresh_run()
	var draft_run := _fresh_run()
	var expected := CatalogScript.resolve(official_run, id, 2)
	var result := CatalogScript.resolve_option(draft_run, id, 2, draft.options[2])
	_check(result == expected and draft_run.coins == official_run.coins and draft_run.supplies == official_run.supplies,
		"a draft with the same ID, seed, and option uses the real resource and risk rules")
	draft.options[2].effects[0] = {"kind": CatalogScript.EFFECT_BATTLE, "encounter": "not_a_real_encounter"}
	_check(DraftValidation.describe_error(draft).contains("options[2].effects[0]"), "an unknown encounter reports the offending effect")


func _fresh_run(seed_value: int = 7) -> SpringRun:
	var run := SpringRun.begin(seed_value)
	run.add_coins(1000)
	run.add_supplies(20)
	run.dew_cap = 20
	run.hero_health = run.effective_max_health()
	return run


func _test_pool_shape() -> void:
	_check(CatalogScript.EVENTS.size() == 11, "the pool holds the ten document events plus the hidden hoard")
	for event_id in CatalogScript.EVENTS:
		var key := StringName(event_id)
		_check(not CatalogScript.title_of(key).is_empty(), "%s has a title" % event_id)
		_check(not CatalogScript.body_of(key).is_empty(), "%s has body text" % event_id)
		_check(CatalogScript.option_count(key) >= 2, "%s offers at least two options" % event_id)
		var risk: String = CatalogScript.risk_of(key)
		_check([CatalogScript.RISK_SAFE, CatalogScript.RISK_UNKNOWN, CatalogScript.RISK_DANGER, CatalogScript.RISK_HIGH].has(risk),
			"%s carries one of the four risk labels" % event_id)


func _test_every_option_resolves_when_affordable() -> void:
	for event_id in CatalogScript.EVENTS:
		var key := StringName(event_id)
		for index in range(CatalogScript.option_count(key)):
			var run := _fresh_run()
			# The collector's "trade one in" needs a collectible in hand; a rich
			# purse is not enough for that one, so hand it one first.
			if not run.collectibles.is_empty() or run.collectibles.size() == 0:
				run.grant_collectible(&"col_petal_purse")
			if not CatalogScript.can_afford(run, key, index):
				_check(false, "%s option %d should be affordable on a stocked run" % [event_id, index])
				continue
			var result: Dictionary = CatalogScript.resolve(run, key, index)
			_check(bool(result["ok"]), "%s option %d resolves" % [event_id, index])
			_check(not (result["log"] as Array).is_empty(), "%s option %d says what happened" % [event_id, index])
			_check(run.hero_health >= 1, "%s option %d never kills the hero" % [event_id, index])


func _test_unaffordable_option_touches_nothing() -> void:
	var run := _fresh_run()
	run.coins = 5
	var before := {"coins": run.coins, "supplies": run.supplies, "pages": run.memory_pages}
	_check(not CatalogScript.can_afford(run, &"unworshipped_shrine", 0), "an empty purse cannot buy the shrine offering")
	var result: Dictionary = CatalogScript.resolve(run, &"unworshipped_shrine", 0)
	_check(not bool(result["ok"]), "the shrine refuses the choice")
	_check(run.coins == before["coins"] and run.supplies == before["supplies"] and run.memory_pages == before["pages"],
		"a refused choice changes nothing")
	_check(CatalogScript.resolve(run, &"unworshipped_shrine", 99).is_empty() == false, "an out-of-range option still returns a result")
	_check(not bool(CatalogScript.resolve(run, &"unworshipped_shrine", 99)["ok"]), "an out-of-range option resolves to nothing")


func _test_logs_report_actual_changes() -> void:
	var run := _fresh_run()
	var rng := RandomNumberGenerator.new()
	var ctx := {}

	var log: Array = []
	run.supplies = 1
	CatalogScript._apply(run, {"kind": CatalogScript.EFFECT_SUPPLIES, "amount": -2}, rng, log, ctx)
	_check(run.supplies == 1 and str(log.back()) == "补给 0。", "an unaffordable supply loss is logged as the zero it actually took")

	log = []
	run.coins = 10
	CatalogScript._apply(run, {"kind": CatalogScript.EFFECT_COINS, "amount": -20}, rng, log, ctx)
	_check(run.coins == 0 and str(log.back()) == "花钿 -10。", "a coin loss is logged as the amount the purse actually lost")

	log = []
	run.hero_health = run.effective_max_health()
	CatalogScript._apply(run, {"kind": CatalogScript.EFFECT_HEALTH, "amount": 300}, rng, log, ctx)
	_check(str(log.back()) == "回复 0 点生命。", "a heal at the ceiling reports zero restored")

	log = []
	run.hero_health = 1
	CatalogScript._apply(run, {"kind": CatalogScript.EFFECT_HEALTH, "amount": -300}, rng, log, ctx)
	_check(run.hero_health == 1 and str(log.back()) == "失去 0 点生命。", "the map damage floor reports zero lost")

	var poor := _fresh_run()
	poor.supplies = 1
	_check(not CatalogScript.can_afford(poor, &"lost_traveler", 2), "the satchel needs two supplies")
	_check(not bool(CatalogScript.resolve(poor, &"lost_traveler", 2)["ok"]), "a broke traveller cannot lose the satchel")
	_check(poor.supplies == 1 and poor.collectibles.is_empty() and poor.items.is_empty(),
		"the refused satchel grants nothing")


## The collector's second option trades one of your own collectibles for two
## better ones. The bag is a stack, so the log has to name what left it - the
## player has no other way to learn which entry the trade took.
func _test_traded_collectible_is_named() -> void:
	var run := _fresh_run()
	_check(run.grant_collectible(&"col_petal_purse"), "the collector needs something to trade for")
	var owned: StringName = run.collectibles.back()
	var result: Dictionary = CatalogScript.resolve(run, &"mysterious_collector", 1)
	_check(bool(result.get("ok", false)), "trading a collectible resolves")
	var expected := "交出藏品「%s」。" % run.collectible_name(owned)
	var named := false
	for line in result.get("log", []):
		if str(line) == expected:
			named = true
	_check(named, "the trade log names the collectible it took")
	_check(not run.collectibles.has(owned), "the traded collectible left the bag")


func _test_named_effects_land_where_the_document_says() -> void:
	# 神龛: pay 20 coins, gain one page.
	var run := _fresh_run()
	var coins_before: int = run.coins
	var pages_before: int = run.memory_pages
	CatalogScript.resolve(run, &"unworshipped_shrine", 0)
	_check(run.coins == coins_before - 20, "the shrine offering costs 20 coins")
	_check(run.memory_pages == pages_before + 1, "the shrine offering grants a page")

	# 失落的旅人: asking for payment pays coins and nothing else.
	run = _fresh_run()
	coins_before = run.coins
	CatalogScript.resolve(run, &"lost_traveler", 1)
	_check(run.coins == coins_before + 25, "the traveller pays 25 for the errand")

	# 无人的营地: resting costs supplies and restores health.
	run = _fresh_run()
	run.hero_health = 1000
	var supplies_before: int = run.supplies
	CatalogScript.resolve(run, &"empty_camp", 0)
	_check(run.supplies == supplies_before - 2, "resting costs two supplies")
	_check(run.hero_health > 1000, "resting restores health")

	# 没有寄出的信: reading pays two pages, burning one.
	run = _fresh_run()
	pages_before = run.memory_pages
	CatalogScript.resolve(run, &"unsent_letter", 0)
	_check(run.memory_pages == pages_before + 2, "reading the letter grants two pages")
	run = _fresh_run()
	pages_before = run.memory_pages
	CatalogScript.resolve(run, &"unsent_letter", 2)
	_check(run.memory_pages == pages_before + 1, "burning the letter grants one page")


func _test_economic_events_price_the_next_shop() -> void:
	var run := _fresh_run()
	CatalogScript.resolve(run, &"old_contract", 0)
	_check(is_equal_approx(run.shop_price_multiplier, 0.80), "signing the old contract prices the next shop at 80%")
	run = _fresh_run()
	CatalogScript.resolve(run, &"old_contract", 2)
	_check(is_equal_approx(run.shop_price_multiplier, 1.20), "tearing it up raises the next shop to 120%")
	# The modifier multiplies rather than replaces.
	run = _fresh_run()
	CatalogScript.resolve(run, &"stranded_caravan", 0)
	CatalogScript.resolve(run, &"old_contract", 0)
	_check(is_equal_approx(run.shop_price_multiplier, 0.85 * 0.80), "two economic events compound")

	# Entering a shop spends the effect; leaving does not bring it back.
	var base_price: int = SpringShop.BASE_PRICE["gear"]
	run = _fresh_run()
	CatalogScript.resolve(run, &"old_contract", 0)
	var shop: SpringShop = run.enter_shop()
	_check(is_equal_approx(shop.price_multiplier, 0.80), "the shop opened with the event's price")
	var discounted: bool = false
	for entry in shop.stock:
		if str(entry["category"]) == "gear":
			discounted = int(entry["price"]) == int(round(float(base_price) * 0.80))
	_check(discounted, "gear on the shelf is priced at the discount")
	run.leave_shop()
	_check(is_equal_approx(run.shop_price_multiplier, 1.0), "leaving clears the pending modifier")


func _test_health_floor_is_one() -> void:
	# The rule lives on the run, so pin it there.
	var run := _fresh_run()
	run.hero_health = 100
	run.damage_hero(300)
	_check(run.hero_health == 1, "event damage stops at one point of health")

	# And the shrine's "take the offering" path must respect it on every seed.
	for seed_value in range(0, 24):
		var seeded := _fresh_run(seed_value)
		seeded.hero_health = 120
		CatalogScript.resolve(seeded, &"unworshipped_shrine", 2)
		if seeded.hero_health < 120:
			_check(seeded.hero_health == 1, "seed %d stops the shrine's curse at one point" % seed_value)
		_check(seeded.hero_health >= 1, "seed %d leaves the hero alive" % seed_value)


func _test_repeat_resolution_is_identical() -> void:
	# Risk rolls are seeded from (run seed, event, option), so replaying the same
	# choice on the same run must land the same way.
	var cases := [["sealed_chest", 1], ["empty_camp", 1], ["unworshipped_shrine", 2]]
	for pair in cases:
		var event_id: String = str(pair[0])
		var option_index: int = int(pair[1])
		var first := _fresh_run(11)
		var second := _fresh_run(11)
		var first_result: Dictionary = CatalogScript.resolve(first, StringName(event_id), option_index)
		var second_result: Dictionary = CatalogScript.resolve(second, StringName(event_id), option_index)
		_check(first_result["log"] == second_result["log"], "%s rolls identically on the same seed" % event_id)
		_check(first.hero_health == second.hero_health, "%s leaves the same health on the same seed" % event_id)
		_check(first.coins == second.coins, "%s leaves the same purse on the same seed" % event_id)


func _test_battles_are_real_encounters() -> void:
	var run := _fresh_run()
	var result: Dictionary = CatalogScript.resolve(run, &"forest_noise", 0)
	_check(String(result["battle"]) == "B007", "investigating the noise starts B007")
	_check(EncounterCatalogScript.has_encounter(StringName(str(result["battle"]))), "the ambush id is a real encounter")

	# Every battle an event can start - including one nested under a risk roll -
	# must exist in the encounter catalog, or the ambush opens an empty board.
	for event_id in CatalogScript.EVENTS:
		var battles: Array[String] = []
		_collect_battles(CatalogScript.EVENTS[event_id]["options"], battles)
		for battle_id in battles:
			_check(EncounterCatalogScript.has_encounter(StringName(battle_id)),
				"%s starts a real encounter (%s)" % [event_id, battle_id])


func _collect_battles(options: Array, out: Array[String]) -> void:
	for option in options:
		for effect in option.get("effects", []):
			_collect_battles_from_effect(effect, out)


func _collect_battles_from_effect(effect: Dictionary, out: Array[String]) -> void:
	if str(effect.get("kind", "")) == CatalogScript.EFFECT_BATTLE:
		out.append(str(effect.get("encounter", "")))
	for nested in effect.get("effects", []):
		_collect_battles_from_effect(nested, out)


func _test_collectibles_never_duplicate() -> void:
	var run := _fresh_run()
	var satchel: Dictionary = CatalogScript.resolve(run, &"lost_traveler", 2)
	_check(bool(satchel["ok"]), "the traveller's satchel resolves")
	_check(run.collectibles.size() == 1, "the satchel yields exactly one collectible")
	if not run.collectibles.is_empty():
		var owned: StringName = run.collectibles[0]
		_check(not run.grant_collectible(owned), "the same passive collectible cannot be granted twice")

	# 藏品池集齐之后就没有可给的了——道具拆出去之后，这里不再有"可重复获得"的
	# 东西兜底，所以抽到空是正确结果而不是缺陷。
	var exhausted := _fresh_run()
	for collectible_id in CollectibleCatalogScript.candidates_for("event"):
		exhausted.grant_collectible(StringName(collectible_id))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_check(exhausted.grant_random_collectible(rng) == &"", "an exhausted pool yields nothing rather than a duplicate")

	# Elite draws never contain the epic (§14).
	for candidate_id in CollectibleCatalogScript.candidates_for("elite"):
		_check(CollectibleCatalogScript.rarity_of(StringName(candidate_id)) != CollectibleCatalogScript.RARITY_EPIC,
			"elite rewards never include %s" % candidate_id)


func _test_reveal_is_reported() -> void:
	var revealed: bool = false
	# 石门之后 option 1 always reveals, whatever the roll says about the trap.
	var run := _fresh_run()
	var result: Dictionary = CatalogScript.resolve(run, &"beyond_stone_door", 1)
	revealed = bool(result.get("reveal_hidden", false))
	_check(revealed, "forcing the stone door always reveals the hidden place")
	_check(run.pending_hidden_reveal == false, "the event itself does not touch the map")


func _test_feast_of_hidden_hoard() -> void:
	var run := _fresh_run()
	var coins_before: int = run.coins
	var result: Dictionary = CatalogScript.resolve(run, &"hidden_hoard", 0)
	_check(bool(result["ok"]), "the hidden hoard opens")
	_check(run.coins >= coins_before + 40, "the hoard pays 40 coins plus any immediate coin collectible")
	# 遗物并入藏品之后，宝库给的是「一件普通藏品 + 一件永久强化藏品」。
	_check(run.collectibles.size() == 2, "the hoard yields one ordinary and one permanent-stat collectible",
		"got %d" % run.collectibles.size())
	var hoard_stats: int = run.stat_bonus("max_health") + run.stat_bonus("attack") + run.stat_bonus("defense") + run.stat_bonus("page_cap")
	_check(hoard_stats > 0, "the hidden hoard also grants one permanent stat collectible")
	if not run.collectibles.is_empty():
		var gained: StringName = run.collectibles[0]
		match String(gained):
			"col_dried_ration":
				_check(run.supplies >= 23, "passive supply collectibles apply when obtained")
			"col_memory_scrap":
				_check(run.memory_pages >= 2, "passive page collectibles apply when obtained")
			"col_spring_vial":
				_check(run.dew_total() >= 1, "passive dew collectibles apply when obtained")
			"col_old_map":
				_check(run.pending_hidden_reveal, "passive map collectibles apply when obtained")
			"col_petal_purse":
				_check(run.coins >= coins_before + 100, "passive coin collectibles apply when obtained")
	else:
		_check(run.collectibles.is_empty(), "an empty hoard hands out nothing")


## 满栏拾取是"还欠一个决定"，不是一个瞬时的界面状态。它必须活过存档——
## 「空营地·翻找物资」同时会给道具和 40% 触发战斗，如果待决只存在视图上，
## 这场战斗就会把它吞掉，玩家白丢一件。
func _test_a_full_bag_keeps_the_pending_pickup() -> void:
	var run := _fresh_run()
	_check(run.add_item(&"item_field_ration") and run.add_item(&"item_spring_draught")
		and run.add_item(&"item_medicinal_pouch"), "three items fill the bag")
	var result: Dictionary = CatalogScript.resolve(run, &"empty_camp", 1)
	_check(bool(result["ok"]), "the camp can still be searched with a full bag")
	_check(run.pending_item_pickup != &"", "a full bag leaves the new item pending")
	var reloaded := SpringRun.from_dict(run.to_dict())
	_check(reloaded != null, "the run reloads")
	if reloaded == null:
		return
	_check(reloaded.pending_item_pickup == run.pending_item_pickup,
		"the pending pickup survives a save, so a fight in between cannot swallow it")
	_check(reloaded.items.size() == 3, "the bag is still full after the round trip")
	_check(reloaded.replace_item(&"item_field_ration", reloaded.pending_item_pickup),
		"and the swap still works after the round trip")
	_check(reloaded.pending_item_pickup != &"", "the pending slot is cleared by the view, not by the swap")


## `add_item` 对"已带着同一件"和"栏位满"都返回 false，但只有后者该弹选择。
## 判错顺序会让玩家丢掉一件、换进一件自己本来就有的，把"不堆叠"破坏掉。
func _test_a_duplicate_item_never_asks_to_swap() -> void:
	# 满栏且其中三件已被携带；事件随机给的那件有六成概率是重复的。
	var run := _fresh_run()
	_check(run.add_item(&"item_field_ration") and run.add_item(&"item_spring_draught")
		and run.add_item(&"item_medicinal_pouch"), "three items fill the bag")
	var result: Dictionary = CatalogScript.resolve(run, &"empty_camp", 1)
	_check(bool(result["ok"]), "the camp resolves with a full bag")
	if run.pending_item_pickup != &"":
		_check(not run.items.has(run.pending_item_pickup),
			"a pending item is never one already carried: " + String(run.pending_item_pickup))
	# 换装本身也要挡住重复，否则界面之外还有一条制造重复的路。
	_check(not run.replace_item(&"item_field_ration", &"item_spring_draught"),
		"swapping in an item you already carry is refused")
	_check(run.items.count(&"item_spring_draught") == 1, "and it does not create a duplicate slot")


## 宝库的"随机永久强化"在池子见底时折算成花钿。这条兜底提示原本写的是「遗物」——
## 遗物系统早就并入藏品了，玩家不该在界面上再看到这个词。
func _test_the_hoard_fallback_speaks_of_collectibles() -> void:
	var run := _fresh_run()
	for raw_id in CollectibleCatalogScript.all_ids():
		run.grant_collectible(StringName(raw_id))
	var result: Dictionary = CatalogScript.resolve(run, &"hidden_hoard", 0)
	_check(bool(result["ok"]), "the hoard still opens with everything owned")
	var joined: String = " ".join(PackedStringArray(result.get("log", [])))
	_check(not joined.is_empty(), "the hoard still says something")
	_check(not joined.contains("遗物"), "the fallback no longer calls them relics: " + joined)


## 季节表（夏/秋/冬）以前没有任何断言，于是"表里写了一个不存在的战斗"、"事件
## 查不到所以选项点不动"这类错可以一直躺着。这里把三张表按同一套规则过一遍：
## 结构完整、`get_event` 查得到（否则界面画得出来但选不了）、战斗是真的、露是
## 已知的那几味。
func _test_seasonal_event_tables_are_sound() -> void:
	var tables := {
		"summer": CatalogScript.seasonal_events("summer"),
		"autumn": CatalogScript.seasonal_events("autumn"),
		"winter": CatalogScript.seasonal_events("winter"),
	}
	var dew_kinds: Array[String] = ["spring", "summer", "autumn", "winter"]
	_check(tables["summer"].size() == 12, "Summer has ten ordinary events and two special events", str(tables["summer"].size()))
	for season in tables:
		var table: Dictionary = tables[season]
		_check(table.size() >= 4, "%s has a pool of its own" % season, str(table.size()))
		for event_id in table:
			var key := StringName(str(event_id))
			_check(not CatalogScript.title_of(key).is_empty(), "%s has a title" % event_id)
			_check(not CatalogScript.body_of(key).is_empty(), "%s has body text" % event_id)
			if key == &"summer_exchange":
				_check(CatalogScript.option_count(key) == 0, "summer exchange uses its dedicated inventory interface")
			else:
				_check(CatalogScript.option_count(key) >= 2, "%s offers at least two options" % event_id)
			_check(not CatalogScript.get_event(key).is_empty(), "%s resolves through the catalogue" % event_id)
			var battles: Array[String] = []
			_collect_battles(table[event_id]["options"], battles)
			for battle_id in battles:
				_check(EncounterCatalogScript.has_encounter(StringName(battle_id)),
					"%s starts a real encounter (%s)" % [event_id, battle_id])
			for option in table[event_id]["options"]:
				for effect in option.get("effects", []):
					if str(effect.get("kind", "")) == CatalogScript.EFFECT_DEW:
						_check(dew_kinds.has(str(effect.get("dew_kind", ""))),
							"%s names a real dew kind" % event_id)
	# 夏之境的井是它那一味露的稳定来源：打一桶就该进 summer 那一桶。
	var run := _fresh_run()
	var before: int = int(run.dew.get("summer", 0))
	var result: Dictionary = CatalogScript.resolve(run, &"summer_well", 0)
	_check(bool(result.get("ok", false)), "the summer well resolves")
	_check(int(run.dew.get("summer", 0)) == before + 1, "the well hands over a drop of 夏辉")
	# 日志曾经写死"春露"，于是夏/秋/冬的事件都在说错话。
	_check("夏辉 +1" in str(result.get("log", [])), "the log names the kind it actually granted", str(result.get("log", [])))
	var autumn := _fresh_run()
	var autumn_result: Dictionary = CatalogScript.resolve(autumn, &"autumn_last_grain", 0)
	_check("秋实 +1" in str(autumn_result.get("log", [])), "autumn's log names 秋实", str(autumn_result.get("log", [])))


## 显式指定的永久强化藏品如果已经拥有，`grant_collectible` 会拒绝；日志不能还写
## "获得藏品"，否则玩家以为拿到了、实际什么都没有。按"已收集齐全"换花钿。
func _test_an_owned_stat_collectible_pays_coins_instead() -> void:
	var run := _fresh_run()
	_check(run.grant_collectible(&"relic_spring_charm"), "the fixture already owns the charm")
	var coins_before: int = run.coins
	var rng := RandomNumberGenerator.new()
	var log: Array = []
	CatalogScript._apply(run, {"kind": CatalogScript.EFFECT_STAT_COLLECTIBLE, "relic_id": "relic_spring_charm"}, rng, log, {})
	_check(run.collectibles.count(&"relic_spring_charm") == 1, "the owned collectible is not duplicated")
	_check(run.coins == coins_before + 40, "a duplicate pays the fallback instead of nothing")
	_check(not str(log).contains("获得藏品"), "the log does not claim a collectible arrived")



func _test_false_star_turns_one_hidden_hoard_collectible_into_three_choices() -> void:
	var run := _fresh_run()
	_check(run.grant_collectible(&"col_false_star"), "false star can be granted")
	var result: Dictionary = CatalogScript.resolve(run, &"hidden_hoard", 0)
	_check(bool(result.get("ok", false)), "hidden hoard still resolves while false star is owned")
	_check(bool(result.get("false_star_reward", false)), "false star marks the choice as used for this run")
	_check(run.reward_choices.size() == 3, "false star presents three distinct collectible choices")
	var choices: Array = run.reward_choices.duplicate()
	_check(choices.size() == 3 and choices[0] != choices[1] and choices[1] != choices[2] and choices[0] != choices[2],
		"false star never offers duplicate choices")
	var second: Dictionary = CatalogScript.resolve(run, &"hidden_hoard", 0)
	_check(not bool(second.get("false_star_reward", false)), "false star cannot trigger a second time in the same run")


## 数据里写错一个效果 kind 时，过去只在日志里留一句「未知效果，已跳过」，
## 同一选项里其它效果照常生效——玩家扣了钱却没拿到东西。现在整条选项在动手
## 之前就被拒绝，资源一分不动。
func _test_unknown_effect_refuses_the_whole_option() -> void:
	var run := SpringRun.begin(17)
	run.add_coins(100)
	var option := {
		"label": "坏掉的选项",
		"effects": [
			{"kind": CatalogScript.EFFECT_COINS, "amount": -30},
			{"kind": "collectible_typo"},
		],
	}
	var result := CatalogScript.resolve_option(run, &"test_event", 0, option)
	_check(not bool(result["ok"]), "an option carrying an unknown effect is refused")
	_check(run.coins == 100, "and it spends nothing")
	_check(str(result["log"][0]).contains("未消耗"), "the message tells the player nothing was spent")
	# 嵌套在风险事件里的拼写错误同样要拦。
	var nested := {
		"label": "坏掉的风险",
		"effects": [{"kind": CatalogScript.EFFECT_RISK, "chance": 1.0, "effects": [{"kind": "nope"}]}],
	}
	var nested_result := CatalogScript.resolve_option(run, &"test_event", 0, nested)
	_check(not bool(nested_result["ok"]), "an unknown nested risk effect is refused too")
	_check(run.coins == 100, "the nested refusal also spends nothing")
