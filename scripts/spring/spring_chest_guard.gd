class_name SpringChestGuard
extends RefCounted

## 一季一回。每组先抽一件，避免三张候选只是同一属性的不同数值。
const COMMON := [
	["col_blunt_training_ring", "col_broken_arrowhead", "col_cinder_glove", "col_sakura_seed"],
	["col_guard_thread", "col_stone_button", "col_oath_scrap", "col_faded_ribbon", "col_guardian_chalk"],
	["col_bamboo_token", "col_petal_purse", "col_dried_ration", "col_spring_coin_knot"],
]
const RARE := [
	["col_silent_spur", "col_hunters_lens", "relic_sakura_wand"],
	["col_last_petals", "col_moon_bandage", "col_rootbound_stone"],
	["col_stopped_watch", "col_pierced_coin", "col_route_ledger"],
]
const PENDING := "chest_guard_pending"
const FALLBACK_COINS := 30


static func _key(run) -> String:
	return "chest_guard_%s" % String(run.region_id)


static func available(run, place, kind: String) -> bool:
	return kind == "battle" and place != null and place.kind == SpringPlace.Kind.BATTLE \
		and not run.collectible_state.has(_key(run)) and run.reward_choices.is_empty()


static func category(id: StringName) -> String:
	for group in [RARE, COMMON]:
		for index in range(group.size()):
			if group[index].has(String(id)): return ["进攻", "守护", "节奏" if group == RARE else "补给"][index]
	return ""


static func hand(run, rare: bool, place_id: StringName) -> Array[StringName]:
	var choices: Array[StringName] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|%s" % [run.seed_value, _key(run), String(place_id)])
	var groups := RARE if rare else COMMON
	var pool := SpringCollectibleCatalog.candidates_for("elite" if rare else "normal", run.region_id)
	var spare: Array[StringName] = []
	for group in groups:
		var candidates: Array[StringName] = []
		for id in group:
			if pool.has(id) and not run.has_collectible(StringName(id)):
				candidates.append(StringName(id))
		if candidates.is_empty(): continue
		choices.append(candidates.pop_at(rng.randi_range(0, candidates.size() - 1)))
		spare.append_array(candidates)
	while choices.size() < groups.size() and not spare.is_empty():
		choices.append(spare.pop_at(rng.randi_range(0, spare.size() - 1)))
	_complete_one_synergy(run.collectibles, choices, spare, rng)
	return choices


## Retain a seeded hand if any card crosses a threshold. Otherwise replace
## at most one card in its own lane, using the already filtered leftovers.
static func _complete_one_synergy(owned: Array, choices: Array[StringName], spare: Array[StringName], rng: RandomNumberGenerator) -> void:
	if owned.is_empty() or spare.is_empty(): return
	for card in choices:
		if not CollectibleSynergyCatalog.upgrades_for(owned, card).is_empty(): return
	var options: Array[StringName] = []
	for card in spare:
		if not CollectibleSynergyCatalog.upgrades_for(owned, card).is_empty():
			options.append(card)
	if options.is_empty(): return
	var replacement := options[rng.randi_range(0, options.size() - 1)]
	for index in choices.size():
		if category(choices[index]) == category(replacement):
			choices[index] = replacement
			return


## Only new results carry a verified denominator. Older saves counted loose
## equipment among saved chests and cannot prove a successful defense.
static func offer(run, place, result: Dictionary) -> String:
	if str(result.get("result", "")) != "victory" or not available(run, place, str(result.get("kind", ""))):
		return ""
	var saved := int(result.get("chests_saved", 0))
	var total := int(result.get("chests_total", 0))
	if saved <= 0 or saved > total: return ""
	var rare: bool = saved == total and result.get("guarded_chest", false) == true
	var cards := hand(run, rare, place.id)
	run.collectible_state[_key(run)] = true
	if cards.is_empty():
		run.add_coins(FALLBACK_COINS)
		return "护宝成功，候选已集齐，改得 %d 花钿。" % FALLBACK_COINS
	run.reward_choices.assign(cards)
	run.collectible_state[PENDING] = "rare" if rare else "common"
	if rare: return "守在宝箱旁并保住全部宝箱，奖励升至稀有。"
	if saved == total: return "保住了全部宝箱，获得普通藏品。曾在宝箱正邻格结束回合或取胜，可升至稀有。"
	return "护宝成功，获得普通藏品。"
