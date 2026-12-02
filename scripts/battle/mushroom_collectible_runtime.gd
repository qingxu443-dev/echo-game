extends RefCounted

## Battle-only passive effects from the special mushroom collectibles.
## The controller keeps thin public facades so skill executors do not depend on
## this module directly.

static func trigger_rage(battle, actor_id: String, action_kind: String) -> bool:
	if battle.run_state == null or not battle.run_state.mushroom_rage_enabled:
		return false
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player" or not actor.is_alive():
		return false
	var cost: int = maxi(1, roundi(float(actor.max_health) * 0.05))
	if actor.health <= cost:
		battle._emit_event("mushroom_rage_unpaid", actor_id, actor_id,
			"action=%s required=%d health=%d" % [action_kind, cost, actor.health])
		return false
	actor.health -= cost
	actor.attack += cost
	actor.mushroom_rage_attack_bonus += cost
	battle._emit_event("mushroom_rage_triggered", actor_id, actor_id,
		"action=%s health_cost=%d attack_bonus=%d total_bonus=%d" % [
			action_kind, cost, cost, actor.mushroom_rage_attack_bonus
		],
		{"health_cost": cost, "attack_bonus": cost, "total_attack_bonus": actor.mushroom_rage_attack_bonus})
	return true


## Every successful attack action grants one shared party stack. Call only after
## all segments/targets for the action have resolved, so multi-hit skills add one.
static func trigger_war_spirit(battle, actor_id: String) -> bool:
	if battle.run_state == null or not battle.run_state.mushroom_war_spirit_enabled:
		return false
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player" or not actor.is_alive():
		return false
	var current: int = battle.run_state.mushroom_war_spirit_stacks
	if current >= 10:
		return false
	battle.run_state.mushroom_war_spirit_stacks = current + 1
	battle._emit_event("mushroom_war_spirit_stacked", actor_id, actor_id,
		"stacks=%d damage_bonus=%d%%" % [
			battle.run_state.mushroom_war_spirit_stacks,
			battle.run_state.mushroom_war_spirit_stacks * 3
		],
		{"stacks": battle.run_state.mushroom_war_spirit_stacks,
		 "damage_bonus_percent": battle.run_state.mushroom_war_spirit_stacks * 3})
	return true
