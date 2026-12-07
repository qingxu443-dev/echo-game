extends RefCounted

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

static func owns(battle, collectible_id: StringName) -> bool:
	return battle.run_state != null and battle.run_state.collectible_ids.has(collectible_id)


## 易伤按「来源藏品 + 目标 + 回合」分键：多件藏品同时挂在同一目标上时互不覆盖，
## 消费时由 battle runtime 把同一目标、同一回合的所有来源累加后再统一结算。
## 键里带回合号，未消费的窗口在回合结束后自然失效（见 prune_turn_scoped_flags）。
static func vulnerability_key(collectible_id: String, target_id: String, turn: int) -> String:
	return "collectible_vulnerability:%s:%s:%d" % [collectible_id, target_id, turn]


## 解析易伤键，兼容三代格式：
##   collectible_vulnerability:<target>                 旧档，无来源与回合
##   collectible_vulnerability:<collectible>:<target>   b1d380d，无回合
##   collectible_vulnerability:<collectible>:<target>:<turn>  当前格式
## 旧键的 turn 返回 -1，消费时按「当前回合」处理。
static func parse_vulnerability_key(key: String) -> Dictionary:
	var parts: PackedStringArray = key.trim_prefix("collectible_vulnerability:").split(":")
	if parts.size() >= 3 and parts[2].is_valid_int():
		return {"collectible": parts[0], "target": parts[1], "turn": int(parts[2]), "legacy": false}
	if parts.size() >= 2:
		return {"collectible": parts[0], "target": parts[1], "turn": -1, "legacy": false}
	return {"collectible": "", "target": parts[0], "turn": -1, "legacy": true}


## 移除一份过期易伤；连环印的「本次待结算」标记跟着一起清，永久记录不动。
static func expire_vulnerability(battle, key: String, parsed: Dictionary) -> void:
	battle.ledger.collectible_flags.erase(key)
	if str(parsed.get("collectible", "")) == "col_chain_of_marks":
		battle.ledger.collectible_flags.erase("chain_marks_target:%s" % str(parsed.get("target", "")))


## 玩家回合开始时清掉上一回合的一次性记录，避免单场战斗里键无限增长。
## 只清理带回合号、且与本回合不匹配的键；旧档易伤键没有回合信息，按当前回合保留。
static func prune_turn_scoped_flags(battle) -> void:
	for raw_key in battle.ledger.collectible_flags.keys():
		var key: String = str(raw_key)
		if key.begins_with("red_thread_applied:") or key.begins_with("red_thread_attackers:"):
			var parts: PackedStringArray = key.split(":")
			if parts.size() >= 3 and parts[1].is_valid_int() and int(parts[1]) != battle.turn_number:
				battle.ledger.collectible_flags.erase(raw_key)
		elif key.begins_with("collectible_vulnerability:"):
			var parsed: Dictionary = parse_vulnerability_key(key)
			var key_turn: int = int(parsed.get("turn", -1))
			if key_turn >= 0 and key_turn != battle.turn_number:
				expire_vulnerability(battle, key, parsed)


static func _team_actors(battle) -> Array:
	var result: Array = []
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team == "player" and actor.is_alive():
			result.append(actor)
	return result


static func _grant_shield(battle, actor, amount: int, collectible_id: String) -> int:
	if actor == null or not actor.is_alive() or amount <= 0:
		return 0
	var before: int = actor.shield
	# 藏品护盾是"固定数值"，不该被镜税那类技能增幅乘一遍——那是给技能效果用的。
	var previous_multiplier: float = actor.skill_non_damage_multiplier
	actor.skill_non_damage_multiplier = 1.0
	actor.grant_shield(actor.shield + amount)
	actor.skill_non_damage_multiplier = previous_multiplier
	var granted: int = maxi(0, actor.shield - before)
	if granted > 0:
		battle._emit_event("collectible_effect_resolved", "", actor.actor_id,
			"collectible=%s effect=shield amount=%d" % [collectible_id, granted], {"amount": granted})
	return granted


## 藏品以生命为代价：不能致死，且要计入本场承伤。
##
## 过去燃命契约直接 `attacker.health -= cost`，战后统计会少算这笔代价，玩家
## 看到的"本场承伤"与实际掉血对不上。所有"以血换效果"的藏品都走这里。
static func _pay_health(battle, actor, amount: int, collectible_id: String) -> int:
	if actor == null or amount <= 0:
		return 0
	var paid: int = mini(amount, maxi(0, actor.health - 1))
	if paid <= 0:
		return 0
	actor.health -= paid
	battle.damage_taken += paid
	battle._emit_event("collectible_effect_resolved", actor.actor_id, actor.actor_id,
		"collectible=%s effect=health_cost amount=%d" % [collectible_id, paid], {"amount": paid})
	return paid


static func _is_controlled(battle, actor_id: String) -> bool:
	var statuses: Dictionary = battle.statuses._statuses_by_actor.get(actor_id, {})
	for raw_id in statuses.keys():
		var id: String = str(raw_id).to_lower()
		if id in ["stun", "root", "bind", "freeze", "silence", "control", "immobilize", "petrify"]:
			return true
	return false


static func _has_damage_over_time(battle, actor_id: String) -> bool:
	if battle == null or battle.statuses == null or actor_id.is_empty():
		return false
	var actor_statuses: Dictionary = battle.statuses._statuses_by_actor.get(actor_id, {})
	for raw_status_id in actor_statuses.keys():
		var status_id: String = String(raw_status_id).to_lower()
		# `dest_lee_ignition` 是游戏里唯一实际存在的持续伤害状态，但它的 id 里
		# 没有 burn/poison 这些词。少了 ignition，燃命契约这类"攻击带持续伤害
		# 的敌人"的藏品在实战里永远不会触发。
		if status_id.contains("burn") or status_id.contains("poison") or status_id.contains("bleed") \
				or status_id.contains("rot") or status_id.contains("toxin") or status_id.contains("decay") \
				or status_id.contains("ignition"):
			return true
	return false


## Ultimate-skill resonance: shield living allies other than the caster.


static func _collectible_damage(battle, target_id: String, amount: int, source_id: String, action_id: String, damage_type: String = "true") -> void:
	if amount <= 0 or not battle.actors.has(target_id):
		return
	var was_dispatching: bool = battle.collectible_dispatching
	battle.collectible_dispatching = true
	battle._apply_damage(target_id, amount, source_id, action_id, damage_type, false)
	battle.collectible_dispatching = was_dispatching


static func _status_id_from_detail(detail: String) -> String:
	for part in detail.split(" "):
		if str(part).begins_with("status="):
			return str(part).trim_prefix("status=")
	return ""


static func _remaining_ignition_damage(battle, target, status, action_id: String = "") -> int:
	if target == null or status == null:
		return 0
	var source = battle.actors.get(status.source_actor_id)
	if source == null:
		return 0
	var ticks: int = mini(2, maxi(0, int(status.enemy_turns_remaining)))
	if action_id == "dest_lee_ignition_dot":
		ticks = maxi(0, ticks - 1)
	var multiplier: float = 0.40 if status.stacks >= 2 else 0.25
	var per_tick: int = CombatMathScript.calculate_raw_damage(source.combat_attack(), multiplier)
	var remaining: int = per_tick * ticks
	remaining -= int(battle.ledger.collectible_flags.get("black_sun_dot_reduction:%s" % target.actor_id, 0))
	return maxi(0, remaining)
