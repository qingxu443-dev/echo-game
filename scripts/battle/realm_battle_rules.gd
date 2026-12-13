class_name RealmBattleRules
extends RefCounted

## 区域专属战斗律令与四时花露被动祈福：
## - `spring`（春生律）：每第 3 个玩家回合开始时，当前上场队员回复 5% 最大生命。
## - `summer`（夏烈律）：第 2 回合起，我方直接攻击伤害每回合 +5%（上限 +25%）。
## - `autumn`（秋肃律）：攻击生命低于 35% 的敌人直接伤害 +15%；击碎霜痕使当前角色 +1 终结能量。
## 默认 `run_state.region_id == &""` 时完全不触发，保证非远征/独立单元测试零回归。

const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")
const SkillRegistryScript = preload("res://scripts/battle/skill_registry.gd")

const PLAYER_DIRECT_ACTIONS := {
	"basic_attack": true,
	"vanguard_strike": true,
	"archer_shot": true,
}

const REGION_LAWS := {
	"spring": {
		"title": "区域律令 · 春生律",
		"desc": "每 3 回合开始，当前上场角色回复 5% 最大生命",
	},
	"summer": {
		"title": "区域律令 · 夏烈律",
		"desc": "第 2 回合起双方直接伤害每回合 +5%（上限 +25%）",
	},
	"autumn": {
		"title": "区域律令 · 秋肃律",
		"desc": "斩杀低于 35% 生命敌人 +15%；碎霜 +1 终结能量",
	},
}


static func describe(region_id: StringName) -> Dictionary:
	return REGION_LAWS.get(String(region_id), {}).duplicate(true)


static func _is_combat_action(action_id: String) -> bool:
	if action_id.is_empty() or action_id.begins_with("collectible:") or action_id.begins_with("hazard_"):
		return false
	return PLAYER_DIRECT_ACTIONS.has(action_id) or SkillRegistryScript.get_skill(StringName(action_id)) != null


static func on_battle_start(battle) -> void:
	if battle == null or battle.run_state == null:
		return
	var dew: Dictionary = battle.run_state.dew_snapshot
	if dew.is_empty() or bool(battle.ledger.collectible_flags.get("dew_blessing_applied", false)):
		return
	battle.ledger.collectible_flags["dew_blessing_applied"] = true
	var bonuses: Dictionary = DewRulesScript.battle_bonuses(dew)
	var hp_pct: float = float(bonuses.get("hp_pct", 0.0))
	var atk_pct: float = float(bonuses.get("atk_pct", 0.0))
	var def_pct: float = float(bonuses.get("def_pct", 0.0))
	var mres_pct: float = float(bonuses.get("mres_pct", 0.0))
	if hp_pct <= 0.0 and atk_pct <= 0.0 and def_pct <= 0.0 and mres_pct <= 0.0:
		return
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor == null or actor.team != "player":
			continue
		if hp_pct > 0.0:
			var add_hp: int = maxi(1, roundi(float(actor.max_health) * hp_pct))
			actor.max_health += add_hp
			if actor.health > 0:
				actor.health = mini(actor.max_health, actor.health + add_hp)
		if atk_pct > 0.0:
			actor.attack += maxi(1, roundi(float(actor.attack) * atk_pct))
		if def_pct > 0.0:
			actor.defense += maxi(1, roundi(float(actor.defense) * def_pct))
		if mres_pct > 0.0:
			actor.magic_resistance += maxi(1, roundi(float(actor.magic_resistance) * mres_pct))


static func on_player_turn_start(battle) -> void:
	if battle == null or battle.run_state == null or battle.run_state.region_id != &"spring":
		return
	if battle.turn_number <= 0 or battle.turn_number % 3 != 0:
		return
	var key := "realm_law_spring_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(key, false)):
		return
	battle.ledger.collectible_flags[key] = true
	var active = battle.get_active_character()
	if active == null or not active.is_alive() or active.team != "player":
		return
	var amount: int = maxi(1, roundi(float(active.max_health) * 0.05))
	var res: Dictionary = HealingPipelineScript.apply(battle, active.actor_id, amount, "", "realm_law_spring")
	if bool(res.get("healed", false)):
		battle._emit_event("realm_law_triggered", active.actor_id, active.actor_id,
			"region=spring effect=heal amount=%d" % int(res.get("healing", 0)),
			{"amount": int(res.get("healing", 0))})


static func outgoing_extras(battle, attacker, target, action_id: String) -> Array[Dictionary]:
	var extras: Array[Dictionary] = []
	if battle == null or battle.run_state == null or battle.run_state.region_id == &"":
		return extras
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return extras
	if not _is_combat_action(action_id):
		return extras
	var region: StringName = battle.run_state.region_id
	if region == &"summer" and battle.turn_number >= 2:
		var ramp: float = minf(0.25, float(battle.turn_number - 1) * 0.05)
		if ramp > 0.0:
			extras.append({"extra": ramp, "cap": 0})
	elif region == &"autumn":
		var ratio: float = float(target.health) / maxf(1.0, float(target.max_health))
		if ratio < 0.35:
			extras.append({"extra": 0.15, "cap": 0})
	return extras


static func incoming_summer_multiplier(battle, attacker, target, action_id: String) -> float:
	if battle == null or battle.run_state == null or battle.run_state.region_id != &"summer":
		return 1.0
	if battle.turn_number < 2 or attacker == null or target == null:
		return 1.0
	if attacker.team != "enemy" or target.team != "player":
		return 1.0
	if action_id.is_empty() or action_id.begins_with("collectible:") or action_id.begins_with("hazard_"):
		return 1.0
	return 1.0 + minf(0.25, float(battle.turn_number - 1) * 0.05)


static func on_frost_shattered(battle, source_actor_id: String) -> void:
	if battle == null or battle.run_state == null or battle.run_state.region_id != &"autumn":
		return
	var actor = battle.actors.get(source_actor_id)
	if actor == null or actor.team != "player" or not actor.is_alive():
		actor = battle.get_active_character()
	if actor == null or actor.team != "player" or not actor.is_alive():
		return
	var before: int = actor.ultimate_energy
	actor.ultimate_energy = mini(actor.ultimate_energy_max, actor.ultimate_energy + 1)
	if actor.ultimate_energy > before:
		battle._emit_event("realm_law_triggered", actor.actor_id, actor.actor_id,
			"region=autumn effect=frost_shatter_energy amount=1", {"amount": 1})
