extends RefCounted

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")

const SKIP_REWARD_COINS: int = 25
const SKIP_REWARD_PAGES: int = 1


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
		# 隐藏宝库和首领会先摆出待选奖励，再独立发放永久强化。
		if not CollectibleCatalogScript.is_stat(id) or run.collectibles.has(id) or run.reward_choices.has(id):
			continue
		candidates.append(id)
	if candidates.is_empty():
		return &""
	# all_ids() 已按字符串排序。保持字典序，避免按 StringName 内部顺序重新排列。
	var picked := StringName(candidates[rng.randi_range(0, candidates.size() - 1)])
	return picked if grant_collectible(run, picked) else &""


# --- 藏品：只有被动 ----------------------------------------------------------
## 一次性道具已经拆到 `spring_item_catalog.gd`（2026-11-29）。这里只处理
## 永久生效的被动藏品，所以不再有"这件要不要主动使用"的分支。

static func has_collectible(run, collectible_id: StringName) -> bool:
	return run.collectibles.has(collectible_id)


static func grant_collectible(run, collectible_id: StringName) -> bool:
	if collectible_id == &"" or not CollectibleCatalogScript.has_collectible(collectible_id):
		return false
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
	for candidate_id in CollectibleCatalogScript.candidates_for(source, run.region_id):
		var id := StringName(candidate_id)
		if not run.collectibles.has(id) and not run.reward_choices.has(id):
			candidates.append(candidate_id)
	if candidates.is_empty():
		return &""
	var picked := StringName(candidates[rng.randi_range(0, candidates.size() - 1)])
	return picked if grant_collectible(run, picked) else &""


## 奖励卡片的唯一结算入口。地图与战斗结算页都走这里：以前两条路径各写一份
## 伪 ID 分支，结算页对「灰烬车票」直接调 `grant_collectible`，两个 id 都不是
## 藏品，玩家点了什么也拿不到；地图路径则手写 +50 花钿 / +1 补给。
##
## 选择项按目录里的 effect 发资源，并把灰烬车票的下场战斗加成记在 run 上；
## 真实藏品走原来的授予 + 效果结算。
static func resolve_reward_choice(run, choice_id: StringName) -> Dictionary:
	if run.reward_choices.has(choice_id):
		run.collectible_state.erase(SpringChestGuard.PENDING)
	if CollectibleCatalogScript.is_choice(choice_id):
		var entry: Dictionary = CollectibleCatalogScript.choice_of(choice_id)
		var applied: Dictionary = apply_effect(run, entry.get("effect", {}), str(entry.get("message", "")))
		if not bool(applied.get("ok", false)):
			return {"ok": false, "message": "这个奖励暂时无法领取。"}
		var state: Dictionary = entry.get("state", {})
		for key in state:
			run.collectible_state[str(key)] = state[key]
		var region_key: String = str(entry.get("state_region_key", ""))
		if not region_key.is_empty():
			var offer_region: String = str(run.collectible_state.get("ashen_ticket_offer_region", String(run.region_id)))
			run.collectible_state.erase("ashen_ticket_offer_region")
			run.collectible_state[region_key] = offer_region
		return {"ok": true, "message": str(applied.get("message", ""))}
	var preview := CollectibleSynergyCatalog.reward_preview(run.collectibles, choice_id)
	if not grant_collectible(run, choice_id):
		return {"ok": false, "message": "这件藏品已不再可领取。"}
	var bonus := ""
	if preview.active:
		bonus = "%s  %s" % [preview.tag, preview.bonus]
	var note := collectible_acquisition_note(run, choice_id)
	var label := "获得藏品「%s」" % collectible_name(choice_id)
	return {
		"ok": true,
		"message": "%s  %s" % [label, note] if bonus.is_empty() else "%s  %s。%s" % [label, bonus, note],
		"synergy": bonus,
	}


static func can_skip_reward(run) -> bool:
	if run == null or run.reward_choices.is_empty():
		return false
	for cid in run.reward_choices:
		if CollectibleCatalogScript.is_choice(StringName(cid)):
			return false
	return true


static func skip_label(run) -> String:
	var pages := mini(SKIP_REWARD_PAGES, maxi(0, run.effective_page_cap() - run.memory_pages))
	var suffix := " + %d 残页" % pages if pages > 0 else "（残页已满）"
	return "跳过选择 · 换取 %d 花钿%s" % [SKIP_REWARD_COINS, suffix]


static func skip_reward_choice(run) -> Dictionary:
	if not can_skip_reward(run):
		return {"ok": false, "message": "当前奖励不可跳过。"}
	run.collectible_state.erase(SpringChestGuard.PENDING)
	run.reward_choices.clear()
	run.add_coins(SKIP_REWARD_COINS)
	var pages_before: int = run.memory_pages
	run.add_memory_pages(SKIP_REWARD_PAGES)
	var pages_gained: int = maxi(0, run.memory_pages - pages_before)
	var msg := "已放弃藏品选择，换取 %d 花钿" % SKIP_REWARD_COINS
	if pages_gained > 0:
		msg += "与 %d 页记忆残页。" % pages_gained
	else:
		msg += "（记忆残页已满）。"
	return {"ok": true, "coins": SKIP_REWARD_COINS, "pages": pages_gained, "message": msg}


## 领完一张卡后取下一手：首领三选一和灰烬车票二选一同场时，车票被
## `ashen_ticket_offer_pending` 挂起，等当前这一手选完再顶上。地图与结算页
## 都调用这里，两边各自写一份就会有一边忘了把候选放回来（结算页此前正是如此，
## 车票的二选一被无限期推迟）。没有挂起项时返回空数组，调用方不必先判断。
static func take_pending_choices(run) -> Array[StringName]:
	if not bool(run.collectible_state.get("ashen_ticket_offer_pending", false)):
		return []
	run.collectible_state.erase("ashen_ticket_offer_pending")
	return CollectibleCatalogScript.choice_ids()


static func consume_collectible(run) -> StringName:
	if run.collectibles.is_empty():
		return &""
	var collectible_id := StringName(run.collectibles.back())
	return collectible_id if remove_collectible(run, collectible_id) else &""


## Remove the player's chosen collectible, not an implicit last item. The same
## stat/capacity rollback is shared with legacy consume_collectible().
static func remove_collectible(run, collectible_id: StringName) -> bool:
	var index: int = run.collectibles.find(collectible_id)
	if index < 0:
		return false
	run.collectibles.remove_at(index)
	_forget_stat_bonus(run, collectible_id)
	return true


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
	# 残页上限也会随藏品失去而降低：交易掉归乡铃/拾花篮之后，手上超出的残页
	# 要跟着削回去，否则存档里会留下一个"高于上限"的数。
	var page_cap: int = run.effective_page_cap()
	if run.memory_pages > page_cap:
		run.memory_pages = page_cap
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


## One line for "you got this collectible". A passive resolves immediately, and
## one whose effect could not apply must say so rather than pretend it worked.
static func collectible_acquisition_note(run, collectible_id: StringName) -> String:
	var applied: Dictionary = apply_collectible_effect(run, collectible_id)
	if bool(applied.get("ok", false)):
		return str(applied.get("message", "效果已结算。"))
	var failure_message: String = str(applied.get("message", ""))
	return failure_message if not failure_message.is_empty() else "已收纳，但效果未能生效。"


static func apply_collectible_effect(run, collectible_id: StringName) -> Dictionary:
	return apply_effect(run, CollectibleCatalogScript.effect_of(collectible_id),
		CollectibleCatalogScript.desc_of(collectible_id))


# --- 道具：一次性，占道具栏 --------------------------------------------------

## 用掉一件道具。道具栏按 id 存，不堆叠，所以消耗就是把那一个元素移掉。
static func use_item(run, item_id: StringName) -> Dictionary:
	if not run.items.has(item_id):
		return {"ok": false, "message": "道具栏里没有这件道具。"}
	var result: Dictionary = apply_effect(run, ItemCatalogScript.effect_of(item_id),
		ItemCatalogScript.desc_of(item_id))
	if not bool(result.get("ok", false)):
		return result
	run.items.erase(item_id)
	result["message"] = "使用「%s」：%s" % [ItemCatalogScript.name_of(item_id), str(result.get("message", ""))]
	return result


# --- 共用的效果结算 ----------------------------------------------------------

## 藏品和道具的效果语言是同一套，所以结算也只有一处。加新效果时改这里，
## 两边同时生效——分成两份就会慢慢长歪（比如只有道具能回血）。
static func apply_effect(run, effect: Dictionary, fallback_message: String = "") -> Dictionary:
	var result := {"ok": false, "message": ""}
	if effect.is_empty():
		return result
	match str(effect.get("kind", "")):
		"coins":
			run.add_coins(int(effect.get("amount", 0)))
		"supplies":
			run.add_supplies(int(effect.get("amount", 0)))
			var bonus_coins: int = int(effect.get("bonus_coins", 0))
			if bonus_coins > 0:
				run.add_coins(bonus_coins)
		"pages":
			var before: int = run.memory_pages
			var requested := int(effect.get("amount", 0))
			run.add_memory_pages(requested)
			var gained: int = run.memory_pages - before
			if gained < requested:
				result["message"] = "残页已满，未增加残页。" if gained == 0 else "受容量限制，实际获得 %d 页记忆残页。" % gained
		"dew":
			var dew_kind: String = str(effect.get("dew_kind", "spring"))
			if not run.add_dew(dew_kind, int(effect.get("amount", 0))):
				result["message"] = "已收纳；四时花露容量不足，未获得额外花露。"
				return result
		"max_health":
			run.add_bonus_max_health(int(effect.get("amount", 0)))
		"mushroom_rage":
			# This is a battle-only passive. The bridge passes its ownership into
			# RunState; it does not modify expedition stats or healing efficiency.
			result["message"] = "本场战斗的移动与普通攻击会积累攻击力，但要付出生命代价。"
		"mushroom_war_spirit":
			result["message"] = "每次有效攻击行动积累 1 层战意，每层使本场战斗造成的伤害提高 3%，最多 10 层。"
		"stat":
			# 永久属性类（原八件遗物）是**派生**的：`SpringRun.stat_bonus()` 按需
			# 读目录求和，获得时不需要在这里做任何事。少了这个分支，每次捡到它们
			# 都会走到下面的 `_` 报「已收纳，但效果未能生效」——而加成其实已经生效。
			pass
		"heal":
			var healed: int = run.heal_hero(int(effect.get("amount", 0)))
			if healed <= 0:
				result["message"] = "生命已满，这次没有消耗。"
				return result
			result["message"] = "恢复 %d 点生命。" % healed
		"battle_rule":
			var rule_id: String = str(effect.get("rule", ""))
			if not CollectibleCatalogScript.has_collectible(StringName("col_" + rule_id)):
				return result
			if rule_id == "debt_note":
				run.add_coins(150)
				run.collectible_state["debt_note_remaining"] = 180
				run.collectible_state["debt_note_shops"] = 0
				result["message"] = "立即获得 150 花钿；之后最多影响 3 家商店，累计额外支出上限 180 花钿。"
			else:
				result["message"] = "机制已装备，将在符合条件时触发。"
		"reveal_hidden":
			var has_reveal_target: bool = not String(run.hidden_node_id).is_empty() and not run.hidden_revealed and not run.pending_hidden_reveal
			if has_reveal_target:
				var page_cost: int = maxi(0, int(effect.get("page_cost", 0)))
				if page_cost > 0 and not run.spend_memory_pages(page_cost):
					result["message"] = "记忆残页不足，无法揭示隐藏地点。"
					return result
				run.pending_hidden_reveal = true
			else:
				var fallback_coins: int = maxi(0, int(effect.get("fallback_coins", 0)))
				if fallback_coins <= 0:
					result["message"] = "当前没有可揭示的隐藏地点。"
					return result
				run.add_coins(fallback_coins)
				result["message"] = "没有可揭示的隐藏地点，改得 %d 花钿。" % fallback_coins
		_:
			return result
	result["ok"] = true
	if str(result.get("message", "")).is_empty():
		result["message"] = fallback_message
	return result


## Route-ledger reward: one payment per eligible layer, persisted on the run.
static func on_node_completed(run, node: SpringPlace) -> void:
	if node == null or not run.has_collectible(&"col_route_ledger"):
		return
	if node.kind not in [SpringPlace.Kind.EVENT, SpringPlace.Kind.HIDDEN, SpringPlace.Kind.REST]:
		return
	var ledger_key: String = "route_ledger_%s_layer_%d" % [String(run.region_id), node.layer]
	if bool(run.collectible_state.get(ledger_key, false)):
		return
	run.collectible_state[ledger_key] = true
	run.add_coins(35)
