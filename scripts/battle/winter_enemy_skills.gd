class_name WinterEnemySkills
extends RefCounted

## 冬之境专属技能几何与意图构造。覆盖 4 种普通敌人、3 种精英与 3 候轮换首领。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const IntentSupportScript = preload("res://scripts/battle/intent_support.gd")
const WinterEnemyResolverScript = preload("res://scripts/battle/winter_enemy_resolver.gd")


static func _append_if_valid(battle, cells: Array[Vector2i], cell: Vector2i) -> void:
	if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell) and not cells.has(cell):
		cells.append(cell)


## 霜枪哨兵：沿正交方向两格凛枪突刺并留下冰棱，蓄势可被打断。
static func frost_lance(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"frost_lance")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_orthogonal_line(enemy.cell, target.cell, battle.blocked_cells, battle.get_occupied_cells(enemy.actor_id)):
		return null
	var step := Vector2i(signi(target.cell.x - enemy.cell.x), signi(target.cell.y - enemy.cell.y))
	if step == Vector2i.ZERO or (step.x != 0 and step.y != 0):
		return null
	var affected: Array[Vector2i] = []
	_append_if_valid(battle, affected, enemy.cell + step)
	_append_if_valid(battle, affected, enemy.cell + step * 2)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "frost_lance",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 雪鸮猎手：沿清晰视线贯射两格寒羽冰矢，命中附加短期降防。
static func snow_bolt(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"snow_bolt")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var distance: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if distance < spec.min_range or distance > spec.max_range:
		return null
	if not GridRulesScript.has_clear_line_of_sight(enemy.cell, target.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id)):
		return null
	var step := Vector2i(signi(target.cell.x - enemy.cell.x), signi(target.cell.y - enemy.cell.y))
	var affected: Array[Vector2i] = []
	_append_if_valid(battle, affected, target.cell)
	if step != Vector2i.ZERO:
		_append_if_valid(battle, affected, target.cell + step)
	if affected.is_empty():
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "snow_bolt",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)


## 冰川重卫：优先为 2 格内最脆弱的无盾普通友军套盾，无合适同伴则保护自己。
static func glacier_bulwark(battle, enemy, _target):
	var spec = EnemySkillCatalogScript.get_skill(&"glacier_bulwark")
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
				IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "glacier_bulwark",
				BattleIntentScript.TargetMode.ACTOR_LOCKED, best.actor_id, best.cell, [], ally_amount, spec.execution_priority
			)
	var percent: float = IntentSupportScript.stance_percent_of(enemy)
	if percent <= 0.0 or enemy.shield > 0:
		return null
	var self_amount: int = roundi(float(enemy.max_health) * percent)
	if self_amount <= 0:
		return null
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "glacier_bulwark",
		BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], self_amount, spec.execution_priority
	)


## 寒灯灵：远程三格横带法术爆发并在命中格铺设冰棱。
static func rime_lantern_burst(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"rime_lantern_burst")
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
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "rime_lantern_burst",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


## 冰原誓卫（精英）：可突进靠近后沿正交方向三格冰枪横扫并留冰棱，蓄势可被打断。
static func glacier_charge(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"glacier_charge")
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
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "glacier_charge",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.move_path = move_path
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 暴雪咏者（精英）：远程五格十字暴雪爆发并留冰棱，结算后为自身升起护盾。
static func blizzard_hymn(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"blizzard_hymn")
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
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "blizzard_hymn",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


## 霜脊猎犬（精英）：追猎突进后沿视线贯射三格霜风走廊。
static func frost_pounce(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"frost_pounce")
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
	var step := Vector2i(signi(target.cell.x - origin.x), signi(target.cell.y - origin.y))
	var affected: Array[Vector2i] = []
	_append_if_valid(battle, affected, target.cell)
	if step != Vector2i.ZERO:
		if target.cell - step != origin:
			_append_if_valid(battle, affected, target.cell - step)
		_append_if_valid(battle, affected, target.cell + step)
	if affected.is_empty():
		return null
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "frost_pounce",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected,
		IntentSupportScript.signature_damage(enemy, spec.damage_multiplier), spec.execution_priority, spec.damage_type
	)
	intent.move_path = move_path
	return intent


## 永冻守门人（首领）：正交十字冰柱裁断，随阶段拉长臂长（2->3->4）并留冰棱，可被打断。
static func permafrost_judgment(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"permafrost_judgment")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = WinterEnemyResolverScript.boss_phase(enemy)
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
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "permafrost_judgment",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 白蚀雪主（首领）：一阶段五格十字寒潮，二/三阶段扩张为 3x3 暴雪领域并留冰棱。
static func whiteout_storm(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"whiteout_storm")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = WinterEnemyResolverScript.boss_phase(enemy)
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
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "whiteout_storm",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)


## 寂炉守夜人（首领）：对角 X 型寒焰，二阶段扩展南北格，三阶段扩展东西格，蓄势可被打断。
static func silent_ember_wave(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"silent_ember_wave")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = WinterEnemyResolverScript.boss_phase(enemy)
	var offsets: Array[Vector2i] = [
		Vector2i.ZERO, Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
	]
	if phase >= 2:
		offsets.append(Vector2i(0, -1))
		offsets.append(Vector2i(0, 1))
	if phase >= 3:
		offsets.append(Vector2i(-1, 0))
		offsets.append(Vector2i(1, 0))
	var affected: Array[Vector2i] = []
	for offset in offsets:
		_append_if_valid(battle, affected, target.cell + offset)
	if affected.is_empty():
		return null
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "silent_ember_wave",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent
