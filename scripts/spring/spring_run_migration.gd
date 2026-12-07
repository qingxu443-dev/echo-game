class_name SpringRunMigration
extends RefCounted

## 版本迁移表：键是「从这一版升上去」，值是把该版数据改写成下一版的函数。
## 加版本时只加一行；缺一行会让旧档加载失败并报出确切版本，而不是静默读错
## 字段——静默读错是最坏的一种：玩家看到的是血量翻倍或资源归零。
##
## **没有 5 → 6 这一行，是有意的。** v6 把 5×5 模板换成了每局生成的分层图，
## 旧档里只有「体力 + 格子坐标」，没有节点 id，任何换算都是编造——玩家可能
## 被扔进一场必败的战斗，或者站在一个不存在的层上。所以 v5 的春之境档一律
## 拒绝（`migrate_to_current` 返回 "no migration from version 5"），由
## `SpringRun.from_dict` 给出「地图已重做，请重新开始本局」。
##
## 6 → 7 是真正的迁移：v7 把「遗物」并入「藏品」，遗物 id 与藏品 id 一一对应，
## 所以这一步只是把 `resources.relics` 里的 id 搬进 `collectibles` 并去重，
## 玩家手里的东西一件不少。
##
## 7 → 8 把一次性道具从藏品里拆出来，并给出「最多三件、不堆叠」的道具栏。
## 旧档的 `collectible_consumables` 是"id → 堆叠数"的字典，这里展开成数组并
## 截断到三件——多出来的部分会丢，但旧规则本来就允许无限堆叠，新规则下它们
## 无处安放；宁可截断也不改上限。
##
## 8 → 9 把"一局一家店"改成"一节点一家店"：旧的单个 `shop` 挂到存档记录的
## `current_node` 上；没有节点可挂时丢弃并告警（见 spring_shop_ledger.gd）。
const MIGRATIONS := {
	1: "_migrate_v1_to_v2",
	2: "_migrate_v2_to_v3",
	3: "_migrate_v3_to_v4",
	4: "_migrate_v4_to_v5",
	6: "_migrate_v6_to_v7",
	7: "_migrate_v7_to_v8",
	8: "_migrate_v8_to_v9",
}


## 就地把 data 推到 current_version。返回空串表示成功，否则返回拒绝原因。
## 未来版本（比本程序新）一律拒绝：读得动不代表读得对。
static func migrate_to_current(data: Dictionary, current_version: int, defaults: Dictionary) -> String:
	var version: int = int(data.get("version", 1))
	if version > current_version:
		return "save is version %d, this build reads up to %d" % [version, current_version]
	while version < current_version:
		var step: String = str(MIGRATIONS.get(version, ""))
		if step.is_empty():
			return "no migration from version %d" % version
		# 传副本进去：迁移函数返回的是它自己那份时，下面的 clear() 会把
		# 返回值一起清空，v1 档就这样丢过全部字段。
		var migrated: Dictionary = Callable(SpringRunMigration, step).call(data.duplicate(true), defaults)
		data.clear()
		data.merge(migrated, true)
		version += 1
	data["version"] = current_version
	return ""


static func _migrate_v1_to_v2(data: Dictionary, _defaults: Dictionary) -> Dictionary:
	# v2 只是加了字段，每个默认值都等于 v1 的语义，所以这一步不改写任何东西。
	# 留一个空迁移是有意的：表必须覆盖每一个中间版本，否则 1 → 4 会找不到路。
	return data


static func _migrate_v2_to_v3(data: Dictionary, _defaults: Dictionary) -> Dictionary:
	# v3 把探索者从 瑟弗林（3600 血）换成 樱（1800）。v2 存档带着旧上限，
	# 留着会让樱以两倍血量开局——这是唯一一次「照读不误比丢弃更糟」。
	var result: Dictionary = data.duplicate(true)
	var hero: Dictionary = result.get("hero", {})
	hero.erase("carry_max_health")
	result["hero"] = hero
	return result


static func _migrate_v3_to_v4(data: Dictionary, defaults: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["party_character_ids"] = []
	var hero: Dictionary = result.get("hero", {})
	hero["character_id"] = str(defaults.get("hero_character_id", "sakura"))
	hero["base_max_health"] = int(defaults.get("base_max_health", 1800))
	hero["base_attack"] = int(defaults.get("base_attack", 520))
	hero["base_defense"] = int(defaults.get("base_defense", 180))
	hero["base_magic_resistance"] = int(defaults.get("base_magic_resistance", 111))
	result["hero"] = hero
	result["party_vitals"] = {}
	return result




static func _migrate_v4_to_v5(data: Dictionary, _defaults: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	var resources: Dictionary = result.get("resources", {})
	if not resources.has("collectible_consumables"):
		resources["collectible_consumables"] = {}
	result["resources"] = resources
	return result


## v6 把遗物存在 `resources.relics` 这个独立数组里；v7 取消了这个概念，遗物就是
## 藏品。id 不变，所以搬过去即可。`resources` 是 data 内部那个字典的引用，
## 直接 erase 就够，不需要重新赋值回去。
static func _migrate_v6_to_v7(data: Dictionary, _defaults: Dictionary) -> Dictionary:
	var resources: Dictionary = data.get("resources", {})
	var legacy: Array = resources.get("relics", [])
	var owned: Array = data.get("collectibles", [])
	for relic_id in legacy:
		var key := String(relic_id)
		if not owned.has(key):
			owned.append(key)
	data["collectibles"] = owned
	resources.erase("relics")
	return data


## v7 把一次性道具存成 `resources.collectible_consumables`（id → 堆叠数）。
## v8 拆出独立道具栏：数组、不堆叠、上限三件。
const V7_ITEM_ID_MAP := {
	"col_field_ration": "item_field_ration",
	"col_medicinal_pouch": "item_medicinal_pouch",
	"col_silk_bandage": "item_silk_bandage",
}
const ITEM_CAP: int = 3


static func _migrate_v7_to_v8(data: Dictionary, _defaults: Dictionary) -> Dictionary:
	var resources: Dictionary = data.get("resources", {})
	var legacy: Dictionary = resources.get("collectible_consumables", {})
	var carried: Array = []
	var legacy_ids: Array = legacy.keys()
	legacy_ids.sort()
	for raw_id in legacy_ids:
		var new_id: String = str(V7_ITEM_ID_MAP.get(String(raw_id), String(raw_id)))
		for _copy in range(maxi(0, int(legacy[raw_id]))):
			if carried.size() >= ITEM_CAP:
				break
			carried.append(new_id)
	# 道具和资源一起存在 resources 段里（与 image() 保持一致）。
	resources["items"] = carried
	resources.erase("collectible_consumables")
	return data


## v8 只有一个 `shop`；v9 按节点存 `shops`。挂到 `current_node` 上，读档后
## `enter_shop()` 才找得到它；没有当前节点时丢弃，不编一个空 id。
static func _migrate_v8_to_v9(data: Dictionary, _defaults: Dictionary) -> Dictionary:
	SpringShopLedger.migrate_legacy_shop(data)
	return data
