class_name SpringCollectibleExploration
extends RefCounted

const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const SpringShopScript = preload("res://scripts/spring/spring_shop.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const BattleControllerScript = preload("res://scripts/battle/battle_controller.gd")
const APBudgetScript = preload("res://scripts/battle/ap_budget.gd")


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
			var shop = run.shops.get(place.id)
			if shop == null:
				var salt: int = place.layer * 131 + place.slot * 17
				shop = SpringShopScript.create(run.seed_value + salt, 1.0, SpringVitality.active_roster(run), [], run)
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

## Preview is read-only. The map commits this information only after the
## player confirms the route and the node transition succeeds.
static func scout_pin_preview(run, place: SpringPlace) -> String:
	if run == null or place == null or place.kind != SpringPlace.Kind.ELITE or not run.has_collectible(&"col_scout_pin"):
		return ""
	var key: String = "scout_pin_%s_layer_%d" % [String(run.region_id), place.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	var roster: Array[String] = EncounterCatalogScript.roster_of(place.payload)
	if roster.is_empty():
		return ""
	var variant: int = posmod(int(run.seed_value) + place.layer, 3)
	var info: String = ""
	match variant:
		0:
			info = "敌人数 %d" % roster.size()
		1:
			info = _scout_pin_composition(roster)
		2:
			info = _scout_pin_first_intent(place)
	if info.is_empty():
		info = "敌人数 %d" % roster.size()
	return "斥候别针：" + info


static func commit_scout_pin(run, place: SpringPlace) -> void:
	if scout_pin_preview(run, place).is_empty():
		return
	var key: String = "scout_pin_%s_layer_%d" % [String(run.region_id), place.layer]
	run.collectible_state[key] = true
	_record_endless_equation_exploration_tag(run)


## Compatibility helper for callers that intentionally preview and consume at once.
static func scout_pin_info(run, place: SpringPlace) -> String:
	var info: String = scout_pin_preview(run, place)
	if not info.is_empty():
		commit_scout_pin(run, place)
	return info

static func _scout_pin_composition(roster: Array[String]) -> String:
	var order: Array[String] = []
	var counts: Dictionary = {}
	for archetype in roster:
		var definition = EnemyCatalogScript.get_definition(archetype)
		var label: String = definition.display_name_zh if definition != null else archetype
		if not counts.has(label):
			order.append(label)
		counts[label] = int(counts.get(label, 0)) + 1
	var parts: Array[String] = []
	for label in order:
		parts.append("%s×%d" % [label, int(counts[label])])
	return "敌方构成：" + "、".join(parts)


static func _scout_pin_first_intent(place: SpringPlace) -> String:
	var encounter = EncounterCatalogScript.build(place.payload)
	if encounter == null:
		return ""
	var battle = BattleControllerScript.new()
	battle.ap = APBudgetScript.new(battle.team_ap)
	var started: bool = battle.start_encounter(
		encounter.player_cell,
		encounter.enemy_cells,
		encounter.obstacles,
		encounter.enemy_archetypes,
		encounter.character_ids,
		encounter.ally_cells,
		encounter.chest_items,
		encounter.ward_nodes,
		encounter.deploy_cells,
		false,
		encounter.enemy_stat_multiplier,
		encounter.anomaly_overrides
	)
	var info: String = ""
	if started and not battle.intents.is_empty():
		var intent = battle.intents[0]
		var enemy = battle.actors.get(intent.source_actor_id)
		var skill = EnemySkillCatalogScript.get_skill(StringName(intent.action_id))
		if enemy != null and skill != null:
			info = "首个公开意图：%s准备使用「%s」" % [enemy.display_name_zh, skill.label_zh]
	battle.free()
	return info


## Combine the read-only collectible hints shown while choosing a map route.
static func route_preview_for(run, target: SpringPlace) -> String:
	var lines: Array[String] = []
	var scout: String = scout_pin_preview(run, target)
	var grave: String = grave_compass_preview(run, target)
	if not scout.is_empty(): lines.append(scout)
	if not grave.is_empty(): lines.append(grave)
	return " · ".join(lines)


## Read-only route preview. The selected node must be one of at least two
## currently reachable choices; the compass reveals one unselected alternative.
static func grave_compass_preview(run, target: SpringPlace) -> String:
	if run == null or target == null or not run.has_collectible(&"col_grave_compass"):
		return ""
	var key: String = "grave_compass_%s_layer_%d" % [String(run.region_id), target.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	var choices: Array[StringName] = run.available_next()
	if choices.size() < 2 or not choices.has(target.id):
		return ""
	var alternatives: Array[SpringPlace] = []
	for raw_id in choices:
		if StringName(raw_id) == target.id:
			continue
		var candidate: SpringPlace = run.map.node(StringName(raw_id))
		if candidate != null:
			alternatives.append(candidate)
	alternatives.sort_custom(func(a, b): return String(a.id) < String(b.id))
	if alternatives.is_empty():
		return ""
	var category: String = _route_category(alternatives[0])
	var has_later_shop: bool = _has_later_shop(run, target)
	var suffix: String = "；确认后本层下一家商店价格 +10%" if has_later_shop else "；后续没有商店，不追加价格代价"
	return "墓园罗盘：另一条可选路线为「%s」%s" % [category, suffix]


## Commit only after enter_node succeeds. SpringRun consumes the multiplier
## at the next shop, so this surcharge cannot leak into later shops.
static func commit_grave_compass(run, target: SpringPlace, confirmed_preview: String = "") -> void:
	## Preview is captured before enter_node(). After a successful move,
	## available_next() points at the following layer, so preview cannot be
	## re-evaluated against the already-entered target.
	if confirmed_preview.is_empty() or run == null or target == null:
		return
	if not run.has_collectible(&"col_grave_compass"):
		return
	var key: String = "grave_compass_%s_layer_%d" % [String(run.region_id), target.layer]
	if bool(run.collectible_state.get(key, false)):
		return
	run.collectible_state[key] = true
	if _has_later_shop(run, target):
		run.shop_price_multiplier *= 1.10
		run.shop_price_notes.append("墓园罗盘：路线情报的代价，下一家商店价格 +10%。")
	_record_endless_equation_exploration_tag(run)


## Compatibility helper for callers that intentionally preview and consume at once.
static func grave_compass_info(run, target: SpringPlace) -> String:
	var info: String = grave_compass_preview(run, target)
	if not info.is_empty():
		commit_grave_compass(run, target, info)
	return info


static func _has_later_shop(run, target: SpringPlace) -> bool:
	if run == null or run.map == null or target == null:
		return false
	var visited := {}
	var stack: Array[StringName] = [target.id]
	while not stack.is_empty():
		var nid: StringName = stack.pop_back()
		if visited.has(nid):
			continue
		visited[nid] = true
		var node: SpringPlace = run.map.node(nid)
		if node == null:
			continue
		if node.kind == SpringPlace.Kind.SHOP:
			return true
		for nxt in run.map.next_of(nid):
			if not visited.has(nxt):
				stack.append(nxt)
	return false


static func _route_category(place: SpringPlace) -> String:
	match place.kind:
		SpringPlace.Kind.BATTLE: return "普通战斗"
		SpringPlace.Kind.ELITE: return "精英战斗"
		SpringPlace.Kind.EVENT: return "事件"
		SpringPlace.Kind.SHOP: return "商店"
		SpringPlace.Kind.REST: return "休整"
		SpringPlace.Kind.HIDDEN: return "隐藏地点"
		SpringPlace.Kind.BOSS: return "首领"
	return "未知"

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
