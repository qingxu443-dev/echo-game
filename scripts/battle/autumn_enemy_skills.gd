class_name AutumnEnemySkills
extends RefCounted

## 秋之境专属技能几何与意图构造。独立于春/夏技能模块，供 EliteSkills.executors() 统一路由。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const IntentSupportScript = preload("res://scripts/battle/intent_support.gd")
const AutumnEnemyResolverScript = preload("res://scripts/battle/autumn_enemy_resolver.gd")


## 霜镰收割者：正交三格蓄势收割，蓄势可被控制/击退打断。
static func frost_reap(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"frost_reap")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_orthogonal_line(enemy.cell, target.cell, battle.blocked_cells, battle.get_occupied_cells(enemy.actor_id)):
		return null
	var affected: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, enemy.cell, target.cell, enemy.cell)
	if affected.is_empty():
		return null
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "frost_reap",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 落风鸮：沿清晰直线（正交或对角）贯射两格风道（目标格及身后顺风一格）。
static func gale_feather(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"gale_feather")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var step := Vector2i(signi(target.cell.x - enemy.cell.x), signi(target.cell.y - enemy.cell.y))
	var affected: Array[Vector2i] = [target.cell]
	var behind: Vector2i = target.cell + step
	if step != Vector2i.ZERO and GridRulesScript.is_inside_bounds(behind, battle.grid_size) and not battle.blocked_cells.has(behind):
		affected.append(behind)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "gale_feather",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)


## 枯壳守卫：优先为 2 格内最脆弱的无盾普通同伴套盾，无合适同伴则保护自己。
static func husk_aegis(battle, enemy, _target):
	var spec = EnemySkillCatalogScript.get_skill(&"husk_aegis")
	if not IntentSupportScript.charge_ready(enemy, spec):
		return null
	var ally_amount: int = IntentSupportScript.ward_shield_of(enemy)
	if ally_amount > 0:
		var best = null
		var best_ratio: float = 2.0
		for actor_id in battle.actors:
			var ally = battle.actors[actor_id]
			if ally == enemy or ally.team != "enemy" or not ally.is_alive():
				continue
			if IntentSupportScript.tier_of(ally) != 0 or ally.shield > 0:
				continue
			if GridRulesScript.manhattan_distance(enemy.cell, ally.cell) > spec.max_range:
				continue
			var ratio: float = float(ally.health) / float(maxi(1, ally.max_health))
			if ratio < best_ratio:
				best_ratio = ratio
				best = ally
		if best != null:
			return BattleIntentScript.new(
				IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "husk_aegis",
				BattleIntentScript.TargetMode.ACTOR_LOCKED, best.actor_id, best.cell, [], ally_amount, spec.execution_priority
			)
	var percent: float = IntentSupportScript.stance_percent_of(enemy)
	if percent <= 0.0 or enemy.shield > 0:
		return null
	var self_amount: int = roundi(float(enemy.max_health) * percent)
	if self_amount <= 0:
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "husk_aegis",
		BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], self_amount, spec.execution_priority
	)


## 霜尘蛾：三格法术霜尘爆发，并在覆盖格留下一回合「霜痕」地格。
static func frost_dust(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"frost_dust")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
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
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "frost_dust",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


static func _append_if_valid(battle, cells: Array[Vector2i], cell: Vector2i) -> void:
	if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell) and not cells.has(cell):
		cells.append(cell)


## 霜降收割长（精英）：可突进靠近后沿正交方向三格横刈并留霜痕，蓄势可被打断。
static func harvest_cleave(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"harvest_cleave")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var origin: Vector2i = enemy.cell
	var move_path: Array[Vector2i] = []
	var dist: int = GridRulesScript.manhattan_distance(origin, target.cell)
	if dist > spec.max_range:
		var steps: int = clampi(int(spec.move_steps), 1, 3)
		move_path = IntentSupportScript.pursuit_path(battle, enemy.cell, target.cell, enemy.actor_id, steps)
		if not move_path.is_empty():
			origin = move_path[move_path.size() - 1]
	dist = GridRulesScript.manhattan_distance(origin, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var affected: Array[Vector2i] = IntentSupportScript.three_cell_band(battle, origin, target.cell, origin)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "harvest_cleave",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.move_path = move_path
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 琥珀丧钟（精英）：远程五格十字法术爆发并在十字格留下霜痕。
static func amber_toll(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"amber_toll")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var affected: Array[Vector2i] = []
	for offset in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_append_if_valid(battle, affected, target.cell + offset)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "amber_toll",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


## 凋牧行者（精英）：沿视线贯射三格风道，并在结算后为自身附加护盾。
static func wither_herding(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"wither_herding")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var step := Vector2i(signi(target.cell.x - enemy.cell.x), signi(target.cell.y - enemy.cell.y))
	var affected: Array[Vector2i] = []
	_append_if_valid(battle, affected, target.cell)
	if step != Vector2i.ZERO:
		_append_if_valid(battle, affected, target.cell - step)
		_append_if_valid(battle, affected, target.cell + step)
	if affected.is_empty():
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "wither_herding",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)


## 秋秤裁决者（首领）：以目标为中心的正交双盘裁决轴，随阶段扩展臂长并留霜痕，可被打断。
static func scale_verdict(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"scale_verdict")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = AutumnEnemyResolverScript.boss_phase(enemy)
	var arm: int = 2 if phase == 1 else (3 if phase == 2 else 4)
	var affected: Array[Vector2i] = []
	_append_if_valid(battle, affected, target.cell)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for step_i in range(1, arm + 1):
			var c: Vector2i = target.cell + dir * step_i
			if not GridRulesScript.is_inside_bounds(c, battle.grid_size) or battle.blocked_cells.has(c):
				break
			_append_if_valid(battle, affected, c)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "scale_verdict",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 赤枫穹冠（首领）：一阶段五格菱形风暴，二阶段起扩张为 3x3 整片落叶风暴并留霜痕。
static func crimson_gale(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"crimson_gale")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = AutumnEnemyResolverScript.boss_phase(enemy)
	var affected: Array[Vector2i] = []
	if phase <= 1:
		for offset in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			_append_if_valid(battle, affected, target.cell + offset)
	else:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				_append_if_valid(battle, affected, target.cell + Vector2i(dx, dy))
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "crimson_gale",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


## 空仓守墓（首领）：以目标为中心的斜向交叉霜印，二阶段扩展南北封镇格并留霜痕。
static func granary_seal(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"granary_seal")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = AutumnEnemyResolverScript.boss_phase(enemy)
	var offsets: Array[Vector2i] = [
		Vector2i.ZERO, Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
	]
	if phase >= 2:
		offsets.append(Vector2i(0, -1))
		offsets.append(Vector2i(0, 1))
	var affected: Array[Vector2i] = []
	for offset in offsets:
		_append_if_valid(battle, affected, target.cell + offset)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "granary_seal",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
