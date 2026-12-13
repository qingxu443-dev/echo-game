extends "res://tests/framework/test_case.gd"

const CatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const SummerRuntimeScript = preload("res://scripts/battle/summer_collectible_battle_runtime.gd")
const AutumnRuntimeScript = preload("res://scripts/battle/autumn_collectible_battle_runtime.gd")
const WinterRuntimeScript = preload("res://scripts/battle/winter_collectible_battle_runtime.gd")
const FinaleRuntimeScript = preload("res://scripts/battle/finale_collectible_battle_runtime.gd")

const EXPECTED_TOTAL := 153
const EXPECTED_STANDARD := 149
const EXPECTED_SPECIAL := 4
const VALID_RARITIES := ["普通", "稀有", "史诗", "传说"]
const VALID_POOLS := ["any", "boss", "special"]
const VALID_TYPES := ["passive", "consumable"]


func _run() -> void:
	_test_catalog_counts_and_special_visibility()
	_test_every_entry_has_complete_display_metadata()
	_test_every_entry_has_a_well_formed_effect()
	_test_battle_rule_entries_declare_interaction_contracts()
	_test_pool_membership_is_consistent()
	_test_exchange_rarity_ladder()
	_test_exchange_candidates_respect_pool_and_ownership()
	_test_exchange_reward_roll_is_valid()
	_test_summer_entries_are_region_scoped_and_tiered()
	_test_all_summer_collectible_rules_have_runtime_handlers()
	_test_autumn_entries_are_region_scoped_and_tiered()
	_test_all_autumn_collectible_rules_have_runtime_handlers()
	_test_winter_and_finale_entries_and_runtime_handlers()


func _test_catalog_counts_and_special_visibility() -> void:
	var ids := CatalogScript.all_ids()
	var special_count := 0
	for raw_id in ids:
		var entry: Dictionary = CatalogScript.COLLECTIBLES.get(raw_id, {})
		if str(entry.get("pool", "any")) == "special":
			special_count += 1
	_check(ids.size() == EXPECTED_TOTAL,
		"the merged catalogue contains 136 registered entries", str(ids.size()))
	_check(special_count == EXPECTED_SPECIAL,
		"four Spring/Summer special entries are reserved for the special pool", str(special_count))
	_check(ids.size() - special_count == EXPECTED_STANDARD,
		"the standard catalogue exposes 132 non-special entries", str(ids.size() - special_count))
	_check(CatalogScript.has_collectible(&"col_mushroom_rage")
		and CatalogScript.has_collectible(&"col_mushroom_war_spirit")
		and CatalogScript.has_collectible(&"col_summer_mushroom_heart")
		and CatalogScript.has_collectible(&"col_summer_thousand_eye_fragment"),
		"both special mushroom collectibles remain registered")


func _test_every_entry_has_complete_display_metadata() -> void:
	for raw_id in CatalogScript.all_ids():
		var entry: Dictionary = CatalogScript.COLLECTIBLES.get(raw_id, {})
		_check(not str(entry.get("name", "")).strip_edges().is_empty(),
			"%s has a non-empty player-facing name" % raw_id)
		_check(not str(entry.get("desc", "")).strip_edges().is_empty(),
			"%s has a non-empty player-facing description" % raw_id)
		_check(VALID_RARITIES.has(str(entry.get("rarity", ""))),
			"%s uses a supported rarity" % raw_id, str(entry.get("rarity", "")))
		_check(VALID_POOLS.has(str(entry.get("pool", "any"))),
			"%s uses a supported drop pool" % raw_id, str(entry.get("pool", "any")))
		_check(VALID_TYPES.has(str(entry.get("type", "passive"))),
			"%s uses a supported collectible type" % raw_id, str(entry.get("type", "passive")))


func _test_every_entry_has_a_well_formed_effect() -> void:
	for raw_id in CatalogScript.all_ids():
		var entry: Dictionary = CatalogScript.COLLECTIBLES.get(raw_id, {})
		var effect: Variant = entry.get("effect", {})
		_check(effect is Dictionary and not str(effect.get("kind", "")).is_empty(),
			"%s has a structured effect with a kind" % raw_id)
		if not effect is Dictionary:
			continue
		if str(effect.get("kind", "")) == "stat":
			_check(not str(effect.get("stat", "")).is_empty(),
				"%s stat effects identify the affected stat" % raw_id)
		if str(effect.get("kind", "")) == "battle_rule":
			_check(not str(effect.get("rule", "")).is_empty(),
				"%s battle-rule effects identify their runtime rule" % raw_id)


func _test_battle_rule_entries_declare_interaction_contracts() -> void:
	for raw_id in CatalogScript.all_ids():
		var entry: Dictionary = CatalogScript.COLLECTIBLES.get(raw_id, {})
		var effect: Dictionary = entry.get("effect", {})
		if str(effect.get("kind", "")) != "battle_rule":
			continue
		var interaction: Variant = entry.get("interaction", {})
		_check(interaction is Dictionary,
			"%s declares an interaction contract" % raw_id)
		if not interaction is Dictionary:
			continue
		_check(interaction.get("triggers", []) is Array
			and not interaction.get("triggers", []).is_empty(),
			"%s declares at least one trigger" % raw_id)
		_check(interaction.get("emits", []) is Array
			and not interaction.get("emits", []).is_empty(),
			"%s declares its emitted event" % raw_id)
		_check(interaction.get("writes", []) is Array
			and not interaction.get("writes", []).is_empty(),
			"%s declares its state namespace" % raw_id)
		_check(int(interaction.get("max_triggers", 0)) > 0,
			"%s has a positive trigger limit" % raw_id)
		_check(["per_action", "per_turn", "per_battle", "per_layer", "per_run"].has(
			str(interaction.get("trigger_scope", ""))),
			"%s uses a supported trigger scope" % raw_id,
			str(interaction.get("trigger_scope", "")))
		_check(interaction.has("recursive"),
			"%s explicitly declares recursion policy")


func _test_pool_membership_is_consistent() -> void:
	var normal := CatalogScript.candidates_for("normal")
	var elite := CatalogScript.candidates_for("elite")
	var boss_epic := CatalogScript.candidates_for("boss_epic")
	var legendary := CatalogScript.candidates_for("legendary")
	for raw_id in normal:
		_check(CatalogScript.rarity_of(StringName(raw_id)) == CatalogScript.RARITY_COMMON,
			"%s in normal pool is common" % raw_id)
	for raw_id in elite:
		_check(not [CatalogScript.RARITY_EPIC, CatalogScript.RARITY_LEGENDARY].has(
			CatalogScript.rarity_of(StringName(raw_id))),
			"%s in elite pool is below epic" % raw_id)
	for raw_id in boss_epic:
		_check(CatalogScript.rarity_of(StringName(raw_id)) == CatalogScript.RARITY_EPIC,
			"%s in boss-epic pool is epic" % raw_id)
	for raw_id in legendary:
		_check(CatalogScript.rarity_of(StringName(raw_id)) == CatalogScript.RARITY_LEGENDARY,
			"%s in legendary pool is legendary" % raw_id)
	_check(not normal.has("col_mushroom_rage") and not normal.has("col_mushroom_war_spirit"),
		"special mushroom collectibles never leak into ordinary drops")


func _test_exchange_rarity_ladder() -> void:
	_check(CatalogScript.exchange_next_rarity(CatalogScript.RARITY_COMMON) == CatalogScript.RARITY_RARE,
		"common exchange advances to rare")
	_check(CatalogScript.exchange_next_rarity(CatalogScript.RARITY_RARE) == CatalogScript.RARITY_EPIC,
		"rare exchange advances to epic")
	_check(CatalogScript.exchange_next_rarity(CatalogScript.RARITY_EPIC) == CatalogScript.RARITY_LEGENDARY,
		"epic exchange advances to legendary")
	_check(CatalogScript.exchange_next_rarity(CatalogScript.RARITY_LEGENDARY).is_empty(),
		"legendary exchange has no higher tier")


func _test_exchange_candidates_respect_pool_and_ownership() -> void:
	var run := _ExchangeRun.new()
	run.region_id = &"spring"
	run.collectibles = [&"col_traveler_coin", &"col_mushroom_rage"]
	var owned := CatalogScript.exchange_owned_candidates(run)
	_check(owned == [&"col_traveler_coin"],
		"exchange offers owned standard passive collectibles but excludes special rewards", str(owned))
	var common_rewards := CatalogScript.exchange_reward_candidates(run, &"col_traveler_coin", CatalogScript.RARITY_COMMON)
	_check(not common_rewards.has(&"col_traveler_coin") and not common_rewards.has(&"col_mushroom_rage"),
		"exchange rewards exclude the surrendered item and special-pool items")
	var legendary_rewards := CatalogScript.exchange_reward_candidates(run, &"col_traveler_coin", CatalogScript.RARITY_LEGENDARY)
	_check(not legendary_rewards.has(&"col_eternal_spring"),
		"legendary exchange rewards exclude boss-only legendary collectibles")
	for raw_id in legendary_rewards:
		var entry: Dictionary = CatalogScript.COLLECTIBLES.get(String(raw_id), {})
		_check(not ["boss", "special"].has(str(entry.get("pool", "any"))),
			"%s is not a boss/special-only legendary exchange reward" % raw_id)



func _test_summer_entries_are_region_scoped_and_tiered() -> void:
	var summer_ids := []
	for id in CatalogScript.all_ids():
		if str(CatalogScript.COLLECTIBLES[id].get("region", "")) == "summer":
			summer_ids.append(id)
	_check(summer_ids.size() == 25, "the Summer catalogue registers exactly 25 dedicated entries", str(summer_ids.size()))
	var summer_rare := CatalogScript.candidates_for("elite", &"summer")
	var summer_epic := CatalogScript.candidates_for("boss_epic", &"summer")
	var summer_legendary := CatalogScript.candidates_for("legendary", &"summer")
	_check(summer_rare.filter(func(id): return str(id).begins_with("col_summer_")).size() == 12, "all 12 Summer rare collectibles enter the Summer elite pool")
	_check(summer_epic.filter(func(id): return str(id).begins_with("col_summer_")).size() == 8, "all 8 Summer epic collectibles enter the Summer boss epic pool")
	_check(summer_legendary.filter(func(id): return str(id).begins_with("col_summer_")).size() == 3, "all 3 Summer legendary collectibles enter the Summer legendary gate")
	_check(not CatalogScript.candidates_for("elite", &"spring").has("col_summer_sun_scythe"), "Summer collectibles never leak into Spring pools")
	_check(not CatalogScript.candidates_for("event", &"summer").has("col_summer_mushroom_heart") and not CatalogScript.candidates_for("event", &"summer").has("col_summer_thousand_eye_fragment"), "both Summer special collectibles stay out of event and exchange pools")
	_check(not CatalogScript.candidates_for("special", &"summer").has("col_summer_mushroom_heart") and not CatalogScript.candidates_for("special", &"summer").has("col_summer_thousand_eye_fragment"), "special rewards cannot leak into generic special drops")



func _test_all_summer_collectible_rules_have_runtime_handlers() -> void:
	var checked := 0
	for id in CatalogScript.all_ids():
		var entry: Dictionary = CatalogScript.COLLECTIBLES[id]
		if str(entry.get("region", "")) != "summer":
			continue
		var effect: Dictionary = entry.get("effect", {})
		var rule := str(effect.get("rule", ""))
		_check(effect.get("kind", "") == "battle_rule", "%s uses the battle runtime" % id)
		_check(SummerRuntimeScript.supports_rule(rule), "%s has an explicit Summer runtime handler (%s)" % [id, rule])
		checked += 1
	_check(checked == 25, "runtime coverage enumerates all 25 Summer collectibles", str(checked))


func _test_autumn_entries_are_region_scoped_and_tiered() -> void:
	var autumn_ids := []
	for id in CatalogScript.all_ids():
		if str(CatalogScript.COLLECTIBLES[id].get("region", "")) == "autumn":
			autumn_ids.append(id)
	_check(autumn_ids.size() == 9, "the Autumn catalogue registers exactly 9 dedicated entries", str(autumn_ids.size()))
	var autumn_rare := CatalogScript.candidates_for("elite", &"autumn")
	var autumn_epic := CatalogScript.candidates_for("boss_epic", &"autumn")
	var autumn_legendary := CatalogScript.candidates_for("legendary", &"autumn")
	_check(autumn_rare.filter(func(id): return str(id).begins_with("col_autumn_")).size() == 4, "all 4 Autumn rare collectibles enter the Autumn elite pool")
	_check(autumn_epic.filter(func(id): return str(id).begins_with("col_autumn_")).size() == 3, "all 3 Autumn epic collectibles enter the Autumn boss epic pool")
	_check(autumn_legendary.filter(func(id): return str(id).begins_with("col_autumn_")).size() == 2, "all 2 Autumn legendary collectibles enter the Autumn legendary gate")
	_check(not CatalogScript.candidates_for("elite", &"spring").has("col_autumn_frost_sickle"), "Autumn collectibles never leak into Spring pools")
	_check(not CatalogScript.candidates_for("elite", &"summer").has("col_autumn_frost_sickle"), "Autumn collectibles never leak into Summer pools")
	_check(not CatalogScript.candidates_for("boss_epic", &"autumn").has("col_summer_mantis_bone"), "Summer collectibles never leak into Autumn pools")


func _test_all_autumn_collectible_rules_have_runtime_handlers() -> void:
	var checked := 0
	for id in CatalogScript.all_ids():
		var entry: Dictionary = CatalogScript.COLLECTIBLES[id]
		if str(entry.get("region", "")) != "autumn":
			continue
		var effect: Dictionary = entry.get("effect", {})
		var rule := str(effect.get("rule", ""))
		_check(effect.get("kind", "") == "battle_rule", "%s uses the battle runtime" % id)
		_check(AutumnRuntimeScript.supports_rule(rule), "%s has an explicit Autumn runtime handler (%s)" % [id, rule])
		checked += 1
	_check(checked == 9, "runtime coverage enumerates all 9 Autumn collectibles", str(checked))


func _test_winter_and_finale_entries_and_runtime_handlers() -> void:
	var winter_checked := 0
	var finale_checked := 0
	for id in CatalogScript.all_ids():
		var entry: Dictionary = CatalogScript.COLLECTIBLES[id]
		var reg := str(entry.get("region", ""))
		if reg == "winter":
			var w_rule := str(entry.get("effect", {}).get("rule", ""))
			_check(WinterRuntimeScript.supports_rule(w_rule), "%s has an explicit Winter runtime handler (%s)" % [id, w_rule])
			winter_checked += 1
		elif reg == "finale":
			var f_rule := str(entry.get("effect", {}).get("rule", ""))
			_check(FinaleRuntimeScript.supports_rule(f_rule), "%s has an explicit Finale runtime handler (%s)" % [id, f_rule])
			finale_checked += 1
	_check(winter_checked == 9, "the Winter catalogue registers all 9 dedicated entries", str(winter_checked))
	_check(finale_checked == 4, "the Finale catalogue registers all 4 dedicated entries", str(finale_checked))
	_check(not CatalogScript.candidates_for("elite", &"spring").has("col_winter_ice_buckle"), "Winter collectibles never leak into Spring pools")
	_check(not CatalogScript.candidates_for("boss_epic", &"winter").has("col_finale_four_season_chalice"), "Finale collectibles never leak into Winter pools")


class _ExchangeRun:
	extends RefCounted
	var collectibles: Array[StringName] = []
	var region_id: StringName = &"spring"
	func has_collectible(id: StringName) -> bool:
		return collectibles.has(id)


func _test_exchange_reward_roll_is_valid() -> void:
	var run := _ExchangeRun.new()
	run.region_id = &"spring"
	run.collectibles = [&"col_traveler_coin"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204
	var reward := CatalogScript.roll_exchange_reward(run, &"col_traveler_coin", rng)
	_check(reward != &"" and reward != &"col_traveler_coin",
		"exchange returns a different unowned reward when a valid pool exists", String(reward))
	_check(not run.has_collectible(reward),
		"exchange reward remains unowned until the transaction is confirmed")
