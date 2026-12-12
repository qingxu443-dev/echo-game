class_name SpringShop
extends RefCounted

## 春日行商 (设计汇总 2026-11-26 §7): buy / sell / service.
##
## What the document fixes and this file therefore treats as rules:
##   - stock is rolled once and then locked; leaving and re-entering keeps the
##     same goods and the same remaining counts (§7.2);
##   - bought goods never come back, not even after a paid refresh (§7.2);
##   - refresh costs grow with the number of refreshes in this shop (§7.2);
##   - an economic event only touches the *next* shop, applied once on arrival
##     (§7.3 / §10.4);
##   - every trade is atomic: money and goods move together or not at all (§7.4).
##
## What the document leaves open, and what is therefore a draft in one table:
## the six-slot layout, the base prices, the refresh fees (the document's
## 15/25/40/60/85 are explicitly examples) and the sell rate.
##
## One deliberate departure: the document asks for a "季节商品" slot whose spring
## direction is recovery. Spring has exactly one healing item, so a dedicated slot
## would sit empty half the time; the slot is folded into the consumable/gear
## pools instead. Recorded in PROJECT_STATUS.md.

const LootCatalogScript = preload("res://scripts/battle/loot_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const DewScript = preload("res://scripts/spring/spring_run_dew.gd")

const SLOT_COUNT: int = 6
const SUPPLY_BUNDLE: int = 3

## The document's example ladder, not a confirmed price list.
## 刷新货架花的是**记忆残页**，不是花钿（用户 2026-11-29 定）。残页原本只能
## 捡不能花，这条给了它唯一且明确的出口；也让"再刷一次"变成资源决策，而不是
## 顺手点一下。
const REFRESH_PAGE_COSTS: Array[int] = [1, 1, 2, 3, 5]

const BASE_PRICE := {
	"supply": 18,
	"consumable": 40,
	"upgrade": 70,
	"gear": 90,
}

## 藏品按稀有度定价（用户 2026-11-29 定）。四档价差要够大，"买史诗"才是一次
## 真正的取舍，而不是"顺手再拿一件"。
const CATEGORY_COLLECTIBLE: String = "collectible"
const COLLECTIBLE_PRICE := {"普通": 60, "稀有": 110, "史诗": 190, "传说": 320}
## 本区域那一味四时花露。它是进终章的门槛，所以商店也得卖——休息处能拿，
## 但"拿露就治不了伤"，商店是第二条路（用户 2026-11-29 定）。
const CATEGORY_DEW: String = "dew"
const DEW_PRICE: int = 45

## Sell prices are computed independently of buy prices (§7.4) so there is no
## buy-low / sell-high loop.
const SELL_RATE := 0.5

const SERVICE_REST: String = "rest"
const SERVICE_REST_COST: int = 30
const SERVICE_REST_FRACTION: float = 0.25
const SERVICE_REFORGE: String = "reforge"
const SERVICE_REFORGE_COST: int = 45

## Slot plan: the guaranteed categories first, then two wildcard slots.
## 第五格固定卖一件藏品：商店是"把钱换成永久成长"的地方，不给藏品留位置
## 等于把这个功能藏起来。第六格仍是随机。
const SLOT_PLAN: Array[String] = ["supply", "consumable", "upgrade", "gear", "collectible", "random"]

var seed_value: int = 0
## Price multiplier handed down by economic events. 1.0 means "no event".
var price_multiplier: float = 1.0
var stock: Array[Dictionary] = []
## Item ids bought here. Kept so a refresh cannot re-offer them.
var sold_out: Array[String] = []
var purchases: Array[Dictionary] = []
var sales: Array[Dictionary] = []
var services_done: Array[String] = []
var refresh_count: int = 0
## The squad this shop was stocked for. Cross-character skill mods that nobody in
## the party can use are filtered out of the shelves (see `_pool_for`), and the
## roster travels with the save so a reloaded shop keeps the same shelves.
var roster: Array[String] = []
## 这家店的价为什么和标价不一样（事件写下的理由）。挂在店上而不是 run 上：
## `enter_shop()` 会在开店那一刻把 run 上的临时修正清掉，理由必须活得比它久，
## 否则玩家只会看到价格变了、不知道为什么。
var price_notes: Array[String] = []


## `p_run` 只用于筛掉已拥有的藏品（§6.1）。测试里可以不给，那样藏品格不筛重，
## 但真实流程由 `SpringRun.enter_shop()` 传入。
static func create(p_seed: int, p_multiplier: float = 1.0, p_roster: Array[String] = [], p_notes: Array[String] = [], p_run = null) -> SpringShop:
	var shop := SpringShop.new()
	shop.seed_value = p_seed
	shop.price_multiplier = p_multiplier
	shop.refresh_count = 0
	shop.roster = p_roster.duplicate()
	shop.price_notes = p_notes.duplicate()
	shop._roll_stock(p_run)
	return shop


static func from_dict(data: Dictionary) -> SpringShop:
	var shop := SpringShop.new()
	shop.seed_value = int(data.get("seed", 0))
	shop.price_multiplier = float(data.get("price_multiplier", 1.0))
	shop.refresh_count = int(data.get("refresh_count", 0))
	for cid in data.get("roster", []):
		shop.roster.append(str(cid))
	for note in data.get("price_notes", []):
		shop.price_notes.append(str(note))
	for entry in data.get("stock", []):
		shop.stock.append((entry as Dictionary).duplicate(true))
	for item_id in data.get("sold_out", []):
		shop.sold_out.append(str(item_id))
	for entry in data.get("purchases", []):
		shop.purchases.append((entry as Dictionary).duplicate(true))
	for entry in data.get("sales", []):
		shop.sales.append((entry as Dictionary).duplicate(true))
	for service in data.get("services_done", []):
		shop.services_done.append(str(service))
	return shop


func to_dict() -> Dictionary:
	return {
		"seed": seed_value,
		"price_multiplier": price_multiplier,
		"refresh_count": refresh_count,
		"roster": roster.duplicate(),
		"price_notes": price_notes.duplicate(),
		"stock": stock.duplicate(true),
		"sold_out": sold_out.duplicate(),
		"purchases": purchases.duplicate(true),
		"sales": sales.duplicate(true),
		"services_done": services_done.duplicate(),
	}


# --- stock -------------------------------------------------------------------

## Rolls the six slots. Guaranteed categories first; a category with no candidate
## falls back to the full pool, per §7.1.
func _roll_stock(run = null) -> void:
	stock.clear()
	var rng := RandomNumberGenerator.new()
	# Each refresh is a different roll but still reproducible from the save.
	rng.seed = hash("%d|%d" % [seed_value, refresh_count])
	# Anything already bought here is off the shelves for good (§7.2). Without
	# this, a refresh would top a partly-bought bundle back up to full.
	var used: Array[String] = sold_out.duplicate()
	for record in purchases:
		var bought_id: String = str(record.get("id", ""))
		if not bought_id.is_empty() and not used.has(bought_id):
			used.append(bought_id)

	for index in range(SLOT_COUNT):
		var category: String = SLOT_PLAN[index]
		if category == "random":
			category = _pick_category(rng)
		var entry := _make_entry(category, rng, used, run)
		if entry.is_empty():
			# The drawn category may be empty for this roster (a solo squad can
			# have no usable upgrade at all), so walk the others before leaving
			# the slot blank.
			for fallback in ["gear", "consumable", "upgrade", "supply"]:
				entry = _make_entry(fallback, rng, used, run)
				if not entry.is_empty():
					break
		if entry.is_empty():
			continue
		entry["slot"] = index
		stock.append(entry)
		used.append(str(entry["id"]))


func _pick_category(rng: RandomNumberGenerator) -> String:
	var categories: Array[String] = ["consumable", "upgrade", "gear", "supply", "dew"]
	return categories[rng.randi_range(0, categories.size() - 1)]


func _make_entry(category: String, rng: RandomNumberGenerator, used: Array[String], run = null) -> Dictionary:
	if category == CATEGORY_DEW:
		var dew_kind: String = RealmContent.dew_kind_of(run.region_id) if run != null else ""
		if dew_kind.is_empty() or used.has("dew_" + dew_kind):
			return {}
		return {
			"id": "dew_" + dew_kind,
			"category": CATEGORY_DEW,
			"name": RealmContent.dew_name_of(dew_kind),
			"desc": "四时花露之一，集齐四味才能进终章。",
			"price": maxi(1, int(round(float(DEW_PRICE) * price_multiplier))),
			# 卖两滴：刷新之后还能再上一滴，符合"商店可能会刷新"。
			"remaining": 2,
			"item": {},
		}
	if category == CATEGORY_COLLECTIBLE:
		# §6.1：已拥有的藏品不再出现在商店里。生成时筛一次，购买时再筛一次
		# （玩家可能在两次之间从别处拿到同一件）。
		var owned: Array = run.collectibles if run != null else []
		var candidates: Array[String] = []
		var region_id: StringName = run.region_id if run != null else RealmContent.SPRING
		for raw_id in CollectibleCatalogScript.candidates_for("shop", region_id):
			if owned.has(StringName(raw_id)) or used.has(raw_id):
				continue
			candidates.append(raw_id)
		if candidates.is_empty():
			return {}
		var picked_id: String = candidates[rng.randi_range(0, candidates.size() - 1)]
		var picked_key := StringName(picked_id)
		return {
			"id": picked_id,
			"category": CATEGORY_COLLECTIBLE,
			"name": CollectibleCatalogScript.name_of(picked_key),
			"desc": CollectibleCatalogScript.desc_of(picked_key),
			"price": _price_for_rarity(CollectibleCatalogScript.rarity_of(picked_key)),
			"remaining": 1,
			"item": {},
		}

	if category == "supply":
		# Bought-out supplies do not come back on a refresh (§7.2), so a shop that
		# has already sold both bundles simply has no supply slot.
		if used.has("supply_bundle"):
			return {}
		return {
			"id": "supply_bundle",
			"category": "supply",
			"name": "补给 ×%d" % SUPPLY_BUNDLE,
			"desc": "全队共享的补给，用于恢复、事件与交易。",
			"price": _price("supply"),
			"remaining": 2,
			"item": {},
		}

	var pool := _pool_for(category)
	if pool.is_empty():
		return {}
	var candidates: Array[Dictionary] = []
	for item in pool:
		if used.has(str(item["id"])):
			continue
		candidates.append(item)
	if candidates.is_empty():
		return {}
	var picked: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
	var kind: String = str(picked.get("kind", ""))
	var rarity: String = "consumable" if kind == "consumable" else ("upgrade" if kind == "skill_upgrade" else "gear")
	return {
		"id": str(picked["id"]),
		"category": rarity,
		"name": str(picked.get("name", "")),
		"desc": str(picked.get("desc", "")),
		"price": _price(rarity),
		"remaining": 1 if rarity != "consumable" else 2,
		"item": picked.duplicate(true),
	}


func _pool_for(category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item_id in _catalog_ids():
		var item: Dictionary = LootCatalogScript.get_item(item_id)
		if item.is_empty():
			continue
		if not roster.is_empty() and not LootCatalogScript.is_item_usable_by_roster(item, roster):
			continue
		var kind: String = str(item.get("kind", ""))
		match category:
			"consumable":
				if kind == LootCatalogScript.KIND_CONSUMABLE:
					result.append(item)
			"upgrade":
				if kind == LootCatalogScript.KIND_SKILL_UPGRADE:
					result.append(item)
			"gear":
				if kind == LootCatalogScript.KIND_WEAPON or kind == LootCatalogScript.KIND_ARMOR:
					result.append(item)
	return result


## The shop stocks whatever the loot roster holds, so a new .tres joins the
## shelves without a second list to remember. This used to be a hand-written
## copy of the ids and it went stale: `upg_deep_judgment` shipped as a drop but
## was never buyable, because nobody re-typed the list.
static func _catalog_ids() -> Array[StringName]:
	return LootCatalogScript.all_ids()


func _price_for_rarity(rarity: String) -> int:
	var base: int = int(COLLECTIBLE_PRICE.get(rarity, COLLECTIBLE_PRICE["普通"]))
	return maxi(1, int(round(float(base) * price_multiplier)))


func _price(category: String) -> int:
	var base: int = int(BASE_PRICE.get(category, 50))
	return maxi(1, int(round(float(base) * price_multiplier)))



## Final displayed price, including the Debt Note surcharge. The surcharge is
## clipped to the remaining run-wide 180-coin budget and is identical in UI and
## transaction validation.
func price_for_entry(entry: Dictionary, run) -> int:
	var base: int = int(entry.get("price", 0))
	return base + _debt_note_surcharge(base, run)


func service_price(run) -> int:
	return SERVICE_REST_COST + _debt_note_surcharge(SERVICE_REST_COST, run)


func service_price_for(service_id: String, run) -> int:
	var base: int = SERVICE_REFORGE_COST if service_id == SERVICE_REFORGE else SERVICE_REST_COST
	return base + _debt_note_surcharge(base, run)


func _debt_note_surcharge(base: int, run) -> int:
	if run == null or not bool(run.collectible_state.get("debt_note_active_shop", false)):
		return 0
	if not run.has_collectible(&"col_debt_note"):
		return 0
	var remaining: int = maxi(0, int(run.collectible_state.get("debt_note_remaining", 0)))
	if remaining <= 0:
		return 0
	return mini(remaining, maxi(0, ceili(float(base) * 0.15)))


func _commit_debt_note_surcharge(base: int, actual: int, run) -> void:
	var extra: int = maxi(0, actual - base)
	if extra <= 0:
		return
	run.collectible_state["debt_note_remaining"] = maxi(0, int(run.collectible_state.get("debt_note_remaining", 0)) - extra)

# --- buying ------------------------------------------------------------------

## 这件东西现在为什么交付不了；空字符串表示能交付。灰显和成交共用这一份判断：
## 露满了 / 这件藏品已经持有，都是"付了钱也拿不到"的情况。
func delivery_blocker(entry: Dictionary, run) -> String:
	var category: String = str(entry.get("category", ""))
	if category == CATEGORY_DEW:
		var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
		if int(run.dew.get(dew_kind, 0)) >= DewScript.PER_KIND_CAP:
			return "「%s」已经持有，四时花露每种只带一滴。" % RealmContent.dew_name_of(dew_kind)
		if run.dew_total() >= run.effective_dew_cap():
			return "四时花露已满，这一滴带不走。"
	if category == CATEGORY_COLLECTIBLE and run.collectibles.has(StringName(str(entry.get("id", "")))):
		return "「%s」已经在藏品栏里了。" % str(entry.get("name", ""))
	return ""


func can_buy(index: int, run) -> bool:
	if index < 0 or index >= stock.size():
		return false
	var entry: Dictionary = stock[index]
	if int(entry.get("remaining", 0)) <= 0:
		return false
	if not delivery_blocker(entry, run).is_empty():
		return false
	return run.coins >= price_for_entry(entry, run)


## Atomic: the coins leave and the goods arrive together, or nothing happens.
func buy(index: int, run) -> Dictionary:
	var result := {"ok": false, "message": ""}
	if index < 0 or index >= stock.size():
		result["message"] = "没有这件商品。"
		return result
	var entry: Dictionary = stock[index]
	if int(entry.get("remaining", 0)) <= 0:
		result["message"] = "这件已经卖光了。"
		return result
	# 点击命中只看 `remaining`（灰显不是闸门），所以这里必须自己再判一次"装不装得下"：
	# 否则玩家付了 45 花钿买一滴装不下的露，货没到，提示还写着"买下了"。
	var blocker: String = delivery_blocker(entry, run)
	if not blocker.is_empty():
		result["message"] = blocker
		return result
	var base_price: int = int(entry.get("price", 0))
	var price: int = price_for_entry(entry, run)
	if not run.spend_coins(price):
		result["message"] = "花钿不足：需要 %d，现有 %d。" % [price, run.coins]
		return result

	var had_memory_lens: bool = run.has_collectible(&"col_memory_lens")
	entry["remaining"] = int(entry["remaining"]) - 1
	stock[index] = entry
	if not _deliver(entry, run):
		# 兜底：交付失败就不该收钱。花钿与库存一起退回，不留一笔空交易。
		run.add_coins(price)
		entry["remaining"] = int(entry["remaining"]) + 1
		stock[index] = entry
		var why: String = delivery_blocker(entry, run)
		result["message"] = why if not why.is_empty() else "这件东西暂时拿不了，花钿已退回。"
		return result

	var acquire_note: String = ""
	if str(entry.get("category", "")) == CATEGORY_COLLECTIBLE:
		var acquired: String = run.collectible_acquisition_note(StringName(str(entry["id"])))
		if not acquired.is_empty():
			acquire_note = " " + acquired

	var record := {
		"id": str(entry["id"]),
		"name": str(entry["name"]),
		"price": price,
		"slot": int(entry.get("slot", index)),
	}
	purchases.append(record)
	_commit_debt_note_surcharge(base_price, price, run)
	if int(entry["remaining"]) <= 0 and not sold_out.has(str(entry["id"])):
		sold_out.append(str(entry["id"]))
	var collectible_refund_note: String = ""
	if str(entry.get("category", "")) == CATEGORY_COLLECTIBLE and had_memory_lens:
		if not bool(run.collectible_state.get("memory_lens_purchase_refund_used", false)):
			var refund: int = int(CollectibleCatalogScript.effect_of(&"col_memory_lens").get("purchase_refund_coins", 30))
			run.add_coins(refund)
			run.collectible_state["memory_lens_purchase_refund_used"] = true
			collectible_refund_note = " 记忆透镜返还 %d 花钿。" % refund
	result["ok"] = true
	result["message"] = "买下了「%s」。%s%s" % [str(entry["name"]), acquire_note, collectible_refund_note]
	return result


## 把货交到玩家手上；返回 false 表示交不了（露满、藏品已持有、目录里没有）。
func _deliver(entry: Dictionary, run) -> bool:
	var category: String = str(entry.get("category", ""))
	if category == CATEGORY_DEW:
		return run.add_dew(RealmContent.dew_kind_of(run.region_id), 1)
	if category == CATEGORY_COLLECTIBLE:
		return run.grant_collectible(StringName(str(entry.get("id", ""))))
	if category == "supply":
		run.add_supplies(SUPPLY_BUNDLE)
		return true
	var item: Dictionary = entry.get("item", {})
	if not item.is_empty():
		run.add_battle_item(item)
	return true


# --- selling -----------------------------------------------------------------

## What the player may sell: the gear and consumables sitting in the battle
## backpack. Relics, memory pages and collectibles are progress, and §7.4 says
## story-critical items are not for sale.
func sellable_index(run, index: int) -> bool:
	var bag: Array = run.battle_backpack()
	if index < 0 or index >= bag.size():
		return false
	var item: Dictionary = bag[index]
	var kind: String = str(item.get("kind", ""))
	return kind == LootCatalogScript.KIND_WEAPON \
		or kind == LootCatalogScript.KIND_ARMOR \
		or kind == LootCatalogScript.KIND_CONSUMABLE \
		or kind == LootCatalogScript.KIND_SKILL_UPGRADE


static func sell_price(item: Dictionary) -> int:
	var kind: String = str(item.get("kind", ""))
	var category: String = "gear"
	if kind == LootCatalogScript.KIND_CONSUMABLE:
		category = "consumable"
	elif kind == LootCatalogScript.KIND_SKILL_UPGRADE:
		category = "upgrade"
	var base: int = int(BASE_PRICE.get(category, 50))
	return maxi(1, int(round(float(base) * SELL_RATE)))


## Atomic, like buying. Sold items do not return to the shop's shelves (§7.4).
func sell(run, index: int) -> Dictionary:
	var result := {"ok": false, "message": ""}
	if not sellable_index(run, index):
		result["message"] = "这件不能出售。"
		return result
	var bag: Array = run.battle_backpack()
	var item: Dictionary = bag[index]
	var price: int = sell_price(item)
	if not run.remove_battle_item(index):
		result["message"] = "背包里没有这件东西。"
		return result
	run.add_coins(price)
	sales.append({"id": str(item.get("id", "")), "name": str(item.get("name", "")), "price": price})
	result["ok"] = true
	result["message"] = "卖掉「%s」，得到 %d 花钿。" % [str(item.get("name", "")), price]
	return result


# --- refresh -----------------------------------------------------------------

func refresh_cost() -> int:
	var index: int = mini(refresh_count, REFRESH_PAGE_COSTS.size() - 1)
	return REFRESH_PAGE_COSTS[index]


func can_refresh(run) -> bool:
	return run.memory_pages >= refresh_cost()


## Paid re-roll. Bought goods stay bought: `sold_out` is carried into the new roll.
func refresh(run) -> Dictionary:
	var result := {"ok": false, "message": ""}
	var cost: int = refresh_cost()
	if not run.spend_memory_pages(cost):
		result["message"] = "记忆残页不足：刷新需要 %d 页，现有 %d 页。" % [cost, run.memory_pages]
		return result
	refresh_count += 1
	_roll_stock(run)
	result["ok"] = true
	result["message"] = "花 %d 页记忆残页换了新货。" % cost
	return result


# --- services ----------------------------------------------------------------

func _reforge_pair(run) -> Dictionary:
	if run == null:
		return {}
	var owned: Array[StringName] = CollectibleCatalogScript.exchange_owned_candidates(run)
	if owned.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|reforge|%d" % [seed_value, run.collectibles.size()])
	var start_idx: int = rng.randi_range(0, owned.size() - 1)
	for step in range(owned.size()):
		var surrendered: StringName = owned[(start_idx + step) % owned.size()]
		var rarity: String = CollectibleCatalogScript.rarity_of(surrendered)
		var next_tier: String = CollectibleCatalogScript.exchange_next_rarity(rarity)
		var pool: Array[StringName] = CollectibleCatalogScript.exchange_reward_candidates(run, surrendered, next_tier) if not next_tier.is_empty() else []
		if pool.is_empty():
			pool = CollectibleCatalogScript.exchange_reward_candidates(run, surrendered, rarity)
		if not pool.is_empty():
			var replacement: StringName = pool[rng.randi_range(0, pool.size() - 1)]
			return {"old": surrendered, "new": replacement}
	return {}


func can_use_service(service_id: String, run) -> bool:
	if services_done.has(service_id):
		return false
	if service_id == SERVICE_REST:
		if not SpringVitality.any_wounded(run):
			return false
		return run.coins >= service_price_for(SERVICE_REST, run)
	if service_id == SERVICE_REFORGE:
		if run == null or _reforge_pair(run).is_empty():
			return false
		return run.coins >= service_price_for(SERVICE_REFORGE, run)
	return false


## One service per shop (§7.2 keeps "已完成服务" across visits). The rest is
## capped at max health, and the coin leaves only if there is health to restore.
func use_service(service_id: String, run) -> Dictionary:
	var result := {"ok": false, "message": ""}
	if service_id != SERVICE_REST and service_id != SERVICE_REFORGE:
		result["message"] = "没有这项服务。"
		return result
	if services_done.has(service_id):
		result["message"] = "这项服务已经用过了。"
		return result
	if service_id == SERVICE_REFORGE:
		var pair: Dictionary = _reforge_pair(run)
		if pair.is_empty():
			result["message"] = "当前没有可用于重铸的普通藏品。"
			return result
		var r_price: int = service_price_for(SERVICE_REFORGE, run)
		if not run.spend_coins(r_price):
			result["message"] = "花钿不足：重铸需要 %d。" % r_price
			return result
		var old_id: StringName = pair["old"]
		var new_id: StringName = pair["new"]
		if not run.remove_collectible(old_id) or not run.grant_collectible(new_id):
			run.add_coins(r_price)
			result["message"] = "藏品重铸暂时失败，花钿已退回。"
			return result
		services_done.append(SERVICE_REFORGE)
		_commit_debt_note_surcharge(SERVICE_REFORGE_COST, r_price, run)
		result["ok"] = true
		result["old_id"] = String(old_id)
		result["new_id"] = String(new_id)
		result["message"] = "以「%s」重铸出「%s」。" % [CollectibleCatalogScript.name_of(old_id), CollectibleCatalogScript.name_of(new_id)]
		return result
	if not SpringVitality.any_wounded(run):
		result["message"] = "生命已满，不需要疗养。"
		return result
	var base_price: int = SERVICE_REST_COST
	var price: int = service_price_for(SERVICE_REST, run)
	if not run.spend_coins(price):
		result["message"] = "花钿不足：疗养需要 %d。" % price
		return result
	var healed: int = run.heal_fraction(SERVICE_REST_FRACTION)
	services_done.append(service_id)
	_commit_debt_note_surcharge(base_price, price, run)
	result["ok"] = true
	result["message"] = "疗养完毕，回复 %d 点生命。" % healed
	return result


static func service_label(service_id: String, run = null) -> String:
	if service_id == SERVICE_REST:
		var price: int = SERVICE_REST_COST
		if run != null:
			price = SpringShop.new().service_price_for(SERVICE_REST, run)
		return "疗养（%d 花钿 · 回复 %d%% 生命）" % [price, int(SERVICE_REST_FRACTION * 100.0)]
	if service_id == SERVICE_REFORGE:
		var r_price: int = SERVICE_REFORGE_COST
		if run != null:
			r_price = SpringShop.new().service_price_for(SERVICE_REFORGE, run)
		return "藏品重铸（%d 花钿 · 以旧换新）" % r_price
	return service_id

