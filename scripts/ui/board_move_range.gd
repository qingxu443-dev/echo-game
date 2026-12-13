class_name BoardMoveRange
extends RefCounted


## CONTRACT: _test_movement_matches_controller
static func cells(controller) -> Dictionary:
	var result := {}
	var actor = controller.get_active_character()
	if controller.phase != controller.BattlePhase.PLAYER or actor == null or not actor.is_alive() or actor.movement_locked(): return result
	if not controller.ap.can_spend(controller.player_move_cost()): return result
	var occupied: Dictionary = controller.get_occupied_cells(actor.actor_id)
	var limit: int = controller.player_move_step_limit()
	for dy in range(-limit, limit + 1):
		for dx in range(-limit, limit + 1):
			var goal: Vector2i = actor.cell + Vector2i(dx, dy)
			if absi(dx) + absi(dy) > limit or goal == actor.cell: continue
			if not GridRules.is_inside_bounds(goal, controller.grid_size): continue
			var path := GridRules.find_path(actor.cell, goal, controller.grid_size, controller.blocked_cells, occupied, limit)
			if GridRules.is_path_legal(actor.cell, path, controller.grid_size, controller.blocked_cells, occupied, limit): result[goal] = true
	return result


static func visible_cells(controller, selected_skill: int, state: Dictionary) -> Dictionary:
	if selected_skill >= 0 or str(state.get("move_actor_id", "")) != controller.active_character_id: return {}
	return cells(controller)


## Called with the exact green cells from this frame. Conditional strikes
## and terrain are separate risks, never counted as guaranteed avoided HP.
static func comparison(controller, cell: Vector2i, here: Dictionary, there: Dictionary, state: Dictionary) -> Dictionary:
	if not state.get("hover_reachable", false) or not state.get("attack_tiles_visible", true): return {}
	var hero = controller.get_active_character()
	var cost: int = controller.player_move_cost()
	var price := "免费" if cost == 0 else "%d AP" % cost
	var before := int(here.total_dmg)
	var after := int(there.total_dmg)
	var title := "敌方预告  %d → %d   ·   %s" % [before, after, price]
	var risk := str(there.caution)
	var hazard: Dictionary = controller.hazards.get(cell, {})
	if int(hazard.get("damage", 0)) > 0:
		var used: bool = int(controller.ledger.hazard_trigger_turn.get(hero.actor_id, -1)) == controller.turn_number
		var terrain := HazardField.label_of(str(hazard.get("kind", "")))
		var protected_step := not used and HazardField.walker_ready(controller, hero)
		var warning := "本回合地形已结算" if used else "踏入%s会触发地面伤害" % terrain
		if protected_step: warning = "踏霜长靴免伤，下次直击 +15%"
		risk = warning if risk.is_empty() else "%s，另有条件追击" % warning
		if not used and not protected_step: title = "落点有%s   ·   %s" % [terrain, price]
	var good := false
	var note := ""
	if risk.is_empty() and after == 0 and there.entries.is_empty():
		if before > 0 or here.hit_count > 0:
			note = "可避开 %d 次预告攻击" % int(here.hit_count)
			good = true
		elif not str(here.caution).is_empty():
			note = "可离开追击范围"
			good = true
		else:
			note = "落点无直接攻击预告"
	elif after >= hero.health:
		title += "  [致死!]"
	elif after < before and risk.is_empty():
		good = true
	if state.get("chest_guard", false) and not controller.ledger.guarded_chest and BattleLootService.cell_beside_chest(controller, cell):
		var tally := BattleLootService.chest_counts(controller)
		if tally.x == tally.y and risk.is_empty() and there.entries.is_empty():
			note = "在此结束回合可完成驻守" if note.is_empty() else note + " · 可驻守"
	var lines := GameplayHudLayout.threat_lines(there.entries, risk)
	if not note.is_empty(): lines.append({"text": note, "color": UiPalette.TEXT_STRONG})
	var accent := UiPalette.CYAN if there.entries.is_empty() else UiPalette.WARN
	if good: accent = UiPalette.HP_PLAYER
	if not risk.is_empty(): accent = UiPalette.GOLD_LIGHT
	if after >= hero.health: accent = Color("#ff4d4f")
	return {"title": title, "lines": lines, "color": accent}
