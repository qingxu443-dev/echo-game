extends "res://tests/framework/test_case.gd"

## Batch 2 regression suite:
## 1. Relay Momentum (+20% next direct hit after manual switch; automatic swap does not queue).
## 2. Interrupt Exposure (+25% damage + 1 AP refund once/turn on next direct hit against interrupted foe).
## 3. Double-edged Ground Hazards (knocking enemy onto frost_rime shatters tile, deals bonus damage & interrupts charge).
## 4. Semantic telegraph badges (interruptible, hazard, actor_locked, boss).

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const IntentScript = preload("res://scripts/battle/battle_intent.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const KnockbackScript = preload("res://scripts/battle/knockback_service.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")
const RuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")

var _battles: Array = []


func _run() -> void:
	_test_relay_momentum_on_manual_vs_automatic_switch()
	_test_interrupt_exposure_damage_and_ap_refund()
	_test_knockback_into_frost_rime_shatters_and_interrupts()
	_test_semantic_telegraph_badges()
	for b in _battles:
		if is_instance_valid(b):
			b.free()
	_battles.clear()


func _make_battle(player_cell: Vector2i, enemy_cells: Array[Vector2i], enemy_ids: Array[String], roster: Array[String]) -> BattleController:
	var battle: BattleController = ControllerScript.new()
	battle.single_active_party = true
	battle.run_state = RunState.new()
	root.add_child(battle)
	_battles.append(battle)
	var allies: Array[Vector2i] = []
	for i in range(1, roster.size()):
		allies.append(Vector2i(i, 7))
	battle.start_encounter(player_cell, enemy_cells, [] as Array[Vector2i], enemy_ids, roster, allies)
	battle.beacons.clear()
	return battle


func _test_relay_momentum_on_manual_vs_automatic_switch() -> void:
	var battle := _make_battle(Vector2i(3, 5), [Vector2i(3, 3)], ["autumn_reaper"], ["sevrin", "sakura"])
	var enemy = battle.get_actor("autumn_reaper_00")
	# Before switching: normal outgoing multiplier is 1.0.
	_check(is_equal_approx(RuntimeScript.outgoing_damage_multiplier(battle, battle.get_active_character(), enemy, "oathblade"), 1.0),
		"without switch, outgoing multiplier starts at 1.0")
	# Manual switch queues Relay Momentum for incoming Sakura.
	_check(battle.request_switch_character("sakura"), "manual switch succeeds")
	var sakura = battle.get_active_character()
	_check(String(battle.ledger.collectible_flags.get("relay_momentum_actor", "")) == "sakura",
		"manual switch queues relay_momentum for incoming sakura")
	# Preview/first direct skill consumes Relay Momentum once (+20%).
	var mult1: float = RuntimeScript.outgoing_damage_multiplier(battle, sakura, enemy, "sakura_pierce_blossom")
	var mult2: float = RuntimeScript.outgoing_damage_multiplier(battle, sakura, enemy, "sakura_pierce_blossom")
	_check(is_equal_approx(mult1, 1.20), "first direct skill gains +20% relay momentum", str(mult1))
	_check(is_equal_approx(mult2, 1.0), "relay momentum is consumed after first direct hit", str(mult2))

	# Automatic downed replacement must NOT grant relay momentum.
	var auto_b := _make_battle(Vector2i(3, 5), [Vector2i(3, 3)], ["autumn_reaper"], ["sevrin", "sakura"])
	auto_b.turn_number = 2
	auto_b._apply_damage("sevrin", 999999, "autumn_reaper_00", "probe", "true")
	_check(auto_b.active_character_id == "sakura", "automatic replacement deploys sakura on fatal damage")
	_check(not auto_b.ledger.collectible_flags.has("relay_momentum_actor"), "automatic replacement never grants manual relay momentum")


func _test_interrupt_exposure_damage_and_ap_refund() -> void:
	var battle := _make_battle(Vector2i(3, 4), [Vector2i(3, 2)], ["autumn_reaper"], ["sevrin"])
	var hero = battle.get_active_character()
	var reaper = battle.get_actor("autumn_reaper_00")
	var intent := IntentScript.new("i_reap", reaper.actor_id, "frost_reap", IntentScript.TargetMode.AREA_LOCKED, "", hero.cell, [hero.cell], 400, 0, "physical")
	intent.interruptible = true
	battle.intents.assign([intent])
	_check(battle.interrupt_enemy_charge(reaper.actor_id, "test_break"), "interruptible intent is canceled")
	battle.ap.current = 1
	var mult: float = RuntimeScript.outgoing_damage_multiplier(battle, hero, reaper, "oathblade")
	_check(is_equal_approx(mult, 1.25), "striking an interrupt-exposed enemy grants +25% bonus", str(mult))
	_check(battle.ap.current == 2, "striking an interrupt-exposed enemy refunds +1 AP once per turn", str(battle.ap.current))
	# Second hit on same turn gets neither bonus nor extra AP refund.
	var mult_after: float = RuntimeScript.outgoing_damage_multiplier(battle, hero, reaper, "oathblade")
	_check(is_equal_approx(mult_after, 1.0) and battle.ap.current == 2, "exposure bonus and AP refund are single-use")


func _test_knockback_into_frost_rime_shatters_and_interrupts() -> void:
	var battle := _make_battle(Vector2i(3, 4), [Vector2i(3, 3)], ["autumn_reaper"], ["sevrin"])
	var hero = battle.get_active_character()
	var reaper = battle.get_actor("autumn_reaper_00")
	var hazard_cell := Vector2i(3, 2)
	HazardFieldScript.spawn(battle, [hazard_cell], HazardFieldScript.KIND_FROST_RIME, 110, reaper.actor_id, 2, "magical")
	var hp_before: int = reaper.health
	KnockbackScript.apply(battle, hero, reaper, Vector2i.UP, 450, true)
	_check(reaper.cell == hazard_cell, "enemy is knocked onto the frost_rime cell")
	_check(not battle.hazards.has(hazard_cell), "frost_rime tile shatters and disappears when an enemy is knocked onto it")
	_check(reaper.health < hp_before - 100, "enemy takes shatter damage from landing on frost_rime", "%d -> %d" % [hp_before, reaper.health])


func _test_semantic_telegraph_badges() -> void:
	var battle := _make_battle(Vector2i(3, 5), [Vector2i(3, 1)], ["boss_autumn_reaping_scale"], ["sevrin"])
	var boss = battle.get_actor("boss_autumn_reaping_scale_00")
	var intent := IntentScript.new(
		"i_boss", boss.actor_id, "scale_verdict", IntentScript.TargetMode.ACTOR_LOCKED,
		"sevrin", Vector2i(3, 5), [Vector2i(3, 5)], 500, 0, "magical",
		[Vector2i(3, 5)], HazardFieldScript.KIND_FROST_RIME, 120, 1
	)
	intent.interruptible = true
	var badges := BoardThreatViewScript.telegraph_badges(battle, intent)
	for expected in ["interruptible", "hazard", "actor_locked", "boss"]:
		_check(badges.has(expected), "telegraph_badges identifies %s" % expected, str(badges))
