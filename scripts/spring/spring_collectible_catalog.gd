class_name SpringCollectibleCatalog
extends RefCounted

## 春之境 collectible definitions. Passive collectibles are unique per run;
## active consumables are stackable and are only applied when the player uses them.

const RARITY_COMMON: String = "普通"
const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
## §6.2 允许 Boss 池极低概率开出传说；精英与普通池永远不碰它。
const RARITY_LEGENDARY: String = "传说"

const COLLECTIBLES := {
	"col_petal_purse": {
		"name": "落樱钱袋", "desc": "获得 60 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "coins", "amount": 60},
	},
	"col_dried_ration": {
		"name": "风干干粮", "desc": "获得 3 份补给。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "supplies", "amount": 3},
	},
	"col_memory_scrap": {
		"name": "残页抄本", "desc": "获得 2 页记忆残页。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "pages", "amount": 2},
	},
	"col_spring_vial": {
		"name": "凝春小瓶", "desc": "获得 3 滴春露（容量可容纳时）。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "dew", "dew_kind": "spring", "amount": 3},
	},
	"col_old_map": {
		"name": "褪色旧图", "desc": "在地图上标出一处从未留意的地方。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "reveal_hidden"},
	},
	"col_keeper_seal": {
		"name": "守庭印", "desc": "本局最大生命 +250。", "rarity": RARITY_EPIC,
		"pool": "boss", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 250},
	},
	"col_field_ration": {
		"name": "行军口粮", "desc": "主动使用：获得 2 份补给。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "consumable", "effect": {"kind": "supplies", "amount": 2},
	},
	"col_medicinal_pouch": {
		"name": "草药急救包", "desc": "主动使用：恢复 300 点生命。", "rarity": RARITY_RARE,
		"pool": "any", "type": "consumable", "effect": {"kind": "heal", "amount": 300},
	},
	"col_traveler_coin": {
		"name": "旅人铜板", "desc": "获得 40 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "coins", "amount": 40},
	},
	"col_herb_bundle": {
		"name": "成束药草", "desc": "恢复 200 点生命。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "heal", "amount": 200},
	},
	"col_ink_stone": {
		"name": "残砚", "desc": "获得 3 页记忆残页。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "pages", "amount": 3},
	},
	"col_silk_bandage": {
		"name": "丝帛绷带", "desc": "主动使用：恢复 500 点生命。", "rarity": RARITY_RARE,
		# Boss pool on purpose: the elite hand needs three distinct candidates, and
		# a third repeatable consumable would make the "too few left, compensate"
		# branch unreachable - which is exactly the state §14 asks the code to handle.
		"pool": "boss", "type": "consumable", "effect": {"kind": "heal", "amount": 500},
	},
	"col_petalfall_crown": {
		"name": "凋樱冠冕", "desc": "本局最大生命 +400。", "rarity": RARITY_EPIC,
		"pool": "boss", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 400},
	},
	"col_eternal_spring": {
		"name": "不谢之春", "desc": "本局最大生命 +600。", "rarity": RARITY_LEGENDARY,
		"pool": "boss", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 600},
	},

	# --- 原「遗物」并入藏品（2026-11-29）-------------------------------------
	# 遗物原本是另一套并行系统：独立的目录、独立的存档字段、独立的授予入口，
	# 效果却和藏品的 stat 类完全同构。两套并存的结果是同一个「永久强化」概念
	# 有两个名字、两个池子、两套稀有度规则（遗物干脆没有档位）。合并后只有
	# 一种东西：藏品。`stat` 效果按需累加，不做持久字段，所以不会和
	# `bonus_max_health` 这种战斗回传值重复计算。
	"relic_spring_charm": {
		"name": "春痕护符", "desc": "本局最大生命 +300。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 300},
	},
	"relic_old_hairpin": {
		"name": "旧日发簪", "desc": "本局攻击 +80。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "attack", "amount": 80},
	},
	"relic_fallen_petal_sachet": {
		"name": "落樱香囊", "desc": "本局防御 +60。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "defense", "amount": 60},
	},
	"relic_homeward_bell": {
		"name": "归乡铃", "desc": "四时花露容量 +2。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "dew_cap", "amount": 2},
	},
	"relic_vigil_lamp": {
		"name": "守夜灯", "desc": "本局最大生命 +180。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 180},
	},
	"relic_battle_wrist": {
		"name": "旧战护腕", "desc": "本局防御 +40。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "defense", "amount": 40},
	},
	"relic_sakura_wand": {
		"name": "樱枝短杖", "desc": "本局攻击 +50。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "attack", "amount": 50},
	},
	"relic_gathering_basket": {
		"name": "拾花篮", "desc": "四时花露容量 +1。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "dew_cap", "amount": 1},
	},
}

static func all_ids() -> Array[String]:
	var result: Array[String] = []
	for key in COLLECTIBLES.keys():
		result.append(String(key))
	result.sort()
	return result

static func has_collectible(collectible_id: StringName) -> bool:
	return COLLECTIBLES.has(String(collectible_id))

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
		match source:
			"normal":
				if boss_only or rarity != RARITY_COMMON:
					continue
			"elite":
				# §6.2: the elite pool opens neither epic nor legendary.
				if boss_only or rarity in [RARITY_EPIC, RARITY_LEGENDARY]:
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
