class_name JourneyGuide
extends RefCounted

static var _visible := true


static func toggle_from(event: InputEvent) -> bool:
	if not event is InputEventKey or event.keycode != KEY_F1 or not event.pressed or event.echo:
		return false
	_visible = not _visible
	return true


static func lesson_voice_line(view) -> StringName:
	if not _visible or view.spring_mode or view.inventory_open or view.selected_skill >= 0:
		return &""
	return BattleBannerText.lesson_line(view.controller, view._current_level())


static func battle_message(view) -> String:
	var battle: BattleController = view.controller
	var level: EncounterDefinition = view._current_level()
	var base: String = view.status_message
	if battle.phase == BattleController.BattlePhase.DEPLOY:
		return BattleBannerText.effective_message(battle, level, base)
	if level == null or battle.phase != BattleController.BattlePhase.PLAYER:
		return base
	var is_lesson := String(level.level_id).begins_with("lesson_")
	if not view.spring_mode and not is_lesson: return base
	if not _visible: return base + "  [F1 引导]"
	if view.inventory_open or view.selected_skill >= 0 or not view.fx.move_actor_id.is_empty(): return base
	if is_lesson:
		return BattleBannerText.effective_message(battle, level, base) + "  [F1 跳过]"
	if battle.turn_number == 1 and battle.party_order.size() > 1 and not battle.ledger.manual_switch_used:
		if battle.get_switchable_characters().size() > 1:
			return "任选一位替补头像，花 1 AP 换人。新角色在原格上场。 [F1 跳过]"
	if battle.turn_number == 1 and battle.ledger.manual_switch_used:
		return "换人成功。先查看红色攻击区，再用剩余 AP 移动或施放技能。 [F1 跳过]"
	return base


static func map_message(run: SpringRun, selected: StringName) -> String:
	if run.finished: return ""
	if not _visible: return "[F1 显示出征引导]"
	var hint: String
	if run.route_plan != null and run.route_plan.is_planning():
		hint = "沿连线逐层选择，路线抵达首领后即可锁定。"
	elif run.current_node.is_empty():
		hint = "选一处起点。沿连线前进，比较战斗、事件和休整。"
	elif run.can_enter(selected):
		hint = "检查选中地点和后续连线，确认后前往。"
	else:
		hint = "沿连线选下一站。道具可在地图顶栏打开。"
	return hint + " [F1 跳过]"
