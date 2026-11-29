extends RefCounted

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")


## 容量底数 + 所有藏品提供的容量加成。原遗物归乡铃/拾花篮现在是普通藏品，
## 走同一条求和路径。
static func effective_dew_cap(run) -> int:
	return maxi(0, run.dew_cap + run.stat_bonus("dew_cap"))


## 随机一件尚未拥有的 stat 类藏品，**发完再返回 id**——和它取代的
## `grant_random_relic` 同语义。只挑不发的写法会让调用方以为东西已经到手，
## Boss 与隐藏宝库都踩过这个坑。
static func grant_random_stat(run, rng: RandomNumberGenerator) -> StringName:
	var candidates: Array[StringName] = []
	for raw_id in CollectibleCatalogScript.all_ids():
		var id := StringName(raw_id)
		if not CollectibleCatalogScript.is_stat(id):
			continue
		if CollectibleCatalogScript.is_consumable(id) or run.collectibles.has(id):
			continue
		candidates.append(id)
	if candidates.is_empty():
		return &""
	candidates.sort()
	var picked := StringName(candidates[rng.randi_range(0, candidates.size() - 1)])
	return picked if grant_collectible(run, picked) else &""


static func has_collectible(run, collectible_id: StringName) -> bool:
	if CollectibleCatalogScript.is_consumable(collectible_id):
		return int(run.collectible_consumables.get(String(collectible_id), 0)) > 0
	return run.collectibles.has(collectible_id)


static func grant_collectible(run, collectible_id: StringName) -> bool:
	if collectible_id == &"" or not CollectibleCatalogScript.has_collectible(collectible_id):
		return false
	if CollectibleCatalogScript.is_consumable(collectible_id):
		var key := String(collectible_id)
		run.collectible_consumables[key] = int(run.collectible_consumables.get(key, 0)) + 1
		return true
	if run.collectibles.has(collectible_id):
		return false
	run.collectibles.append(collectible_id)
	# 永久强化会抬高上限。不同步的话 `party_vitals` 里留着旧上限，而
	# `effective_maximum()` 已经算进新加成——读档时两者对不上，血量会被按旧比例
	# 重算（原 `add_relic` 就是在这里同步的）。
	if CollectibleCatalogScript.is_stat(collectible_id):
		run.sync_lead_vitals(false)
	return true


static func grant_random_collectible(run, rng: RandomNumberGenerator, source: String) -> StringName:
	var candidates: Array[String] = []
	for candidate_id in CollectibleCatalogScript.candidates_for(source):
		var id := StringName(candidate_id)
		if CollectibleCatalogScript.is_consumable(id) or not run.collectibles.has(id):
			candidates.append(candidate_id)
	if candidates.is_empty():
		return &""
	var picked := StringName(candidates[rng.randi_range(0, candidates.size() - 1)])
	return picked if grant_collectible(run, picked) else &""


static func consume_collectible(run) -> StringName:
	if not run.collectibles.is_empty():
		var given: StringName = run.collectibles.pop_back()
		_forget_stat_bonus(run, given)
		return given
	var active_ids: Array = run.collectible_consumables.keys()
	active_ids.sort()
	for item_id in active_ids:
		var count: int = int(run.collectible_consumables[item_id])
		if count <= 0:
			continue
		if count == 1:
			run.collectible_consumables.erase(item_id)
		else:
			run.collectible_consumables[item_id] = count - 1
		return StringName(item_id)
	return &""


## Losing a stat collectible has to undo what it granted. Two consequences the
## trade used to ignore:
##
## - `carry_max_health` is a *floor* in `SpringVitality.unscaled_maximum()` (the
##   battle layer may report a higher core than the map's formula, because equipped
##   gear counts there), so the lost max-health share is subtracted from it
##   explicitly. With gear present that leaves `formula + gear`, without it
##   `formula` - both correct, because the formula has already lost the bonus.
## - Dew capacity has no spending path at all, so a run whose dew now exceeds the
##   new cap would fail save validation forever. The excess is discarded here,
##   largest kind first, rather than leaving an unsaveable run behind.
static func _forget_stat_bonus(run, collectible_id: StringName) -> void:
	var dropped_health: int = CollectibleCatalogScript.stat_amount(collectible_id, "max_health")
	if dropped_health > 0:
		run.carry_max_health = maxi(0, run.carry_max_health - dropped_health)
		run.sync_lead_vitals()
	var cap: int = run.effective_dew_cap()
	while run.dew_total() > cap:
		var biggest: String = ""
		var most: int = 0
		for key in run.dew:
			var held: int = int(run.dew[key])
			if held > most:
				most = held
				biggest = str(key)
		if biggest == "":
			break
		run.dew[biggest] = most - 1


static func collectible_name(collectible_id: StringName) -> String:
	return CollectibleCatalogScript.name_of(collectible_id)


## One line for "you got this collectible". Actives wait in the bag; passives
## resolve now, and a passive whose effect could not apply must not borrow the
## active-use wording ("this one was not consumed").
static func collectible_acquisition_note(run, collectible_id: StringName) -> String:
	if CollectibleCatalogScript.is_consumable(collectible_id):
		return "已收纳，可在藏品栏中选择使用。"
	var applied: Dictionary = apply_collectible_effect(run, collectible_id)
	if bool(applied.get("ok", false)):
		return str(applied.get("message", "效果已结算。"))
	return "已收纳，但效果未能生效。"


static func apply_collectible_effect(run, collectible_id: StringName) -> Dictionary:
	if CollectibleCatalogScript.is_consumable(collectible_id):
		return {"ok": false, "message": "这件藏品需要主动使用。"}
	return _apply_collectible_effect_data(run, collectible_id)


static func use_collectible(run, collectible_id: StringName) -> Dictionary:
	var key := String(collectible_id)
	var count: int = int(run.collectible_consumables.get(key, 0))
	if count <= 0 or not CollectibleCatalogScript.is_consumable(collectible_id):
		return {"ok": false, "message": "没有可使用的这件藏品。"}
	var result := _apply_collectible_effect_data(run, collectible_id)
	if not bool(result.get("ok", false)):
		return result
	count -= 1
	if count <= 0:
		run.collectible_consumables.erase(key)
	else:
		run.collectible_consumables[key] = count
	result["message"] = "使用「%s」：%s" % [collectible_name(collectible_id), str(result.get("message", ""))]
	return result


static func _apply_collectible_effect_data(run, collectible_id: StringName) -> Dictionary:
	var effect: Dictionary = CollectibleCatalogScript.effect_of(collectible_id)
	var result := {"ok": false, "message": ""}
	if effect.is_empty():
		return result
	match str(effect.get("kind", "")):
		"coins":
			run.add_coins(int(effect.get("amount", 0)))
		"supplies":
			run.add_supplies(int(effect.get("amount", 0)))
		"pages":
			run.add_memory_pages(int(effect.get("amount", 0)))
		"dew":
			var dew_kind: String = str(effect.get("dew_kind", "spring"))
			if not run.add_dew(dew_kind, int(effect.get("amount", 0))):
				result["message"] = "四时花露容量不足，这件藏品没有消耗。"
				return result
		"max_health":
			run.add_bonus_max_health(int(effect.get("amount", 0)))
		"stat":
			# A stat collectible (the eight former relics) is permanent and
			# derived: `SpringRun.stat_bonus()` reads the catalogue on demand, so
			# acquiring one applies nothing here. Without this case the `_` branch
			# below reports "已收纳，但效果未能生效" for every relic pickup, even
			# though the bonus is already live.
			pass
		"heal":
			var healed: int = run.heal_hero(int(effect.get("amount", 0)))
			if healed <= 0:
				result["message"] = "生命已满，这件藏品没有消耗。"
				return result
			result["message"] = "恢复 %d 点生命。" % healed
		"reveal_hidden":
			run.pending_hidden_reveal = true
		_:
			return result
	result["ok"] = true
	if str(result.get("message", "")).is_empty():
		result["message"] = CollectibleCatalogScript.desc_of(collectible_id)
	return result
