class_name SpringItemRules
extends RefCounted

## 道具栏的规则：有上限、不堆叠、满了由玩家自己决定丢哪件。
##
## 从 `spring_run.gd` 拆出来的——那边贴着 600 行上限，而这一组规则自成一块：只碰
## `run.items`，效果结算仍然走 `spring_run_collectible_rules`（道具和藏品共用一套
## 效果语言，分成两份就会慢慢长歪）。

const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const CollectibleRulesScript = preload("res://scripts/spring/spring_run_collectible_rules.gd")


static func item_count(run) -> int:
	return run.items.size()


static func can_carry_item(run) -> bool:
	return run.items.size() < ItemCatalogScript.MAX_CARRIED


static func has_item(run, item_id: StringName) -> bool:
	return run.items.has(item_id)


## 收进道具栏。满了就返回 false——**不自动替换**，丢哪一件是玩家的决定，
## 由界面在 `can_carry_item()` 为假时先问，再调用 `replace_item`。
static func add_item(run, item_id: StringName) -> bool:
	# 不堆叠：同一件道具只占一个位置，带两件同名既无法区分也没意义。
	if item_id == &"" or not ItemCatalogScript.has_item(item_id) or not can_carry_item(run) or run.items.has(item_id):
		return false
	run.items.append(item_id)
	return true


## 丢掉道具栏里的一件（不结算任何效果）。满栏时先丢再 `add_item`。
static func drop_item(run, item_id: StringName) -> bool:
	var index: int = run.items.find(item_id)
	if index < 0:
		return false
	run.items.remove_at(index)
	return true


## 满栏拾取：丢一件、拿一件，原子完成——中途失败不会出现"丢了没拿到"。
static func replace_item(run, drop_id: StringName, gain_id: StringName) -> bool:
	# 换进一件已经带着的东西会造出重复，而道具栏的"不堆叠"是硬约束。
	if not run.items.has(drop_id) or gain_id == &"" or not ItemCatalogScript.has_item(gain_id):
		return false
	if run.items.has(gain_id):
		return false
	var index: int = run.items.find(drop_id)
	run.items[index] = gain_id
	return true


static func use_item(run, item_id: StringName) -> Dictionary:
	return CollectibleRulesScript.use_item(run, item_id)
