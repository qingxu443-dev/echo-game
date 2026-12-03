class_name BattleContributionView
extends RefCounted

const P = preload("res://scripts/ui/theme_palette.gd")
const PANEL := Rect2(1070, 210, 194, 286)

static func draw(canvas: CanvasItem, font: Font, controller) -> void:
	var ledger: BattleLedger = controller.ledger
	if ledger.party_damage_dealt.is_empty() and ledger.party_damage_taken.is_empty() and ledger.collectible_contributions.is_empty():
		return
	canvas.draw_rect(PANEL, P.OVERLAY_BG)
	canvas.draw_rect(PANEL, P.PANEL_BORDER, false, 1.0)
	_line(canvas, font, 31, "本场贡献", P.GOLD_PALE, 18)
	_line(canvas, font, 55, "生命伤害 · 造成 / 承受", P.TEXT_MUTED)
	var y := 79
	for id in controller.party_order:
		var dealt := int(ledger.party_damage_dealt.get(id, 0))
		var taken := int(ledger.party_damage_taken.get(id, 0))
		var actor = controller.get_actor(id)
		if actor == null or (dealt == 0 and taken == 0): continue
		_line(canvas, font, y, "%s  %d / %d" % [actor.display_name_zh, dealt, taken])
		y += 22
		if y > 123: break
	var counts := ledger.collectible_contributions
	if counts.is_empty(): return
	var ids := counts.keys()
	ids.sort_custom(func(a, b): return counts[a] > counts[b] if counts[a] != counts[b] else String(a) < String(b))
	_line(canvas, font, y + 20, "主要藏品触发", P.GOLD_PALE)
	y += 43
	for index in range(mini(ids.size(), 3)):
		var id := StringName(ids[index])
		_line(canvas, font, y, "%s ×%d" % [SpringCollectibleCatalog.name_of(id), counts[String(id)]])
		y += 22


static func _line(canvas: CanvasItem, font: Font, offset: int, value: String, color: Color = P.TEXT_BODY, size: int = 14) -> void:
	canvas.draw_string(font, PANEL.position + Vector2(11, offset), value, HORIZONTAL_ALIGNMENT_LEFT, PANEL.size.x - 22, size, color)
