class_name SpringCollectibleExploration
extends RefCounted

const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const SpringShopScript = preload("res://scripts/spring/spring_shop.gd")


## One non-spoiler information item on the first newly entered node of each
## layer. Only the category-level fact is returned; no specific reward is named.
static func reverse_compass_info(run, place: SpringPlace) -> String:
	if run == null or place == null or not run.has_collectible(&"col_reverse_compass"):
		return ""
	var key: String = "reverse_compass_%s_layer_%d" % [String(run.region_id), place.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	var info: String = ""
	match place.kind:
		SpringPlace.Kind.BATTLE, SpringPlace.Kind.ELITE, SpringPlace.Kind.BOSS:
			var roster: Array[String] = EncounterCatalogScript.roster_of(place.payload)
			if not roster.is_empty():
				info = "敌人数 %d" % roster.size()
		SpringPlace.Kind.EVENT, SpringPlace.Kind.HIDDEN:
			var risk: String = EventCatalogScript.risk_of(place.payload)
			if not risk.is_empty():
				info = "事件风险类别：%s" % risk
		SpringPlace.Kind.SHOP:
			var shop = run.enter_shop()
			for entry in shop.stock:
				if str(entry.get("category", "")) == SpringShopScript.CATEGORY_COLLECTIBLE:
					var rarity: String = CollectibleCatalogScript.rarity_of(StringName(str(entry.get("id", ""))))
					if not rarity.is_empty():
						info = "藏品稀有度：%s" % rarity
					break
		SpringPlace.Kind.REST:
			info = "休整内容：恢复生命或换取补给"
	if info.is_empty():
		return ""
	run.collectible_state[key] = true
	_record_endless_equation_exploration_tag(run)
	return "逆针罗盘：" + info

## Before entering an elite node, the pin reveals one coarse fact only. The
## per-layer key is persisted in SpringRun.collectible_state.
static func scout_pin_info(run, place: SpringPlace) -> String:
	if run == null or place == null or place.kind != SpringPlace.Kind.ELITE or not run.has_collectible(&"col_scout_pin"):
		return ""
	var key: String = "scout_pin_%s_layer_%d" % [String(run.region_id), place.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	var roster: Array[String] = EncounterCatalogScript.roster_of(place.payload)
	if roster.is_empty():
		return ""
	run.collectible_state[key] = true
	_record_endless_equation_exploration_tag(run)
	return "斥候别针：敌人数 %d" % roster.size()


## On the first boss-route commitment each layer, reveal one adjacent branch's
## category without naming its reward, and price the next shop at +10%.
static func grave_compass_info(run, target: SpringPlace) -> String:
	if run == null or target == null or target.kind != SpringPlace.Kind.BOSS or not run.has_collectible(&"col_grave_compass"):
		return ""
	var key: String = "grave_compass_%s_layer_%d" % [String(run.region_id), target.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	run.collectible_state[key] = true
	_record_endless_equation_exploration_tag(run)
	var has_later_shop: bool = false
	for candidate in run.map.all_nodes():
		if candidate.kind == SpringPlace.Kind.SHOP and candidate.layer > target.layer:
			has_later_shop = true
			break
	if has_later_shop:
		run.shop_price_multiplier *= 1.10
		run.shop_price_notes.append("墓园罗盘：首领路线情报的代价，下一家商店价格 +10%。")
	for raw_id in run.available_next():
		if StringName(raw_id) == target.id:
			continue
		var adjacent: SpringPlace = run.map.node(StringName(raw_id))
		if adjacent != null:
			var category: String = "未知"
			match adjacent.kind:
				SpringPlace.Kind.BATTLE: category = "普通战斗"
				SpringPlace.Kind.ELITE: category = "精英战斗"
				SpringPlace.Kind.EVENT: category = "事件"
				SpringPlace.Kind.SHOP: category = "商店"
				SpringPlace.Kind.REST: category = "休整"
				SpringPlace.Kind.HIDDEN: category = "隐藏地点"
				SpringPlace.Kind.BOSS: category = "首领"
			return "墓园罗盘：相邻路线类别「%s」" % category
	return "墓园罗盘：已记录相邻路线。" if not has_later_shop else "墓园罗盘：已记录相邻路线；下一家商店价格 +10%。"




## After the first route commitment on each layer, reveal two categories on the
## next reachable layer. This is information only: it never changes graph edges
## or creates nodes.
static func unwritten_route_info(run, entered_place: SpringPlace) -> String:
	if run == null or entered_place == null or not run.has_collectible(&"col_unwritten_route"):
		return ""
	var key: String = "unwritten_route_%s_layer_%d" % [String(run.region_id), entered_place.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	var candidates: Array = []
	for raw_id in run.available_next():
		var candidate: SpringPlace = run.map.node(StringName(raw_id))
		if candidate != null:
			candidates.append(candidate)
	candidates.sort_custom(func(a, b): return String(a.id) < String(b.id))
	if candidates.size() < 2:
		return ""
	var labels: Array[String] = []
	for index in range(2):
		var candidate: SpringPlace = candidates[index]
		var category: String = "未知"
		match candidate.kind:
			SpringPlace.Kind.BATTLE: category = "普通战斗"
			SpringPlace.Kind.ELITE: category = "精英战斗"
			SpringPlace.Kind.BOSS: category = "首领"
			SpringPlace.Kind.EVENT: category = "事件"
			SpringPlace.Kind.HIDDEN: category = "隐藏地点"
			SpringPlace.Kind.SHOP: category = "商店"
			SpringPlace.Kind.REST: category = "休整"
		labels.append(category)
	run.collectible_state[key] = true
	_record_endless_equation_exploration_tag(run)
	return "未书之路：下一层两条备选路线为「%s」与「%s」" % [labels[0], labels[1]]



static func _record_endless_equation_exploration_tag(run) -> void:
	if run == null or not run.has_collectible(&"col_endless_equation"):
		return
	var tags: Array = run.collectible_state.get("endless_equation_tags", [])
	if not tags.has("exploration_fate"):
		tags.append("exploration_fate")
		run.collectible_state["endless_equation_tags"] = tags
