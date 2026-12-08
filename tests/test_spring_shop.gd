extends "res://tests/framework/test_case.gd"

## 春日行商 (设计汇总 2026-11-26 §7).
##
## Pinned: six guaranteed slots, stock locked after the first roll, bought goods
## never return (not even after a paid refresh), refresh fees climb, every trade is
## atomic, selling pays independently of buying, one service per shop, and the whole
## thing survives a save round-trip.

const LootCatalogScript = preload("res://scripts/battle/loot_catalog.gd")


const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")


func _run() -> void:
	_test_stock_shape()
	_test_stock_is_locked()
	_test_buy_is_atomic()
	_test_bought_goods_never_return()
	_test_refresh_costs_memory_pages()
	_test_sell_pays_and_removes()
	_test_sell_refuses_progress()
	_test_service_is_one_shot()
	_test_predicates_agree_with_settlement()
	_test_price_modifier_applies()
	_test_collectibles_are_sold_by_rarity()
	_test_save_round_trip()
	_test_deterministic_stock()
	_test_rows_clear_the_footer()
	_test_shelves_cover_the_whole_roster()
	_test_roster_filters_cross_character_upgrades()
	_test_rest_service_heals_wounded_reserve()
	_test_service_note_agrees_with_the_button()
	_test_full_dew_is_refused_instead_of_charged()
	_test_memory_lens_refunds_only_first_successful_collectible_purchase()
	_test_two_shop_nodes_have_independent_shelves()
	_test_service_is_per_shop()
	_test_price_modifier_prices_only_the_next_shop()


func _fresh_run(seed_value: int = 21) -> SpringRun:
	var run := SpringRun.begin(seed_value)
	run.add_coins(500)
	run.add_supplies(10)
	return run


func _test_stock_shape() -> void:
	var shop := SpringShop.create(1234)
	_check(shop.stock.size() == SpringShop.SLOT_COUNT, "the shop opens six slots")
	var seen: Dictionary = {}
	var has_supply: bool = false
	for entry in shop.stock:
		var entry_id: String = str(entry["id"])
		_check(not seen.has(entry_id), "slot %d holds a distinct item (%s)" % [int(entry["slot"]), entry_id])
		seen[entry_id] = true
		_check(int(entry["price"]) > 0, "%s carries a price" % entry_id)
		_check(int(entry["remaining"]) > 0, "%s starts with stock" % entry_id)
		if str(entry["category"]) == "supply":
			has_supply = true
	_check(has_supply, "the supply slot is always filled (§7.1)")

	# The guaranteed categories: one supply, one consumable, one upgrade, one gear.
	var categories: Dictionary = {}
	for entry in shop.stock:
		categories[str(entry["category"])] = int(categories.get(str(entry["category"]), 0)) + 1
	_check(int(categories.get("supply", 0)) == 1, "exactly one supply slot")
	_check(int(categories.get("consumable", 0)) >= 1, "at least one combat consumable")
	_check(int(categories.get("upgrade", 0)) >= 1, "at least one passive collectible")
	_check(int(categories.get("gear", 0)) >= 1, "at least one piece of gear")


func _test_stock_is_locked() -> void:
	# §7.2: leaving and coming back must show the same goods, not a fresh roll.
	var run := _fresh_run()
	var shop: SpringShop = run.enter_shop()
	var first_ids: Array[String] = []
	for entry in shop.stock:
		first_ids.append(str(entry["id"]))
	run.leave_shop()
	var again: SpringShop = run.enter_shop()
	var second_ids: Array[String] = []
	for entry in again.stock:
		second_ids.append(str(entry["id"]))
	_check(first_ids == second_ids, "re-entering keeps the same stock")
	_check(again == shop, "re-entering returns the same shop object")


func _test_buy_is_atomic() -> void:
	var run := _fresh_run()
	var shop: SpringShop = run.enter_shop()
	var entry: Dictionary = shop.stock[0]
	var price: int = int(entry["price"])
	var remaining: int = int(entry["remaining"])
	var coins_before: int = run.coins

	var result: Dictionary = shop.buy(0, run)
	_check(bool(result["ok"]), "the first purchase goes through")
	_check(run.coins == coins_before - price, "the purchase costs its price")
	_check(int(shop.stock[0]["remaining"]) == remaining - 1, "the shelf loses one unit")
	_check(shop.purchases.size() == 1, "the purchase is recorded")

	# Too poor: nothing moves.
	var poor := _fresh_run()
	poor.coins = 0
	var poor_shop: SpringShop = poor.enter_shop()
	var poor_stock: Array = poor_shop.stock.duplicate(true)
	var denied: Dictionary = poor_shop.buy(0, poor)
	_check(not bool(denied["ok"]), "an empty purse cannot buy")
	_check(poor.coins == 0, "a refused purchase charges nothing")
	_check(poor_shop.stock == poor_stock, "a refused purchase leaves the shelf untouched")
	_check(poor_shop.purchases.is_empty(), "a refused purchase is not recorded")


func _test_bought_goods_never_return() -> void:
	var run := _fresh_run()
	run.add_coins(5000)
	var shop: SpringShop = run.enter_shop()
	var bought_id: String = str(shop.stock[1]["id"])
	# Empty that slot.
	var guard: int = 0
	while int(shop.stock[1]["remaining"]) > 0 and guard < 8:
		shop.buy(1, run)
		guard += 1
	_check(shop.sold_out.has(bought_id), "a sold-out item is remembered")
	run.add_memory_pages(10)
	shop.refresh(run)
	var reappeared: bool = false
	for entry in shop.stock:
		if str(entry["id"]) == bought_id:
			reappeared = true
	_check(not reappeared, "a refresh never re-offers a bought item (§7.2)")

	# A partly-bought bundle must not be topped back up by a refresh, or buying one
	# supply and refreshing would refill the shelf for free.
	var partial := _fresh_run()
	partial.add_coins(5000)
	var partial_shop: SpringShop = partial.enter_shop()
	var bundle_index: int = -1
	for index in range(partial_shop.stock.size()):
		if str(partial_shop.stock[index]["category"]) == "supply":
			bundle_index = index
	_check(bundle_index >= 0, "a supply bundle is on the shelf")
	partial_shop.buy(bundle_index, partial)
	_check(int(partial_shop.stock[bundle_index]["remaining"]) == 1, "one bundle of two was bought")
	partial.add_memory_pages(10)
	partial_shop.refresh(partial)
	var bundle_back: bool = false
	var bundle_remaining: int = 0
	for entry in partial_shop.stock:
		if str(entry["category"]) == "supply":
			bundle_back = true
			bundle_remaining = int(entry["remaining"])
	_check(not bundle_back, "a refresh does not restock a partly-bought bundle")
	_check(bundle_remaining == 0, "no supply slot is re-created after a purchase")


## 刷新花的是记忆残页（2026-11-29 定），不是花钿——残页原本只能捡不能花。
func _test_refresh_costs_memory_pages() -> void:
	var run := _fresh_run()
	run.add_memory_pages(20)
	var shop: SpringShop = run.enter_shop()
	_check(shop.refresh_cost() == SpringShop.REFRESH_PAGE_COSTS[0], "the first refresh costs the first fee")
	var pages_before: int = run.memory_pages
	var coins_before: int = run.coins
	var result: Dictionary = shop.refresh(run)
	_check(bool(result["ok"]), "a paid refresh goes through")
	_check(run.memory_pages == pages_before - SpringShop.REFRESH_PAGE_COSTS[0], "the refresh charges pages")
	_check(run.coins == coins_before, "and leaves 花钿 alone")
	_check(shop.refresh_cost() == SpringShop.REFRESH_PAGE_COSTS[1], "the next refresh asks for its own fee")
	_check(shop.refresh_count == 1, "the refresh is counted")

	# 残页不够就整笔不动，连计数都不该加。
	var poor := _fresh_run()
	poor.memory_pages = 0
	var poor_shop: SpringShop = poor.enter_shop()
	_check(not bool(poor_shop.refresh(poor)["ok"]), "a refresh without pages is refused")
	_check(poor_shop.refresh_count == 0, "a refused refresh is not counted")
	_check(poor.memory_pages == 0, "a refused refresh charges nothing")


func _test_sell_pays_and_removes() -> void:
	var run := _fresh_run()
	var sword: Dictionary = LootCatalogScript.get_item(&"weapon_oath_greatsword")
	run.add_battle_item(sword)
	var shop: SpringShop = run.enter_shop()
	var coins_before: int = run.coins
	var expected: int = SpringShop.sell_price(sword)
	var stock_before: int = shop.stock.size()

	var result: Dictionary = shop.sell(run, 0)
	_check(bool(result["ok"]), "the sword sells")
	_check(run.coins == coins_before + expected, "selling pays the sell price")
	_check(run.battle_backpack().is_empty(), "the sold item leaves the backpack")
	_check(shop.stock.size() == stock_before, "selling does not restock the shelves (§7.4)")
	_check(shop.sales.size() == 1, "the sale is recorded")
	_check(not bool(shop.sell(run, 0)["ok"]), "selling an empty slot is refused")

	# Sell price is below buy price, so there is no arbitrage.
	var greatsword_price: int = int(SpringShop.BASE_PRICE["gear"])
	_check(expected < greatsword_price, "selling pays less than buying")


func _test_sell_refuses_progress() -> void:
	# §7.4: story items and progress are not for sale. A collectible never enters
	# the backpack, so an index that points at nothing must be refused.
	var run := _fresh_run()
	var shop: SpringShop = run.enter_shop()
	_check(not bool(shop.sell(run, 0)["ok"]), "an empty backpack has nothing to sell")
	_check(not bool(shop.sell(run, 99)["ok"]), "an out-of-range sale is refused")
	_check(run.coins == 500, "a refused sale changes nothing")


func _test_service_is_one_shot() -> void:
	var run := _fresh_run()
	run.hero_health = 1000
	var shop: SpringShop = run.enter_shop()
	var coins_before: int = run.coins
	var first: Dictionary = shop.use_service(SpringShop.SERVICE_REST, run)
	_check(bool(first["ok"]), "the rest service works")
	_check(run.coins == coins_before - SpringShop.SERVICE_REST_COST, "the service costs its price")
	_check(run.hero_health > 1000, "the service restores health")
	var second: Dictionary = shop.use_service(SpringShop.SERVICE_REST, run)
	_check(not bool(second["ok"]), "the same service cannot be bought twice")

	var full := _fresh_run()
	full.hero_health = full.effective_max_health()
	var full_shop: SpringShop = full.enter_shop()
	_check(not bool(full_shop.use_service(SpringShop.SERVICE_REST, full)["ok"]), "a full-health hero cannot rest")
	_check(full.coins == 500, "a refused service charges nothing")


## 界面用 can_buy / can_refresh / can_use_service 决定按钮亮不亮，结算用
## buy / refresh / use_service。两份判断一旦不一致，玩家看到的就是"按钮能点、
## 点下去报错"或者"明明有钱却灰着"。这组断言把预判钉在结算上：预判为假时
## 结算必须拒绝，预判为真时结算必须成功。
##
## 补这组的原因：三个 can_* 之前一条测试都没有，界面也各自重写了一份判断，
## 所以没人发现它们是死代码。
func _test_predicates_agree_with_settlement() -> void:
	var run := _fresh_run()
	var shop: SpringShop = run.enter_shop()

	_check(shop.can_buy(0, run), "an affordable slot is flagged buyable")
	_check(bool(shop.buy(0, run)["ok"]), "and buying it goes through")
	_check(not shop.can_buy(-1, run), "a negative index is never buyable")
	_check(not shop.can_buy(shop.stock.size(), run), "an out-of-range index is never buyable")
	_check(not bool(shop.buy(shop.stock.size(), run)["ok"]), "and settlement refuses it as well")

	run.add_memory_pages(10)
	_check(shop.can_refresh(run), "a run with pages may refresh")
	_check(bool(shop.refresh(run)["ok"]), "and the refresh goes through")

	# 穷：三个预判全假，三个结算全拒。
	run.coins = 0
	run.memory_pages = 0
	for index in range(shop.stock.size()):
		_check(not shop.can_buy(index, run), "slot %d is not buyable with no coins" % index)
	_check(not shop.can_refresh(run), "refresh is blocked with no pages")
	_check(not shop.can_use_service(SpringShop.SERVICE_REST, run), "rest is blocked with no coins")
	_check(not bool(shop.buy(0, run)["ok"]), "buying is refused with no coins")
	_check(not bool(shop.refresh(run)["ok"]), "refreshing is refused with no pages")
	_check(not bool(shop.use_service(SpringShop.SERVICE_REST, run)["ok"]), "resting is refused with no coins")

	# 满血：疗养预判为假，结算也拒绝。
	var full := _fresh_run()
	full.hero_health = full.effective_max_health()
	var full_shop: SpringShop = full.enter_shop()
	_check(not full_shop.can_use_service(SpringShop.SERVICE_REST, full), "a full-health hero is not offered rest")
	_check(not bool(full_shop.use_service(SpringShop.SERVICE_REST, full)["ok"]), "and settlement refuses it")

	# 已经用过：预判随之变假。
	var once := _fresh_run()
	once.hero_health = 1000
	var once_shop: SpringShop = once.enter_shop()
	_check(bool(once_shop.use_service(SpringShop.SERVICE_REST, once)["ok"]), "the first rest goes through")
	_check(not once_shop.can_use_service(SpringShop.SERVICE_REST, once), "the used service is no longer offered")

	# 未知服务 id：永远不提供。
	_check(not once_shop.can_use_service("not_a_service", once), "an unknown service id is never offered")


func _test_price_modifier_applies() -> void:
	var run := _fresh_run()
	run.apply_shop_price_modifier(0.5, "旧契仍然有效")
	var shop: SpringShop = run.enter_shop()
	_check(is_equal_approx(shop.price_multiplier, 0.5), "the modifier reaches the shop")
	# 理由要活到店里：`enter_shop()` 会清掉 run 上的临时修正，如果理由只挂在
	# run 上，玩家看到价变了却看不到原因。
	_check(shop.price_notes.has("旧契仍然有效"), "the reason travels with the shop")
	var reloaded := SpringRun.from_dict(run.to_dict())
	_check(reloaded != null and reloaded.shop != null, "the shop survives a save")
	if reloaded != null and reloaded.shop != null:
		_check(reloaded.shop.price_notes.has("旧契仍然有效"), "and the reason survives with it")
		_check(is_equal_approx(reloaded.shop.price_multiplier, 0.5), "the price survives too")
	for entry in shop.stock:
		var category: String = str(entry["category"])
		if SpringShop.BASE_PRICE.has(category):
			var expected: int = int(round(float(SpringShop.BASE_PRICE[category]) * 0.5))
			_check(int(entry["price"]) == expected, "%s is priced at half" % str(entry["id"]))


func _test_save_round_trip() -> void:
	var run := _fresh_run()
	run.add_coins(1000)
	run.add_memory_pages(10)
	var shop: SpringShop = run.enter_shop()
	shop.buy(0, run)
	shop.refresh(run)
	var saved_stock: Array = shop.stock.duplicate(true)
	var saved_purchases: int = shop.purchases.size()

	var data: Dictionary = run.to_dict()
	var restored: SpringRun = SpringRun.from_dict(data)
	_check(restored != null, "the run restores")
	if restored == null:
		return
	_check(restored.shop != null, "the shop restores with the run")
	_check(restored.shop.stock == saved_stock, "the stock and remaining counts survive the save")
	_check(restored.shop.purchases.size() == saved_purchases, "purchase records survive the save")
	_check(restored.shop.refresh_count == shop.refresh_count, "the refresh count survives the save")
	_check(restored.coins == run.coins, "the purse survives the save")

	# A restored shop still refuses to re-offer what was bought.
	var sold_ids: Array[String] = shop.sold_out.duplicate()
	restored.add_memory_pages(10)
	restored.shop.refresh(restored)
	for entry in restored.shop.stock:
		_check(not sold_ids.has(str(entry["id"])), "a restored shop does not re-offer %s" % str(entry["id"]))


func _test_deterministic_stock() -> void:
	# Two runs with the same seed and no purchases must open the same shelves.
	var first: SpringShop = SpringShop.create(777)
	var second: SpringShop = SpringShop.create(777)
	var first_ids: Array[String] = []
	var second_ids: Array[String] = []
	for entry in first.stock:
		first_ids.append(str(entry["id"]))
	for entry in second.stock:
		second_ids.append(str(entry["id"]))
	_check(first_ids == second_ids, "the same seed rolls the same stock")
	_check(first.price_multiplier == second.price_multiplier, "the same seed carries the same multiplier")


## A full shelf is six rows, and the panel draws them all on one page. The row
## pitch therefore has to leave room for the status line and the footer; at the
## old 62 + 8 pitch the sixth row was painted under the footer buttons and
## through the message, so the last item of every full shop was unreadable.
func _test_rows_clear_the_footer() -> void:
	var panel := SpringShopView.PANEL
	var footer: Array[Rect2] = [
		SpringShopView.REFRESH_BTN, SpringShopView.PAGE_PREV_BTN, SpringShopView.PAGE_NEXT_BTN,
	]
	for index in range(SpringShopView.ROWS_PER_PAGE):
		var row: Rect2 = SpringShopView.row_rect(index)
		var action: Rect2 = SpringShopView.row_action_rect(index)
		_check(row.encloses(action), "row %d encloses its action button" % index)
		for button in footer:
			_check(not action.intersects(button), "row %d's action button clears the footer" % index)
		_check(panel.encloses(row), "row %d stays inside the panel" % index)
		for button in footer:
			_check(not row.intersects(button), "row %d clears the footer button at %s" % [index, button])
		_check(row.end.y < SpringShopView.MESSAGE_Y, "row %d ends above the status line" % index)
	_check(SpringShopView.MESSAGE_Y < SpringShopView.REFRESH_BTN.position.y, "the status line sits above the footer")


## The shop used to keep a hand-written copy of the loot ids, and it went stale:
## `upg_deep_judgment` shipped as a chest drop but never appeared on a shelf.
## The shelves now ask the roster directly, so this guards the wiring rather
## than a list - but it still catches "the pool silently ignores a category".
func _test_shelves_cover_the_whole_roster() -> void:
	var ids: Array[StringName] = LootCatalogScript.all_ids()
	_check(ids.size() == LootCatalogScript.item_count(), "the roster reports one id per sheet")
	var reachable := {}
	# Roll enough shops that every category is drawn many times over.
	for seed_value in range(1, 25):
		var shop := SpringShop.create(seed_value)
		for entry in shop.stock:
			reachable[str(entry["id"])] = true
	var missing: Array[String] = []
	for item_id in ids:
		var item: Dictionary = LootCatalogScript.get_item(item_id)
		var kind := str(item.get("kind", ""))
		# Supplies come from a bundle id, not a sheet, so sheets must all appear.
		if kind == LootCatalog.KIND_WEAPON or kind == LootCatalog.KIND_ARMOR \
				or kind == LootCatalog.KIND_CONSUMABLE or kind == LootCatalog.KIND_SKILL_UPGRADE:
			if not reachable.has(str(item_id)):
				missing.append(str(item_id))
	_check(missing.is_empty(), "every sellable sheet can reach a shelf (missing: %s)" % str(missing))


## A shop stocked for a solo squad used to offer three Sevrin-only skill mods
## nobody could use, and could leave a slot empty when the drawn category ran dry.
func _test_roster_filters_cross_character_upgrades() -> void:
	for s in range(1, 12):
		var run := _fresh_run(s)
		run.party_character_ids = ["sakura"]
		var shop: SpringShop = run.enter_shop()
		_check(shop.stock.size() == SpringShop.SLOT_COUNT, "sakura-only shop still fills all six slots (seed=%d)" % s)
		for entry in shop.stock:
			var item: Dictionary = LootCatalogScript.get_item(StringName(str(entry["id"])))
			if not item.is_empty():
				_check(LootCatalogScript.is_item_usable_by_roster(item, ["sakura"]),
					"sakura-only shop never stocks unusable item %s" % str(entry["id"]))
	var state := RunState.new()
	state.reset()
	var rewards: Array[Dictionary] = state.roll_rewards(3, ["sakura"])
	for reward in rewards:
		_check(not RunState.SEVRIN_ONLY_MODS.has(reward["id"]),
			"sakura-only reward roll excludes Sevrin-only mod %s" % str(reward["id"]))


## The rest service used to look only at the lead, so a wounded reserve was
## refused while a retired one would have been "healed" to life.
func _test_rest_service_heals_wounded_reserve() -> void:
	var run := _fresh_run(9)
	run.hero_health = run.effective_max_health()
	run.party_vitals = {
		run.hero_character_id: {"health": run.hero_health, "max_health": run.effective_max_health()},
		"sevrin": {"health": 1000, "max_health": 3200},
		"dest_lee": {"health": 0, "max_health": 2200},
	}
	var shop: SpringShop = run.enter_shop()
	_check(shop.can_use_service(SpringShop.SERVICE_REST, run), "rest is offered when a living reserve is wounded")
	var res: Dictionary = shop.use_service(SpringShop.SERVICE_REST, run)
	_check(bool(res["ok"]), "rest succeeds for a wounded reserve")
	_check(int(run.party_vitals["sevrin"]["health"]) > 1000, "rest heals the wounded living reserve")
	_check(int(run.party_vitals["dest_lee"]["health"]) == 0, "rest never revives a retired reserve")


## 商店第五格固定卖一件藏品，价格随稀有度走；已拥有的不上架（§6.1）。
func _test_collectibles_are_sold_by_rarity() -> void:
	var run := _fresh_run()
	var shop: SpringShop = run.enter_shop()
	var offers: Array[Dictionary] = []
	for entry in shop.stock:
		if str(entry.get("category", "")) == SpringShop.CATEGORY_COLLECTIBLE:
			offers.append(entry)
	_check(offers.size() == 1, "a shop offers exactly one collectible", "got %d" % offers.size())
	if offers.is_empty():
		return
	var offer: Dictionary = offers[0]
	var offer_key := StringName(str(offer["id"]))
	var rarity: String = CollectibleCatalogScript.rarity_of(offer_key)
	_check(int(offer["price"]) == int(SpringShop.COLLECTIBLE_PRICE[rarity]),
		"the price follows the rarity", "%s -> %d" % [rarity, int(offer["price"])])
	_check(not run.collectibles.has(offer_key), "it is not something the run already owns")

	var index: int = shop.stock.find(offer)
	run.add_coins(int(offer["price"]))
	_check(bool(shop.buy(index, run)["ok"]), "the collectible can be bought")
	_check(run.collectibles.has(offer_key), "and it lands in the collection")
	_check(not shop.can_buy(index, run), "a sold collectible cannot be bought twice")

	# 藏品全收齐之后，那一格该由别的货补上，而不是留个空洞。
	var full := _fresh_run()
	for raw_id in CollectibleCatalogScript.all_ids():
		full.grant_collectible(StringName(raw_id))
	var full_shop: SpringShop = full.enter_shop()
	for entry in full_shop.stock:
		_check(str(entry.get("category", "")) != SpringShop.CATEGORY_COLLECTIBLE,
			"nothing left to sell once the collection is complete")
	_check(full_shop.stock.size() == SpringShop.SLOT_COUNT,
		"the slot is filled by something else instead of left empty", "got %d" % full_shop.stock.size())


## 露满了还点"买下"，旧代码会先扣 45 花钿、再在 `_deliver` 里静默丢掉那一滴，
## 提示还写着"买下了「春露」"。`can_buy()` 早就挡住了，但点击命中只判 `remaining`
## （灰显不是闸门），所以 `buy()` 必须自己再判一次，而且交付失败要退款。
func _test_full_dew_is_refused_instead_of_charged() -> void:
	var run := _fresh_run()
	var shop: SpringShop = run.enter_shop()
	shop.stock.insert(0, {
		"id": "dew_spring", "category": SpringShop.CATEGORY_DEW, "name": "春露",
		"desc": "", "price": 45, "remaining": 2, "slot": 0, "item": {},
	})
	# 已经持有本区域那一味：拒绝。四时花露每种只带一滴，多买没有意义。
	run.dew["spring"] = 1
	var coins_before: int = run.coins
	var denied: Dictionary = shop.buy(0, run)
	_check(not bool(denied["ok"]), "a dew you already hold is refused")
	_check(run.coins == coins_before, "a refused dew purchase charges nothing")
	_check(int(shop.stock[0]["remaining"]) == 2, "a refused dew purchase leaves the shelf untouched")
	_check(shop.purchases.is_empty(), "a refused dew purchase is not recorded")
	_check(str(denied["message"]).contains("已经持有"), "the player is told why")
	_check(not shop.can_buy(0, run), "the greyed-out row agrees with the refusal")

	# 没持有时买得动：钱照扣，露真的进桶。
	run.dew["spring"] = 0
	var price: int = int(shop.stock[0]["price"])
	coins_before = run.coins
	var bought: Dictionary = shop.buy(0, run)
	_check(bool(bought["ok"]), "a dew you do not hold is sold")
	_check(run.coins == coins_before - price, "the dew costs its price")
	_check(int(run.dew["spring"]) == 1, "the drop lands in the region's own kind")
	_check(int(shop.stock[0]["remaining"]) == 1, "the shelf loses one unit")


## 服务页那行说明必须和按钮状态说同一件事：只看主角那一格时，"主角满血、替补
## 带伤"会显示"生命已满"而按钮是可点的——玩家会以为点不了，或者点了以为白花钱。
func _test_service_note_agrees_with_the_button() -> void:
	var run := _fresh_run(9)
	run.hero_health = run.effective_max_health()
	run.party_vitals = {
		run.hero_character_id: {"health": run.hero_health, "max_health": run.effective_max_health()},
		"sevrin": {"health": 1000, "max_health": 3200},
	}
	var shop: SpringShop = run.enter_shop()
	_check(shop.can_use_service(SpringShop.SERVICE_REST, run), "a wounded reserve makes the service available")
	var note: String = SpringShopView.service_note(shop, run)
	_check(note != "全队生命已满。", "the note does not claim the party is at full health", note)
	_check(note.contains("生命"), "and it reports the lead's health instead", note)

	var healthy := _fresh_run(9)
	healthy.hero_health = healthy.effective_max_health()
	healthy.party_vitals = {
		healthy.hero_character_id: {"health": healthy.hero_health, "max_health": healthy.effective_max_health()},
		"sevrin": {"health": 3200, "max_health": 3200},
	}
	var healthy_shop: SpringShop = healthy.enter_shop()
	_check(not healthy_shop.can_use_service(SpringShop.SERVICE_REST, healthy), "a healthy party has no service")
	_check(SpringShopView.service_note(healthy_shop, healthy) == "全队生命已满。",
		"and the note says so")
	_check(bool(healthy_shop.use_service(SpringShop.SERVICE_REST, healthy).get("ok", true)) == false,
		"using it anyway is refused")


func _test_memory_lens_refunds_only_first_successful_collectible_purchase() -> void:
	var run := _fresh_run()
	run.add_coins(5000)
	_check(run.grant_collectible(&"col_memory_lens"), "memory lens can be granted")
	run.collectible_acquisition_note(&"col_memory_lens")
	_check(run.effective_page_cap() == SpringRun.PAGE_BASE_CAP + 1,
		"memory lens increases the memory page cap by exactly one")

	var shop := SpringShop.create(81231, 1.0, [], [], run)
	var collectible_slot: int = -1
	for index in range(shop.stock.size()):
		if str(shop.stock[index].get("category", "")) == SpringShop.CATEGORY_COLLECTIBLE:
			collectible_slot = index
			break
	_check(collectible_slot >= 0, "a collectible is stocked for the memory lens purchase test")
	if collectible_slot < 0:
		return
	var price: int = int(shop.stock[collectible_slot].get("price", 0))
	var first_grant: int = _immediate_coin_grant(StringName(str(shop.stock[collectible_slot].get("id", ""))), run)
	var coins_before: int = run.coins
	var first := shop.buy(collectible_slot, run)
	_check(bool(first.get("ok", false)), "first collectible purchase succeeds")
	_check(run.coins == coins_before - price + first_grant + 30, "memory lens refunds 30 coins after a successful collectible purchase")
	_check(bool(run.collectible_state.get("memory_lens_purchase_refund_used", false)),
		"memory lens records its one-time refund only after delivery succeeds")

	var loaded = SpringRun.from_dict(run.to_dict())
	_check(loaded != null, "memory lens refund state survives a save round trip")
	if loaded == null:
		return
	var second_shop := SpringShop.create(81232, 1.0, [], [], loaded)
	var second_slot: int = -1
	for index in range(second_shop.stock.size()):
		if str(second_shop.stock[index].get("category", "")) == SpringShop.CATEGORY_COLLECTIBLE:
			second_slot = index
			break
	_check(second_slot >= 0, "a later shop stocks another collectible")
	if second_slot < 0:
		return
	var second_price: int = int(second_shop.stock[second_slot].get("price", 0))
	var second_grant: int = _immediate_coin_grant(StringName(str(second_shop.stock[second_slot].get("id", ""))), loaded)
	var second_before: int = loaded.coins
	var second := second_shop.buy(second_slot, loaded)
	_check(bool(second.get("ok", false)), "later collectible purchase succeeds")
	_check(loaded.coins == second_before - second_price + second_grant,
		"memory lens cannot refund a second purchase, including after loading the run")


func _immediate_coin_grant(collectible_id: StringName, run: SpringRun) -> int:
	var effect: Dictionary = SpringCollectibleCatalog.effect_of(collectible_id)
	match str(effect.get("kind", "")):
		"coins":
			return int(effect.get("amount", 0))
		"supplies":
			return maxi(0, int(effect.get("bonus_coins", 0)))
		"battle_rule":
			return 150 if str(effect.get("rule", "")) == "debt_note" else 0
		"reveal_hidden":
			var has_target: bool = not String(run.hidden_node_id).is_empty() and not run.hidden_revealed and not run.pending_hidden_reveal
			return 0 if has_target else maxi(0, int(effect.get("fallback_coins", 0)))
	return 0


## 春之境第 2 层和第 6 层各有一个 SHOP。旧实现只保留一个 `shop` 对象，两家店
## 共用同一个货架；这一组把「按节点分开」钉住。
func _test_two_shop_nodes_have_independent_shelves() -> void:
	var run := _fresh_run(21)
	run.add_coins(5000)
	var places := _shop_places(run)
	_check(places.size() >= 2, "the map carries two shop nodes", "got %d" % places.size())
	if places.size() < 2:
		return
	run.current_node = places[0].id
	var first: SpringShop = run.enter_shop()
	run.leave_shop()
	run.current_node = places[1].id
	var second: SpringShop = run.enter_shop()
	_check(not is_same(first, second), "two shop nodes hold two different shop objects")
	_check(first.seed_value != second.seed_value, "each node folds its own id into the stock seed")
	var first_ids: Array[String] = _shelf_ids(first)
	var second_ids: Array[String] = _shelf_ids(second)
	_check(first_ids != second_ids, "two shop nodes do not stock the same shelf")

	var shared: String = ""
	for item_id in first_ids:
		if second_ids.has(item_id):
			shared = item_id
			break
	_check(not shared.is_empty(), "the fixture has an item both shelves carry")
	if shared.is_empty():
		return
	var first_index: int = _shelf_index(first, shared)
	var second_index: int = _shelf_index(second, shared)
	var guard: int = 0
	while int(first.stock[first_index]["remaining"]) > 0 and guard < 8:
		first.buy(first_index, run)
		guard += 1
	_check(first.sold_out.has(shared), "the first shop remembers selling the item out")
	_check(int(second.stock[second_index]["remaining"]) > 0,
		"the second shop still stocks what the first one sold out")


## 一次性服务属于某一家店，不是整局共享。第二家店的「疗养」必须还能用。
func _test_service_is_per_shop() -> void:
	var run := _fresh_run(21)
	var places := _shop_places(run)
	if places.size() < 2:
		_check(false, "the map carries two shop nodes for the service check")
		return
	run.hero_health = 1000
	run.current_node = places[0].id
	var first: SpringShop = run.enter_shop()
	_check(bool(first.use_service(SpringShop.SERVICE_REST, run)["ok"]), "the first shop's rest works")
	run.leave_shop()
	run.current_node = places[1].id
	var second: SpringShop = run.enter_shop()
	_check(not second.services_done.has(SpringShop.SERVICE_REST),
		"the second shop does not inherit the first one's used service")
	_check(second.can_use_service(SpringShop.SERVICE_REST, run),
		"the second shop's rest is still offered")
	_check(bool(second.use_service(SpringShop.SERVICE_REST, run)["ok"]),
		"and using it there goes through")


## 经济事件只给「下一家」商店定价：进入一家后修正被消费，离开后另一家回到原价。
func _test_price_modifier_prices_only_the_next_shop() -> void:
	var run := _fresh_run(21)
	var places := _shop_places(run)
	if places.size() < 2:
		_check(false, "the map carries two shop nodes for the price check")
		return
	run.current_node = places[0].id
	run.apply_shop_price_modifier(1.15, "下一家商店更贵")
	var first: SpringShop = run.enter_shop()
	_check(is_equal_approx(first.price_multiplier, 1.15), "the next shop opens with the event's price")
	_check(first.price_notes.has("下一家商店更贵"), "and keeps the reason on the shop")
	_check(is_equal_approx(run.shop_price_multiplier, 1.0), "entering consumes the pending modifier")
	var first_gear: Dictionary = _first_entry_of(first, "gear")
	if not first_gear.is_empty():
		var expected: int = int(round(float(SpringShop.BASE_PRICE["gear"]) * 1.15))
		_check(int(first_gear["price"]) == expected, "the first shop's gear carries the +15% price")

	run.leave_shop()
	run.current_node = places[1].id
	var second: SpringShop = run.enter_shop()
	_check(is_equal_approx(second.price_multiplier, 1.0), "the next shop is back at the base price")
	var second_gear: Dictionary = _first_entry_of(second, "gear")
	if not second_gear.is_empty():
		_check(int(second_gear["price"]) == int(SpringShop.BASE_PRICE["gear"]),
			"and its gear is priced at the base rate")


func _shop_places(run: SpringRun) -> Array:
	var places: Array = run.map.places_of(SpringPlace.Kind.SHOP)
	places.sort_custom(func(a, b): return a.layer < b.layer)
	return places


func _shelf_ids(shop: SpringShop) -> Array[String]:
	var ids: Array[String] = []
	for entry in shop.stock:
		ids.append(str(entry["id"]))
	return ids


func _shelf_index(shop: SpringShop, item_id: String) -> int:
	for index in range(shop.stock.size()):
		if str(shop.stock[index]["id"]) == item_id:
			return index
	return -1


func _first_entry_of(shop: SpringShop, category: String) -> Dictionary:
	for entry in shop.stock:
		if str(entry.get("category", "")) == category:
			return entry
	return {}
