extends RefCounted

## 无尽算式：把"不同机制族"当作三个标签收集，集齐三种就结算一次。
##
## 单独成一个模块，是因为这套规则要读别的规则的结果（治疗、护盾、位移、标记、
## 破费都往里塞标签），放进任何一边都会让它变成两边都要改的公共代码。这里只依赖
## shared：owns / _team_actors / _grant_shield / _collectible_damage。

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")




## Endless Equation records distinct mechanism families as their effects really
## occur. Three different tags resolve once per battle, in first-trigger order.
static func _record_endless_equation_tag(battle, tag: String) -> void:
	if not Shared.owns(battle, &"col_endless_equation") or bool(battle.ledger.collectible_triggered.get("endless_equation", false)):
		return
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	var tags: Array = battle.ledger.collectible_flags.get("endless_equation_tags", [])
	if not tags.has(tag):
		tags.append(tag)
		battle.ledger.collectible_flags["endless_equation_tags"] = tags
	if tags.size() >= 3:
		_resolve_endless_equation(battle, tags.slice(0, 3))
	battle.collectible_dispatching = was_dispatching


static func _resolve_endless_equation_if_ready(battle) -> void:
	if not Shared.owns(battle, &"col_endless_equation") or bool(battle.ledger.collectible_triggered.get("endless_equation", false)):
		return
	var tags: Array = battle.ledger.collectible_flags.get("endless_equation_tags", [])
	if tags.size() >= 3:
		_resolve_endless_equation(battle, tags.slice(0, 3))


static func _resolve_endless_equation(battle, tags: Array) -> void:
	if bool(battle.ledger.collectible_triggered.get("endless_equation", false)):
		return
	battle.ledger.collectible_triggered["endless_equation"] = true
	battle.ledger.collectible_flags["endless_equation_resolved_tags"] = tags.duplicate()
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	var previous_multipliers: Dictionary = {}
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		previous_multipliers[String(actor_id)] = actor.skill_non_damage_multiplier
		actor.skill_non_damage_multiplier = 1.0
	for raw_tag in tags:
		match str(raw_tag):
			"cost_exchange":
				for ally in Shared._team_actors(battle):
					Shared._grant_shield(battle, ally, 240, "col_endless_equation")
			"rhythm_scheduling":
				if battle.ap.current < battle.ap.temporary_maximum():
					battle.ap.current += 1
			"status_chain":
				var target = _enemy_with_most_negative_statuses(battle)
				if target != null:
					var source_id: String = battle.active_character_id
					if source_id.is_empty() or battle.actors.get(source_id) == null:
						var allies: Array = Shared._team_actors(battle)
						if not allies.is_empty(): source_id = allies[0].actor_id
					Shared._collectible_damage(battle, target.actor_id, 220, source_id, "collectible:endless_equation", "true")
			"spatial_formation":
				battle.ledger.collectible_flags["endless_equation_damage_bonus_turn"] = battle.turn_number + 1
			"life_reversal":
				for ally in Shared._team_actors(battle):
					var requested: int = mini(100, maxi(1, roundi(float(ally.max_health) * 0.05)))
					ally.health = mini(ally.max_health, ally.health + requested)
			"exploration_fate":
				battle.ledger.collectible_flags["mirror_tax_coins"] = int(battle.ledger.collectible_flags.get("mirror_tax_coins", 0)) + 60
			"team_synergy":
				for ally in Shared._team_actors(battle):
					Shared._grant_shield(battle, ally, 160, "col_endless_equation")
			_:
				continue
	for actor_id in previous_multipliers:
		var actor = battle.actors.get(String(actor_id))
		if actor != null:
			actor.skill_non_damage_multiplier = float(previous_multipliers[actor_id])
	battle.collectible_dispatching = was_dispatching
	battle._emit_event("collectible_effect_resolved", "", "",
		"collectible=col_endless_equation effect=three_tags tags=%s" % str(tags),
		{"tags": tags.duplicate()})
	battle._check_battle_end()


static func _enemy_with_most_negative_statuses(battle):
	var candidates: Array = []
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team != "enemy" or not actor.is_alive():
			continue
		var statuses: Dictionary = battle.statuses._statuses_by_actor.get(actor.actor_id, {})
		var negative_count: int = 0
		for raw_status_id in statuses.keys():
			var status_id: String = String(raw_status_id).to_lower()
			if status_id.contains("burn") or status_id.contains("poison") or status_id.contains("bleed") or status_id.contains("stun") or status_id.contains("slow") or status_id.contains("root") or status_id.contains("mark") or status_id.contains("vulnerable") or status_id.contains("ignition") or status_id.contains("weaken") or status_id.contains("rot"):
				negative_count += 1
		if negative_count > 0:
			candidates.append({"actor": actor, "count": negative_count})
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(a, b): return int(a["count"]) > int(b["count"]))
	return candidates[0]["actor"]


static func _expire_endless_equation_bonus(battle) -> void:
	if int(battle.ledger.collectible_flags.get("endless_equation_damage_bonus_turn", -1)) == battle.turn_number:
		battle.ledger.collectible_flags.erase("endless_equation_damage_bonus_turn")
