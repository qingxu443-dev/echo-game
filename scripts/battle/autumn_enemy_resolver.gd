class_name AutumnEnemyResolver
extends RefCounted

## 秋之境专属敌方行动与首领三阶段结算器。
## 阶段进度存入 BattleLedger.collectible_flags，天然兼容暂停/恢复存档且不改动旧档结构。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")

const AUTUMN_BOSSES: Array[String] = [
	"boss_autumn_reaping_scale",
	"boss_autumn_crimson_canopy",
	"boss_autumn_hollow_granary",
]


static func boss_phase(enemy) -> int:
	if enemy == null:
		return 1
	var ratio: float = float(enemy.health) / float(maxi(1, enemy.max_health))
	return 3 if ratio <= 0.35 else (2 if ratio <= 0.70 else 1)


static func configure_boss(battle) -> void:
	for actor in battle.actors.values():
		if actor.team != "enemy" or not AUTUMN_BOSSES.has(String(actor.archetype)):
			continue
		var phase_key: String = "autumn_boss_phase:%s" % String(actor.actor_id)
		battle.ledger.collectible_flags[phase_key] = 1
		var opening_phase := {
			"boss_autumn_reaping_scale": "初称",
			"boss_autumn_crimson_canopy": "初枫",
			"boss_autumn_hollow_granary": "闭仓",
		}
		var label: String = str(opening_phase.get(String(actor.archetype), "第一阶段"))
		battle._emit_event(
			"autumn_boss_ready", String(actor.actor_id), "",
			"boss=%s phase=%s" % [String(actor.archetype), label],
			{"phase": 1, "phase_name": label}
		)


static func on_enemy_hit(battle, enemy) -> void:
	if enemy == null or not AUTUMN_BOSSES.has(String(enemy.archetype)) or not enemy.is_alive():
		return
	var phase_key: String = "autumn_boss_phase:%s" % String(enemy.actor_id)
	var old_phase: int = int(battle.ledger.collectible_flags.get(phase_key, 1))
	var next_phase: int = boss_phase(enemy)
	if next_phase <= old_phase:
		return
	battle.ledger.collectible_flags[phase_key] = next_phase
	var labels := {
		"boss_autumn_reaping_scale": {2: "双盘失衡", 3: "终局清算"},
		"boss_autumn_crimson_canopy": {2: "落叶狂岚", 3: "赤林烬幕"},
		"boss_autumn_hollow_granary": {2: "重霜封仓", 3: "寒窖死守"},
	}
	var phase_name: String = str(labels.get(String(enemy.archetype), {}).get(next_phase, "阶段变化"))
	var phase_shield: int = 320 if next_phase == 2 else 480
	var granted: int = enemy.grant_shield(phase_shield)
	enemy.shield_expiry_turn = maxi(enemy.shield_expiry_turn, battle.turn_number + 2)
	battle._emit_event(
		"autumn_boss_phase_changed", String(enemy.actor_id), "",
		"phase=%d label=%s shield=%d health=%d/%d" % [next_phase, phase_name, granted, enemy.health, enemy.max_health],
		{"phase": next_phase, "phase_name": phase_name, "shield": granted}
	)


## 凋牧行者结算「枯野驱风」后获得 10% 最大生命护盾（持续至下一玩家回合）。
static func on_action_resolved(battle, intent) -> void:
	if intent == null or intent.action_id != "wither_herding":
		return
	if intent.state != BattleIntentScript.IntentState.RESOLVED:
		return
	var source = battle.actors.get(intent.source_actor_id)
	if source == null or not source.is_alive():
		return
	var shield_amount: int = roundi(float(source.max_health) * 0.10)
	if shield_amount <= 0:
		return
	var granted: int = source.grant_shield(shield_amount)
	source.shield_expiry_turn = maxi(source.shield_expiry_turn, battle.turn_number + 2)
	battle._emit_event(
		"autumn_wither_herding_shield",
		String(source.actor_id),
		String(source.actor_id),
		"shield=%d" % granted,
		{"shield": granted}
	)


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
