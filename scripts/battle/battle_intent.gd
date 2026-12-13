class_name BattleIntent
extends RefCounted

## Immutable-by-convention snapshot used by both telegraph UI and enemy resolution.

enum TargetMode { NONE, ACTOR_LOCKED, TILE_LOCKED, AREA_LOCKED }
enum IntentState { ACTIVE, RESOLVED, CANCELED }

var intent_id: String
var source_actor_id: String
var action_id: String
var target_mode: TargetMode
var target_actor_id: String
var target_cell: Vector2i
var affected_cells: Array[Vector2i]
var damage: int
var damage_type: String = "physical"
var execution_priority: int
var state: IntentState = IntentState.ACTIVE
var cancel_reason: String = ""
## Cells the source must step through BEFORE this action resolves (pre-attack
## reposition). The planner fills it instead of moving the enemy itself, so
## planning stays free of side effects; IntentResolver walks it during the enemy
## phase. Empty for intents that act from where the enemy already stands.
var move_path: Array[Vector2i] = []
## Ground hazard this action leaves behind (凋零 / 残春). Empty `hazard_cells`
## means the action leaves no ground effect, which is every action but the three
## signature ones. The planner pins the damage here so the telegraph can promise
## the same number the resolver applies.
var hazard_cells: Array[Vector2i] = []
var hazard_kind: String = ""
var hazard_damage: int = 0
var hazard_duration_turns: int = 0
const CollectibleBattleRuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")
const RealmBattleRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const EnemySkillDefinitionScript = preload("res://scripts/battle/enemy_skill_definition.gd")
## 樱华蓄斩 alone: the telegraph can be broken by control before it resolves.
## A cancelled intent keeps this flag so the log explains why it fizzled.
var interruptible: bool = false
## Small immutable payload for seasonal mechanics that need more than one target or a scene object.
var metadata: Dictionary = {}


func _init(
	p_intent_id: String,
	p_source_actor_id: String,
	p_action_id: String,
	p_target_mode: TargetMode,
	p_target_actor_id: String = "",
	p_target_cell: Vector2i = Vector2i.ZERO,
	p_affected_cells: Array[Vector2i] = [],
	p_damage: int = 0,
	p_execution_priority: int = 0,
	p_damage_type: String = "physical",
	p_hazard_cells: Array[Vector2i] = [],
	p_hazard_kind: String = "",
	p_hazard_damage: int = 0,
	p_hazard_duration_turns: int = 0
) -> void:
	intent_id = p_intent_id
	source_actor_id = p_source_actor_id
	action_id = p_action_id
	target_mode = p_target_mode
	target_actor_id = p_target_actor_id
	target_cell = p_target_cell
	affected_cells = p_affected_cells.duplicate()
	damage = maxi(0, p_damage)
	execution_priority = p_execution_priority
	damage_type = p_damage_type
	hazard_cells = p_hazard_cells.duplicate()
	hazard_kind = p_hazard_kind
	hazard_damage = maxi(0, p_hazard_damage)
	hazard_duration_turns = maxi(0, p_hazard_duration_turns)


## 嘲讽能改写哪些意图：只有「打人」的载荷。
##
## 召唤、种根、空壳诱饵、加护、标记这类技能把**落点**当作目标，被挪到守护者
## 身上会直接失效——菌王的召唤落在被守护者占住的格子上，`_is_spawn_cell_legal`
## 返回 false，整次召唤静默取消。所以判断依据是载荷类型，不是一份排除名单：
## 名单每加一个技能就要改一次，而且漏一个就是一条只有玩家能发现的 bug。
func is_attack_payload() -> bool:
	var spec = EnemySkillCatalogScript.get_skill(StringName(action_id))
	if spec != null:
		return spec.payload == EnemySkillDefinitionScript.PAYLOAD_DAMAGE \
			or spec.payload == EnemySkillDefinitionScript.PAYLOAD_DEFENCE_CUT
	# Unknown IDs already log a catalogue error. Keep the legacy fallback for custom intents.
	return damage > 0


## 意图改写的合法入口。位移（击退）、换人、堵路三处过去各自直接写
## `target_cell` / `target_actor_id`，没有任何一处校验改写后的落点还合不合法：
## 击退到棋盘边缘时，意图会被推到界外或留下一个空范围，然后照常"结算"成一次
## 什么也没打中的攻击。三个函数返回 false 表示这次改写不合法，调用方应当取消
## 该意图，而不是让它带着坏落点继续跑。
func translate(battle, delta: Vector2i) -> bool:
	var next: Vector2i = target_cell + delta
	if not GridRulesScript.is_inside_bounds(next, battle.grid_size):
		return false
	target_cell = next
	for index in range(hazard_cells.size()):
		var shifted: Vector2i = hazard_cells[index] + delta
		if GridRulesScript.is_inside_bounds(shifted, battle.grid_size):
			hazard_cells[index] = shifted
	return true


func retarget_actor(battle, actor_id: String) -> bool:
	var actor = battle.actors.get(actor_id)
	if actor == null or not actor.is_alive():
		return false
	target_actor_id = actor_id
	target_cell = actor.cell
	return true


func retarget_cell(battle, cell: Vector2i) -> bool:
	if not GridRulesScript.is_inside_bounds(cell, battle.grid_size) or battle.blocked_cells.has(cell):
		return false
	target_cell = cell
	return true


## 嘲讽与挡路共用此入口，同时更新目标、落点与强类型范围。
## CONTRACT: _test_body_block_resolves_once
func redirect_to(actor_id: String, cell: Vector2i) -> void:
	target_actor_id = actor_id
	target_cell = cell
	var cells: Array[Vector2i] = [cell]
	affected_cells = cells


func cancel(reason: String) -> bool:
	if state != IntentState.ACTIVE:
		return false
	state = IntentState.CANCELED
	cancel_reason = reason
	return true


func mark_resolved() -> bool:
	if state != IntentState.ACTIVE:
		return false
	state = IntentState.RESOLVED
	return true


## CONTRACT: _test_summer_forecasts_match_hits
func damage_at(cell: Vector2i) -> int:
	if action_id == "thousand_gaze" and metadata.get("secondary_cells", []).has(cell):
		return int(metadata.get("secondary_damage", damage))
	return damage


func scaled_damage_at(battle, attacker, defender) -> int:
	return roundi(float(damage_at(defender.cell)) * RealmBattleRulesScript.incoming_summer_multiplier(battle, attacker, defender, action_id))


func preview_victim(battle):
	for unit in battle.actors.values():
		if unit.team == "player" and unit.is_alive() and BattleThreatPreview.targets_cell(self, unit, unit.cell):
			return unit
	return null


## A standalone hit against the current victim. When no one occupies the
## target area, the inspector labels raw power separately from expected loss.
func preview_health_damage(battle) -> int:
	if damage <= 0:
		return 0
	var victim = preview_victim(battle)
	if victim == null or not victim.has_method("preview_damage"):
		return damage
	if not BattleThreatPreview.can_reach(battle, self, victim):
		return 0
	var attacker = battle.actors.get(source_actor_id)
	var scaled_damage := scaled_damage_at(battle, attacker, victim)
	var flat_reduction: int = CollectibleBattleRuntimeScript.preview_incoming_flat_reduction(
		battle, victim, attacker, scaled_damage, damage_type
	)
	return victim.preview_damage(scaled_damage, damage_type, flat_reduction)
