class_name SpringThemeEntries
extends RefCounted

## 图鉴列表的数据构建（藏品 / 遗物 / 敌人）。
##
## 从 spring_theme_view 抽出来的：那边只该负责画，不该同时维护"目录怎么变成
## 列表行"。抽出来也让这套映射可以脱离场景被测试。

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")


## 藏品与遗物共用一个列表：两者都是"这局带在身上的东西"，分开列反而要多点一次。
static func collectible_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var ids: Array = CollectibleCatalogScript.COLLECTIBLES.keys()
	ids.sort()
	for raw_id in ids:
		var id := String(raw_id)
		var data: Dictionary = CollectibleCatalogScript.COLLECTIBLES[id]
		entries.append({
			"id": id,
			"name": str(data.get("name", id)),
			"desc": str(data.get("desc", "")),
			"rarity": str(data.get("rarity", CollectibleCatalogScript.RARITY_COMMON)),
			"kind": "藏品",
			"source": _collectible_source(str(data.get("pool", "any")), str(data.get("region", ""))),
		})
	# 道具也收录：它们现在有稀有度、有图标、有自己的名字与效果说明，和藏品一样
	# 是"这局带在身上的东西"。不收录的话图鉴会缺一整类玩家实际会用到的东西。
	for raw_id in ItemCatalogScript.all_ids():
		var item_id := String(raw_id)
		var item: Dictionary = ItemCatalogScript.ITEMS[item_id]
		entries.append({
			"id": item_id,
			"name": str(item.get("name", item_id)),
			"desc": str(item.get("desc", "")),
			"rarity": str(item.get("rarity", "普通")),
			"kind": "道具",
			"source": "战斗结束与事件的随机掉落",
		})
	return entries


static func _collectible_source(pool: String, region: String = "") -> String:
	var prefix := ""
	if not region.is_empty():
		prefix = SpringRegionProgression.display_name_for(StringName(region)) + " · "
	match pool:
		"boss": return prefix + "首领奖励池"
		"elite": return prefix + "精英奖励池"
		_: return prefix + "通用奖励候选池（实际来源由奖励配置决定）"


static func enemy_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	_append_enemy_group(entries, EnemyCatalogScript.SPRING_COMMON_DEFINITIONS, "普通", "spring")
	_append_enemy_group(entries, EnemyCatalogScript.SPRING_ELITE_DEFINITIONS, "精英", "spring")
	_append_enemy_group(entries, EnemyCatalogScript.SPRING_BOSS_DEFINITIONS, "首领", "spring")
	_append_enemy_group(entries, EnemyCatalogScript.SUMMER_COMMON_DEFINITIONS, "普通", "summer")
	_append_enemy_group(entries, EnemyCatalogScript.SUMMER_ELITE_DEFINITIONS, "精英", "summer")
	_append_enemy_group(entries, EnemyCatalogScript.SUMMER_BOSS_DEFINITIONS, "首领", "summer")
	_append_enemy_group(entries, EnemyCatalogScript.AUTUMN_COMMON_DEFINITIONS, "普通", "autumn")
	_append_enemy_group(entries, EnemyCatalogScript.AUTUMN_ELITE_DEFINITIONS, "精英", "autumn")
	_append_enemy_group(entries, EnemyCatalogScript.AUTUMN_BOSS_DEFINITIONS, "首领", "autumn")
	_append_enemy_group(entries, EnemyCatalogScript.WINTER_COMMON_DEFINITIONS, "普通", "winter")
	_append_enemy_group(entries, EnemyCatalogScript.WINTER_ELITE_DEFINITIONS, "精英", "winter")
	_append_enemy_group(entries, EnemyCatalogScript.WINTER_BOSS_DEFINITIONS, "首领", "winter")
	_append_enemy_group(entries, EnemyCatalogScript.FINALE_COMMON_DEFINITIONS, "普通", "finale")
	_append_enemy_group(entries, EnemyCatalogScript.FINALE_ELITE_DEFINITIONS, "精英", "finale")
	_append_enemy_group(entries, EnemyCatalogScript.FINALE_BOSS_DEFINITIONS, "首领", "finale")
	return entries


static func _append_enemy_group(target: Array[Dictionary], definitions: Array, group: String, realm: String) -> void:
	for definition in definitions:
		target.append({
			"definition": definition,
			"group": group,
			"realm": realm,
			"id": String(definition.archetype_id),
			"name": definition.display_name_zh,
		})
