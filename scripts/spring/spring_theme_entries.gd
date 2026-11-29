class_name SpringThemeEntries
extends RefCounted

## 图鉴列表的数据构建（藏品 / 遗物 / 敌人）。
##
## 从 spring_theme_view 抽出来的：那边只该负责画，不该同时维护"目录怎么变成
## 列表行"。抽出来也让这套映射可以脱离场景被测试。

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RelicCatalogScript = preload("res://scripts/spring/spring_relic_catalog.gd")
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
			"source": _collectible_source(str(data.get("pool", "any"))),
		})
	var relic_ids: Array = RelicCatalogScript.RELICS.keys()
	relic_ids.sort()
	for raw_id in relic_ids:
		var id := String(raw_id)
		var data: Dictionary = RelicCatalogScript.RELICS[id]
		# 遗物没有稀有度档位，`rarity` 这一格放的是分类。界面靠
		# SpringRarityStyle.is_known() 判断，未知就回退中性色、不画色点。
		entries.append({
			"id": id,
			"name": str(data.get("name", id)),
			"desc": str(data.get("desc", "")),
			"rarity": "遗物",
			"kind": "遗物",
			"source": "首领奖励与部分事件",
		})
	return entries


static func _collectible_source(pool: String) -> String:
	match pool:
		"boss": return "首领奖励池"
		"elite": return "精英奖励池"
		_: return "通用奖励候选池（实际来源由奖励配置决定）"


static func enemy_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	_append_enemy_group(entries, EnemyCatalogScript.SPRING_COMMON_DEFINITIONS, "普通")
	_append_enemy_group(entries, EnemyCatalogScript.SPRING_ELITE_DEFINITIONS, "精英")
	_append_enemy_group(entries, EnemyCatalogScript.SPRING_BOSS_DEFINITIONS, "首领")
	return entries


static func _append_enemy_group(target: Array[Dictionary], definitions: Array, group: String) -> void:
	for definition in definitions:
		target.append({"definition": definition, "group": group, "id": String(definition.archetype_id), "name": definition.display_name_zh})
