class_name HudView
extends RefCounted

## Left: turn, build, incoming attacks and party. Right: enemy order and inspector.

const IntentScript = preload("res://scripts/battle/battle_intent.gd")
const IntentPlannerScript = preload("res://scripts/battle/intent_planner.gd")
const P = preload("res://scripts/ui/theme_palette.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const RealmBattleRulesScript = preload("res://scripts/battle/realm_battle_rules.gd")
const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")

const PORTRAIT_DIR: String = "res://assets/actors/portraits/"


static func draw_header(canvas: CanvasItem, level, level_index: int, level_count: int) -> void:
	var font := ThemeDB.fallback_font
	var rect := P.TOP_LEFT_RECT
	_draw_card(canvas, rect, P.PANEL, P.PANEL_BORDER)

	var title: String = "ECHO · 遗迹守望"
	if level != null:
		title = "%s  (%d/%d)" % [level.display_name_zh, level_index + 1, level_count]
	canvas.draw_string(font, rect.position + Vector2(14.0, 26.0), title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24.0, 15, P.GOLD_PALE)


static func draw_status(canvas: CanvasItem, controller, status_message: String, fx_state: Dictionary = {}) -> void:
	var font := ThemeDB.fallback_font
	_draw_turn_and_ap(canvas, font, controller, fx_state)
	_draw_camera_controls(canvas, font, controller, fx_state)
	_draw_active_mods(canvas, font, controller)
	BattleOverlayInput.draw_button(canvas, fx_state.get("attack_tiles_visible", true))
	BoardThreatViewScript.draw_phase_banner(canvas, fx_state)
	_draw_guide_banner(canvas, font, status_message)
	_draw_portrait_card(canvas, font, controller)
	_draw_incoming_threat_card(canvas, font, controller, fx_state)
	_draw_enemy_order_card(canvas, font, controller, fx_state)
	_draw_enemy_inspector_card(canvas, font, controller, fx_state)


static func draw_party(canvas: CanvasItem, controller) -> void:
	PartyPortraitView.draw(canvas, controller)


# --- top-left: turn + visual AP pips ----------------------------------------

## 顶栏 AP 条要画几格。抽成函数是为了让它可测：这段逻辑以前写死在 `_draw` 里，
## 临时加 AP 之后少画一格也没有任何断言能发现。
static func ap_bar_total(controller) -> int:
	return maxi(1, controller.ap.display_ceiling())


static func chest_label(tally: Vector2i, guard: bool, stationed: bool = false) -> String:
	if not guard or tally.y == 0: return "遗迹宝箱 %d/%d" % [tally.x, tally.y]
	if tally.x == 0: return "宝箱失守 · 下战再试"
	var tier := "驻守升稀有" if not stationed else "全保选稀有"
	return "护宝 %d/%d · %s" % [tally.x, tally.y, tier if tally.x == tally.y else "守住选普通"]


static func _draw_turn_and_ap(canvas: CanvasItem, font: Font, controller, fx_state: Dictionary) -> void:
	var guard := bool(fx_state.get("chest_guard", false))
	var rect := P.TOP_LEFT_RECT
	canvas.draw_string(font, rect.position + Vector2(14.0, 56.0), "回合 %02d" % controller.turn_number, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, P.TEXT_STRONG)

	var ap_label_pos := rect.position + Vector2(106.0, 55.0)
	var tally := BattleLootService.chest_counts(controller)
	var color := P.CYAN if guard and tally.x == tally.y else P.GOLD_PALE
	if tally.x == 0: color = P.WARN if tally.y > 0 else P.TEXT_MUTED
	canvas.draw_string(font, ap_label_pos, chest_label(tally, guard, controller.ledger.guarded_chest), HORIZONTAL_ALIGNMENT_LEFT, 168, 13, color)

	if guard and tally.x > 0 and controller.phase != BattleController.BattlePhase.FINISHED and not fx_state.get("skill_inspected", false):
		var text := "护宝  ·  保住至少一箱，胜利可选普通藏品。"
		if tally.x == tally.y:
			text = "护宝  ·  保住宝箱可选普通藏品。在任一宝箱上下左右一格结束回合或取胜，并全保，升至稀有。"
			if controller.ledger.guarded_chest:
				text = "驻守完成  ·  现在可以离开宝箱。保住全部宝箱，胜利后挑选稀有藏品。"
			elif controller.phase == BattleController.BattlePhase.PLAYER and BattleLootService.beside_chest(controller):
				text = "已在宝箱旁  ·  现在结束回合或取胜即可完成驻守。全保可选稀有藏品。"
		canvas.draw_string(font, Vector2(332, 590), text, HORIZONTAL_ALIGNMENT_LEFT, 916, 14, color)

	var pip_start := rect.position + Vector2(14.0, 74.0)
	var total_ap: int = ap_bar_total(controller)
	var cur_ap: int = controller.ap.current
	var pip_count := mini(total_ap, 8)
	var pip_w: float = minf(38.0, (rect.size.x - 28.0 - float(pip_count - 1) * 6.0) / float(pip_count))
	for i in range(pip_count):
		var pr := Rect2(pip_start.x + float(i) * (pip_w + 6.0), pip_start.y, pip_w, 12.0)
		var filled: bool = i < cur_ap
		canvas.draw_rect(pr, P.GOLD_LIGHT if filled else Color(0.14, 0.16, 0.19, 1.0), true)
		canvas.draw_rect(pr, P.GOLD_PALE if filled else P.PANEL_BORDER, false, 1.2)
	if total_ap > pip_count or controller.ap.food_bonus > 0:
		canvas.draw_string(font, rect.position + Vector2(14, 96), "AP %d / %d" % [cur_ap, total_ap], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 28, 10, P.GOLD_PALE)


static func _draw_camera_controls(canvas: CanvasItem, font: Font, controller, fx_state: Dictionary = {}) -> void:
	_draw_card(canvas, P.CAM_LEFT_BTN, P.PANEL, P.PANEL_BORDER)
	_draw_card(canvas, P.CAM_RIGHT_BTN, P.PANEL, P.PANEL_BORDER)
	canvas.draw_string(font, P.CAM_LEFT_BTN.position + Vector2(18.0, 21.0), "[%s] 逆时针视角" % BattleShortcuts.label("echo_rotate_left"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_FAINT)
	canvas.draw_string(font, P.CAM_RIGHT_BTN.position + Vector2(18.0, 21.0), "[%s] 顺时针视角" % BattleShortcuts.label("echo_rotate_right"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_FAINT)
	var law_text := EncounterLaws.summary(controller.law_overrides, controller.team_ap)
	var label := "当前镜头：" + P.camera_label() if law_text.is_empty() else law_text
	canvas.draw_string(font, Vector2(P.CAM_LEFT_BTN.position.x + 2.0, P.CAM_LEFT_BTN.end.y + 18.0), label, HORIZONTAL_ALIGNMENT_LEFT, P.SPEED_BTN.position.x - P.CAM_LEFT_BTN.position.x - 6.0, 11, P.GOLD)
	var speed_label: String = str(fx_state.get("playback_speed_label", "1×"))
	_draw_card(canvas, P.SPEED_BTN, P.BUTTON_BG if speed_label != "1×" else P.PANEL, P.GOLD if speed_label != "1×" else P.PANEL_BORDER)
	canvas.draw_string(font, P.SPEED_BTN.position + Vector2(6.0, 15.0), "[F] 演播 %s" % speed_label, HORIZONTAL_ALIGNMENT_LEFT, P.SPEED_BTN.size.x - 10.0, 11, P.GOLD_PALE if speed_label != "1×" else P.TEXT_FAINT)


static func _draw_active_mods(canvas: CanvasItem, font: Font, controller) -> void:
	if controller.run_state == null:
		return
	# Backpack / Equipment toggle button
	var bag_n: int = controller.run_state.backpack.size()
	var w_tag: String = "有武" if not controller.run_state.equipped_weapon.is_empty() else "无武"
	var a_tag: String = "有甲" if not controller.run_state.equipped_armor.is_empty() else "无甲"
	_draw_card(canvas, P.BAG_BTN, P.BUTTON_BG if bag_n > 0 else P.PANEL, P.GOLD_LIGHT if bag_n > 0 else P.PANEL_BORDER)
	canvas.draw_string(font, P.BAG_BTN.position + Vector2(14.0, 22.0), "[%s] 装备/背包 (%d) · %s/%s" % [BattleShortcuts.label("echo_inventory"), bag_n, w_tag, a_tag], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.BUTTON_TEXT if bag_n > 0 else P.TEXT_FAINT)

	var law: Dictionary = RealmBattleRulesScript.describe(controller.run_state.region_id) if controller.run_state.region_id != &"" else {}
	var syn_badge: String = SynergyCatalogScript.compact_badge_text(controller.run_state.collectible_ids)
	var dew_bonuses: Dictionary = DewRulesScript.battle_bonuses(controller.run_state.dew_snapshot)
	var dew_count: int = 0
	for k in dew_bonuses:
		if float(dew_bonuses[k]) > 0.0:
			dew_count += 1
	if not law.is_empty() or not syn_badge.is_empty() or dew_count > 0:
		var law_rect := GameplayHudLayout.REALM_LAW
		_draw_card(canvas, law_rect, Color(0.11, 0.14, 0.16, 0.92), P.GOLD if not law.is_empty() else P.CYAN)
		var title_line: String = str(law.get("title", "构筑激活"))
		if dew_count > 0:
			title_line += " · 花露祈福×%d" % dew_count
		var both := not law.is_empty() and not syn_badge.is_empty()
		var width := law_rect.size.x - 18.0
		canvas.draw_string(font, law_rect.position + Vector2(10, 12 if both else 15), title_line, HORIZONTAL_ALIGNMENT_LEFT, width, 11, P.GOLD_LIGHT)
		if not law.is_empty():
			canvas.draw_string(font, law_rect.position + Vector2(10, 24 if both else 31), str(law.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, width, 10, P.TEXT_BODY)
		if not syn_badge.is_empty():
			canvas.draw_string(font, law_rect.position + Vector2(10, 36 if both else 31), syn_badge.replace(" · ", " "), HORIZONTAL_ALIGNMENT_LEFT, width, 10, P.CYAN)

	var names: Array[String] = controller.run_state.active_mod_names()
	var war_spirit_active: bool = controller.run_state.mushroom_war_spirit_enabled
	if names.is_empty() and not war_spirit_active:
		return
	var rect := GameplayHudLayout.MODS
	_draw_card(canvas, rect, Color(0.12, 0.14, 0.17, 0.90), P.CYAN)
	if war_spirit_active:
		var stacks: int = clampi(controller.run_state.mushroom_war_spirit_stacks, 0, 10)
		canvas.draw_string(font, rect.position + Vector2(12, 16),
			"菌王战意 %d/10 · 伤害 +%d%%" % [stacks, stacks * 3],
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24, 12, P.GOLD_LIGHT)
	else:
		canvas.draw_string(font, rect.position + Vector2(12, 16), "回声铭文 / 遗物 · %d" % names.size(), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24, 11, P.CYAN)
	for i in range(mini(names.size(), 6)):
		var offset := Vector2(12 + (i % 3) * 88, 32 + (i / 3) * 16)
		canvas.draw_string(font, rect.position + offset, "◆ " + names[i], HORIZONTAL_ALIGNMENT_LEFT, 84, 11, P.GOLD_PALE)


# --- top-center: interactive guide / status banner --------------------------

static func _draw_guide_banner(canvas: CanvasItem, font: Font, message: String) -> void:
	var rect := P.GUIDE_BANNER_RECT
	_draw_card(canvas, rect, Color(0.13, 0.15, 0.18, 0.94), P.GOLD)
	canvas.draw_rect(Rect2(rect.position, Vector2(5.0, rect.size.y)), P.GOLD_LIGHT, true)
	var width := rect.size.x - 28.0
	var size := DesktopDisplayPreferences.block_size(font, message, width, 14, 2)
	WrappedText.draw(canvas, font, message, rect.position + Vector2(16.0, 22.0), width, size, P.TEXT, 2)


# --- bottom-left: hero portrait + bottom HP bar -----------------------------

static func _draw_portrait_card(canvas: CanvasItem, font: Font, controller) -> void:
	var rect := P.PORTRAIT_CARD_RECT
	_draw_card(canvas, rect, Color(0.13, 0.15, 0.18, 0.96), P.GOLD)

	var hero = controller.get_active_character()
	if hero == null:
		return

	# Portrait frame on the left
	var p_size: float = 96.0
	var p_rect := Rect2(rect.position + Vector2(12.0, 12.0), Vector2(p_size, p_size))
	canvas.draw_rect(p_rect, Color(0.09, 0.11, 0.14, 1.0), true)
	var p_key: String = String(hero.character_id) if hero.character_id != &"" else String(hero.actor_id)
	var tex: Texture2D = TextureCache.get_illustration(PORTRAIT_DIR + p_key)
	if tex != null:
		canvas.draw_texture_rect(tex, p_rect, false)
	canvas.draw_rect(p_rect, P.GOLD_LIGHT, false, 2.0)

	# HP bar & shield bar directly underneath the portrait (full card width)
	var hp_y: float = p_rect.end.y + 10.0
	var bar_rect := Rect2(rect.position.x + 12.0, hp_y, rect.size.x - 24.0, 18.0)
	canvas.draw_rect(bar_rect, P.HP_BG, true)
	var hp_ratio: float = clampf(float(hero.health) / float(maxi(1, hero.max_health)), 0.0, 1.0)
	if hp_ratio > 0.0:
		canvas.draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * hp_ratio, bar_rect.size.y)), P.HP_PLAYER, true)
	if hero.shield > 0:
		var sh_ratio: float = clampf(float(hero.shield) / float(maxi(1, hero.max_health)), 0.0, 1.0)
		canvas.draw_rect(Rect2(bar_rect.position.x, bar_rect.position.y - 4.0, bar_rect.size.x * minf(1.0, sh_ratio * 2.5), 3.0), P.HP_SHIELD, true)
	canvas.draw_rect(bar_rect, Color(0.45, 0.50, 0.56, 0.9), false, 1.2)

	var hp_text: String = "HP %d / %d" % [hero.health, hero.max_health]
	if hero.shield > 0:
		hp_text += "  (+%d 盾)" % hero.shield
	canvas.draw_string(font, bar_rect.position + Vector2(8.0, 14.0), hp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.97, 0.98))

	# Compact stats to the right of the portrait
	var info_x: float = p_rect.end.x + 14.0
	var name_str: String = String(hero.display_name_zh) if not String(hero.display_name_zh).is_empty() else String(hero.actor_id)
	canvas.draw_string(font, Vector2(info_x, rect.position.y + 28.0), name_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, P.TEXT)
	if not String(hero.role_label_zh).is_empty():
		canvas.draw_string(font, Vector2(info_x, rect.position.y + 46.0), String(hero.role_label_zh), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.GOLD)
	canvas.draw_string(font, Vector2(info_x, rect.position.y + 68.0), "攻 %d   防 %d" % [hero.combat_attack(), hero.combat_defense()], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_BODY)

	# Ultimate energy pips
	canvas.draw_string(font, Vector2(info_x, rect.position.y + 88.0), "能量", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.CYAN)
	for i in range(hero.ultimate_energy_max):
		var c := Vector2(info_x + 38.0 + float(i) * 16.0, rect.position.y + 83.0)
		var lit: bool = i < hero.ultimate_energy
		canvas.draw_circle(c, 5.0, P.CYAN if lit else Color(0.18, 0.21, 0.25))
		canvas.draw_arc(c, 5.0, 0.0, TAU, 16, P.TEXT_DIM, 1.0)

	# Character signature resource (e.g. Sakura's Blade Intent) or character passive summary
	if hero.has_resource():
		var res_label: String = hero.resource_name_zh if not hero.resource_name_zh.is_empty() else "蓄力"
		var res_text: String = "%s %d / %d" % [res_label, hero.resource_current, hero.resource_max]
		var res_col: Color = P.RING_PETAL if hero.is_resource_full() else P.PETAL_LABEL
		if hero.is_resource_full():
			res_text += " · 满"
		canvas.draw_string(font, Vector2(info_x, rect.position.y + 106.0), res_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, res_col)
	elif controller.has_passive(hero.actor_id, &"oath_vow"):
		var vow: int = controller.get_oath_vow_stacks()
		canvas.draw_string(font, Vector2(info_x, rect.position.y + 106.0), "守誓 %d / %d" % [vow, P.OATH_VOW_MAX], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.GOLD_LIGHT)
	elif controller.has_passive(hero.actor_id, &"dest_lee_death_embers"):
		canvas.draw_string(font, Vector2(info_x, rect.position.y + 106.0), "死亡余烬 · 引燃共鸣", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#ff8a4c"))

	var food_summary := SupplyFoodEffects.summary(hero)
	if not food_summary.is_empty():
		canvas.draw_string(font, Vector2(rect.position.x + 12, rect.end.y + 16), food_summary, HORIZONTAL_ALIGNMENT_LEFT, 480, 11, P.GOLD_PALE)


# --- top-right: enemy turn order + hovered enemy skill inspector ------------

static func _draw_incoming_threat_card(canvas: CanvasItem, font: Font, controller, fx_state: Dictionary) -> void:
	if controller.phase != controller.BattlePhase.PLAYER:
		return
	var hero = controller.get_active_character()
	if hero == null or not hero.is_alive():
		return
	var target_cell: Vector2i = hero.cell
	var title_prefix := "当前站位将受击"
	var summary := BoardThreatViewScript.incoming_threats_at(controller, hero.cell)
	var comparison := {}
	if fx_state.has("hover_cell"):
		var hc: Vector2i = fx_state["hover_cell"]
		if P.is_inside_board(hc, controller.grid_size) and hc != hero.cell:
			var hover_sum := BoardThreatViewScript.incoming_threats_at(controller, hc)
			comparison = BoardMoveRange.comparison(controller, hc, summary, hover_sum, fx_state)
			if not (hover_sum["entries"] as Array).is_empty() or not str(hover_sum["caution"]).is_empty():
				target_cell = hc
				title_prefix = "悬停格将受击"
				summary = hover_sum
	var entries: Array = summary["entries"]
	var caution: String = str(summary["caution"])
	if comparison.is_empty() and entries.is_empty() and caution.is_empty():
		return
	var total_dmg: int = int(summary["total_dmg"])
	var hit_count: int = int(summary["hit_count"])
	var lines := GameplayHudLayout.threat_lines(entries, caution)
	if not comparison.is_empty(): lines = comparison.lines
	var rect := GameplayHudLayout.threat_rect(lines.size(), controller.single_active_party)
	var lethal: bool = total_dmg > 0 and target_cell == hero.cell and total_dmg >= hero.health
	var border := Color("#ff4d4f") if (hit_count > 0) else Color("#ffae52")
	var fill := Color(0.18, 0.08, 0.09, 0.96) if hit_count > 0 else Color(0.17, 0.13, 0.08, 0.96)
	if not comparison.is_empty():
		border = comparison.color
		fill = P.PANEL.lerp(border, 0.10)
	_draw_card(canvas, rect, fill, border)
	canvas.draw_rect(Rect2(rect.position, Vector2(4.0, rect.size.y)), border, true)
	var hdr: String = "⚠ %s：-%d (%d击)" % [title_prefix, total_dmg, hit_count] if hit_count > 0 else "⚠ %s警戒" % ("当前站位" if target_cell == hero.cell else "悬停格")
	if lethal:
		hdr += " [致死!]"
	if not comparison.is_empty(): hdr = comparison.title
	var hdr_width := rect.size.x - 18.0
	var hdr_size := DesktopDisplayPreferences.line_size(font, hdr, hdr_width, 12)
	canvas.draw_string(font, rect.position + Vector2(12.0, 21.0), hdr, HORIZONTAL_ALIGNMENT_LEFT, hdr_width, hdr_size, Color("#ffe9d6"))
	var y: float = rect.position.y + 40.0
	for e in lines:
		var line := str(e["text"])
		var width := rect.size.x - 24.0
		var size := DesktopDisplayPreferences.line_size(font, line, width, int(e.get("font_size", 12)))
		canvas.draw_string(font, Vector2(rect.position.x + 14.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, size, e["color"])
		y += 19.0


static func _draw_enemy_order_card(canvas: CanvasItem, font: Font, controller, fx_state: Dictionary = {}) -> void:
	var rect := P.ORDER_CARD_RECT
	_draw_card(canvas, rect, P.PANEL, P.PANEL_BORDER)
	canvas.draw_string(font, rect.position + Vector2(14.0, 24.0), "敌方行动顺序", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.GOLD)
	var formation: Dictionary = fx_state["formation"] if fx_state.has("formation") else IntentPlannerScript.analyze_formation(controller)
	if not formation.is_empty():
		var f_id: String = str(formation.get("id", ""))
		var f_col := P.GOLD_LIGHT if f_id == "shield_wall" else (P.WARN if f_id == "pincer_lockdown" else P.CYAN)
		var f_bg := Color(f_col.r * 0.22, f_col.g * 0.20, f_col.b * 0.22, 0.92)
		var badge := Rect2(rect.end.x - 112.0, rect.position.y + 8.0, 102.0, 22.0)
		canvas.draw_rect(badge, f_bg, true)
		canvas.draw_rect(badge, Color(f_col.r, f_col.g, f_col.b, 0.85), false, 1.2)
		canvas.draw_string(font, badge.position + Vector2(0.0, 15.0), "阵·" + str(formation.get("name_zh", "")), HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 11, f_col)
	else:
		var ward_cnt := 0
		var ward_def := 0
		for b_cell in controller.beacons:
			var b: Dictionary = controller.beacons[b_cell]
			if str(b.get("kind", "")) == "ward_node" and int(b.get("health", 0)) > 0:
				ward_cnt += 1
				ward_def += int(b.get("ward_defense", 80))
		if ward_cnt > 0:
			var w_col := Color("#74ebd5")
			var w_badge := Rect2(rect.end.x - 134.0, rect.position.y + 8.0, 124.0, 22.0)
			canvas.draw_rect(w_badge, Color(0.08, 0.20, 0.18, 0.92), true)
			canvas.draw_rect(w_badge, w_col, false, 1.2)
			canvas.draw_string(font, w_badge.position + Vector2(0.0, 15.0), "结界×%d (+%d防)" % [ward_cnt, ward_def], HORIZONTAL_ALIGNMENT_CENTER, w_badge.size.x, 11, w_col)

	var y: float = rect.position.y + 48.0
	for index in range(mini(controller.intents.size(), 4)):
		var intent = controller.intents[index]
		var dot_color: Color = _intent_color(intent.action_id)
		canvas.draw_circle(Vector2(rect.position.x + 18.0, y - 4.0), 4.5, dot_color)
		var payload := intent_payload(controller, intent, true)
		var dmg_str: String = " (%s)" % payload if not payload.is_empty() else ""
		var line: String = "%d. %s · %s%s" % [index + 1, actor_name(controller, intent.source_actor_id), action_name(intent.action_id), dmg_str]
		var text_col: Color = P.TEXT_FAINT if intent.state == IntentScript.IntentState.ACTIVE else P.TEXT_DISABLED
		var line_size := DesktopDisplayPreferences.line_size(font, line, rect.size.x - 38, 13)
		canvas.draw_string(font, Vector2(rect.position.x + 28.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 38.0, line_size, text_col)
		y += 23.0


static func _draw_enemy_inspector_card(canvas: CanvasItem, font: Font, controller, fx_state: Dictionary) -> void:
	var target_enemy = _pick_inspected_enemy(controller, fx_state)
	if target_enemy == null:
		return

	var rect := P.ENEMY_INFO_RECT
	_draw_card(canvas, rect, Color(0.13, 0.14, 0.17, 0.95), P.ENEMY_OUTLINE)

	# Enemy portrait + name + HP
	var p_rect := Rect2(rect.position + Vector2(12.0, 12.0), Vector2(62.0, 62.0))
	canvas.draw_rect(p_rect, Color(0.09, 0.10, 0.12), true)
	var tex: Texture2D = TextureCache.get_illustration(PORTRAIT_DIR + String(target_enemy.archetype))
	if tex != null:
		canvas.draw_texture_rect(tex, p_rect, false)
	canvas.draw_rect(p_rect, P.ENEMY_OUTLINE, false, 1.5)

	var ix: float = p_rect.end.x + 10.0
	var title_extra: String = ""
	if TacticalSynergy.exposed(controller, String(target_enemy.actor_id)):
		title_extra += " [破绽 +%d%%]" % TacticalSynergy.EXPOSURE_PERCENT
	if target_enemy.boss_phase >= 2:
		title_extra += " · 狂暴Ⅱ"
	if target_enemy.armor_layers > 0:
		title_extra += " [甲×%d]" % target_enemy.armor_layers
	elif target_enemy.armor_max > 0 and target_enemy.armor_broken_until_turn >= controller.turn_number:
		title_extra += " [破甲!]"
	var ign = controller.statuses.get_status(target_enemy.actor_id, &"dest_lee_ignition")
	if ign != null and ign.stacks > 0:
		title_extra += " [燃%d]" % ign.stacks
	var title := actor_name(controller, target_enemy.actor_id) + title_extra
	var title_width := rect.size.x - (ix - rect.position.x) - 10.0
	canvas.draw_string(font, Vector2(ix, rect.position.y + 26.0), title, HORIZONTAL_ALIGNMENT_LEFT, title_width, DesktopDisplayPreferences.line_size(font, title, title_width, 14), P.TEXT)
	canvas.draw_string(font, Vector2(ix, rect.position.y + 46.0), "生命 %d/%d" % [target_enemy.health, target_enemy.max_health], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.WARN)
	canvas.draw_string(font, Vector2(ix, rect.position.y + 64.0), "攻%d 防%d 抗%d" % [target_enemy.attack, target_enemy.defense, target_enemy.magic_resistance], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, P.TEXT_MUTED)
	if target_enemy.skill_charge_max > 0:
		var full_c: bool = target_enemy.skill_charge >= target_enemy.skill_charge_max
		var c_str: String = "充能 %d/%d%s  近战容忍 %d/%d" % [target_enemy.skill_charge, target_enemy.skill_charge_max, "!" if full_c else "", target_enemy.melee_tolerance, target_enemy.melee_tolerance_max]
		var c_col := Color("#ffb347") if target_enemy.melee_tolerance > 0 else (P.TELEGRAPH_CHARGE_LINE if full_c else P.GOLD_LIGHT)
		canvas.draw_string(font, rect.position + Vector2(14.0, 84.0), c_str, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24.0, 11, c_col)
	if not target_enemy.stolen_equipment.is_empty():
		var eq_names: Array[String] = []
		for eq in target_enemy.stolen_equipment:
			eq_names.append(str(eq.get("name", "")))
		canvas.draw_string(font, rect.position + Vector2(14.0, 212.0), "已夺装备：" + "、".join(eq_names), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 28.0, 11, P.GOLD_PALE)

	# Divider
	canvas.draw_line(rect.position + Vector2(12.0, 92.0), rect.position + Vector2(rect.size.x - 12.0, 92.0), P.PANEL_BORDER, 1.0)

	# Enemy active skill intent & tactical counterplay hint
	var active_intent = null
	for intent in controller.intents:
		if intent.source_actor_id == target_enemy.actor_id and intent.state == IntentScript.IntentState.ACTIVE:
			active_intent = intent
			break

	canvas.draw_string(font, rect.position + Vector2(14.0, 108.0), "本回合技能预告", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.TEXT_DIM)
	if active_intent != null:
		var a_col: Color = _intent_color(active_intent.action_id)
		var skill_title: String = action_name(active_intent.action_id)
		var payload := intent_payload(controller, active_intent)
		if not payload.is_empty(): skill_title += "  ·  " + payload
		var title_size := DesktopDisplayPreferences.line_size(font, skill_title, rect.size.x - 28, 15)
		canvas.draw_string(font, rect.position + Vector2(14.0, 132.0), skill_title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 28, title_size, a_col)
		var description := action_description(active_intent.action_id)
		var width := rect.size.x - 28.0
		var size := DesktopDisplayPreferences.block_size(font, description, width, 13, 3)
		WrappedText.draw(canvas, font, description, rect.position + Vector2(14.0, 156.0), width, size, P.TEXT_BODY, 3)
	else:
		canvas.draw_string(font, rect.position + Vector2(14.0, 132.0), "本回合暂无攻击意图", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.TEXT_DIM)


static func _pick_inspected_enemy(controller, fx_state: Dictionary):
	if fx_state.has("hover_cell"):
		var hcell: Vector2i = fx_state["hover_cell"]
		for actor_id in controller.actors:
			var a = controller.actors[actor_id]
			if a.team == "enemy" and a.is_alive() and a.occupied_cells().has(hcell):
				return a
	for intent in controller.intents:
		if intent.state == IntentScript.IntentState.ACTIVE:
			var src = controller.get_actor(intent.source_actor_id)
			if src != null and src.team == "enemy" and src.is_alive():
				return src
	for actor_id in controller.actors:
		var a = controller.actors[actor_id]
		if a.team == "enemy" and a.is_alive():
			return a
	return null


static func _draw_card(canvas: CanvasItem, rect: Rect2, bg: Color, border: Color) -> void:
	canvas.draw_rect(rect, bg, true)
	canvas.draw_rect(rect, border, false, 1.5)


static func _intent_color(action_id: String) -> Color:
	match action_id:
		"charged_strike":
			return P.TELEGRAPH_CHARGE_LINE
		"aimed_shot", "light_shot", "gale_feather":
			return P.TELEGRAPH_SHOT_LINE
		"ground_pulse", "echo_bolt", "frost_dust":
			return P.TELEGRAPH_PULSE_LINE
		"blight_field":
			return P.HAZARD_BLIGHT_LINE
		"spring_bloom":
			return P.HAZARD_SPRING_LINE
		"sakura_shock":
			return P.TELEGRAPH_CHARGE_LINE
		"lock_on", "locked_shot":
			return P.TELEGRAPH_SHOT_LINE
		"shadow_raid":
			return P.TELEGRAPH_CHARGE_LINE
		"rot_curse":
			return P.TELEGRAPH_PULSE_LINE
		"basic_melee", "frost_reap", "harvest_cleave", "granary_seal":
			return P.RING_MELEE
		"pursuit":
			return P.GOLD
		"mushroom_cap_slam":
			return P.TELEGRAPH_CHARGE_LINE
		"mushroom_summon", "mushroom_spore_erosion", "mushroom_spore_burst", "mushroom_mycelium", "amber_toll", "wither_herding", "scale_verdict", "crimson_gale":
			return P.TELEGRAPH_PULSE_LINE
		_:
			return P.TEXT_DIM


static func actor_name(controller, actor_id: String) -> String:
	var definition = CharacterCatalogScript.get_definition(actor_id)
	if definition != null:
		return definition.display_name_zh
	var unit = null if controller == null else controller.get_actor(actor_id)
	if unit != null:
		var enemy = EnemyCatalogScript.get_definition(String(unit.archetype))
		if enemy != null and not enemy.display_name_zh.is_empty():
			return enemy.display_name_zh
		if not String(unit.display_name_zh).is_empty():
			return String(unit.display_name_zh)
	return "未知单位"


## Actions whose integer payload is a shield amount rather than damage.
static func _is_shield_action(action_id: String) -> bool:
	return EnemySkillCatalogScript.has(action_id) and EnemySkillCatalogScript.get_skill(action_id).payload == EnemySkillDefinition.PAYLOAD_SHIELD


static func intent_payload(controller, intent, compact: bool = false) -> String:
	if intent.state == IntentScript.IntentState.CANCELED:
		return "已打断" if intent.cancel_reason == "interrupted" else "已取消"
	if intent.state == IntentScript.IntentState.RESOLVED: return "已行动"
	if intent.damage <= 0: return ""
	if _is_shield_action(intent.action_id): return ("盾 %d" if compact else "%d 护盾") % intent.damage
	if intent.action_id == "rot_curse": return "降防 %d" % intent.damage
	if intent.action_id in ["root_seed", "hollow_decoy"]: return "生命 %d" % intent.damage
	if intent.preview_victim(controller) == null: return "威力 %d" % intent.damage
	return ("%d" if compact else "%d 伤害") % intent.preview_health_damage(controller)


static func action_name(action_id: String) -> String:
	if action_id == "root_consume": return "吞噬残骸"
	if action_id == "reversed_molt": return "逆生蜕变"
	# Labels come from the skill catalogue. Keep unknown IDs visible for diagnosis.
	if EnemySkillCatalogScript.has(StringName(action_id)):
		var spec = EnemySkillCatalogScript.get_skill(StringName(action_id))
		if spec != null and not String(spec.label_zh).is_empty():
			return String(spec.label_zh)
	return action_id


static func action_description(action_id: String) -> String:
	match action_id:
		"charged_strike":
			return "锁定面前 3×2（6 格）大范围横扫重击！必须撤出红区，或举起「誓盾庇护」硬扛。"
		"basic_melee":
			return "锁定相邻 1 格重斩！走离该格，或用「誓刃」击退先锋即可让其挥空。"
		"pursuit":
			return "本回合向你逼近占位，下一回合将展开攻击。趁机抢占先手或保持距离。"
		"aimed_shot":
			return "【满充能技】沿正交或对角直线穿透 3 格重狙！走出射界，或击退偏移其瞄准线。"
		"light_shot":
			return "沿直线或对角线点射一格，走离标记格即可躲避。"
		"ground_pulse":
			return "【满充能技】十字范围爆破，撤出红区即可躲避。"
		"echo_bolt":
			return "锁定单格释放回声弹，走离标记格即可躲避。"
		"ward_ally":
			return "为 2 格内一名普通同伴套上 500 护盾。先拆掉被保护的对象，或让它与守卫拉开距离。"
		"ward_stance":
			return "【满充能技】为自己升起护盾，每个存活结界节点都会让它更厚。先拆节点，再决战。"
		"blight_field":
			return "【满充能技】三格樱落斩；被斩过的地格化为凋零，站上去或走进去都会持续受伤两回合。"
		"spring_bloom":
			return "【满充能技】三格春痕爆发，并在原地留下残春；残春不挡路，但每一回合都会咬人。"
		"sakura_shock":
			return "【满充能技】预告相邻三格震荡；离开这三格就不会被震到。"
		"lock_on":
			return "【满充能技】在目标身上留下锁命印记；下一敌方阶段才射出强化箭。跑出 6 格或断开视线即可取消。"
		"locked_shot":
			return "锁命箭已上弦：追踪被标记的目标，走出射程或借障碍断线才会落空。"
		"shadow_raid":
			return "沿白色路径突进。远离落点，别站在路径上，否则会被截击。"
		"summer_dash":
			return "突进后攻击相邻的目标。站上白色路径阻断突进，或远离落点。"
		"thunder_pulse":
			return "雷击后留下余雷。先离开红区，下回合再留意地面。"
		"sun_mark":
			return "标记目标，准备追射。侧移断开射线或借障碍物遮挡。"
		"sun_pierce":
			return "追射已标记的角色。沿射线后退仍可能中箭，试试侧移或绕到掩体后。"
		"thorn_gore":
			return "沿白色路径冲撞。避开落点周围标红的地格。"
		"molt_lunge":
			return "向诱饵突进并攻击红区。提前击破对应诱饵可以取消这一击。"
		"thousand_gaze":
			return "留意折射光束。不同区域威力不同，悬停地格可比较预计伤害。"
		"root_spread":
			return "根系攻击红区。留意蔓延后地上残留的根蚀。"
		"reversed_sun":
			return "日蚀的范围会随阶段变化。沿红区边缘寻找退路。"
		"root_seed", "hollow_decoy":
			return "将在标记格生成可击破的装置。上方数值是装置生命。"
		"shell_guard", "crown_ward":
			return "即将施加护盾。可在护盾生效前抢攻，或转火其他敌人。"
		"rot_curse":
			return "【满充能技】剥离目标 100 防御，持续到下一敌方阶段结束；不叠加，只会刷新时长。"
		"wait":
			return "当前无合法目标，原地待机。"
		"mushroom_summon":
			return "在空地召唤 1 株孢子。优先击杀孢子以阻断首领成长并避免侵蚀。"
		"mushroom_spore_erosion":
			return "孢子即将爆发侵蚀，永久降低我方本场最大生命 5% 并强化首领防御与回复。"
		"mushroom_cap_slam":
			return "【首领重击】砸击前方区域造成高额物理伤害，撤出红区即可规避。"
		"mushroom_spore_burst":
			return "【首领喷发】对标记范围造成高额法术爆发伤害，注意规避或举盾。"
		"mushroom_mycelium":
			return "【菌丝蔓延】锁定一片区域持续压迫并造成法术伤害，及时转移站位。"
		"frost_reap":
			return "【满充能技】蓄势横斩前方三格！可借击退或控制打断蓄势，或撤出红区规避。"
		"gale_feather":
			return "【满充能技】沿直线扫出两格落羽风矢，横向移出直线轴即可躲避。"
		"husk_aegis":
			return "【满充能技】优先为 2 格内最脆弱的无盾普通同伴套上护盾，无合适同伴时保护自己。"
		"frost_dust":
			return "【满充能技】三格法术霜尘爆发，并在命中格留下一回合「霜痕」地格。"
		"harvest_cleave":
			return "【精英满充能技】可突进靠近后三格横刈并留下「霜痕」；蓄势可被控制或击退打断。"
		"amber_toll":
			return "【精英满充能技】远程五格十字法术爆发并铺开「霜痕」；斜向对角格为十字空档。"
		"wither_herding":
			return "【精英满充能技】沿直线贯射三格风道，结算后自身获得护盾。"
		"scale_verdict":
			return "【首领满充能技】以目标为中心的正交双盘裁决轴并留「霜痕」，可被打断；转阶段会拉长轴线。"
		"crimson_gale":
			return "【首领满充能技】一阶段五格菱形风暴、二阶段起扩张为 3×3 落叶风暴并留「霜痕」。"
		"granary_seal":
			return "【首领满充能技】斜向交叉霜印封镇并留「霜痕」，二阶段扩展南北封镇格。"
		_:
			return "敌方正在准备行动。"
