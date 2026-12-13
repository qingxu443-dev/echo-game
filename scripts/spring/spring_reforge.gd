class_name SpringReforge
extends RefCounted

## Each service offers at most three distinct sacrifices. The first draw
## keeps the original shop RNG, and viewing the list never mutates the run.
const Catalog = preload("res://scripts/spring/spring_collectible_catalog.gd")
const Dew = preload("res://scripts/spring/spring_run_dew.gd")
const LIMIT := 3
var _inputs: Array = []
var _pairs: Array[Dictionary] = []


## Only the open service panel uses this cache. Never persist it or trust
## it for delivery. Collection and dew data are copied to detect in-place edits.
func preview(seed_value: int, run) -> Array[Dictionary]:
	if run == null: return []
	var inputs := [
		seed_value, run.region_id, run.collectibles, run.dew, run.dew_cap,
		run.memory_pages, run.hero_health, run.hero_character_id, run.hero_base_max_health,
		run.bonus_max_health, run.carry_max_health, run.party_vitals.get(run.hero_character_id, {}),
		run.hidden_node_id, run.hidden_revealed, run.pending_hidden_reveal,
	]
	if inputs != _inputs:
		_inputs = inputs.duplicate(true)
		_pairs = offers(seed_value, run)
		for pair in _pairs:
			pair.merge(impact(run.collectibles, pair))
	return _pairs.duplicate(true)


static func offers(seed_value: int, run) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if run == null: return result
	var owned: Array[StringName] = Catalog.exchange_owned_candidates(run)
	if owned.is_empty(): return result
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|reforge|%d" % [seed_value, run.collectibles.size()])
	var offered := {}
	var start := rng.randi_range(0, owned.size() - 1)
	for step in owned.size():
		var old := owned[(start + step) % owned.size()]
		var rarity := Catalog.rarity_of(old)
		for tier in [Catalog.exchange_next_rarity(rarity), rarity]:
			if tier.is_empty(): continue
			var pool := Catalog.exchange_reward_candidates(run, old, tier)
			if pool.is_empty(): continue
			var offset := rng.randi_range(0, pool.size() - 1)
			var pick: StringName = &""
			for i in pool.size():
				var candidate := pool[(offset + i) % pool.size()]
				if not deliverable(run, old, candidate): continue
				pick = candidate
				if not offered.has(candidate): break
			if pick != &"":
				offered[pick] = true
				result.append({"old": old, "new": pick})
				break
		if result.size() >= LIMIT: break
	_offer_upgrade(result, run, rng)
	return result


## Keep the original first trade. If none of the offers improves the build
## without losing a tier, try one same-rarity alternative on a later row.
static func _offer_upgrade(pairs: Array[Dictionary], run, rng: RandomNumberGenerator) -> void:
	if pairs.size() < 2: return
	var tiers := CollectibleSynergyCatalog.active_tiers(run.collectibles)
	var shown := {}
	for pair in pairs:
		shown[pair.new] = true
		if _improves(run.collectibles, tiers, pair.old, pair.new): return
	for index in range(pairs.size() - 1, 0, -1):
		var pair := pairs[index]
		var pool := Catalog.exchange_reward_candidates(run, pair.old, Catalog.rarity_of(pair.new))
		if pool.is_empty(): continue
		var offset := rng.randi_range(0, pool.size() - 1)
		for i in pool.size():
			var candidate := pool[(offset + i) % pool.size()]
			if shown.has(candidate) or not _improves(run.collectibles, tiers, pair.old, candidate): continue
			if deliverable(run, pair.old, candidate):
				pair.new = candidate
				return


static func _improves(owned: Array, tiers: Dictionary, old: StringName, candidate: StringName) -> bool:
	var after := owned.duplicate()
	after.erase(old)
	after.append(candidate)
	var updated := CollectibleSynergyCatalog.active_tiers(after)
	for family in tiers:
		if int(updated.get(family, 0)) < int(tiers[family]): return false
	return updated != tiers


## Capacity changes on surrender can destroy held resources. Avoid offering
## trades that would discard them or cannot deliver the promised pickup.
static func deliverable(run, old: StringName, candidate: StringName) -> bool:
	var page_cap: int = run.effective_page_cap() - Catalog.stat_amount(old, "page_cap") + Catalog.stat_amount(candidate, "page_cap")
	var dew_cap: int = run.effective_dew_cap() - Catalog.stat_amount(old, "dew_cap") + Catalog.stat_amount(candidate, "dew_cap")
	if run.memory_pages > page_cap or run.dew_total() > dew_cap: return false
	var effect := Catalog.effect_of(candidate)
	var amount := int(effect.get("amount", 0))
	match str(effect.get("kind", "")):
		"pages":
			return run.memory_pages + amount <= page_cap
		"dew":
			var kind := str(effect.get("dew_kind", "spring"))
			return run.dew.has(kind) and int(run.dew[kind]) + amount <= Dew.PER_KIND_CAP and run.dew_total() + amount <= dew_cap
		"reveal_hidden":
			if String(run.hidden_node_id).is_empty() or run.hidden_revealed or run.pending_hidden_reveal:
				return int(effect.get("fallback_coins", 0)) > 0
			return run.memory_pages >= int(effect.get("page_cost", 0))
		"heal":
			return run.hero_health > 0 and run.hero_health < run.effective_max_health() - Catalog.stat_amount(old, "max_health")
	return true


static func impact(owned: Array, pair: Dictionary) -> Dictionary:
	var after := owned.duplicate()
	after.erase(pair.old)
	after.append(pair.new)
	var before_tiers := CollectibleSynergyCatalog.active_tiers(owned)
	var after_tiers := CollectibleSynergyCatalog.active_tiers(after)
	var changes: Array[String] = []
	var upgrades := {}
	var lost := {}
	for family in CollectibleSynergyCatalog.FAMILIES:
		var before := int(before_tiers.get(family, 0))
		var now := int(after_tiers.get(family, 0))
		if now == before: continue
		var name := CollectibleSynergyCatalog.family_name(family).trim_prefix("连携·")
		changes.append("%s %d→%d" % [name, before, now])
		if now > before: upgrades[family] = now
		else: lost[family] = before
	var bonus: String = CollectibleSynergyCatalog.bonus_preview(upgrades).bonus
	if upgrades.is_empty() and not lost.is_empty():
		bonus = "失去「%s」" % CollectibleSynergyCatalog.bonus_preview(lost).bonus
	return {"change": "  ".join(changes), "bonus": bonus, "loss": not lost.is_empty()}


static func apply(shop, run, index: int, expected: Dictionary = {}) -> Dictionary:
	if shop.services_done.has(shop.SERVICE_REFORGE):
		return {"ok": false, "message": "本店重铸已完成。"}
	var pairs := offers(shop.seed_value, run)
	if index < 0 or index >= pairs.size():
		return {"ok": false, "message": "没有可交付的重铸方案，请检查藏品和剩余容量。"}
	var pair := pairs[index]
	if not expected.is_empty() and (expected.get("old") != pair.old or expected.get("new") != pair.new):
		return {"ok": false, "message": "重铸方案已变化，请重新选择。"}
	var price: int = shop.service_price_for(shop.SERVICE_REFORGE, run)
	if not run.spend_coins(price):
		return {"ok": false, "message": "花钿不足，重铸需要 %d。" % price}
	var report := impact(run.collectibles, pair)
	# Grant first so a capacity-for-capacity swap never clamps resources
	# during the intermediate step. Neither path awards pickup effects here.
	var granted: bool = run.grant_collectible(pair.new)
	if not granted or not run.remove_collectible(pair.old):
		if granted: run.remove_collectible(pair.new)
		run.add_coins(price)
		return {"ok": false, "message": "重铸失败，已退回花钿。"}
	shop.services_done.append(shop.SERVICE_REFORGE)
	shop._commit_debt_note_surcharge(shop.SERVICE_REFORGE_COST, price, run)
	var receipt: String = run.collectible_acquisition_note(pair.new)
	shop.last_reforge = {"old": pair.old, "new": pair.new, "price": price}
	shop.last_reforge.merge(report)
	var message := "以「%s」重铸出「%s」。" % [Catalog.name_of(pair.old), Catalog.name_of(pair.new)]
	if not report.change.is_empty(): message += " " + report.change + "  "
	return {"ok": true, "old_id": String(pair.old), "new_id": String(pair.new), "message": message + receipt}
