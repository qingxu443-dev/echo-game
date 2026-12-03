class_name PartyPortraitView
extends RefCounted

const P = preload("res://scripts/ui/theme_palette.gd")
const AREA := Rect2(24, 464, 284, 66)
const CARD_GAP: float = 6.0
const HORIZONTAL_MARGIN: float = 24.0
const VERTICAL_MARGIN: float = 24.0
const CARD_HEIGHT: float = 66.0


## The roster strip is anchored to the shared active-character panel rather than
## to a particular encounter scene. On shorter landscape viewports it moves up
## as one unit; on narrower viewports its cards share the available width.
static func area_rect(viewport_size: Vector2 = Vector2(1280.0, 720.0), party_count: int = 3) -> Rect2:
	var count: int = maxi(1, mini(party_count, 3))
	var available_width: float = maxf(1.0, viewport_size.x - HORIZONTAL_MARGIN * 2.0)
	var width: float = minf(AREA.size.x, available_width)
	var preferred_y: float = P.PORTRAIT_CARD_RECT.position.y - CARD_HEIGHT - 10.0
	var max_y: float = maxf(VERTICAL_MARGIN, viewport_size.y - CARD_HEIGHT - VERTICAL_MARGIN)
	var y: float = clampf(preferred_y, VERTICAL_MARGIN, max_y)
	return Rect2(HORIZONTAL_MARGIN, y, width, CARD_HEIGHT)


static func card_rect(index: int, viewport_size: Vector2 = Vector2(1280.0, 720.0), party_count: int = 3) -> Rect2:
	var count: int = maxi(1, mini(party_count, 3))
	var area := area_rect(viewport_size, count)
	var card_width: float = maxf(1.0, (area.size.x - CARD_GAP * float(count - 1)) / float(count))
	return Rect2(Vector2(area.position.x + float(index) * (card_width + CARD_GAP), area.position.y), Vector2(card_width, CARD_HEIGHT))


static func hit(controller, position: Vector2, viewport_size: Vector2 = Vector2(1280.0, 720.0)) -> String:
	if not controller.single_active_party or controller.party_order.size() <= 1:
		return ""
	for index in range(controller.party_order.size()):
		if card_rect(index, viewport_size, controller.party_order.size()).has_point(position):
			return controller.party_order[index]
	return ""


static func draw(canvas: CanvasItem, controller) -> void:
	if not controller.single_active_party or controller.party_order.size() <= 1:
		return
	var viewport_size: Vector2 = canvas.get_viewport_rect().size
	var area := area_rect(viewport_size, controller.party_order.size())
	var font := ThemeDB.fallback_font
	canvas.draw_string(font, area.position + Vector2(0, -7), "队伍成员 · 点击替补消耗 1 AP  [%s]" % BattleShortcuts.label("echo_switch"), HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 11, P.GOLD_PALE)
	for index in range(controller.party_order.size()):
		var actor = controller.get_actor(controller.party_order[index])
		if actor == null:
			continue
		var rect := card_rect(index, viewport_size, controller.party_order.size())
		var active: bool = actor.actor_id == controller.active_character_id and actor.is_available()
		var retired: bool = not actor.is_available()
		var can_switch: bool = not active and controller.phase == controller.BattlePhase.PLAYER and controller.ap.current >= 1 and not retired
		var tint := Color.WHITE if active else Color(0.55, 0.55, 0.58, 1.0)
		if retired:
			tint = Color(0.28, 0.26, 0.28, 1)
		canvas.draw_rect(rect, Color("#343027") if active else P.PANEL, true)
		canvas.draw_rect(rect, P.GOLD_LIGHT if active else (P.WARN if retired else P.PANEL_BORDER), false, 1.5)
		var portrait_width: float = minf(36.0, maxf(24.0, rect.size.x * 0.40))
		var image_rect := Rect2(rect.position + Vector2(5, 5), Vector2(portrait_width, 45))
		var portrait_path: String = actor.portrait_path if not actor.portrait_path.is_empty() else "res://assets/actors/portraits/%s.png" % actor.character_id
		var texture := TextureCache.get_texture(portrait_path)
		if texture != null:
			canvas.draw_texture_rect(texture, image_rect, false, tint)
		else:
			canvas.draw_string(font, image_rect.position + Vector2(4, 29), actor.glyph, HORIZONTAL_ALIGNMENT_LEFT, portrait_width - 4, 20, tint)
		var text_x: float = image_rect.end.x - rect.position.x + 5.0
		var text_width: float = maxf(1.0, rect.size.x - text_x - 4.0)
		var name_size: int = 9 if actor.display_name_zh.length() > 3 or rect.size.x < 84.0 else 11
		canvas.draw_string(font, rect.position + Vector2(text_x, 19), actor.display_name_zh, HORIZONTAL_ALIGNMENT_LEFT, text_width, name_size, P.TEXT if active else P.TEXT_DIM)
		var label := "上场中" if active else ("已退场" if retired else "1 AP")
		canvas.draw_string(font, rect.position + Vector2(text_x, 40), label, HORIZONTAL_ALIGNMENT_LEFT, text_width, 10, P.GOLD_LIGHT if active or can_switch else P.TEXT_DISABLED)
		var bar_width: float = maxf(1.0, rect.size.x - 10.0)
		var bar := Rect2(rect.position + Vector2(5, 56), Vector2(bar_width, 4))
		canvas.draw_rect(bar, P.HP_BG, true)
		var hp_ratio: float = clampf(float(actor.health) / float(maxi(1, actor.max_health)), 0.0, 1.0)
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp_ratio, 4)), P.HP_PLAYER * tint, true)
		if retired:
			canvas.draw_line(image_rect.position, image_rect.end, P.WARN, 2)
			canvas.draw_line(Vector2(image_rect.end.x, image_rect.position.y), Vector2(image_rect.position.x, image_rect.end.y), P.WARN, 2)
