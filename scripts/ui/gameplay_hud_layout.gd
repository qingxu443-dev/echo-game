class_name GameplayHudLayout
extends RefCounted

const VIEW := Vector2(1280, 720)
const MAP_COLLECTIBLES := Rect2(1088, 18, 72, 38)
## 道具栏按钮：紧挨藏品按钮左侧，两者都只在春之境顶栏出现。
const MAP_ITEMS := Rect2(1000, 18, 72, 38)
const MAP_PAUSE := Rect2(1172, 18, 84, 38)
const BATTLE_PAUSE := Rect2(846, 84, 102, 38)
const ATTACK_TOGGLE := Rect2(332, 84, 102, 38)
const PHASE_BANNER := Rect2(440, 84, 400, 38)
const REALM_LAW := Rect2(24, 228, 284, 40)
const MODS := Rect2(24, 272, 284, 54)
const MUSHROOM_PHASE := Rect2(972, 530, 284, 66)
const THREAT_ROWS := 3


static func pause_rect(scene: CanvasItem) -> Rect2:
	if scene.has_method("get_pause_button_rect"): return scene.get_pause_button_rect()
	return scene.get_global_transform() * BATTLE_PAUSE


static func pause_visible(scene: Node) -> bool:
	if scene == null: return false
	if scene.has_method("_current_level"):
		if scene.get("inventory_open") == true: return false
		var ctrl = scene.get("controller")
		if ctrl == null or int(ctrl.get("phase")) == BattleController.BattlePhase.FINISHED:
			return false
	return true


static func map_fit(extent: Vector2) -> Transform2D:
	var factor := minf(extent.x / VIEW.x, extent.y / VIEW.y)
	if factor <= 0.0: factor = 1.0
	return Transform2D(Vector2(factor, 0), Vector2(0, factor), (extent - VIEW * factor) * 0.5)


static func threat_rect(rows: int, single_party: bool) -> Rect2:
	var bottom := PartyPortraitView.AREA.position.y - 32.0 if single_party else UiPalette.PORTRAIT_CARD_RECT.position.y - 8.0
	var height := 42.0 + mini(rows, THREAT_ROWS) * 19.0
	return Rect2(24, bottom - height, 284, height)


## Full damage/hit totals stay in the header; long detail lists reserve a row
## for the remaining attacks and keep conditional warnings visible.
static func threat_lines(entries: Array, caution: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var budget := THREAT_ROWS - (0 if caution.is_empty() else 1)
	var shown := entries.size() if entries.size() <= budget else budget - 1
	for index in range(shown): result.append(entries[index].duplicate(true))
	if shown < entries.size():
		result.append({"text": "另 %d 项攻击（已计入合计）" % (entries.size() - shown), "color": UiPalette.GOLD_PALE})
	if not caution.is_empty(): result.append({"text": caution, "color": Color("#ffd18a"), "font_size": 11})
	return result
