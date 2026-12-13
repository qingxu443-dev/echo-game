class_name TacticalSynergy
extends RefCounted

## 战术联动机制：
##   1. 换人接力（Relay Momentum）：每回合首次主动轮换上场的角色，下一次直接攻击伤害 +20%。
##   2. 打断破绽（Interrupt Exposure）：成功打断敌方蓄势后标记该目标；本回合下次命中
##      该破绽目标时伤害 +25% 并返还 1 AP（每回合至多返还 1 次且不超过临时 AP 上限）。

const SkillRegistryScript = preload("res://scripts/battle/skill_registry.gd")
const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const SynergyRuntimeScript = preload("res://scripts/battle/collectible_synergy_runtime.gd")
const EXPOSURE_PERCENT := 25

const PLAYER_DIRECT_ACTIONS: Array[String] = [
	"basic_attack",
	"sakura_extreme_follow_up",
	"sakura_flowing_wind_extreme",
	"sakura_endless_fragrance_finisher",
	"dest_lee_ignition_detonate",
]


static func _is_player_combat_action(action_id: String) -> bool:
	if action_id.is_empty() or action_id.begins_with("collectible:") or action_id.begins_with("hazard_"):
		return false
	if SkillRegistryScript.get_skill(StringName(action_id)) != null:
		return true
	return PLAYER_DIRECT_ACTIONS.has(action_id)


static func relay_percent(battle) -> int:
	if battle.run_state != null and int(SynergyCatalogScript.active_tiers(battle.run_state.collectible_ids).get(SynergyCatalogScript.SYN_TEMPO, 0)) >= 4:
		return 35
	return 20


static func relay_ready(battle, actor_id: String) -> bool:
	var flags: Dictionary = battle.ledger.collectible_flags
	return flags.get("relay_momentum_actor", "") == actor_id and int(flags.get("relay_momentum_turn", -1)) == battle.turn_number


static func exposed(battle, target_id: String) -> bool:
	return int(battle.ledger.collectible_flags.get("interrupt_exposed:%s" % target_id, -1)) == battle.turn_number


static func on_manual_switch(battle, incoming) -> void:
	if battle == null or incoming == null or battle.ledger == null:
		return
	var flags: Dictionary = battle.ledger.collectible_flags
	if int(flags.get("relay_used_turn", -1)) == battle.turn_number:
		return
	flags["relay_momentum_actor"] = String(incoming.actor_id)
	flags["relay_momentum_turn"] = battle.turn_number
	battle._emit_event("tactical_synergy_queued", String(incoming.actor_id), "", "kind=relay_momentum bonus=%d" % relay_percent(battle))
	SynergyRuntimeScript.on_manual_switch(battle, String(incoming.actor_id))


static func on_enemy_interrupted(battle, source_actor_id: String, enemy_id: String) -> void:
	if battle == null or enemy_id.is_empty() or battle.ledger == null:
		return
	battle.ledger.collectible_flags["interrupt_exposed:%s" % enemy_id] = battle.turn_number
	battle._emit_event("tactical_synergy_queued", source_actor_id, enemy_id, "kind=interrupt_exposure bonus=%d" % EXPOSURE_PERCENT)


static func consumes_outgoing_extras(battle, attacker, target, action_id: String) -> Array[Dictionary]:
	var extras: Array[Dictionary] = []
	if battle == null or attacker == null or target == null or battle.ledger == null:
		return extras
	if attacker.team != "player" or target.team != "enemy":
		return extras
	if not _is_player_combat_action(action_id):
		return extras
	var flags: Dictionary = battle.ledger.collectible_flags

	if relay_ready(battle, String(attacker.actor_id)):
		flags.erase("relay_momentum_actor")
		flags.erase("relay_momentum_turn")
		flags["relay_used_turn"] = battle.turn_number
		var percent := relay_percent(battle)
		extras.append({"extra": percent / 100.0, "cap": 0})
		battle._emit_event("tactical_synergy_triggered", String(attacker.actor_id), String(target.actor_id),
			"kind=relay_momentum bonus=%d" % percent, {"synergy": "relay_momentum", "percent": percent})

	var exp_key: String = "interrupt_exposed:%s" % String(target.actor_id)
	if exposed(battle, String(target.actor_id)):
		flags.erase(exp_key)
		extras.append({"extra": EXPOSURE_PERCENT / 100.0, "cap": 0})
		var refunded := false
		if int(flags.get("interrupt_refund_turn", -1)) != battle.turn_number and battle.ap != null and battle.ap.current < battle.ap.temporary_maximum():
			battle.ap.current += 1
			flags["interrupt_refund_turn"] = battle.turn_number
			refunded = true
		battle._emit_event("tactical_synergy_triggered", String(attacker.actor_id), String(target.actor_id),
			"kind=interrupt_exposure bonus=%d ap_refund=%d" % [EXPOSURE_PERCENT, int(refunded)],
			{"synergy": "interrupt_exposure", "percent": EXPOSURE_PERCENT, "ap_refund": int(refunded)})
	return extras
