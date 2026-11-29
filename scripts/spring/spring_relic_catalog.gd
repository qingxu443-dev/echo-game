class_name SpringRelicCatalog
extends RefCounted

## Relics are unique passive run upgrades. Their effects are consumed by SpringRun
## and SpringBattleBridge so map resources and battle stats stay in sync.

## 设计汇总 §5.5 列了七种遗物来源，但没给数量。这里按"每局最多拿 2 件、池子
## 够撑十几局不重样"来铺：四条基础属性各两档，加上花露容量一条。数值只走
## 已接通的三项（max_health / attack / defense）与 dew_cap——加新属性要同时改
## SpringVitality 与战斗桥接，不是往这张表里加一行的事。
const RELICS := {
	"relic_spring_charm": {"name": "春痕护符", "desc": "最大生命 +300。", "max_health": 300},
	"relic_old_hairpin": {"name": "旧日发簪", "desc": "攻击 +80。", "attack": 80},
	"relic_fallen_petal_sachet": {"name": "落樱香囊", "desc": "防御 +60。", "defense": 60},
	"relic_homeward_bell": {"name": "归乡铃", "desc": "四时花露容量 +2。", "dew_cap": 2},
	"relic_vigil_lamp": {"name": "守夜灯", "desc": "最大生命 +180。", "max_health": 180},
	"relic_battle_wrist": {"name": "旧战护腕", "desc": "防御 +40。", "defense": 40},
	"relic_sakura_wand": {"name": "樱枝短杖", "desc": "攻击 +50。", "attack": 50},
	"relic_gathering_basket": {"name": "拾花篮", "desc": "四时花露容量 +1。", "dew_cap": 1},
}

static func all_ids() -> Array[String]:
	var result: Array[String] = []
	for key in RELICS.keys():
		result.append(String(key))
	result.sort()
	return result

static func has_relic(relic_id: StringName) -> bool:
	return RELICS.has(String(relic_id))

static func name_of(relic_id: StringName) -> String:
	return str(RELICS.get(String(relic_id), {}).get("name", String(relic_id)))

static func desc_of(relic_id: StringName) -> String:
	return str(RELICS.get(String(relic_id), {}).get("desc", ""))

static func total_bonus(relic_ids: Array, field: String) -> int:
	var total: int = 0
	for relic_id in relic_ids:
		total += int(RELICS.get(String(relic_id), {}).get(field, 0))
	return total

static func candidates_for(relic_ids: Array) -> Array[String]:
	var result: Array[String] = []
	for relic_id in all_ids():
		if not relic_ids.has(StringName(relic_id)):
			result.append(relic_id)
	return result
