class_name SpringRunCarry
extends RefCounted

## 战斗往返的那一段：出发时的背包快照、回来时写回的生命与装备携带。
##
## 从 `spring_run.gd` 拆出来的——那边贴着 600 行上限。规则本身很短，但注释里那条
## "不要自己再造一个 payload"的约束值得单独放着，免得下次又长出一个副本。


## Writes back what the fight left behind. Health is clamped to the run's max,
## because gear sold or lost mid-fight can shrink the ceiling.
##
## The matching outbound snapshot is SpringBattleBridge.prepare(): it carries
## `hero_unscaled_max_health` alongside `hero_max_health`, and that raw value is
## what becomes the next `carry_max_health`. A payload without it would write the
## already-scaled ceiling into the carry and scale the fragments a second time on
## the following fight, which is why there is no local "battle_payload()" here any
## more — one caller, one shape.
static func apply_payload(run, payload: Dictionary) -> void:
	if payload.has("hero_max_health"):
		run.carry_max_health = maxi(0, int(payload.get("hero_unscaled_max_health", payload["hero_max_health"])))
	if payload.has("bonus_max_health"):
		run.bonus_max_health = maxi(0, int(payload["bonus_max_health"]))
	if payload.has("carry"):
		run.battle_carry = (payload["carry"] as Dictionary).duplicate(true)
	if payload.has("hero_health"):
		run.hero_health = clampi(int(payload["hero_health"]), 1, maxi(run.effective_max_health(), int(payload.get("hero_max_health", 1))))


static func backpack(run) -> Array:
	if not run.battle_carry.has("backpack"):
		run.battle_carry["backpack"] = []
	return run.battle_carry["backpack"]


static func add_item(run, item: Dictionary) -> void:
	if item.is_empty():
		return
	backpack(run).append(item.duplicate(true))


static func remove_item(run, index: int) -> bool:
	var bag: Array = backpack(run)
	if index < 0 or index >= bag.size():
		return false
	bag.remove_at(index)
	return true
