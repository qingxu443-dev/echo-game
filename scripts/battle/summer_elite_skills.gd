class_name SummerEliteSkills
extends RefCounted

## 夏之境蜂群标记技能：保留在夏季技能模块中，避免春季模块承担夏季行为。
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

## 夏之境专属技能几何与意图构造。独立于春季精英技能表，供统一 executors 路由。
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const IntentSupportScript = preload("res://scripts/battle/intent_support.gd")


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
					BattleIntentScript.TargetMode.NONE, "", actor.cell, [actor.cell], 0, EnemySkillCatalogScript.get_skill(&"root_consume").execution_priority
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
		var priority: int = EnemySkillCatalogScript.get_skill(&"reversed_molt").execution_priority if pending_action == "reversed_molt" else spec.execution_priority
		return BattleIntentScript.new(
			IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, pending_action,
			BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], 0, priority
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

