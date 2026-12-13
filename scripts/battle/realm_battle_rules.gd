class_name RealmBattleRules
extends RefCounted

## 区域专属战斗律令与四时花露被动祈福：
## - `spring`（春生律）：每第 3 个玩家回合开始时，当前上场队员回复 5% 最大生命。
## - `summer`（夏烈律）：第 2 回合起，双方直接攻击伤害每回合 +5%（上限 +25%）。
## - `autumn`（秋肃律）：攻击生命低于 35% 的敌人直接伤害 +15%；击碎霜痕使当前角色 +1 终结能量。
## - `winter`（冬凛律）：回合结束时若当前角色持盾，下回合首次直伤 +12%；击碎冰棱获 60 点护盾。
## - `finale`（四时回响律）：每回合按春→夏→秋→冬轮转激活一季共鸣加持。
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
	"winter": {
		"title": "区域律令 · 冬凛律",
		"desc": "回合末持盾则下回合首次直伤 +12%；碎冰获 60 护盾",
	},
	"finale": {
		"title": "区域律令 · 四时回响律",
		"desc": "每回合按春→夏→秋→冬轮转激活四季律令共鸣",
	},
}


static func describe(region_id: StringName) -> Dictionary:
	return REGION_LAWS.get(String(region_id), {}).duplicate(true)


static func finale_season_index(turn_number: int) -> int:
	return posmod(maxi(1, turn_number) - 1, 4)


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
	if battle == null or battle.run_state == null or battle.turn_number <= 0:
		return
	var region: StringName = battle.run_state.region_id
	if region == &"spring" and battle.turn_number % 3 == 0:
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
	elif region == &"finale":
		var f_key := "realm_law_finale_turn:%d" % battle.turn_number
		if bool(battle.ledger.collectible_flags.get(f_key, false)):
			return
		battle.ledger.collectible_flags[f_key] = true
		var f_active = battle.get_active_character()
		if f_active == null or not f_active.is_alive() or f_active.team != "player":
			return
		var cycle: int = finale_season_index(battle.turn_number)
		if cycle == 0:
			var f_heal: int = maxi(1, roundi(float(f_active.max_health) * 0.05))
			var f_res: Dictionary = HealingPipelineScript.apply(battle, f_active.actor_id, f_heal, "", "realm_law_finale_spring")
			if bool(f_res.get("healed", false)):
				battle._emit_event("realm_law_triggered", f_active.actor_id, f_active.actor_id,
					"region=finale cycle=spring effect=heal amount=%d" % int(f_res.get("healing", 0)),
					{"amount": int(f_res.get("healing", 0))})
		elif cycle == 3:
			var granted: int = f_active.grant_shield(80)
			battle._emit_event("realm_law_triggered", f_active.actor_id, f_active.actor_id,
				"region=finale cycle=winter effect=shield amount=%d" % granted,
				{"amount": granted})


static func on_player_turn_end(battle) -> void:
	if battle == null or battle.run_state == null or battle.run_state.region_id != &"winter":
		return
	var active = battle.get_active_character()
	if active != null and active.is_alive() and active.team == "player" and active.shield > 0:
		battle.ledger.collectible_flags["winter_law_primed_turn"] = battle.turn_number + 1
		battle._emit_event("realm_law_triggered", active.actor_id, active.actor_id,
			"region=winter effect=shield_primed next_turn=%d" % (battle.turn_number + 1),
			{"next_turn": battle.turn_number + 1})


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
	elif region == &"winter":
		if int(battle.ledger.collectible_flags.get("winter_law_primed_turn", -1)) == battle.turn_number:
			battle.ledger.collectible_flags.erase("winter_law_primed_turn")
			extras.append({"extra": 0.12, "cap": 0})
			battle._emit_event("realm_law_triggered", attacker.actor_id, target.actor_id,
				"region=winter effect=primed_strike bonus=12", {"bonus_pct": 12})
	elif region == &"finale":
		var cycle: int = finale_season_index(battle.turn_number)
		if cycle == 1:
			extras.append({"extra": 0.15, "cap": 0})
		elif cycle == 2:
			if float(target.health) / maxf(1.0, float(target.max_health)) < 0.35:
				extras.append({"extra": 0.15, "cap": 0})
		elif cycle == 3:
			if attacker.shield > 0:
				extras.append({"extra": 0.12, "cap": 0})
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


static func _resolve_player_recipient(battle, source_actor_id: String):
	var actor = battle.actors.get(source_actor_id)
	if actor == null or actor.team != "player" or not actor.is_alive():
		actor = battle.get_active_character()
	if actor == null or actor.team != "player" or not actor.is_alive():
		return null
	return actor


static func on_frost_shattered(battle, source_actor_id: String) -> void:
	if battle == null or battle.run_state == null:
		return
	var region: StringName = battle.run_state.region_id
	var active_autumn: bool = region == &"autumn" or (region == &"finale" and finale_season_index(battle.turn_number) == 2)
	if not active_autumn:
		return
	var actor = _resolve_player_recipient(battle, source_actor_id)
	if actor == null:
		return
	var before: int = actor.ultimate_energy
	actor.ultimate_energy = mini(actor.ultimate_energy_max, actor.ultimate_energy + 1)
	if actor.ultimate_energy > before:
		battle._emit_event("realm_law_triggered", actor.actor_id, actor.actor_id,
			"region=%s effect=frost_shatter_energy amount=1" % String(region), {"amount": 1})


static func on_ice_shattered(battle, source_actor_id: String) -> void:
	if battle == null or battle.run_state == null:
		return
	var region: StringName = battle.run_state.region_id
	var actor = _resolve_player_recipient(battle, source_actor_id)
	if actor == null:
		return
	if region == &"winter" or (region == &"finale" and finale_season_index(battle.turn_number) == 3):
		var granted: int = actor.grant_shield(60)
		battle._emit_event("realm_law_triggered", actor.actor_id, actor.actor_id,
			"region=%s effect=ice_shatter_shield amount=%d" % [String(region), granted], {"amount": granted})
	elif region == &"finale" and finale_season_index(battle.turn_number) == 2:
		var before: int = actor.ultimate_energy
		actor.ultimate_energy = mini(actor.ultimate_energy_max, actor.ultimate_energy + 1)
		if actor.ultimate_energy > before:
			battle._emit_event("realm_law_triggered", actor.actor_id, actor.actor_id,
				"region=finale effect=ice_shatter_energy amount=1", {"amount": 1})
