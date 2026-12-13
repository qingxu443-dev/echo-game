class_name BattleActionFeedback
extends RefCounted

## Only the last confirmed player command is shown. Keep this on the view:
## reopening a saved battle must not replay an old hit, refund or animation.
const AREA := Rect2(972, 416, 284, 102)
const DURATION := 4.0
const P = preload("res://scripts/ui/theme_palette.gd")
var lines: Array[String] = []
var accent := P.CYAN
var started := 0.0


func clear() -> void:
	lines.clear()


func show_relay(battle, event: Dictionary, time: float) -> void:
	clear()
	if event.get("automatic", false) or not TacticalSynergy.relay_ready(battle, event.actor_id): return
	started = time
	accent = P.GOLD_LIGHT
	lines.append("换人接力  ·  就绪")
	lines.append("本回合下一次直接命中 +%d%%" % TacticalSynergy.relay_percent(battle))
	lines.append("剩余 %d AP" % battle.ap.current)


func show_move(battle, before: Dictionary, cost: int, time: float) -> void:
	clear()
	if before.is_empty() or battle.phase != battle.BattlePhase.PLAYER: return
	var hero = battle.get_active_character()
	if hero == null or hero.actor_id != before.actor_id or not hero.is_alive(): return
	var after := BoardThreatView.incoming_threats_at(battle, hero.cell)
	var old := int(before.total_dmg)
	var now := int(after.total_dmg)
	if old <= now and (str(before.caution).is_empty() or not str(after.caution).is_empty() or now > 0): return
	started = time
	var risk: bool = not str(after.caution).is_empty() or battle.hazards.has(hero.cell) or not after.entries.is_empty()
	accent = P.GOLD_LIGHT if risk else P.HP_PLAYER
	lines.append("走位  ·  预告变化" if risk else ("避开预告攻击" if old > 0 else "离开追击范围"))
	lines.append("预计受击  %d → %d" % [old, now] if old > 0 else "已离开条件追击区")
	var price := "余响迅步 · 免费" if cost == 0 else "移动 1 AP"
	lines.append("%s   ·   剩余 %d AP" % [price, battle.ap.current])


## request_skill resolves synchronously, including collectible and counter
## callbacks. Only this command's events can contribute to its summary.
func show_skill(battle, skill: Dictionary, events: Array[Dictionary], time: float) -> int:
	clear()
	var hits := 0
	var targets := {}
	var dealt := 0
	var crits := 0
	var kills := 0
	var interrupted := 0
	var broken := false
	var healed := 0
	var shield := 0
	var refund := 0
	var openings: Array[String] = []
	var synergies: Array[String] = []
	var bonuses: Array[String] = []
	for event in events:
		var target = battle.get_actor(str(event.get("target_id", "")))
		match event.type:
			"damage_applied":
				if target == null or target.team != "enemy" or int(event.applied) <= 0: continue
				hits += 1
				targets[target.actor_id] = true
				dealt += int(event.applied)
				if event.get("critical", false): crits += 1
			"actor_defeated":
				if event.detail == "enemy": kills += 1
			"healing_applied":
				if target != null and target.team == "player": healed += int(event.applied)
			"oath_shield_applied":
				shield += int(event.get("applied", 0))
			"enemy_skill_interrupted":
				interrupted += 1
				if TacticalSynergy.exposed(battle, event.actor_id): openings.append(str(event.actor_id))
			"tactical_synergy_triggered":
				if event.get("synergy") == "relay_momentum":
					synergies.append("接力 +%d%%" % int(event.percent))
				elif event.get("synergy") == "interrupt_exposure":
					var text := "破绽 +%d%%" % int(event.percent)
					if int(event.ap_refund) > 0: text += " · 返还 %d AP" % int(event.ap_refund)
					if not synergies.has(text): synergies.append(text)
			"armor_broken":
				var enemy = battle.get_actor(event.actor_id)
				if enemy != null and enemy.is_alive() and enemy.armor_layers == 0 and enemy.armor_broken_until_turn >= battle.turn_number:
					broken = true
			"ap_refunded":
				refund += int(event.amount)
			"collectible_effect_resolved":
				var id := BattleContribution.collectible_id(event)
				if not id.is_empty() and not bonuses.has(id): bonuses.append(id)
	var results: Array[String] = []
	if hits > 0: results.append("%d 击 · %d 名敌人" % [hits, targets.size()])
	if crits > 0: results.append("暴击 %d" % crits)
	if kills > 0: results.append("击败 %d" % kills)
	if healed > 0: results.append("治疗 +%d" % healed)
	if shield > 0: results.append("护盾 +%d" % shield)
	var gains: Array[String] = []
	if refund > 0: gains.append("击杀返还 %d AP" % refund)
	if interrupted > 0:
		var tip := "打断 %d 招" % interrupted
		if not openings.is_empty(): tip += " · 追击 +%d%%" % TacticalSynergy.EXPOSURE_PERCENT
		gains.append(tip)
	gains.append_array(synergies)
	if broken: gains.append("破甲 · 易伤 +%d%%" % roundi((TacticalPressure.ARMOR_BREAK_VULN_MULT - 1.0) * 100.0))
	if not bonuses.is_empty() and gains.size() < 2:
		var name := SpringCollectibleCatalog.name_of(bonuses.front())
		gains.append("触发「%s」" % name if bonuses.size() == 1 else "触发 %d 件藏品" % bonuses.size())
	if results.is_empty() and gains.is_empty(): return refund
	started = time
	accent = P.GOLD_LIGHT if kills > 0 or broken or crits > 0 else P.CYAN
	lines.append("%s  ·  %d 伤害" % [skill.name, dealt] if dealt > 0 else str(skill.name))
	if not results.is_empty(): lines.append("   ".join(results))
	lines.append("   ".join(gains) if not gains.is_empty() else "剩余 %d AP" % battle.ap.current)
	return refund


func draw(canvas: CanvasItem, time: float) -> void:
	var age := time - started
	if lines.is_empty() or age < 0 or age >= DURATION: return
	var alpha := clampf((DURATION - age) / 0.35, 0, 1)
	var rect := AREA
	rect.position.y += 6.0 * pow(maxf(0, 1.0 - age / 0.18), 2)
	canvas.draw_rect(rect, Color(P.PANEL, alpha))
	canvas.draw_rect(rect, Color(accent, 0.55 * alpha), false, 1.0)
	canvas.draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), Color(accent, alpha))
	var font := ThemeDB.fallback_font
	for index in range(lines.size()):
		var text := lines[index]
		var size := DesktopDisplayPreferences.line_size(font, text, rect.size.x - 28, 17 if index == 0 else 13)
		var color := accent if index == 0 else (P.TEXT_STRONG if index == 1 else P.GOLD_PALE)
		var width := rect.size.x - 28
		if index == 2 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			WrappedText.draw(canvas, font, text, rect.position + Vector2(15, 75), width, 12, Color(color, alpha), 2)
		else:
			while size > 11 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width: size -= 1
			canvas.draw_string(font, rect.position + Vector2(15, 28 + index * 28), text,
				HORIZONTAL_ALIGNMENT_LEFT, width, size, Color(color, alpha))
