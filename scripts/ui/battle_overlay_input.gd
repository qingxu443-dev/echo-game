class_name BattleOverlayInput
extends RefCounted

const P = preload("res://scripts/ui/theme_palette.gd")
const TOGGLE_RECT := GameplayHudLayout.ATTACK_TOGGLE


static func select_movement(view) -> void:
	if view.controller.phase != BattleController.BattlePhase.PLAYER: return
	view.selected_skill = -1
	view.fx.move_actor_id = view.controller.active_character_id
	var cost: int = view.controller.player_move_cost()
	if view.controller.get_active_character().movement_locked():
		view.status_message = "魔化糯米生效中，无法移动或位移。"
	elif not view.controller.ap.can_spend(cost):
		view.status_message = "本次移动需要 %d AP，当前行动点不足。" % cost
	else:
		var limit: int = view.controller.player_move_step_limit()
		var price := "余响迅步免费" if cost == 0 else "%d AP" % cost
		view.status_message = "%s最多移动 %d 格 · %s。悬停绿区比较落点，右键取消。" % ["减速中，" if limit == 1 else "", limit, price]
	view.queue_redraw()


static func handle(view, position: Vector2) -> bool:
	if TOGGLE_RECT.has_point(position):
		view.fx.attack_tiles_visible = not view.fx.attack_tiles_visible
		view.status_message = "攻击地块预告已%s；敌人移动意图与伤害结算保持原样。" % ("显示" if view.fx.attack_tiles_visible else "隐藏")
		view.queue_redraw()
		return true
	if view.controller.phase != BattleController.BattlePhase.PLAYER: return false
	if view.controller.single_active_party and view.controller.party_order.size() > 1:
		var current: int = view.controller.party_order.find(view.controller.active_character_id)
		var vp_size: Vector2 = view.get_viewport_rect().size
		if current >= 0 and PartyPortraitView.card_rect(current, vp_size, view.controller.party_order.size()).has_point(position):
			select_movement(view)
			return true
	if view.selected_skill >= 0: return false
	var hero = view.controller.get_active_character()
	if hero == null or not hero.is_alive(): return false
	var foot: Vector2 = view.fx.actor_visual_pos.get(hero.actor_id, P.cell_center(hero.cell))
	var body := Rect2(foot + Vector2(-18, -P.STANDEE_HEIGHT + 7), Vector2(36, P.STANDEE_HEIGHT - 7))
	var clicked_cell := P.cell_at(position)
	if clicked_cell == hero.cell or (view.fx.move_actor_id != hero.actor_id and body.has_point(position)):
		select_movement(view)
		return true
	return false


static func draw_button(canvas: CanvasItem, visible: bool) -> void:
	canvas.draw_rect(TOGGLE_RECT, P.BUTTON_BG, true)
	canvas.draw_rect(TOGGLE_RECT, BoardOverlayRegion.ATTACK_LINE if visible else P.BUTTON_BORDER, false, 1.4)
	canvas.draw_string(ThemeDB.fallback_font, TOGGLE_RECT.position + Vector2(0, 24), "隐藏攻击区" if visible else "显示攻击区", HORIZONTAL_ALIGNMENT_CENTER, TOGGLE_RECT.size.x, 13, P.TEXT_STRONG)
