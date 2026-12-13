class_name CollectibleSynergyRuntime
extends RefCounted

## 藏品流派连携与新规则藏品的战斗侧结算：
## - `on_battle_start`: 磐守/深响开战护盾、焚锋4件暴击、磐守4件治疗加成。
## - `outgoing_extras`: 焚锋/深响/踏霜长靴/四时汇流伤害加成。
## - `on_manual_switch`: 换手铃铎 & 瞬息 2件主动切人返 1 AP。
## - `on_enemy_interrupted`: 镇律 2/4件 & 破律印章打断追加魔法伤害与回能/护盾。
## - `post_battle_coin_bonus`: 权衡 2/4件战后花钿加成。

const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const SkillRegistryScript = preload("res://scripts/battle/skill_registry.gd")

const PLAYER_DIRECT_ACTIONS := {
	"basic_attack": true,
	"vanguard_strike": true,
	"archer_shot": true,
}


static func _tiers(battle) -> Dictionary:
	if battle == null or battle.run_state == null or battle.run_state.collectible_ids.is_empty():
		return {}
	return SynergyCatalogScript.active_tiers(battle.run_state.collectible_ids)


static func _is_direct_combat_action(action_id: String) -> bool:
	if action_id.is_empty() or action_id.begins_with("collectible:"):
		return false
	return PLAYER_DIRECT_ACTIONS.has(action_id) or SkillRegistryScript.get_skill(StringName(action_id)) != null


static func on_battle_start(battle) -> void:
	if battle == null or battle.run_state == null or battle.run_state.collectible_ids.is_empty():
		return
	if bool(battle.ledger.collectible_flags.get("synergy_start_applied", false)):
		return
	battle.ledger.collectible_flags["synergy_start_applied"] = true
	var tiers := _tiers(battle)
	var bastion_tier := int(tiers.get(SynergyCatalogScript.SYN_BASTION, 0))
	var echo_tier := int(tiers.get(SynergyCatalogScript.SYN_ECHO, 0))
	var ember_tier := int(tiers.get(SynergyCatalogScript.SYN_EMBER, 0))
	if bastion_tier <= 0 and echo_tier <= 0 and ember_tier < 4:
		return
	var team := Shared._team_actors(battle)
	for actor in team:
		if bastion_tier >= 4:
			Shared._grant_shield(battle, actor, 160, SynergyCatalogScript.SYN_BASTION)
			actor.healing_efficiency += 12.0
		elif bastion_tier >= 2:
			Shared._grant_shield(battle, actor, 80, SynergyCatalogScript.SYN_BASTION)
		if echo_tier >= 4:
			Shared._grant_shield(battle, actor, 100, SynergyCatalogScript.SYN_ECHO)
		elif echo_tier >= 2:
			Shared._grant_shield(battle, actor, 40, SynergyCatalogScript.SYN_ECHO)
		if ember_tier >= 4:
			actor.crit_rate = minf(100.0, actor.crit_rate + 8.0)


static func outgoing_extras(battle, attacker, target, action_id: String) -> Array[Dictionary]:
	var extras: Array[Dictionary] = []
	if battle == null or battle.run_state == null or battle.run_state.collectible_ids.is_empty():
		return extras
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return extras
	if not _is_direct_combat_action(action_id):
		return extras
	var tiers := _tiers(battle)
	var ember_tier := int(tiers.get(SynergyCatalogScript.SYN_EMBER, 0))
	if ember_tier >= 4:
		extras.append({"extra": 0.16, "cap": 0})
	elif ember_tier >= 2:
		extras.append({"extra": 0.08, "cap": 0})
	var echo_tier := int(tiers.get(SynergyCatalogScript.SYN_ECHO, 0))
	if echo_tier >= 4:
		extras.append({"extra": 0.12, "cap": 0})
	elif echo_tier >= 2:
		extras.append({"extra": 0.06, "cap": 0})
	if Shared.owns(battle, &"col_season_convergence") and not tiers.is_empty():
		extras.append({"extra": 0.06 * float(tiers.size()), "cap": 0})
	var boots_key := "hazard_walker_buff:%s" % attacker.actor_id
	if Shared.owns(battle, &"col_hazard_walker_boots") and bool(battle.ledger.collectible_flags.get(boots_key, false)):
		battle.ledger.collectible_flags[boots_key] = false
		extras.append({"extra": 0.15, "cap": 150})
	return extras


static func on_manual_switch(battle, to_actor_id: String) -> void:
	if battle == null or battle.run_state == null:
		return
	var limit: int = battle.ap.temporary_maximum()
	if Shared.owns(battle, &"col_relay_catalyst_bell") and not bool(battle.ledger.collectible_flags.get("relay_catalyst_bell_used", false)):
		battle.ledger.collectible_flags["relay_catalyst_bell_used"] = true
		if battle.ap.current < limit:
			battle.ap.current = mini(limit, battle.ap.current + 1)
			battle._emit_event("collectible_effect_resolved", to_actor_id, to_actor_id,
				"collectible=col_relay_catalyst_bell effect=temporary_ap amount=1", {"amount": 1})
		return
	var tiers := _tiers(battle)
	if int(tiers.get(SynergyCatalogScript.SYN_TEMPO, 0)) >= 2 and not bool(battle.ledger.collectible_flags.get("synergy_tempo_ap_refunded", false)):
		battle.ledger.collectible_flags["synergy_tempo_ap_refunded"] = true
		if battle.ap.current < limit:
			battle.ap.current = mini(limit, battle.ap.current + 1)
			battle._emit_event("collectible_effect_resolved", to_actor_id, to_actor_id,
				"collectible=syn_tempo effect=temporary_ap amount=1", {"amount": 1})


static func on_enemy_interrupted(battle, enemy, source_actor_id: String) -> void:
	if battle == null or battle.run_state == null or enemy == null or not enemy.is_alive():
		return
	var tiers := _tiers(battle)
	var control_tier := int(tiers.get(SynergyCatalogScript.SYN_CONTROL, 0))
	if control_tier >= 2:
		var ctrl_key := "synergy_control_turn:%d" % battle.turn_number
		if not bool(battle.ledger.collectible_flags.get(ctrl_key, false)):
			battle.ledger.collectible_flags[ctrl_key] = true
			var c_before: int = enemy.health
			battle._apply_damage(enemy.actor_id, 100, source_actor_id, "collectible:syn_control", "magical")
			var c_applied: int = maxi(0, c_before - enemy.health)
			battle._emit_event("collectible_effect_resolved", source_actor_id, enemy.actor_id,
				"collectible=syn_control effect=interrupt_damage amount=%d" % c_applied,
				{"amount": c_applied})
			if control_tier >= 4:
				for actor in Shared._team_actors(battle):
					Shared._grant_shield(battle, actor, 60, SynergyCatalogScript.SYN_CONTROL)
	if Shared.owns(battle, &"col_echo_breaker_seal") and enemy.is_alive():
		var seal_key := "echo_breaker_turn:%d" % battle.turn_number
		if not bool(battle.ledger.collectible_flags.get(seal_key, false)):
			battle.ledger.collectible_flags[seal_key] = true
			var s_before: int = enemy.health
			battle._apply_damage(enemy.actor_id, 120, source_actor_id, "collectible:col_echo_breaker_seal", "magical")
			var s_applied: int = maxi(0, s_before - enemy.health)
			var active = battle.get_active_character()
			if active != null and active.team == "player" and active.is_alive():
				active.ultimate_energy = mini(active.ultimate_energy_max, active.ultimate_energy + 1)
			battle._emit_event("collectible_effect_resolved", source_actor_id, enemy.actor_id,
				"collectible=col_echo_breaker_seal effect=interrupt_seal amount=%d" % s_applied,
				{"amount": s_applied})


static func post_battle_coin_bonus(run, base_coins: int) -> int:
	if run == null or run.collectibles.is_empty():
		return 0
	var tiers := SynergyCatalogScript.active_tiers(run.collectibles)
	var scale_tier := int(tiers.get(SynergyCatalogScript.SYN_SCALE, 0))
	if scale_tier >= 4:
		return roundi(float(base_coins) * 0.30) + 15
	if scale_tier >= 2:
		return roundi(float(base_coins) * 0.15)
	return 0
