class_name SupplyFoodEffects
extends RefCounted

const DURATION := 5
const AP_GAIN := 5

## Same food refreshes its clock; distinct foods coexist multiplicatively.
static func apply(battle, actor, effect: String) -> bool:
	match effect:
		"angry_mushroom":
			actor.angry_mushroom_turns = DURATION
			_grant_ap(battle, actor)
		"enchanted_rice":
			actor.enchanted_rice_turns = DURATION
		_: return false
	battle._emit_event("food_applied", actor.actor_id, actor.actor_id, "effect=%s turns=5" % effect)
	return true

## Runs before start-of-turn hazards, then grants AP after the pool resets.
## Reserve units' clocks also advance; their shared AP grant does not require deployment.
static func tick(battle) -> void:
	for actor in battle.actors.values():
		actor.angry_mushroom_turns = maxi(0, actor.angry_mushroom_turns - 1)
		actor.enchanted_rice_turns = maxi(0, actor.enchanted_rice_turns - 1)

static func grant_turn_ap(battle) -> void:
	for actor in battle.actors.values():
		if actor.team == "player" and actor.is_available() and actor.angry_mushroom_turns > 0:
			_grant_ap(battle, actor)

static func _grant_ap(battle, actor) -> void:
	if actor.mushroom_ap_turn == battle.turn_number: return
	actor.mushroom_ap_turn = battle.turn_number
	battle.ap.food_bonus += AP_GAIN
	battle.ap.current += AP_GAIN
	battle._emit_event("food_ap_granted", actor.actor_id, "", "gain=5 ap=%d" % battle.ap.current)

static func summary(actor) -> String:
	var labels: Array[String] = []
	if actor.angry_mushroom_turns > 0:
		labels.append("怒菇%d回合·攻×2·受伤×1.2" % actor.angry_mushroom_turns)
	if actor.enchanted_rice_turns > 0:
		labels.append("糯米%d回合·免死·防×2·受伤×0.3·定身" % actor.enchanted_rice_turns)
	return " / ".join(labels)
