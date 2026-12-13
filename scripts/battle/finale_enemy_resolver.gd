class_name FinaleEnemyResolver
extends RefCounted

## 终焉之境专属敌方行动与最终首领「未尽之春 · 时停之核」三阶段结算器。
## 阶段进度存入 BattleLedger.collectible_flags，天然兼容暂停与恢复存档。

const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")

const FINALE_BOSSES: Array[String] = [
	"boss_finale_unending_spring",
]


static func boss_phase(enemy) -> int:
	if enemy == null:
		return 1
	var ratio: float = float(enemy.health) / float(maxi(1, enemy.max_health))
	return 3 if ratio <= 0.35 else (2 if ratio <= 0.70 else 1)


static func configure_boss(battle) -> void:
	for actor in battle.actors.values():
		if actor.team != "enemy" or not FINALE_BOSSES.has(String(actor.archetype)):
			continue
		var phase_key: String = "finale_boss_phase:%s" % String(actor.actor_id)
		battle.ledger.collectible_flags[phase_key] = 1
		var label: String = "驻春"
		battle._emit_event(
			"finale_boss_ready", String(actor.actor_id), "",
			"boss=%s phase=%s" % [String(actor.archetype), label],
			{"phase": 1, "phase_name": label}
		)


static func on_enemy_hit(battle, enemy) -> void:
	if enemy == null or not FINALE_BOSSES.has(String(enemy.archetype)) or not enemy.is_alive():
		return
	var phase_key: String = "finale_boss_phase:%s" % String(enemy.actor_id)
	var old_phase: int = int(battle.ledger.collectible_flags.get(phase_key, 1))
	var next_phase: int = boss_phase(enemy)
	if next_phase <= old_phase:
		return
	battle.ledger.collectible_flags[phase_key] = next_phase
	var labels := {
		2: "四时逆流",
		3: "花落之前",
	}
	var phase_name: String = str(labels.get(next_phase, "终末回响"))
	var phase_shield: int = 420 if next_phase == 2 else 600
	var granted: int = enemy.grant_shield(phase_shield)
	enemy.shield_expiry_turn = maxi(enemy.shield_expiry_turn, battle.turn_number + 2)
	battle._emit_event(
		"finale_boss_phase_changed", String(enemy.actor_id), "",
		"phase=%d label=%s shield=%d health=%d/%d" % [next_phase, phase_name, granted, enemy.health, enemy.max_health],
		{"phase": next_phase, "phase_name": phase_name, "shield": granted}
	)


static func on_action_resolved(battle, intent) -> void:
	if intent == null or intent.state != BattleIntentScript.IntentState.RESOLVED:
		return
	if intent.action_id == "arbiter_decree":
		var source = battle.actors.get(intent.source_actor_id)
		if source == null or not source.is_alive():
			return
		var shield_amount: int = roundi(float(source.max_health) * 0.10)
		if shield_amount <= 0:
			return
		var granted: int = source.grant_shield(shield_amount)
		source.shield_expiry_turn = maxi(source.shield_expiry_turn, battle.turn_number + 2)
		battle._emit_event(
			"finale_arbiter_decree_shield",
			String(source.actor_id),
			String(source.actor_id),
			"shield=%d" % granted,
			{"shield": granted}
		)
