extends RefCounted

## Battle-side runtime for passive SpringRun collectibles.
##
## AP 上限一律读 `ap.temporary_maximum()`，不要自己用 `temporary_limit(maximum)`：
## 食物（愤怒蘑菇）会往同一个池子里加 `food_bonus`，写成 `limit` 的话，池子被食物
## 撑高之后这两处会把 +1 AP 当成"已满"直接吞掉。
## All state lives in BattleLedger so suspended fights resume without replaying a proc.

const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

## Pure preview of the flat reduction, shared with telegraph calculation.
## This function never mutates trigger budgets or actor state.

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const RulesDefense = preload("res://scripts/battle/spring_collectible_rules_defense.gd")
const RulesAction = preload("res://scripts/battle/spring_collectible_rules_action.gd")
const RulesAdvanced = preload("res://scripts/battle/spring_collectible_rules_advanced.gd")
const RulesEndless = preload("res://scripts/battle/spring_collectible_rules_endless.gd")
const SummerRuntime = preload("res://scripts/battle/summer_collectible_battle_runtime.gd")
const AutumnRuntime = preload("res://scripts/battle/autumn_collectible_battle_runtime.gd")
const WinterRuntime = preload("res://scripts/battle/winter_collectible_battle_runtime.gd")
const FinaleRuntime = preload("res://scripts/battle/finale_collectible_battle_runtime.gd")
const TacticalSynergyScript = preload("res://scripts/battle/tactical_synergy.gd")
const SynergyRuntimeScript = preload("res://scripts/battle/collectible_synergy_runtime.gd")
const RealmBattleRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")


static func preview_incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0) -> int:
	if target == null or target.team != "player" or raw_amount <= 0:
		return 0
	var no_additional_reductions: Array[int] = []
	var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_additional_reductions, crit_multiplier)
	var reduction: int = 0
	if Shared.owns(battle, &"col_cracked_porcelain") and not bool(battle.ledger.collectible_triggered.get("col_cracked_porcelain", false)):
		if preview >= ceili(float(target.max_health) * 0.20):
			reduction += mini(300, roundi(float(preview) * 0.30))
	if attacker != null and attacker.team == "enemy" and bool(battle.ledger.collectible_flags.get("silent_judgment_weakened:%s" % attacker.actor_id, false)):
		reduction += roundi(float(preview) * 0.30)
	if Shared.owns(battle, &"col_rootbound_stone") and attacker != null and attacker.team == "enemy":
		var moved_key: String = "rootbound_moved_turn:%s" % target.actor_id
		if int(battle.ledger.collectible_flags.get(moved_key, -1)) != battle.turn_number:
			var reduced_by_actor: Dictionary = battle.ledger.collectible_flags.get("rootbound_reduced", {})
			var actor_record: Dictionary = reduced_by_actor.get(target.actor_id, {})
			var already: int = int(actor_record.get("amount", 0)) if int(actor_record.get("turn", -1)) == battle.turn_number else 0
			var remaining: int = maxi(0, 180 - already)
			reduction += mini(remaining, roundi(float(preview) * 0.15))
	if Shared.owns(battle, &"col_disgraced_will") and int(battle.ledger.collectible_flags.get("disgraced_will_until", -1)) >= battle.turn_number:
		reduction += roundi(float(preview) * 0.10)
	if Shared.owns(battle, &"col_scales_of_worlds") and int(battle.ledger.collectible_flags.get("scales_of_worlds_until", -1)) >= battle.turn_number:
		reduction += roundi(float(preview) * 0.12)
	reduction += SummerRuntime.preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier)
	reduction += AutumnRuntime.preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier)
	reduction += WinterRuntime.preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier)
	return reduction


## Commit the reductions selected by the pure preview. State is changed only
## when the actual hit resolves, never while the telegraph is being drawn.



static func incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0, action_id: String = "", resolving_intent_id: String = "") -> int:
	var reduction: int = preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier)
	if reduction <= 0 or target == null:
		return 0
	var no_additional_reductions: Array[int] = []
	var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_additional_reductions, crit_multiplier)
	if attacker != null and attacker.team == "enemy":
		var weakened_key: String = "silent_judgment_weakened:%s" % attacker.actor_id
		var active_key: String = "silent_judgment_active_intent:%s" % attacker.actor_id
		if bool(battle.ledger.collectible_flags.get(weakened_key, false)):
			var token: String = resolving_intent_id if not resolving_intent_id.is_empty() else action_id
			var active_token: String = str(battle.ledger.collectible_flags.get(active_key, ""))
			if active_token.is_empty() or active_token == token:
				if active_token.is_empty():
					battle.ledger.collectible_flags[active_key] = token
					battle._emit_event("collectible_effect_resolved", attacker.actor_id, target.actor_id,
						"collectible=col_silent_judgment effect=weakened_attack amount=30")
				if resolving_intent_id.is_empty():
					battle.ledger.collectible_flags.erase(weakened_key)
					battle.ledger.collectible_flags.erase(active_key)
	if Shared.owns(battle, &"col_cracked_porcelain") and not bool(battle.ledger.collectible_triggered.get("col_cracked_porcelain", false)):
		if preview >= ceili(float(target.max_health) * 0.20):
			var porcelain_reduction: int = mini(300, roundi(float(preview) * 0.30))
			if porcelain_reduction > 0:
				battle.ledger.collectible_triggered["col_cracked_porcelain"] = true
				battle.ledger.collectible_flags["cracked_porcelain_healing_penalty"] = true
				battle._emit_event("collectible_effect_resolved", "", target.actor_id,
					"collectible=col_cracked_porcelain effect=damage_reduction amount=%d" % porcelain_reduction,
					{"amount": porcelain_reduction})
	if Shared.owns(battle, &"col_rootbound_stone") and attacker != null and attacker.team == "enemy":
		var moved_key: String = "rootbound_moved_turn:%s" % target.actor_id
		if int(battle.ledger.collectible_flags.get(moved_key, -1)) != battle.turn_number:
			var reduced_by_actor: Dictionary = battle.ledger.collectible_flags.get("rootbound_reduced", {})
			var actor_record: Dictionary = reduced_by_actor.get(target.actor_id, {})
			var already: int = int(actor_record.get("amount", 0)) if int(actor_record.get("turn", -1)) == battle.turn_number else 0
			var remaining: int = maxi(0, 180 - already)
			var rootbound_reduction: int = mini(remaining, roundi(float(preview) * 0.15))
			if rootbound_reduction > 0:
				reduced_by_actor[target.actor_id] = {"turn": battle.turn_number, "amount": already + rootbound_reduction}
				battle.ledger.collectible_flags["rootbound_reduced"] = reduced_by_actor
				battle._emit_event("collectible_effect_resolved", "", target.actor_id,
					"collectible=col_rootbound_stone effect=damage_reduction amount=%d" % rootbound_reduction,
					{"amount": rootbound_reduction})
	SummerRuntime.commit_incoming_reduction(battle, target, attacker,
		SummerRuntime.preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier))
	AutumnRuntime.commit_incoming_reduction(battle, target, attacker,
		AutumnRuntime.preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier))
	WinterRuntime.commit_incoming_reduction(battle, target, attacker,
		WinterRuntime.preview_incoming_flat_reduction(battle, target, attacker, raw_amount, damage_type, crit_multiplier))
	return reduction



static func on_event(battle, event: Dictionary) -> void:
	if battle.run_state == null:
		return
	match str(event.get("type", "")):
		"battle_started":
			RulesDefense._apply_blood_contract_start(battle)
			RulesAction._apply_borrowed_sun_start(battle)
			RulesAction._apply_black_spring_start(battle)
			SynergyRuntimeScript.on_battle_start(battle)
			RealmBattleRulesScript.on_battle_start(battle)
		"damage_applied":
			RulesAdvanced._track_outside_mirror(battle, event)
			RulesDefense._resolve_blood_contract_depletion(battle, event)
			RulesAction._apply_last_petals(battle, event)
			RulesAction._apply_copper_choir(battle, event)
			RulesAction._apply_red_thread_engine(battle, event)
			RulesAction._apply_skewed_astrolabe_action(battle, event, "attack")
			RulesAction._apply_clockwork_action(battle, event, "attack")
			RulesAction._apply_prisoner_chain(battle, event)
			RulesAction._track_scales_of_worlds(battle, event, "attack")
			RulesAction._track_kill_source(battle, event)
			RulesAdvanced._apply_predator_line(battle, event)
		"status_applied":
			RulesAction._apply_broken_mask(battle, event)
			RulesAction._apply_myriad_shard(battle, event)
			RulesAdvanced._apply_black_sun_fragment(battle, event)
			if Shared._is_controlled(battle, str(event.get("target_id", ""))):
				RulesAction._track_scales_of_worlds(battle, event, "control")
		"status_expired":
			RulesAdvanced._apply_warmth_flask(battle, event)
		"member_downed":
			RulesAction._apply_downed_collectibles(battle, event)
		"enemy_skill_interrupted":
			RulesDefense._apply_stopped_watch(battle, event)
			RulesAction._apply_opening_theatre(battle, event)
			RulesAdvanced._apply_silent_judgment(battle, event)
			RulesAction._track_scales_of_worlds(battle, event, "control")
		"enemy_action_resolved", "enemy_action_missed":
			RulesAdvanced._clear_silent_judgment_action(battle, event)
		"turn_ended":
			RulesDefense._arm_pierced_coin(battle, event)
			RulesAdvanced._settle_mirror_tax(battle)
			RulesAdvanced._expire_outside_mirror(battle, event)
			RulesAdvanced._apply_final_moment_end_turn(battle)
			RulesAdvanced._restore_final_moment_ap_cap(battle)
			RulesEndless._expire_endless_equation_bonus(battle)
		"player_turn_started":
			Shared.prune_turn_scoped_flags(battle)
			RulesDefense._resolve_pierced_coin(battle)
			RulesAdvanced._apply_final_moment_ap_penalty(battle)
			RulesAction._apply_stillwater_formation(battle)
			RulesAction._apply_iron_weather(battle)
			RulesAction._resolve_borrowed_sun(battle)
			battle.ledger.collectible_flags["clockwork_actions:%d" % battle.turn_number] = {}
		"healing_applied":
			RulesDefense._apply_shared_cup(battle, event)
			RulesDefense._apply_undying_stoneheart(battle, event)
			RulesAction._apply_fate_spindle(battle, event)
			RulesAction._track_scales_of_worlds(battle, event, "healing")
			RulesAction._track_black_spring_healing(battle, event)
		"oath_shield_applied":
			RulesAction._track_scales_of_worlds(battle, event, "shield")
		"battle_victory":
			RulesAdvanced._settle_mirror_tax(battle)
			RulesAdvanced._apply_final_moment_end_turn(battle)
			RulesDefense._apply_moon_bandage(battle)
			RulesAction._apply_black_spring_cost(battle)
			RulesAction._apply_disgraced_will_cost(battle)
		"battle_defeat":
			RulesAdvanced._settle_mirror_tax(battle)
			RulesAdvanced._apply_final_moment_end_turn(battle)
		"actor_moved":
			var moved_actor = battle.actors.get(str(event.get("actor_id", "")))
			if moved_actor != null and moved_actor.team == "player":
				battle.ledger.collectible_flags["rootbound_moved_turn:%s" % moved_actor.actor_id] = battle.turn_number
				battle.ledger.collectible_flags["moved_turn:%s" % moved_actor.actor_id] = battle.turn_number
				if int(event.get("steps", 0)) >= 2 and Shared.owns(battle, &"col_silent_spur"):
					battle.ledger.collectible_flags["silent_spur_ready:%s" % moved_actor.actor_id] = true
				RulesAction._apply_skewed_astrolabe_action(battle, event, "move")
				RulesAction._apply_clockwork_action(battle, event, "move")
		"skill_resolved":
			RulesAdvanced._apply_echo_shell(battle, event)
			RulesAction._apply_skewed_astrolabe_action(battle, event, "skill")
			RulesAction._apply_clockwork_action(battle, event, "skill")
			RulesAction._apply_second_shadow(battle, event)
			RulesAdvanced._apply_shared_pulse(battle, event)
		"actor_defeated":
			RulesAction._apply_hungry_blade_kill(battle, event)
			RulesAdvanced._apply_chain_of_marks(battle, event)
			RulesAdvanced._apply_cinder_rebirth(battle, event)
			RulesAdvanced._apply_gravity_well(battle, event)
	SummerRuntime.on_event(battle, event)
	AutumnRuntime.on_event(battle, event)
	WinterRuntime.on_event(battle, event)
	FinaleRuntime.on_event(battle, event)



## 描述里写了「额外伤害上限 N」的藏品，这里登记同一份数字。
##
## 上限约束的是**这件藏品额外贡献的那部分伤害**，不是总伤害：伤害管线先按倍率
## 放大，再把超出基础值的部分截到上限之和。多件藏品同时生效时按各自上限相加，
## 与乘区是乘积还是和无关，也不会因为结算顺序不同而变。
##
## 只登记描述明确给了上限的来源。没写上限的（终结时刻、无尽算式、空王座、失冠
## 遗嘱、零之冠、铁雨仪、饥饿之刃、借来的太阳、镜税）保持无上限，不要在这里
## 替设计补数字。
const OUTGOING_DAMAGE_CAPS: Dictionary = {
	&"col_silent_spur": 120,
	&"col_hunters_lens": 120,
	&"col_broken_mask": 160,
	&"col_opening_theatre": 220,
	&"col_flaw_theater": 220,
	&"col_red_thread_engine": 180,
	&"col_skewed_astrolabe": 180,
	&"col_burning_contract": 240,
}

## 旧存档的易伤键没有来源段，认不出是哪一件；按四件里最大的上限兜底，
## 既不让旧档绕过上限，也不至于把一次正常命中截得太狠。
const LEGACY_VULNERABILITY_CAP: int = 220


## 本击所有藏品加成的「额外比例」清单。每项形如 `{extra: 0.12, cap: 120}`，
## `cap == 0` 表示这一项没有上限。
##
## 一次性标记的消费都发生在这里（马刺、星盘、易伤、猎手镜片预算、燃命契约的
## 扣血），所以每击只能调用一次；下面的两个入口各调一次，不要在同一击里都调。
static func _outgoing_extras(battle, attacker, target, action_id: String) -> Array[Dictionary]:
	var extras: Array[Dictionary] = []
	if action_id.begins_with("collectible:"):
		return extras
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return extras
	if Shared.owns(battle, &"col_final_moment") and int(battle.ledger.collectible_flags.get("final_moment_damage_turn", -1)) == battle.turn_number:
		extras.append({"extra": 0.25, "cap": 0})
	if Shared.owns(battle, &"col_endless_equation") and int(battle.ledger.collectible_flags.get("endless_equation_damage_bonus_turn", -1)) == battle.turn_number:
		extras.append({"extra": 0.12, "cap": 0})
	var mirror_skill: String = str(battle.ledger.collectible_flags.get("mirror_tax_active_skill_id", ""))
	if Shared.owns(battle, &"col_mirror_tax") and bool(battle.ledger.collectible_flags.get("mirror_tax_boosted", false)) and not mirror_skill.is_empty() and (action_id == mirror_skill or action_id.contains(mirror_skill)):
		extras.append({"extra": 0.15, "cap": 0})
	if Shared.owns(battle, &"col_hungry_blade"):
		extras.append({"extra": 0.12, "cap": 0})
	if Shared.owns(battle, &"col_borrowed_sun") and battle.turn_number <= 2:
		extras.append({"extra": 0.20, "cap": 0})
	if Shared.owns(battle, &"col_empty_throne"):
		var stacks: int = mini(2, int(battle.ledger.collectible_flags.get("empty_throne_stacks", 0)))
		if stacks > 0:
			extras.append({"extra": 0.12 * stacks, "cap": 0})
	if Shared.owns(battle, &"col_disgraced_will") and int(battle.ledger.collectible_flags.get("disgraced_will_until", -1)) >= battle.turn_number:
		extras.append({"extra": 0.18, "cap": 0})
	if Shared.owns(battle, &"col_scales_of_worlds") and int(battle.ledger.collectible_flags.get("scales_of_worlds_until", -1)) >= battle.turn_number:
		extras.append({"extra": 0.18, "cap": 0})
	if Shared.owns(battle, &"col_crown_of_zero") and int(battle.ledger.collectible_flags.get("crown_zero_until", -1)) >= battle.turn_number:
		extras.append({"extra": 0.25, "cap": 0})
	if Shared.owns(battle, &"col_iron_weather") and int(battle.ledger.collectible_flags.get("iron_weather_buff_turn", -1)) == battle.turn_number:
		extras.append({"extra": 0.10, "cap": 0})
	var spur_key: String = "silent_spur_ready:%s" % attacker.actor_id
	if Shared.owns(battle, &"col_silent_spur") and bool(battle.ledger.collectible_flags.get(spur_key, false)):
		extras.append({"extra": 0.12, "cap": int(OUTGOING_DAMAGE_CAPS[&"col_silent_spur"])})
		battle.ledger.collectible_flags[spur_key] = false
	var skewed_key: String = "skewed_astrolabe_ready:%s" % attacker.actor_id
	if Shared.owns(battle, &"col_skewed_astrolabe") and bool(battle.ledger.collectible_flags.get(skewed_key, false)):
		extras.append({"extra": 0.20, "cap": int(OUTGOING_DAMAGE_CAPS[&"col_skewed_astrolabe"])})
		battle.ledger.collectible_flags[skewed_key] = false
	# 易伤按来源分键、键里带回合号：只结算本回合的键，过期键顺手清掉。
	# 旧档键没有回合段，按当前回合处理，保证旧存档仍能正常消费。
	# 每个来源单独成项，这样「每件藏品各自的上限」才有意义：两件同时生效时
	# 各自截各自的，而不是把两份加成加起来再套一个上限。
	var consumed_vulnerabilities: Array[String] = []
	var consumed_chain: bool = false
	for raw_key in battle.ledger.collectible_flags.keys():
		var key: String = str(raw_key)
		if not key.begins_with("collectible_vulnerability:"):
			continue
		var parsed: Dictionary = Shared.parse_vulnerability_key(key)
		if str(parsed.get("target", "")) != target.actor_id:
			continue
		var key_turn: int = int(parsed.get("turn", -1))
		if key_turn >= 0 and key_turn != battle.turn_number:
			Shared.expire_vulnerability(battle, key, parsed)
			continue
		var source_id: StringName = StringName(str(parsed.get("collectible", "")))
		var source_cap: int = int(OUTGOING_DAMAGE_CAPS.get(source_id, LEGACY_VULNERABILITY_CAP if bool(parsed.get("legacy", false)) else 0))
		extras.append({"extra": float(battle.ledger.collectible_flags[raw_key]), "cap": source_cap})
		consumed_vulnerabilities.append(key)
		if source_id == &"col_chain_of_marks" or bool(parsed.get("legacy", false)):
			consumed_chain = true
	if not consumed_vulnerabilities.is_empty():
		for key in consumed_vulnerabilities:
			battle.ledger.collectible_flags.erase(key)
		if consumed_chain:
			battle.ledger.collectible_flags.erase("chain_marks_target:%s" % target.actor_id)
	if Shared.owns(battle, &"col_hunters_lens") and target.skill_charge > 0:
		var action_key: String = "%s:%s:%d" % [attacker.actor_id, action_id, battle.turn_number]
		var actions: Dictionary = battle.ledger.collectible_flags.get("hunters_lens_actions", {})
		if actions.has(action_key):
			extras.append({"extra": 0.12, "cap": int(OUTGOING_DAMAGE_CAPS[&"col_hunters_lens"])})
		elif int(battle.ledger.collectible_flags.get("hunters_lens_count:%d" % battle.turn_number, 0)) < 2:
			actions[action_key] = true
			battle.ledger.collectible_flags["hunters_lens_actions"] = actions
			battle.ledger.collectible_flags["hunters_lens_count:%d" % battle.turn_number] = int(battle.ledger.collectible_flags.get("hunters_lens_count:%d" % battle.turn_number, 0)) + 1
			extras.append({"extra": 0.12, "cap": int(OUTGOING_DAMAGE_CAPS[&"col_hunters_lens"])})
	var summer_multiplier: float = SummerRuntime.outgoing_damage_multiplier(battle, attacker, target, action_id)
	if summer_multiplier > 1.0:
		extras.append({"extra": summer_multiplier - 1.0, "cap": 0})
	var autumn_multiplier: float = AutumnRuntime.outgoing_damage_multiplier(battle, attacker, target, action_id)
	if autumn_multiplier > 1.0:
		extras.append({"extra": autumn_multiplier - 1.0, "cap": 0})
	var winter_multiplier: float = WinterRuntime.outgoing_damage_multiplier(battle, attacker, target, action_id)
	if winter_multiplier > 1.0:
		extras.append({"extra": winter_multiplier - 1.0, "cap": 0})
	var finale_multiplier: float = FinaleRuntime.outgoing_damage_multiplier(battle, attacker, target, action_id)
	if finale_multiplier > 1.0:
		extras.append({"extra": finale_multiplier - 1.0, "cap": 0})
	extras.append_array(TacticalSynergyScript.consumes_outgoing_extras(battle, attacker, target, action_id))
	extras.append_array(SynergyRuntimeScript.outgoing_extras(battle, attacker, target, action_id))
	extras.append_array(RealmBattleRulesScript.outgoing_extras(battle, attacker, target, action_id))
	if Shared.owns(battle, &"col_burning_contract") and Shared._has_damage_over_time(battle, target.actor_id):
		var cost_key: String = "burning_contract_turn:%d" % battle.turn_number
		if int(battle.ledger.collectible_flags.get(cost_key, 0)) == 0:
			var cost: int = maxi(1, roundi(float(attacker.max_health) * 0.04))
			if attacker.health > cost and Shared._pay_health(battle, attacker, cost, "col_burning_contract") > 0:
				battle.ledger.collectible_flags[cost_key] = 1
				extras.append({"extra": 0.30, "cap": int(OUTGOING_DAMAGE_CAPS[&"col_burning_contract"])})
	return extras


## 本击的加成比例之和，给只关心倍率的调用方。加成是**相加**的：每件藏品的
## 描述都是一个独立百分比，相加后每件都能单独套自己的上限（见 apply_outgoing_damage）。
static func outgoing_damage_multiplier(battle, attacker, target, action_id: String) -> float:
	var total: float = 1.0
	for entry in _outgoing_extras(battle, attacker, target, action_id):
		total += float(entry.get("extra", 0.0))
	return total


## 把加成结算到具体伤害上：每一项先按基础伤害换算成绝对增量，再按它自己的
## 上限截断，最后逐项相加。这样「+12%，上限 120」在一次 5000 的命中里只多打
## 120，而不会多打 600。
static func apply_outgoing_damage(battle, attacker, target, action_id: String, base_amount: int) -> int:
	var total: int = base_amount
	for entry in _outgoing_extras(battle, attacker, target, action_id):
		var bonus: int = roundi(float(base_amount) * float(entry.get("extra", 0.0)))
		if bonus <= 0:
			continue
		var cap: int = int(entry.get("cap", 0))
		if cap > 0:
			bonus = mini(bonus, cap)
		total += bonus
	return total

## 兼容入口：实现分布在 shared 与 rules_*，外部仍通过本脚本调用。
static func owns(battle, collectible_id: StringName) -> bool:
	return Shared.owns(battle, collectible_id)


static func on_intents_planned(battle) -> void:
	RulesAdvanced.on_intents_planned(battle)
	SummerRuntime.on_intents_planned(battle)


static func activate_final_moment(battle) -> bool:
	return RulesAdvanced.activate_final_moment(battle)


static func begin_mirror_tax(battle, skill_id: StringName) -> Dictionary:
	return RulesAdvanced.begin_mirror_tax(battle, skill_id)


static func finish_mirror_tax(battle, context: Dictionary, succeeded: bool) -> void:
	RulesAdvanced.finish_mirror_tax(battle, context, succeeded)


## 无尽算式的标签记录住在 rules_endless，测试与旧调用点仍从这里进来。
static func _record_endless_equation_tag(battle, tag: String) -> void:
	RulesEndless._record_endless_equation_tag(battle, tag)
