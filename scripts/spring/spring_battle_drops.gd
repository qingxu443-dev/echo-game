extends RefCounted

## 战利品与藏品候选的抽取规则：击杀掉落、战斗结束掉落、首领三选一。
##
## 这些是"这一仗值多少"的规则（§6.1、§6.2、§16.1），与战斗场景和地图场景都无关，
## 所以从 spring_battle_bridge 里拆出来单独成模块——桥接层只负责搬运，不该同时
## 承载掉落曲线；拆开之后两边都能单独读，也能各自守住 600 行预算。
##
## 种子一律由（战斗种子, 序号, 档位）拼成，同一场仗重放得到同一批掉落。


const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")

## Draws reward candidates the player does not own yet. Returns [] when every
## candidate is already owned - the caller then falls back to resources rather
## than offering a dead choice (§6.1).
static func roll_reward_choices(run, source: String, count: int, seed_value: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var candidates: Array[String] = []
	for candidate_id in SpringCollectibleCatalog.candidates_for(source, run.region_id):
		var candidate := StringName(candidate_id)
		if SpringCollectibleCatalog.is_consumable(candidate) or not run.has_collectible(candidate):
			candidates.append(candidate_id)
	if candidates.is_empty():
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|%d" % [seed_value, source, run.battles_won])
	var pool: Array[String] = candidates.duplicate()
	# 多选一（如首领三选一、护宝三选一）时，若玩家某条连携差 1 件即可激活 2/4 件，
	# 首位候选按固定种子给予 65% 流派倾向，既保证种子可复现又不影响单抽掉落。
	if count >= 2 and run != null and not run.collectibles.is_empty() and pool.size() >= 2:
		var owned_counts := SynergyCatalogScript.counts_for(run.collectibles)
		var matching: Array[int] = []
		for i in range(pool.size()):
			var fam := SynergyCatalogScript.family_of(StringName(pool[i]))
			if not fam.is_empty() and int(owned_counts.get(fam, 0)) in [1, 3]:
				matching.append(i)
		if not matching.is_empty() and rng.randf() < 0.65:
			var picked_idx: int = matching[rng.randi_range(0, matching.size() - 1)]
			var first_held: String = pool[0]
			pool[0] = pool[picked_idx]
			pool[picked_idx] = first_held
			result.append(StringName(pool[0]))
	# Partial Fisher-Yates: stable for a given seed, no duplicates in the hand.
	var start_idx: int = result.size()
	for index in range(start_idx, mini(count, pool.size())):
		var swap: int = rng.randi_range(index, pool.size() - 1)
		var held: String = pool[index]
		pool[index] = pool[swap]
		pool[swap] = held
		result.append(StringName(pool[index]))
	return result


## §6.2: the boss pool may reach a legendary, but only rarely. Rolled as its own
## gate rather than by shelf ratio - with one legendary among a dozen candidates
## the "very low probability" the document asks for would be an eighth, not a
## rarity. Falls back to the ordinary boss pool when the legendary is already
## owned, so a completed collection does not turn the slot into nothing.
const LEGENDARY_CHANCE: float = 0.06

## 击杀掉落概率，按**每个倒下的敌人**独立判定。档位 0 普通 / 1 精英 / 2 首领。
## 2026-11-29 下调过一次：主收益改为由下面那条战斗结束判定承担，击杀掉落只作为
## "打得细"的额外回报，不再承担主要产量。
const KILL_DROP_CHANCE := {0: 0.08, 1: 0.25, 2: 1.0}
## 战斗结束的随机藏品判定，与击杀掉落独立。这是当前的主要产出通道。
const BATTLE_END_DROP_CHANCE: float = 0.30
const BOSS_CHOICE_COUNT: int = 3


## 从战斗控制器里取出击杀名单。春之境按"每个敌人"判定掉落，所以需要每个倒下
## 敌人的档位（0 普通 / 1 精英 / 2 首领）——只报数量不够，档位不同概率不同。
static func kills_from(controller) -> Array[Dictionary]:
	var kills: Array[Dictionary] = []
	for actor_id in controller.actors:
		var actor = controller.actors[actor_id]
		if actor.team != "player" and actor._is_defeated:
			kills.append({"id": str(actor_id), "tier": actor.tier})
	return kills


## 按击杀名单逐个体判定掉落，返回一句给玩家看的说明（没掉就返回空串）。
## 种子按（战斗种子, 序号, 档位）固定，所以同一场仗重放得到同一批掉落。
static func _settle_kill_drops(run, result: Dictionary) -> String:
	var seed_value: int = int(result.get("seed", run.seed_value))
	var kills: Array = result.get("kills", [])
	var names: Array[String] = []
	for index in range(kills.size()):
		var kill: Dictionary = kills[index] if kills[index] is Dictionary else {}
		var tier: int = int(kill.get("tier", 0))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d|kill|%d|%d" % [seed_value, index, tier])
		if rng.randf() >= float(KILL_DROP_CHANCE.get(tier, 0.0)):
			continue
		var source: String = "elite" if tier >= 1 else "normal"
		var gained: StringName = _drop_one(run, source, seed_value + index)
		if gained != &"":
			names.append(run.collectible_name(gained))
	# 战斗结束的额外一次判定，和击杀掉落分开算。
	var end_rng := RandomNumberGenerator.new()
	end_rng.seed = hash("%d|battle_end|%d" % [seed_value, run.battles_won])
	if end_rng.randf() < BATTLE_END_DROP_CHANCE:
		# 用"普通+稀有"的通用池，而不是首领池——结束判定是常规产出，不该白送史诗。
		var extra: StringName = _drop_one(run, "elite", seed_value + 997)
		if extra != &"":
			names.append(run.collectible_name(extra))
	if names.is_empty():
		return ""
	return "战斗结束，获得藏品：" + "、".join(PackedStringArray(names)) + "。"


static func _drop_one(run, source: String, seed_value: int) -> StringName:
	var pool: Array[StringName] = roll_reward_choices(run, source, 1, seed_value)
	if pool.is_empty():
		return &""
	if not run.grant_collectible(pool[0]):
		return &""
	run.collectible_acquisition_note(pool[0])
	return pool[0]


## 首领的三选一。传说仍然走独立闸：中了就把它放进候选，其余两件从普通首领
## 池里补——不中的话三件都来自首领池。
static func roll_boss_choices(run, seed_value: int, count: int = BOSS_CHOICE_COUNT, place_id: StringName = &"") -> Array[StringName]:
	# 优先用结算里已经定下来的那个首领节点：地图可能在结果写入之后又推进了一层，
	# 那时 run.node_here() 已经不是这一仗打的地方，"未写之路"的减量就会算错。
	var boss_place = run.map.node(place_id) if run != null and run.map != null and not String(place_id).is_empty() else (run.node_here() if run != null else null)
	if run != null and boss_place != null and boss_place.kind == SpringPlace.Kind.BOSS and run.has_collectible(&"col_unwritten_route"):
		var route_key: String = "unwritten_route_boss_%s_layer_%d" % [String(run.region_id), boss_place.layer]
		if not bool(run.collectible_state.get(route_key, false)):
			count = maxi(1, count - 1)
			run.collectible_state[route_key] = true
	var hand: Array[StringName] = []
	var tier_rng := RandomNumberGenerator.new()
	tier_rng.seed = hash("%d|boss_tier|%d" % [seed_value, run.battles_won])
	if tier_rng.randf() < LEGENDARY_CHANCE:
		var legendary: Array[StringName] = roll_reward_choices(run, "legendary", 1, seed_value)
		if not legendary.is_empty():
			hand.append(legendary[0])
	# §6.2 + 用户 2026-11-29：首领的候选**不低于史诗**，所以从 epic 起步的池子抽。
	var pool: Array[StringName] = roll_reward_choices(run, "boss_epic", count, seed_value)
	for candidate in pool:
		if hand.size() >= count:
			break
		if not hand.has(candidate):
			hand.append(candidate)
	return hand
