class_name SpringCollectibleCatalog
extends RefCounted

## 春之境 collectible definitions. Passive collectibles are unique per run;
## active consumables are stackable and are only applied when the player uses them.

const RARITY_COMMON: String = "普通"
const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
## §6.2 允许 Boss 池极低概率开出传说；精英与普通池永远不碰它。
const RARITY_LEGENDARY: String = "传说"

const CatalogBase = preload("res://scripts/spring/spring_collectible_catalog_base.gd")
const CatalogExpansion = preload("res://scripts/spring/spring_collectible_catalog_expansion.gd")

## 两个数据文件的合并视图。只读：目录条目在运行时不应被改写。
static var COLLECTIBLES: Dictionary = _merged_catalog()

## 「选择项」：会出现在 `reward_choices` 里，但不是藏品——不进背包、不进图鉴，
## 也不参与掉落池。和 COLLECTIBLES 分开，是为了让「奖励候选」与「能收进背包的
## 东西」各自成立：灰烬车票的二选一发的是一次性资源，收进背包反而无处可用。
const CHOICES: Dictionary = {
	"ashen_ticket_coins": {
		"label": "50 花钿",
		"desc": "立即获得 50 花钿；灰烬车票将强化本区域下一场战斗。",
		"message": "灰烬车票：获得 50 花钿。下一场战斗敌人最大生命 +8%。",
		"effect": {"kind": "coins", "amount": 50},
		"state": {"ashen_ticket_enemy_health_bonus": 0.08},
		"state_region_key": "ashen_ticket_enemy_health_bonus_region",
	},
	"ashen_ticket_supplies": {
		"label": "1 份补给",
		"desc": "立即获得 1 份补给；灰烬车票将强化本区域下一场战斗。",
		"message": "灰烬车票：获得 1 份补给。下一场战斗敌人最大生命 +8%。",
		"effect": {"kind": "supplies", "amount": 1},
		"state": {"ashen_ticket_enemy_health_bonus": 0.08},
		"state_region_key": "ashen_ticket_enemy_health_bonus_region",
	},
}


static func _merged_catalog() -> Dictionary:
	var merged: Dictionary = CatalogBase.ENTRIES.duplicate(true)
	merged.merge(CatalogExpansion.ENTRIES, true)
	return merged

static func all_ids() -> Array[String]:
	var result: Array[String] = []
	for key in COLLECTIBLES.keys():
		result.append(String(key))
	result.sort()
	return result

static func has_collectible(collectible_id: StringName) -> bool:
	return COLLECTIBLES.has(String(collectible_id))


## 奖励候选里的资源型选项。存档校验与两条领奖路径都问这里，避免再各写一份
## 伪 ID 名单。
static func is_choice(choice_id: StringName) -> bool:
	return CHOICES.has(String(choice_id))


static func choice_of(choice_id: StringName) -> Dictionary:
	return CHOICES.get(String(choice_id), {}).duplicate(true)


## 全部选择项 id，按名字排序；顺序稳定，奖励卡从左到右固定。
static func choice_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for key in CHOICES.keys():
		result.append(StringName(key))
	result.sort()
	return result

static func is_consumable(collectible_id: StringName) -> bool:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("type", "passive")) == "consumable"

static func name_of(collectible_id: StringName) -> String:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("name", String(collectible_id)))

static func desc_of(collectible_id: StringName) -> String:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("desc", ""))

static func rarity_of(collectible_id: StringName) -> String:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("rarity", RARITY_COMMON))

## 某件藏品提供的永久属性加成；非 stat 效果返回 0。四时花露容量走这里，
## 所以容量不再需要一条独立的遗物求和。
static func stat_amount(collectible_id: StringName, stat: String) -> int:
	var effect: Dictionary = effect_of(collectible_id)
	if str(effect.get("kind", "")) != "stat" or str(effect.get("stat", "")) != stat:
		return 0
	return int(effect.get("amount", 0))


static func is_stat(collectible_id: StringName) -> bool:
	return str(effect_of(collectible_id).get("kind", "")) == "stat"


static func effect_of(collectible_id: StringName) -> Dictionary:
	return COLLECTIBLES.get(String(collectible_id), {}).get("effect", {}).duplicate(true)

## Normal battles draw common items; elites exclude epic; bosses may draw the full pool.
static func candidates_for(source: String) -> Array[String]:
	var result: Array[String] = []
	for key in COLLECTIBLES.keys():
		var entry: Dictionary = COLLECTIBLES[key]
		var rarity: String = str(entry.get("rarity", RARITY_COMMON))
		var boss_only: bool = str(entry.get("pool", "any")) == "boss"
		var special_only: bool = str(entry.get("pool", "any")) == "special"
		if special_only and source != "special":
			continue
		match source:
			"shop", "event":
				# Boss-gated and legendary entries have dedicated reward gates; they
				# must not leak into ordinary shop/event rolls.
				if boss_only or rarity == RARITY_LEGENDARY:
					continue
			"normal":
				if boss_only or rarity != RARITY_COMMON:
					continue
			"elite":
				# §6.2: the elite pool opens neither epic nor legendary.
				if boss_only or rarity in [RARITY_EPIC, RARITY_LEGENDARY]:
					continue
			"boss_epic":
				# 首领候选的品质下限：只出史诗。传说不在这里，它走独立的低概率闸。
				if rarity != RARITY_EPIC:
					continue
			"legendary":
				# Rolled on its own very low chance, never mixed into the boss pool.
				if rarity != RARITY_LEGENDARY:
					continue
			_:
				# Boss pool: common through epic. Legendary is a separate draw so
				# its rarity is a real probability instead of a shelf ratio.
				if rarity == RARITY_LEGENDARY or (source != "boss" and boss_only):
					continue
		result.append(String(key))
	result.sort()
	return result
