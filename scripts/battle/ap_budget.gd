class_name APBudget
extends RefCounted

const TEMPORARY_OVERFLOW: int = 2

static func temporary_limit(base: int) -> int:
	return base + TEMPORARY_OVERFLOW

## Deterministic AP ledger. One instance is the whole party's pool, so every
## character draws from the same numbers. Call spend only after the action is
## confirmed.

var maximum: int
var current: int
## Additional room earned by mushroom grants in this turn.
var food_bonus: int = 0

func temporary_maximum() -> int:
	return temporary_limit(maximum) + food_bonus

## Optional callback invoked whenever AP is actually spent (amount: int).
var on_spend: Callable = Callable()


func _init(ap_maximum: int = 5) -> void:
	maximum = maxi(0, ap_maximum)
	current = maximum


## 一格一格画 HUD 时该用几个格子。
##
## 直接用 `maximum` 会在临时加 AP（回声沙漏等）之后少画一格——玩家手里有 6 点、
## 界面只画 5 格；直接用 `temporary_limit` 又会在平时多画两个空格，看着像"掉了上限"。
## 所以取"正常上限"与"当前持有"的较大者，再用临时上限封顶。
func display_ceiling() -> int:
	return maxi(maximum, mini(current, temporary_limit(maximum) + food_bonus))


func reset() -> void:
	food_bonus = 0
	current = maximum


func can_spend(cost: int) -> bool:
	return cost >= 0 and current >= cost


func spend(cost: int) -> bool:
	if not can_spend(cost):
		return false
	current -= cost
	if cost > 0 and on_spend.is_valid():
		on_spend.call(cost)
	return true


## Explicit refund for a spend that was already committed. An invalid refund
## keeps the ledger untouched; only the battle controller may call this.
func refund(cost: int) -> bool:
	if cost < 0 or current + cost > maximum + food_bonus:
		return false
	current += cost
	return true


func clear() -> void:
	current = 0
