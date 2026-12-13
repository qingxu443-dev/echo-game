class_name BoardView
extends RefCounted

## Composition layer of the 2.5D battlefield: the elevated stone slab grid,
## movement / hover / target hints and the targeting predicates. Everything
## else draws through the two layers it owns - the threat layer (what is
## about to hurt) and the world-object layer (what is standing on the slabs,
## depth-sorted).
##
## The shared isometric draw primitives live in the palette so all three
## layers depend downward only: BoardView -> {threat, objects} -> palette.

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const CombatGeometryScript = preload("res://scripts/battle/combat_geometry.gd")
const P = preload("res://scripts/ui/theme_palette.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")
const BoardObjectsViewScript = preload("res://scripts/ui/board_objects_view.gd")
const SummonServiceScript = preload("res://scripts/battle/summon_service.gd")
const SkillRegistryScript = preload("res://scripts/battle/skill_registry.gd")
const CharacterSkillRuntimeScript = preload("res://scripts/battle/character_skill_runtime.gd")


static func draw(canvas: CanvasItem, controller, selected_skill: int, skill_bar: Array, fx_state: Dictionary = {}) -> void:
	_draw_grid(canvas, controller)
	_draw_deploy_zone(canvas, controller)
	# Paint flat regions once, then restore red threat boundaries and the
	# unchanged enemy movement arrows above any player selection fill.
	BoardThreatViewScript.draw_hazard_tiles(canvas, controller, fx_state)
	BoardThreatViewScript.draw_formation_links(canvas, controller, fx_state)
	var attack := BoardThreatTiles.build(controller) if fx_state.get("attack_tiles_visible", true) else {}
	BoardOverlayRegion.draw(canvas, attack, BoardOverlayRegion.ATTACK_FILL, BoardOverlayRegion.ATTACK_LINE)
	var movement := BoardMoveRange.visible_cells(controller, selected_skill, fx_state)
	BoardOverlayRegion.draw(canvas, movement, BoardOverlayRegion.MOVE_FILL, BoardOverlayRegion.MOVE_LINE)
	_draw_hover_hint(canvas, controller, fx_state)
	var skill_target := _draw_target_hints(canvas, controller, selected_skill, skill_bar, fx_state)
	BoardOverlayRegion.draw_boundary(canvas, attack, BoardOverlayRegion.ATTACK_LINE, 3.2)
	BoardThreatViewScript.draw_telegraphs(canvas, controller, fx_state, false)
	BoardObjectsViewScript.draw_dropped_loot(canvas, controller, fx_state)
	BoardObjectsViewScript.draw_depth_sorted_objects(canvas, controller, fx_state)
	BoardThreatViewScript.draw_impact_flashes(canvas, fx_state)
	BoardThreatViewScript.draw_telegraph_labels(canvas, controller, fx_state)
	BoardThreatViewScript.draw_popups(canvas, fx_state)
	BoardThreatViewScript.draw_danger_vignette(canvas, controller, fx_state)
	var hovered: Vector2i = fx_state.get("hover_cell", Vector2i(-1, -1))
	fx_state["hover_reachable"] = movement.has(hovered)
	var legend := overlay_legend(movement.has(hovered), attack.has(hovered), skill_target)
	var font := ThemeDB.fallback_font
	var text_size := DesktopDisplayPreferences.line_size(font, legend, 920, 12)
	canvas.draw_string(font, Vector2(332, 548), legend, HORIZONTAL_ALIGNMENT_LEFT, 920, text_size, P.TEXT_FAINT)


static func overlay_legend(can_move: bool, in_attack: bool, skill_target: bool) -> String:
	var labels: PackedStringArray = []
	if can_move: labels.append("可移动")
	if in_attack: labels.append("敌方攻击范围")
	if skill_target: labels.append("可选技能目标")
	if not labels.is_empty(): return "悬停格 · " + " · ".join(labels)
	return "红区：敌方攻击  红虚线：条件攻击  白箭头：敌方移动  点击角色显示绿区  淡黄区：技能范围"


# --- 2.5D isometric stone slab grid -----------------------------------------

static func _draw_grid(canvas: CanvasItem, controller) -> void:
	P.board_grid_size = controller.grid_size
	var view_size := P.view_grid_size()
	var max_x: int = view_size.x - 1
	var max_y: int = view_size.y - 1

	# Soft ambient drop shadow beneath the floating ruin board (in view-space)
	var shadow_poly := PackedVector2Array([
		P.view_cell_diamond(Vector2i(0, 0), -4.0, P.ISO_TILE_DEPTH + 10.0)[0],
		P.view_cell_diamond(Vector2i(max_x, 0), -4.0, P.ISO_TILE_DEPTH + 10.0)[1],
		P.view_cell_diamond(Vector2i(max_x, max_y), -4.0, P.ISO_TILE_DEPTH + 10.0)[2],
		P.view_cell_diamond(Vector2i(0, max_y), -4.0, P.ISO_TILE_DEPTH + 10.0)[3],
	])
	canvas.draw_colored_polygon(shadow_poly, Color(0.01, 0.015, 0.025, 0.55))

	# Draw tiles back-to-front by view-space isometric depth (vx + vy)
	for depth in range(view_size.x + view_size.y - 1):
		for vx in range(view_size.x):
			var vy: int = depth - vx
			if vy < 0 or vy >= view_size.y:
				continue
			var vc := Vector2i(vx, vy)
			var logical_cell := P.from_view_cell(vc)
			var pts := P.view_cell_diamond(vc)
			var fill := P.BOARD_LIGHT if (logical_cell.x + logical_cell.y) % 2 == 0 else P.BOARD_DARK
			canvas.draw_colored_polygon(pts, fill)
			P.draw_polyline_closed(canvas, pts, P.BOARD_LINE, 1.0)

			# Outer front edges in view-space always carry the 2.5D slab thickness
			if vy == max_y:
				var left_face := PackedVector2Array([
					pts[3],
					pts[2],
					pts[2] + Vector2(0.0, P.ISO_TILE_DEPTH),
					pts[3] + Vector2(0.0, P.ISO_TILE_DEPTH),
				])
				canvas.draw_colored_polygon(left_face, P.BOARD_SIDE_LEFT)
				P.draw_polyline_closed(canvas, left_face, Color(0.09, 0.11, 0.14, 0.9), 1.0)
			if vx == max_x:
				var right_face := PackedVector2Array([
					pts[2],
					pts[1],
					pts[1] + Vector2(0.0, P.ISO_TILE_DEPTH),
					pts[2] + Vector2(0.0, P.ISO_TILE_DEPTH),
				])
				canvas.draw_colored_polygon(right_face, P.BOARD_SIDE_RIGHT)
				P.draw_polyline_closed(canvas, right_face, Color(0.07, 0.08, 0.11, 0.9), 1.0)


# --- movement / hover / target hints ----------------------------------------

## §11.1 部署区. Same diamond vocabulary as the move hints, different hue: the
## player is choosing a starting position, not spending this turn's movement.
static func _draw_deploy_zone(canvas: CanvasItem, controller) -> void:
	if controller.phase != controller.BattlePhase.DEPLOY:
		return
	var placed: Dictionary = {}
	for index in range(controller.deploy_index):
		var member = controller.get_actor(controller.deploy_order[index])
		if member != null:
			placed[member.cell] = index + 1
	for cell in controller.deploy_zone:
		if controller.blocked_cells.has(cell):
			continue
		if controller.beacons.has(cell) and int(controller.beacons[cell].get("health", 0)) > 0:
			continue
		var pending_here: bool = placed.has(cell)
		var pts := P.cell_diamond(cell, 3.0)
		canvas.draw_colored_polygon(pts, P.DEPLOY_ACTIVE_FILL if pending_here else P.DEPLOY_FILL)
		P.draw_polyline_closed(canvas, pts, P.DEPLOY_ACTIVE_LINE if pending_here else P.DEPLOY_LINE, 2.4 if pending_here else 1.4)
		if pending_here:
			canvas.draw_string(ThemeDB.fallback_font, P.cell_center(cell) + Vector2(-16, 4), "就位%d" % placed[cell], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.GOLD_PALE)


static func _draw_hover_hint(canvas: CanvasItem, controller, fx_state: Dictionary) -> void:
	if not fx_state.has("hover_cell"):
		return
	var cell: Vector2i = fx_state["hover_cell"]
	if not P.is_inside_board(cell, controller.grid_size):
		return
	var pts := P.cell_diamond(cell, 1.5)
	P.draw_polyline_closed(canvas, pts, P.HOVER_LINE, 2.0)


static func _draw_target_hints(canvas: CanvasItem, controller, selected_skill: int, skill_bar: Array, fx_state: Dictionary) -> bool:
	if controller.phase != controller.BattlePhase.PLAYER:
		return false
	if selected_skill < 0 or selected_skill >= skill_bar.size():
		return false
	var skill: Dictionary = skill_bar[selected_skill]
	var mode := str(skill["mode"])
	var hovered: Vector2i = fx_state.get("hover_cell", Vector2i(-1, -1))
	if mode == "cell":
		var definition = SkillRegistryScript.get_skill(StringName(str(skill["id"])))
		if not SkillBarView.is_affordable(controller, skill):
			return false
		var aim_cells := {}
		for y in range(controller.grid_size.y):
			for x in range(controller.grid_size.x):
				var cell := Vector2i(x, y)
				if not SkillEffects.area_cells(controller, definition, cell).is_empty(): aim_cells[cell] = true
		BoardOverlayRegion.draw_boundary(canvas, aim_cells, P.GOLD, 1.2)
		var area := SkillEffects.area_cells(controller, definition, hovered)
		BoardOverlayRegion.draw(canvas, area, BoardOverlayRegion.SKILL_FILL, BoardOverlayRegion.SKILL_LINE)
		return not area.is_empty()
	var hover_is_target := false
	if mode == "actor":
		var hero = controller.get_active_character()
		var sid := str(skill["id"])
		for actor_id in controller.actors:
			if not can_target(controller, skill_bar, sid, str(actor_id)):
				continue
			var enemy = controller.actors[actor_id]
			var enemy_footprint: Dictionary = {}
			for occupied_cell in enemy.occupied_cells():
				enemy_footprint[occupied_cell] = true
			hover_is_target = hover_is_target or enemy_footprint.has(hovered)
			BoardOverlayRegion.draw(canvas, enemy_footprint, BoardOverlayRegion.SKILL_FILL, BoardOverlayRegion.SKILL_LINE)
			var will_melee: bool = hero != null and (GridRulesScript.manhattan_distance(hero.cell, enemy.cell) == 1 or sid == "sakura_flowing_wind")
			if will_melee and enemy.melee_tolerance_max > 0 and enemy.melee_tolerance + 1 >= enemy.melee_tolerance_max:
				var tip_pos := P.cell_center(enemy.cell) + Vector2(-46.0, -P.STANDEE_HEIGHT - 28.0)
				var pill := Rect2(tip_pos, Vector2(92.0, 18.0))
				canvas.draw_rect(pill, Color(0.62, 0.12, 0.10, 0.94), true)
				canvas.draw_rect(pill, Color("#ffae52"), false, 1.4)
				canvas.draw_string(ThemeDB.fallback_font, pill.position + Vector2(0.0, 13.0), "⚠ 命中触发反击!", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 10, Color("#fff5e0"))
		var skill_def = SkillRegistryScript.get_skill(StringName(sid))
		if sid == "sakura_flowing_wind" and skill_def != null:
			var dash_aims := {}
			for y in range(controller.grid_size.y):
				for x in range(controller.grid_size.x):
					var aim_cell := Vector2i(x, y)
					var landing := SkillEffects.flowing_wind_landing_cell(controller, skill_def, aim_cell)
					if landing != Vector2i(-1, -1):
						dash_aims[aim_cell] = true
			BoardOverlayRegion.draw_boundary(canvas, dash_aims, P.GOLD, 1.2)
			var hover_landing := SkillEffects.flowing_wind_landing_cell(controller, skill_def, hovered)
			if hover_landing != Vector2i(-1, -1):
				BoardOverlayRegion.draw(canvas, {hover_landing: true}, BoardOverlayRegion.SKILL_FILL, BoardOverlayRegion.SKILL_LINE)
				hover_is_target = true
		if skill_def != null:
			for b_cell in controller.beacons:
				var b: Dictionary = controller.beacons[b_cell]
				if str(b.get("kind", "")) != "ward_node" or int(b.get("health", 0)) <= 0:
					continue
				if CharacterSkillRuntimeScript.can_aim_ward_node(controller, skill_def, b_cell):
					BoardOverlayRegion.draw(canvas, {b_cell: true}, BoardOverlayRegion.SKILL_FILL, BoardOverlayRegion.SKILL_LINE)
					hover_is_target = hover_is_target or b_cell == hovered
	if mode == "ally":
		for actor_id in controller.actors:
			if not can_target_ally(controller, skill_bar, str(skill["id"]), str(actor_id)):
				continue
			var cell: Vector2i = controller.actors[actor_id].cell
			BoardOverlayRegion.draw(canvas, {cell: true}, BoardOverlayRegion.SKILL_FILL, BoardOverlayRegion.SKILL_LINE)
			hover_is_target = hover_is_target or cell == hovered
	return hover_is_target


# --- targeting predicates (single source of truth with BattleView & tests) ---

static func can_target(controller, skill_bar: Array, skill_id: String, actor_id: String) -> bool:
	var player = controller.get_active_character()
	if player == null:
		return false
	var actor = controller.get_actor(actor_id)
	if actor == null or actor.team != "enemy" or not actor.is_alive():
		return false

	if skill_id.begins_with("summon:"):
		var entry: Dictionary = _entry_for(skill_bar, skill_id)
		if entry.is_empty():
			return false
		var aim_cell: Vector2i = CombatGeometryScript.closest_footprint_cell(player.cell, actor)
		var distance: int = GridRulesScript.manhattan_distance(player.cell, aim_cell)
		if distance < int(entry["min_range"]) or distance > int(entry["max_range"]):
			return false
		return SummonServiceScript.can_summon(controller, StringName(skill_id.substr(7)), actor_id)

	var skill = SkillRegistryScript.get_skill(StringName(skill_id))
	if skill == null:
		return false
	return CharacterSkillRuntimeScript.can_aim(controller, skill, actor)


static func can_target_ally(controller, skill_bar: Array, skill_id: String, actor_id: String) -> bool:
	var player = controller.get_active_character()
	if player == null:
		return false
	var actor = controller.get_actor(actor_id)
	if actor == null or actor.team != "player":
		return false
	var revivable: bool = actor.is_downed() and not controller.ledger.oath_shield_revived.has(actor_id)
	if not (actor.is_alive() or revivable):
		return false
	var entry: Dictionary = _entry_for(skill_bar, skill_id)
	if entry.is_empty() or str(entry["mode"]) != "ally":
		return false
	var distance: int = absi(actor.cell.x - player.cell.x) + absi(actor.cell.y - player.cell.y)
	return distance >= int(entry["min_range"]) and distance <= int(entry["max_range"])


static func _entry_for(skill_bar: Array, skill_id: String) -> Dictionary:
	for entry in skill_bar:
		if str(entry["id"]) == skill_id:
			return entry
	return {}
