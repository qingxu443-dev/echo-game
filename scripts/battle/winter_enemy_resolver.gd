class_name WinterEnemyResolver
extends RefCounted

## 冬之境专属敌方行动与三阶段首领结算器。
## 阶段进度存入 BattleLedger.collectible_flags，支持暂停/恢复存档且零结构入侵。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")

const WINTER_BOSSES: Array[String] = [
	"boss_winter_glacier_warden",
	"boss_winter_white_eclipse",
	"boss_winter_silent_hearth",
]


static func boss_phase(enemy) -> int:
	if enemy == null:
		return 1
	var ratio: float = float(enemy.health) / float(maxi(1, enemy.max_health))
	return 3 if ratio <= 0.35 else (2 if ratio <= 0.70 else 1)


static func configure_boss(battle) -> void:
	for actor in battle.actors.values():
		if actor.team != "enemy" or not WINTER_BOSSES.has(String(actor.archetype)):
			continue
		var phase_key: String = "winter_boss_phase:%s" % String(actor.actor_id)
		battle.ledger.collectible_flags[phase_key] = 1
		var opening_phase := {
			"boss_winter_glacier_warden": "封门",
			"boss_winter_white_eclipse": "凝雪",
			"boss_winter_silent_hearth": "冷灰",
		}
		var label: String = str(opening_phase.get(String(actor.archetype), "第一阶段"))
		battle._emit_event(
			"winter_boss_ready", String(actor.actor_id), "",
			"boss=%s phase=%s" % [String(actor.archetype), label],
			{"phase": 1, "phase_name": label}
		)


static func on_enemy_hit(battle, enemy) -> void:
	if enemy == null or not WINTER_BOSSES.has(String(enemy.archetype)) or not enemy.is_alive():
		return
	var phase_key: String = "winter_boss_phase:%s" % String(enemy.actor_id)
	var old_phase: int = int(battle.ledger.collectible_flags.get(phase_key, 1))
	var next_phase: int = boss_phase(enemy)
	if next_phase <= old_phase:
		return
	battle.ledger.collectible_flags[phase_key] = next_phase
	var labels := {
		"boss_winter_glacier_warden": {2: "冰穹裂震", 3: "永冻绝壁"},
		"boss_winter_white_eclipse": {2: "白昼寒蚀", 3: "极夜暴雪"},
		"boss_winter_silent_hearth": {2: "寒焰复燃", 3: "余烬终守"},
	}
	var phase_name: String = str(labels.get(String(enemy.archetype), {}).get(next_phase, "阶段变化"))
	var phase_shield: int = 350 if next_phase == 2 else 520
	var granted: int = enemy.grant_shield(phase_shield)
	enemy.shield_expiry_turn = maxi(enemy.shield_expiry_turn, battle.turn_number + 2)
	battle._emit_event(
		"winter_boss_phase_changed", String(enemy.actor_id), "",
		"phase=%d label=%s shield=%d health=%d/%d" % [next_phase, phase_name, granted, enemy.health, enemy.max_health],
		{"phase": next_phase, "phase_name": phase_name, "shield": granted}
	)


static func on_action_resolved(battle, intent) -> void:
	if intent == null or intent.state != BattleIntentScript.IntentState.RESOLVED:
		return
	var source = battle.actors.get(intent.source_actor_id)
	if intent.action_id == "blizzard_hymn":
		if source == null or not source.is_alive():
			return
		var shield_amount: int = roundi(float(source.max_health) * 0.10)
		if shield_amount <= 0:
			return
		var granted: int = source.grant_shield(shield_amount)
		source.shield_expiry_turn = maxi(source.shield_expiry_turn, battle.turn_number + 2)
		battle._emit_event(
			"winter_blizzard_hymn_shield",
			String(source.actor_id),
			String(source.actor_id),
			"shield=%d" % granted,
			{"shield": granted}
		)
	elif intent.action_id == "snow_bolt":
		for actor_id in battle.actors:
			var target = battle.actors[actor_id]
			if target.team == "player" and target.is_alive() and intent.affected_cells.has(target.cell):
				target.defense_penalty = maxi(target.defense_penalty, 70)
				target.defense_penalty_expiry_turn = maxi(target.defense_penalty_expiry_turn, battle.turn_number + 2)
				battle._emit_event(
					"winter_snow_bolt_chill",
					intent.source_actor_id,
					String(target.actor_id),
					"def_down=70 expires=%d" % target.defense_penalty_expiry_turn
				)


static func resolve_glacier_bulwark(battle, intent) -> void:
	var source = battle.actors.get(intent.source_actor_id)
	if source == null or not source.is_alive():
		intent.cancel("source_defeated")
		return
	var recipient = source
	if intent.target_mode == BattleIntentScript.TargetMode.ACTOR_LOCKED:
		recipient = battle.actors.get(intent.target_actor_id)
		if recipient == null or not recipient.is_alive() or recipient.team != "enemy":
			intent.cancel("bulwark_target_gone")
			return
		if GridRulesScript.manhattan_distance(source.cell, recipient.cell) > 2:
			intent.cancel("bulwark_out_of_range")
			return
	if recipient.shield > 0:
		intent.cancel("bulwark_already_shielded")
		return
	var granted: int = recipient.grant_shield(intent.damage)
	recipient.shield_expiry_turn = battle.turn_number + 2
	if source.skill_charge_max > 0:
		source.skill_charge = 0
	intent.mark_resolved()
	battle._emit_event(
		"winter_glacier_bulwark_raised",
		intent.source_actor_id,
		String(recipient.actor_id),
		"requested=%d shield=%d expires=%d" % [intent.damage, granted, recipient.shield_expiry_turn]
	)
