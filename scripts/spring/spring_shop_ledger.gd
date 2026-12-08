class_name SpringShopLedger
extends RefCounted

## 商店按地图节点存：同一局里两家店各有一份库存、售罄记录和一次性服务。
##
## 春之境第 2 层和第 6 层各强制一个 SHOP 节点。旧实现只保留一个 `shop` 对象，
## 于是第二家店沿用第一家的货架，库存、`sold_out`、`services_done` 全图共享，
## 第二家的「疗养」会显示已用过。这里用 `shops`（节点 id → SpringShop）分开。
##
## `spring_run.gd` 只转发 `enter_shop()` / `leave_shop()`，本文件承担实逻辑，避免
## 那个文件继续往 600 行上限上撞。价格修正只在**新建**商店时消费；离开时清空
## 待用修正是另一条语义，两者不能合并。

## 取当前节点上的商店；没有就在这个节点上开一家。同一节点反复进入返回同一个
## 对象，货架与售罄记录都留在上面（§7.2）。
static func enter(run) -> SpringShop:
	var key: StringName = run.current_node
	var scoped_key: String = "%s:%s" % [String(run.region_id), String(key)]
	if run.shops.has(key):
		run.shop = run.shops[key]
		run.collectible_state["debt_note_active_shop"] = _debt_note_active(run, scoped_key)
		return run.shop
	var created := SpringShop.create(
		run.seed_value + _node_salt(run),
		run.shop_price_multiplier,
		SpringVitality.active_roster(run),
		run.shop_price_notes,
		run)
	run.shops[key] = created
	run.shop = created
	# 价格修正只给这一家店定价，开完就消费掉；理由已经复制进商店本身。
	run.shop_price_multiplier = 1.0
	run.shop_price_notes.clear()
	run.collectible_state["debt_note_active_shop"] = false
	if run.has_collectible(&"col_debt_note") and int(run.collectible_state.get("debt_note_shops", 0)) < 3:
		run.collectible_state["debt_note_shops"] = int(run.collectible_state.get("debt_note_shops", 0)) + 1
		var keys: Array = run.collectible_state.get("debt_note_shop_keys", []).duplicate()
		if not keys.has(scoped_key):
			keys.append(scoped_key)
		run.collectible_state["debt_note_shop_keys"] = keys
		run.collectible_state["debt_note_active_shop"] = true
	return created


## 离开商店只丢掉还没用掉的价格修正，货架留在账本里等下次回来。
static func leave(run) -> void:
	run.shop_price_multiplier = 1.0
	run.shop_price_notes.clear()
	run.collectible_state["debt_note_active_shop"] = false


## 一个稳定的节点小整数，让同一节点在重开存档后仍摆出同一货架。
static func _node_salt(run) -> int:
	if run.current_node == &"" or run.map == null:
		return 0
	return run.map.layer_of(run.current_node) * 131 + run.map.node(run.current_node).slot * 17


static func _debt_note_active(run, scoped_key: String = "") -> bool:
	if not run.has_collectible(&"col_debt_note"):
		return false
	if run.collectible_state.has("debt_note_shop_keys"):
		var keys: Variant = run.collectible_state.get("debt_note_shop_keys", [])
		return keys is Array and keys.has(scoped_key)
	var shops_seen: int = int(run.collectible_state.get("debt_note_shops", 0))
	return shops_seen > 0 and shops_seen <= 3


# --- persistence -------------------------------------------------------------

## JSON 的键只能是字符串，所以这里把 StringName 节点 id 转成 String 再写盘。
static func image(run) -> Dictionary:
	var result := {}
	for key in run.shops:
		var shop = run.shops[key]
		if shop is SpringShop:
			result[String(key)] = shop.to_dict()
	return result


## 读回账本，并把 `run.shop` 指向当前节点上的那一家（可能没有）。
## 旧格式的单个 `shop` 字段在迁移里已经搬到 `shops`，这里只读新结构。
static func restore(run, data: Dictionary) -> void:
	run.shops.clear()
	for raw_key in data:
		var payload = data[raw_key]
		if not payload is Dictionary:
			continue
		var key := StringName(str(raw_key))
		# 图形版本跳过时，旧节点 id 在新图上不存在：留着它会让下一次存档
		# 校验失败（键不在图上），而它已经没有任何店可对应。
		if key != &"" and run.map != null and run.map.node(key) == null:
			push_warning("SpringRun: 商店节点 %s 已不在图上，丢弃该店" % String(key))
			continue
		run.shops[key] = SpringShop.from_dict(payload)
	run.shop = run.shops.get(StringName(String(run.current_node)))


## v8 及更早只存一个 `shop` 字段：把它挂到存档记录的 `current_node` 上。
## 没有节点可挂（入口处打开的商店）时丢弃并告警——挂到空 id 上读档后
## `enter_shop()` 永远找不到它，等于静默丢失。
static func migrate_legacy_shop(data: Dictionary) -> void:
	var legacy: Variant = data.get("shop", {})
	var has_legacy: bool = legacy is Dictionary and not (legacy as Dictionary).is_empty()
	var existing: Variant = data.get("shops", {})
	if existing is Dictionary and not (existing as Dictionary).is_empty():
		data.erase("shop")
		return
	data["shops"] = {}
	if not has_legacy:
		data.erase("shop")
		return
	var current: String = str(data.get("map", {}).get("current_node", ""))
	if current.is_empty():
		push_warning("SpringRun: v8 存档的商店没有节点可挂，已丢弃")
		data.erase("shop")
		return
	data["shops"] = {current: legacy}
	data.erase("shop")
