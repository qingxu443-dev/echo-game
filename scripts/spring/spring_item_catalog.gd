class_name SpringItemCatalog
extends RefCounted

## 春之境「道具」：一次性的、需要玩家主动使用的东西。
##
## 原本它们混在藏品里（`type: "consumable"`），和被动藏品共用一套池子、一套
## 存档字段（`collectible_consumables` 字典，可无限堆叠）。问题是这两类东西在
## 玩法上根本不是一回事：藏品是永久成长，道具是一次性消耗品，而且道具需要
## 一个**有上限的背包**——「带什么进场」本身就是一个决定。混在一起时这个决定
## 不存在，因为堆叠没有上限。
##
## 现在道具独立成册，规则是：最多带 `MAX_CARRIED` 件，不堆叠，满了再捡必须
## 先丢一件（见 `SpringRun.add_item`）。

const MAX_CARRIED: int = 3

## 效果与藏品共用 `SpringRunCollectibleRules.apply_effect()`，所以这里只描述
## 效果本身，不重复实现结算。
const ITEMS := {
	"item_field_ration": {
		"name": "行军口粮", "desc": "使用：获得 2 份补给。", "rarity": "普通",
		"effect": {"kind": "supplies", "amount": 2},
	},
	"item_spring_draught": {
		"name": "春水煎", "desc": "使用：恢复 200 点生命。", "rarity": "普通",
		"effect": {"kind": "heal", "amount": 200},
	},
	"item_medicinal_pouch": {
		"name": "草药急救包", "desc": "使用：恢复 300 点生命。", "rarity": "稀有",
		"effect": {"kind": "heal", "amount": 300},
	},
	"item_silk_bandage": {
		"name": "丝帛绷带", "desc": "使用：恢复 500 点生命。", "rarity": "稀有",
		"effect": {"kind": "heal", "amount": 500},
	},
	"item_traveler_tea": {
		"name": "旅人茶", "desc": "使用：获得 3 份补给。", "rarity": "稀有",
		"effect": {"kind": "supplies", "amount": 3},
	},
}


static func all_ids() -> Array[String]:
	var result: Array[String] = []
	for key in ITEMS.keys():
		result.append(String(key))
	result.sort()
	return result


static func has_item(item_id: StringName) -> bool:
	return ITEMS.has(String(item_id))


static func name_of(item_id: StringName) -> String:
	return str(ITEMS.get(String(item_id), {}).get("name", String(item_id)))


static func desc_of(item_id: StringName) -> String:
	return str(ITEMS.get(String(item_id), {}).get("desc", ""))


static func rarity_of(item_id: StringName) -> String:
	return str(ITEMS.get(String(item_id), {}).get("rarity", "普通"))


static func effect_of(item_id: StringName) -> Dictionary:
	var effect: Variant = ITEMS.get(String(item_id), {}).get("effect", {})
	return effect if effect is Dictionary else {}
