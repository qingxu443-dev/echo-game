class_name FinaleEnemySkills
extends RefCounted

## 终焉之境专属技能几何与意图构造：残响哨卫、纪年织者、四季裁断者与最终首领「时停之核」。

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const IntentSupportScript = preload("res://scripts/battle/intent_support.gd")
const FinaleEnemyResolverScript = preload("res://scripts/battle/finale_enemy_resolver.gd")


static func _append_if_valid(battle, cells: Array[Vector2i], cell: Vector2i) -> void:
	if GridRulesScript.is_inside_bounds(cell, battle.grid_size) and not battle.blocked_cells.has(cell) and not cells.has(cell):
		cells.append(cell)


## 残响哨卫：正交三格回响裂斩并留下残春地格，蓄势可被打断。
static func echo_sever(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"echo_sever")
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
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "echo_sever",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 纪年织者：远程三格法术爆发，按回合轮转留下残春、霜痕或冰棱。
static func season_weave(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"season_weave")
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
	var cycle_hazards: Array[String] = ["lingering_spring", "frost_rime", "ice_shard"]
	var h_kind: String = cycle_hazards[posmod(maxi(1, battle.turn_number) - 1, cycle_hazards.size())]
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	return BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "season_weave",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, h_kind, hazard_damage, spec.hazard_duration_turns
	)


## 四季裁断者（精英）：五格十字裁决并留下冰棱，可被打断；结算后自套护盾。
static func arbiter_decree(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"arbiter_decree")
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
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "arbiter_decree",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, spec.hazard_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent


## 未尽之春 · 时停之核（最终首领）：三阶段演化四时领域（驻春->四时逆流->花落之前），蓄势可被打断。
static func unending_spring_chorus(battle, enemy, target):
	var spec = EnemySkillCatalogScript.get_skill(&"unending_spring_chorus")
	if not IntentSupportScript.charge_ready(enemy, spec) or target == null:
		return null
	var dist: int = GridRulesScript.manhattan_distance(enemy.cell, target.cell)
	if dist < spec.min_range or dist > spec.max_range:
		return null
	var phase: int = FinaleEnemyResolverScript.boss_phase(enemy)
	var arm: int = 2 if phase == 1 else (3 if phase == 2 else 4)
	var affected: Array[Vector2i] = []
	_append_if_valid(battle, affected, target.cell)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for step_i in range(1, arm + 1):
			var c: Vector2i = target.cell + dir * step_i
			if not GridRulesScript.is_inside_bounds(c, battle.grid_size) or battle.blocked_cells.has(c):
				break
			_append_if_valid(battle, affected, c)
	if phase >= 2:
		for diag in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			_append_if_valid(battle, affected, target.cell + diag)
	if affected.is_empty():
		return null
	var h_kind: String = "lingering_spring" if phase == 1 else ("frost_rime" if phase == 2 else "ice_shard")
	var damage: int = IntentSupportScript.signature_damage(enemy, spec.damage_multiplier)
	var hazard_damage: int = IntentSupportScript.hazard_damage_of(enemy, damage, spec.hazard_multiplier)
	var intent = BattleIntentScript.new(
		IntentSupportScript.intent_id(battle, enemy), enemy.actor_id, "unending_spring_chorus",
		BattleIntentScript.TargetMode.AREA_LOCKED, "", target.cell, affected, damage, spec.execution_priority, spec.damage_type,
		affected, h_kind, hazard_damage, spec.hazard_duration_turns
	)
	intent.interruptible = "interruptible_skill" in enemy and bool(enemy.interruptible_skill)
	return intent
