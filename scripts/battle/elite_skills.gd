class_name EliteSkills
extends RefCounted

## 九条精英与 Boss 专属技的几何判定。
##
## 通用招式（蓄力斩、近战、远程）留在 intent_planner 里；这里只放那些带
## 独特规则的：给友军上盾、留地格、两段式锁命、带路径突袭、降防。加一条新
## 专属技只需要两处：EnemySkillCatalog 加一行数值，本文件加一个函数并登记到
## executors()——规划器不再需要认识它。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const IntentSupportScript = preload("res://scripts/battle/intent_support.gd")


## 古木壁垒 (§14): shield one *ordinary* ally within two cells. Carried on the
## intent's `damage` field because that is the only integer payload the intent
## has; the resolver reads it as a shield amount, never as damage.
##
## The charge bar doubles as the cooldown: spending it here means the ward cannot
## fire again until the player has burned three more AP, which is the document's
## "冷却 3 个敌方行动阶段" expressed with the mechanism the battle layer already
## has. Ties inside two cells go to the ally with the lowest health ratio.
static func ward_ally(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"ward_ally")
	var amount: int = IntentSupportScript.ward_shield_of(enemy)
	if amount <= 0:
		return null
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var best = null
	# Starts above any real ratio so a full-health ally still becomes a candidate.
	var best_health_ratio: float = 2.0
	for actor_id in battle.actors:
		var ally = battle.actors[actor_id]
		if ally == enemy or ally.team != "enemy" or not ally.is_alive():
			continue
		if IntentSupportScript.tier_of(ally) != 0:
			continue
		if ally.shield > 0:
			continue
		if GridRulesScript.manhattan_distance(enemy.cell, ally.cell) > spec.max_range:
			continue
		var ratio: float = float(ally.health) / float(maxi(1, ally.max_health))
		if ratio < best_health_ratio:
			best_health_ratio = ratio
			best = ally
	if best == null:
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "ward_ally",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, best.actor_id, best.cell, [], amount, spec.execution_priority
	)


## 结界守护 (§15.2): a temporary shield worth 6% of max health plus 2% per
## standing node. Shield strength is computed here (the planner owns the numbers)
## and carried on the intent's damage field; the resolver only applies it.
## 结界守护是自身增益，没有目标。签名仍收一个 target，是因为规划器用同一张
## Callable 表调用九条专属技，参数必须一致；多出来的这一个在这里是死参。
static func ward_stance(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"ward_stance")
	var percent: float = IntentSupportScript.stance_percent_of(enemy)
	if percent <= 0.0:
		return null
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var nodes: int = 0
	for beacon in battle.alive_beacons():
		if str(beacon.get("owner_id", "")) == String(enemy.actor_id):
			nodes += 1
	var bonus: float = IntentSupportScript.stance_node_bonus_of(enemy)
	var amount: int = roundi(float(enemy.max_health) * (percent + bonus * float(nodes)))
	if amount <= 0:
		return null
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "ward_stance",
		BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], amount, spec.execution_priority
	)
	# High-mobility bosses advance aggressively while raising their ward instead
	# of standing motionless in the backline.
	if target != null and GridRulesScript.manhattan_distance(enemy.cell, target.cell) > 1:
		var steps: int = clampi(int(enemy.move_steps) if "move_steps" in enemy else 1, 1, 4)
		var charge_path: Array[Vector2i] = IntentSupportScript.pursuit_path(battle, enemy.cell, target.cell, enemy.actor_id, steps)
		if not charge_path.is_empty():
			intent.move_path = charge_path
			intent.target_cell = charge_path[charge_path.size() - 1]
	return intent


## §15.1 樱落领域: a three-tile sweep that leaves 凋零 on every cell it cuts.
## Reach is two cells - 凋樱剑主 is the mobile melee boss, so the field is what it
## does while closing, and the plain 樱刃 is what it does once adjacent.
static func blight_field(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"blight_field")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_orthogonal_line(enemy.cell, target.cell, battle.blocked_cells, battle.get_occupied_cells(enemy.actor_id)):
		return null
	var affected: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var blight: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "blight_field",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, blight, spec.hazard_duration_turns
	)


## §15.3 春痕绽放: arcane burst that also seeds 残春 on the tiles it covers. The
## document says the field is "2～3 个相邻格" while the blast is three, so reusing
## the blast's cells lands inside that range and keeps the telegraph honest: the
## tiles that hurt are exactly the tiles that will keep hurting.
static func spring_bloom(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"spring_bloom")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var affected: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var lingering: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "spring_bloom",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, lingering, spec.hazard_duration_turns
	)


## §14 樱庭震荡: three orthogonal tiles, nothing else. It was borrowing the
## six-tile cleave, which made an area the document pins at three silently larger
## and let the beast hit tiles the telegraph never promised.
static func sakura_shock(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"sakura_shock")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_orthogonal_line(enemy.cell, target.cell, battle.blocked_cells, battle.get_occupied_cells(enemy.actor_id)):
		return null
	var affected: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell)
	if affected.is_empty():
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "sakura_shock",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority
	)


## 百花锁命 第一段 (§14): mark one hero. The mark is placed by the resolver, so
## planning stays read-only, and the shot itself is planned on the next turn -
## that gap is the whole skill: the player sees the mark and gets one turn to
## leave the archer's reach or break its line of sight.
static func lock_on(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"lock_on")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	if "lock_target_id" in enemy and not String(enemy.lock_target_id).is_empty():
		return null
	# Only a hero can be marked; a relic beacon is not "一名玩家".
	if target is Dictionary:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "lock_on",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell, [], 0, spec.execution_priority
	)


## 炽针蜂第一段：日灼标记。沿用 actor-lock 目标契约，但使用夏季独立动作名。
static func sun_mark(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"sun_mark")
	if not IntentSupportScript.charge_ready(enemy, spec) or target is Dictionary:
		return null
	if not String(enemy.lock_target_id).is_empty():
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "sun_mark",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell, [], 0, spec.execution_priority
	)


## 百花锁命 第二段: the delayed arrow. It tracks the marked hero rather than the
## tile they stood on, so stepping aside does not dodge it - only leaving the
## six-cell reach or breaking line of sight does. Range and sight are checked
## again at resolve time, because the hero may move after this telegraph.
static func locked_shot(battle, enemy):
	var sunbee: bool = String(enemy.archetype) == "summer_sunbee"
	var action_id: StringName = &"sun_pierce" if sunbee else &"locked_shot"
	var spec = EnemySkillCatalogScript.get_skill(action_id)
	if not ("lock_target_id" in enemy):
		return null
	var target_id: String = String(enemy.lock_target_id)
	if target_id.is_empty():
		return null
	var target = battle.actors.get(target_id)
	if target == null or not target.is_alive() or target.team != "player":
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, String(action_id),
		BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell, [target.cell],
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority
	)


## 逐影突袭 (§14): up to three cells of path, then a strike on the mark. The path
## travels on the intent (the resolver walks it, the telegraph draws it) so the
## player is warned about both the destination and the blow, and the skill can be
## dodged by vacating the landing tile rather than by outrunning it.
static func shadow_raid(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"shadow_raid")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	if target is Dictionary:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	var path: Array[Vector2i] = IntentSupportScript.pursuit_path(battle, enemy.cell, target.cell, enemy.actor_id, spec.move_steps)
	if path.is_empty():
		return null
	if GridRulesScript.manhattan_distance(path[path.size() - 1], target.cell) != 1:
		return null
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "shadow_raid",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell, [target.cell],
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority
	)
	intent.move_path = path
	return intent


## 腐樱诅咒 (§14): strip flat defence from one hero within four cells. The
## amount rides on the intent's damage field, exactly like a ward's shield
## amount - the resolver reads it as a penalty, never as damage.
static func rot_curse(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"rot_curse")
	if not ("curse_defense_down" in enemy) or int(enemy.curse_defense_down) <= 0:
		return null
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	if target is Dictionary:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "rot_curse",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell, [target.cell],
		int(enemy.curse_defense_down), spec.execution_priority, spec.damage_type
	)

## 夏之境：逐日突袭。与精英的逐影突袭相比，路径上限更短、伤害倍率更低。
static func summer_dash(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"summer_dash")
	if not IntentSupportScript.charge_ready(enemy, spec) or target is Dictionary:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	var path: Array[Vector2i] = IntentSupportScript.pursuit_path(battle, enemy.cell, target.cell, enemy.actor_id, spec.move_steps)
	if path.is_empty() or GridRulesScript.manhattan_distance(path[path.size() - 1], target.cell) != 1:
		return null
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "summer_dash",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell, [target.cell],
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority
	)
	intent.move_path = path
	return intent


## 雷鸣蝉：三格雷击，命中区域留下一个完整玩家回合的余雷。
static func thunder_pulse(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"thunder_pulse")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var affected: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "thunder_pulse",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


## 焦甲蜕卫：缩壳获得有限护盾，护盾在下一轮玩家行动后消失。
static func shell_guard(battle, enemy, _target):
	var spec = EnemySkillCatalogScript.get_skill(&"shell_guard")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var percent: float = IntentSupportScript.stance_percent_of(enemy)
	if percent <= 0.0 or enemy.shield > 0:
		return null
	var amount: int = roundi(float(enemy.max_health) * percent)
	if amount <= 0:
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "shell_guard",
		BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], amount, spec.execution_priority
	)


## action_id → 构造函数。九条统一为 (battle, enemy, target)，规划器才能用
## 一次 .call 分派，而不用为每条判断参数个数。
## 规划器先查这张表，查不到才走自己的通用分支。
## 用 Callable 而不是 match，是因为 match 每加一条就要改规划器，而这张表
## 随技能一起放在本文件里，改一处就够。

## 百枝鹿王：在玩家附近的空格播下可破坏根种，封锁移动两回合。
static func root_seed(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"root_seed")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null or target is Dictionary:
		return null
	var target_distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if target_distance < spec.min_range or target_distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var occupied: Dictionary = battle.get_occupied_cells()
	var candidates: Array[Vector2i] = []
	for y in range(-2, 3):
		for x in range(-2, 3):
			var cell: Vector2i = target.cell + Vector2i(x, y)
			var distance: int = absi(x) + absi(y)
			if distance < 1 or distance > 2 or not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
				continue
			if occupied.has(cell) or battle.blocked_cells.has(cell):
				continue
			candidates.append(cell)
	candidates.sort_custom(func(a, b):
		return GridRulesScript.manhattan_distance(enemy.cell, a) < GridRulesScript.manhattan_distance(enemy.cell, b)
	)
	if candidates.is_empty():
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "root_seed",
		BattleIntentScript.TargetMode.TILE_LOCKED, "", candidates[0], [candidates[0]], 650, spec.execution_priority
	)


## 百枝鹿王：沿预告路径冲撞，落点相邻格受击。
static func thorn_gore(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"thorn_gore")
	if not IntentSupportScript.charge_ready(enemy, spec) or target is Dictionary or target == null:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	var path: Array[Vector2i] = IntentSupportScript.pursuit_path(battle, enemy.cell, target.cell, enemy.actor_id, spec.move_steps)
	if path.is_empty() or GridRulesScript.manhattan_distance(path[path.size() - 1], target.cell) != 1:
		return null
	var landing: Vector2i = path[path.size() - 1]
	var affected: Array[Vector2i] = []
	for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var cell: Vector2i = landing + direction
		if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell):
			affected.append(cell)
	var intent := BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "thorn_gore",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)
	intent.move_path = path
	return intent

## 百枝鹿王：优先庇护附近最脆弱的普通盟友，没有合适盟友时保护自己。
static func crown_ward(battle, enemy, _target):
	var spec = EnemySkillCatalogScript.get_skill(&"crown_ward")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var best = enemy
	var best_ratio: float = float(enemy.health) / float(maxi(1, enemy.max_health))
	for actor_id in battle.actors:
		var ally = battle.actors[actor_id]
		if ally == enemy or ally.team != "enemy" or not ally.is_alive() or int(ally.tier) != 0:
			continue
		if ally.shield > 0 or GridRulesScript.manhattan_distance(enemy.cell, ally.cell) > spec.max_range:
			continue
		var ratio: float = float(ally.health) / float(maxi(1, ally.max_health))
		if ratio < best_ratio:
			best_ratio = ratio
			best = ally
	var amount: int = roundi(float(best.max_health) * 0.12)
	if amount <= 0 or best.shield > 0:
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "crown_ward",
		BattleIntentScript.TargetMode.ACTOR_LOCKED, best.actor_id, best.cell, [], amount, spec.execution_priority
	)


## 腐花母株：一次最多连接两名普通盟友，链接关系在执行时写入遭遇状态。
static func mycelium_link(battle, enemy, _target):
	var spec = EnemySkillCatalogScript.get_skill(&"mycelium_link")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var candidates: Array = []
	for actor_id in battle.actors:
		var ally = battle.actors[actor_id]
		if ally == enemy or ally.team != "enemy" or not ally.is_alive() or int(ally.tier) != 0:
			continue
		if GridRulesScript.manhattan_distance(enemy.cell, ally.cell) > spec.max_range:
			continue
		if not GridRulesScript.has_clear_line_of_sight(enemy.cell, ally.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
			continue
		candidates.append(ally)
	candidates.sort_custom(func(a, b):
		return float(a.health) / float(maxi(1, a.max_health)) < float(b.health) / float(maxi(1, b.max_health))
	)
	if candidates.is_empty():
		return null
	var linked_ids: Array[String] = []
	for index in range(mini(2, candidates.size())):
		linked_ids.append(String(candidates[index].actor_id))
	var intent := BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "mycelium_link",
		BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], 0, spec.execution_priority
	)
	intent.metadata["linked_actor_ids"] = linked_ids
	return intent


## 腐花母株：为仍存活的链接目标恢复生命；每场最多三次。
static func rotbloom_mend(battle, enemy, _target):
	var spec = EnemySkillCatalogScript.get_skill(&"rotbloom_mend")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var links: Dictionary = battle.summer_content_state.get("mycelium_links", {})
	var link_entry = links.get(String(enemy.actor_id), [])
	var linked_ids: Array = link_entry.get("actor_ids", []) if link_entry is Dictionary else link_entry
	var targets: Array[String] = []
	for actor_id in linked_ids:
		var ally = battle.actors.get(String(actor_id))
		if ally != null and ally.is_alive() and ally.health < ally.max_health:
			targets.append(String(actor_id))
	if targets.is_empty():
		return null
	var intent := BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "rotbloom_mend",
		BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], 0, spec.execution_priority
	)
	intent.metadata["heal_target_ids"] = targets
	return intent


## 空蜕之主：放置一具会占格、可被摧毁的空壳诱饵。
static func hollow_decoy(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"hollow_decoy")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null or target is Dictionary:
		return null
	var occupied: Dictionary = battle.get_occupied_cells()
	var candidates: Array[Vector2i] = []
	for y in range(-3, 4):
		for x in range(-3, 4):
			var cell: Vector2i = enemy.cell + Vector2i(x, y)
			var distance: int = absi(x) + absi(y)
			if distance < spec.min_range or distance > spec.max_range or not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
				continue
			if occupied.has(cell) or battle.blocked_cells.has(cell):
				continue
			candidates.append(cell)
	candidates.sort_custom(func(a, b):
		return GridRulesScript.manhattan_distance(a, target.cell) < GridRulesScript.manhattan_distance(b, target.cell)
	)
	if candidates.is_empty():
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "hollow_decoy",
		BattleIntentScript.TargetMode.TILE_LOCKED, "", candidates[0], [candidates[0]], 450, spec.execution_priority
	)


## 空蜕之主：蜕壳突袭使用独立伤害倍率与动作名。
static func molt_lunge(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"molt_lunge")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null or target is Dictionary:
		return null
	var occupied: Dictionary = battle.get_occupied_cells(enemy.actor_id)
	var best_score: int = 999999
	var best_path: Array[Vector2i] = []
	var best_landing := Vector2i(-1, -1)
	var best_decoy := Vector2i(-1, -1)
	var best_decoy_id := ""
	for decoy_cell in battle.beacons:
		var decoy: Dictionary = battle.beacons[decoy_cell]
		if str(decoy.get("kind", "")) != "summer_decoy" or str(decoy.get("owner_id", "")) != String(enemy.actor_id) or int(decoy.get("health", 0)) <= 0:
			continue
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var landing: Vector2i = decoy_cell + direction
			if not GridRulesScript.is_inside_bounds(landing, battle.grid_size) or occupied.has(landing) or battle.blocked_cells.has(landing):
				continue
			var path: Array[Vector2i] = GridRulesScript.find_path(enemy.cell, landing, battle.grid_size, battle.blocked_cells, occupied, spec.move_steps)
			if path.is_empty() or path.size() > spec.move_steps or path[path.size() - 1] != landing:
				continue
			var affected: Array[Vector2i] = []
			for blast_direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var cell: Vector2i = landing + blast_direction
				if cell == decoy_cell or not GridRulesScript.is_inside_bounds(cell, battle.grid_size) or battle.blocked_cells.has(cell):
					continue
				affected.append(cell)
			var can_hit_player := false
			for actor in battle.actors.values():
				if actor.team == "player" and actor.is_alive() and affected.has(actor.cell):
					can_hit_player = true
					break
			if not can_hit_player:
				continue
			var score: int = GridRulesScript.manhattan_distance(landing, target.cell) * 10 + path.size()
			if score < best_score:
				best_score = score
				best_path = path
				best_landing = landing
				best_decoy = decoy_cell
				best_decoy_id = str(decoy.get("id", ""))
	if best_path.is_empty():
		return null
	var affected_cells: Array[Vector2i] = []
	for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var cell: Vector2i = best_landing + direction
		if cell != best_decoy and GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell):
			affected_cells.append(cell)
	var intent := BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "molt_lunge",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", best_decoy, affected_cells,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)
	intent.move_path = best_path
	intent.metadata["decoy_id"] = best_decoy_id
	intent.metadata["landing_cell"] = best_landing
	return intent

static func _summer_boss_phase(battle, enemy) -> int:
	var state: Dictionary = battle.summer_content_state
	if String(state.get("boss_id", "")) == String(enemy.actor_id):
		return maxi(1, int(state.get("phase", 1)))
	var ratio: float = float(enemy.health) / float(maxi(1, enemy.max_health))
	return 3 if ratio <= 0.35 else (2 if ratio <= 0.70 else 1)


static func _summer_cross_cells(battle, enemy, target, length: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var forward := Vector2i(signi(target.cell.x - enemy.cell.x), signi(target.cell.y - enemy.cell.y))
	if forward == Vector2i.ZERO:
		forward = Vector2i.DOWN
	var side := Vector2i(-forward.y, forward.x)
	var half: int = maxi(1, floori(float(length) / 2.0))
	for offset in range(-half, half + 1):
		for cell in [target.cell + forward * offset, target.cell + side * offset]:
			if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell) and not cells.has(cell):
				cells.append(cell)
	return cells


## 万目花冠：阶段越高，凝视射线覆盖越广；摧毁全部眼花节点后终阶段退化为单线。
static func _summer_straight_line(start_cell: Vector2i, target_cell: Vector2i, battle) -> Array[Vector2i]:
	var delta: Vector2i = target_cell - start_cell
	var dx: int = absi(delta.x)
	var dy: int = absi(delta.y)
	if start_cell == target_cell or (dx != 0 and dy != 0 and dx != dy):
		return []
	var step := Vector2i(signi(delta.x), signi(delta.y))
	var cells: Array[Vector2i] = []
	var cursor: Vector2i = start_cell + step
	while cursor != target_cell:
		if not GridRulesScript.is_inside_bounds(cursor, battle.grid_size) or battle.blocked_cells.has(cursor):
			return []
		cells.append(cursor)
		cursor += step
	if GridRulesScript.is_inside_bounds(target_cell, battle.grid_size):
		cells.append(target_cell)
	return cells


static func thousand_gaze(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"thousand_gaze")
	if target == null or target is Dictionary or not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	var blockers: Dictionary = battle.get_sight_blockers(enemy.actor_id)
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, blockers):
		return null
	var phase: int = _summer_boss_phase(battle, enemy)
	var primary_cells: Array[Vector2i] = _summer_straight_line(enemy.cell, target.cell, battle)
	if primary_cells.is_empty():
		return null
	var cells: Array[Vector2i] = primary_cells.duplicate()
	var secondary_cells: Array[Vector2i] = []
	var eyes: Array[Vector2i] = []
	for cell in battle.beacons:
		var beacon: Dictionary = battle.beacons[cell]
		if str(beacon.get("kind", "")) == "summer_eye_node" and int(beacon.get("health", 0)) > 0:
			eyes.append(cell)
	eyes.sort_custom(func(a, b):
		return GridRulesScript.manhattan_distance(a, target.cell) < GridRulesScript.manhattan_distance(b, target.cell)
	)
	if phase == 2 and not eyes.is_empty():
		for eye_cell in eyes:
			if not GridRulesScript.has_clear_line_of_sight(eye_cell, target.cell, battle.blocked_cells, blockers):
				continue
			var refracted: Array[Vector2i] = _summer_straight_line(eye_cell, target.cell, battle)
			for cell in refracted:
				if not cells.has(cell):
					secondary_cells.append(cell)
					cells.append(cell)
			if not secondary_cells.is_empty():
				var intent := BattleIntentScript.new(
					IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "thousand_gaze",
					BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, cells,
					IntentSupportScript.signature_damage(enemy, 0.75), spec.execution_priority, spec.damage_type
				)
				intent.metadata["secondary_cells"] = secondary_cells
				intent.metadata["secondary_damage"] = IntentSupportScript.signature_damage(enemy, 0.45)
				intent.metadata["refraction_source_cell"] = eye_cell
				return intent
	elif phase == 3 and not eyes.is_empty():
		cells = _summer_cross_cells(battle, enemy, target, 5)
		for cell in cells:
			if cell != target.cell:
				secondary_cells.append(cell)
	var primary_multiplier: float = 0.75 if phase <= 2 else 0.9
	var intent := BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "thousand_gaze",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, cells,
		IntentSupportScript.signature_damage(enemy, primary_multiplier), spec.execution_priority, spec.damage_type
	)
	if not secondary_cells.is_empty():
		intent.metadata["secondary_cells"] = secondary_cells
		intent.metadata["secondary_damage"] = IntentSupportScript.signature_damage(enemy, 0.55)
	return intent

## 万物归根：根系蔓延随阶段扩大，并留下短暂根蚀地格。
static func root_spread(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"root_spread")
	if target == null or target is Dictionary or not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var phase: int = _summer_boss_phase(battle, enemy)
	var cells: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell)
	if phase == 2:
		# A nearby defeated enemy is food. If there is no remains in the
		# announced patch, the same action becomes a weaker magical pulse.
		for actor in battle.actors.values():
			if actor != enemy and actor.team == "enemy" and actor.is_defeated() and cells.has(actor.cell):
				var consume := BattleIntentScript.new(
					IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "root_consume",
					BattleIntentScript.TargetMode.NONE, "", actor.cell, [actor.cell], 0, spec.execution_priority
				)
				consume.metadata["corpse_id"] = String(actor.actor_id)
				return consume
		var pulse_damage: int = IntentSupportScript.signature_damage(enemy, 0.65)
		return BattleIntentScript.new(
			IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "root_spread",
			BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, cells, pulse_damage, spec.execution_priority, "magical"
		)
	var multiplier: float = 0.8 if phase == 1 else 0.9
	var damage := IntentSupportScript.signature_damage(enemy, multiplier)
	var ecology_nodes_alive: int = 0
	if phase == 3:
		for cell in battle.beacons:
			var node: Dictionary = battle.beacons[cell]
			if str(node.get("owner_id", "")) == String(enemy.actor_id) \
					and str(node.get("kind", "")) in ["summer_flower_node", "summer_rot_node", "summer_mycelium_node"] \
					and int(node.get("health", 0)) > 0:
				ecology_nodes_alive += 1
	var hazard_cells: Array[Vector2i] = []
	if phase == 3 and ecology_nodes_alive > 0:
		hazard_cells.assign(cells)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier) if not hazard_cells.is_empty() else 0
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "root_spread",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, cells, damage, spec.execution_priority, spec.damage_type,
		hazard_cells, spec.hazard_kind if phase == 3 else "", hazard_damage, spec.hazard_duration_turns if phase == 3 else 0
	)

## 逆生之日：阶段越高，逆生攻击覆盖越广；其范围与预告共用同一份格子快照。
static func reversed_sun(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"reversed_sun")
	var state: Dictionary = battle.summer_content_state
	if bool(state.get("molt_pending", false)):
		var pending_action: String = "reversed_molt" if bool(state.get("molt_core_spawned", false)) else "wait"
		return BattleIntentScript.new(
			IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, pending_action,
			BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], 0, spec.execution_priority
		)
	if target == null or target is Dictionary or not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var phase: int = _summer_boss_phase(battle, enemy)
	var form: int = int(state.get("molt_form", 0))
	var forward := Vector2i(signi(target.cell.x - enemy.cell.x), signi(target.cell.y - enemy.cell.y))
	if forward == Vector2i.ZERO:
		forward = Vector2i.DOWN
	var side := Vector2i(-forward.y, forward.x)
	var cells: Array[Vector2i] = []
	var damage_multiplier: float = 0.8
	var damage_type: String = "magical"
	match phase:
		1:
			if form % 2 == 0:
				cells.append(target.cell)
				for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
					var cell: Vector2i = target.cell + direction
					if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell):
						cells.append(cell)
			else:
				for offset in [-1, 0, 1]:
					var cell: Vector2i = target.cell + side * offset
					if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell):
						cells.append(cell)
			damage_multiplier = 0.8
			damage_type = "magical"
		2:
			var adjacent: Vector2i = target.cell + (forward if form % 2 == 0 else side)
			if not GridRulesScript.is_inside_bounds(adjacent, battle.grid_size) or battle.blocked_cells.has(adjacent):
				adjacent = target.cell + (side if form % 2 == 0 else forward)
			cells = [target.cell]
			if GridRulesScript.is_inside_bounds(adjacent, battle.grid_size) and not battle.blocked_cells.has(adjacent):
				cells.append(adjacent)
			damage_multiplier = 0.7
			damage_type = "physical"
		_:
			cells = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell) if form % 2 == 0 else _summer_cross_cells(battle, enemy, target, 3)
			damage_multiplier = 0.9
			damage_type = "magical"
	if bool(state.get("molt_core_destroyed", false)):
		damage_multiplier *= 0.65
	var damage := IntentSupportScript.signature_damage(enemy, damage_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "reversed_sun",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, cells, damage, spec.execution_priority, damage_type
	)

static func executors() -> Dictionary:
	return {
		&"ward_ally": Callable(EliteSkills, "ward_ally"),
		&"ward_stance": Callable(EliteSkills, "ward_stance"),
		&"blight_field": Callable(EliteSkills, "blight_field"),
		&"spring_bloom": Callable(EliteSkills, "spring_bloom"),
		&"sakura_shock": Callable(EliteSkills, "sakura_shock"),
		&"lock_on": Callable(EliteSkills, "lock_on"),
		&"locked_shot": Callable(EliteSkills, "locked_shot"),
		&"shadow_raid": Callable(EliteSkills, "shadow_raid"),
		&"rot_curse": Callable(EliteSkills, "rot_curse"),
		&"summer_dash": Callable(EliteSkills, "summer_dash"),
		&"thunder_pulse": Callable(EliteSkills, "thunder_pulse"),
		&"shell_guard": Callable(EliteSkills, "shell_guard"),
		&"sun_mark": Callable(EliteSkills, "sun_mark"),
		&"root_seed": Callable(EliteSkills, "root_seed"),
		&"thorn_gore": Callable(EliteSkills, "thorn_gore"),
		&"crown_ward": Callable(EliteSkills, "crown_ward"),
		&"mycelium_link": Callable(EliteSkills, "mycelium_link"),
		&"rotbloom_mend": Callable(EliteSkills, "rotbloom_mend"),
		&"hollow_decoy": Callable(EliteSkills, "hollow_decoy"),
		&"molt_lunge": Callable(EliteSkills, "molt_lunge"),
		&"thousand_gaze": Callable(EliteSkills, "thousand_gaze"),
		&"root_spread": Callable(EliteSkills, "root_spread"),
		&"reversed_sun": Callable(EliteSkills, "reversed_sun"),
	}


## 规划器用这个开关决定「这条是不是专属技」，而不是维护第二份 id 名单。
static func handles(action_id: StringName) -> bool:
	return executors().has(action_id)

