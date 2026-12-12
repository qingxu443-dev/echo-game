class_name AutumnEnemyResolver
extends RefCounted

## 秋之境专属敌方行动结算器。保持独立边界，不把秋季专属状态耦合进春/夏分支。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")


## 枯壳守卫：为 2 格内普通同伴或自身升起持续一完整玩家回合的护盾。
static func resolve_husk_aegis(battle, intent) -> void:
	var source = battle.actors.get(intent.source_actor_id)
	if source == null or not source.is_alive():
		intent.cancel("source_defeated")
		return
	var recipient = source
	if intent.target_mode == BattleIntentScript.TargetMode.ACTOR_LOCKED:
		recipient = battle.actors.get(intent.target_actor_id)
		if recipient == null or not recipient.is_alive() or recipient.team != "enemy":
			intent.cancel("aegis_target_gone")
			return
		if GridRulesScript.manhattan_distance(source.cell, recipient.cell) > 2:
			intent.cancel("aegis_out_of_range")
			return
	if recipient.shield > 0:
		intent.cancel("aegis_already_shielded")
		return
	var granted: int = recipient.grant_shield(intent.damage)
	recipient.shield_expiry_turn = battle.turn_number + 2
	if source.skill_charge_max > 0:
		source.skill_charge = 0
	intent.mark_resolved()
	battle._emit_event(
		"autumn_husk_aegis_raised",
		intent.source_actor_id,
		String(recipient.actor_id),
		"requested=%d shield=%d expires=%d" % [intent.damage, granted, recipient.shield_expiry_turn]
	)
