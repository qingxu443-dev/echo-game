extends RefCounted

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

static func owns(battle, collectible_id: StringName) -> bool:
	return battle.run_state != null and battle.run_state.collectible_ids.has(collectible_id)


## 易伤按「来源藏品 + 目标」分键：多件藏品同时挂在同一目标上时互不覆盖，
## 消费时由 battle runtime 把同一目标的所有来源累加后再统一结算。
static func vulnerability_key(collectible_id: String, target_id: String) -> String:
	return "collectible_vulnerability:%s:%s" % [collectible_id, target_id]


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
		if status_id.contains("burn") or status_id.contains("poison") or status_id.contains("bleed") or status_id.contains("rot") or status_id.contains("toxin") or status_id.contains("decay"):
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
