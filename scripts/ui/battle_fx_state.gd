class_name BattleFxState
extends RefCounted

## 战斗视觉效果的专属状态容器（P1 拆分：从 battle_view.gd 抽出）。
##
## 持有全部瞬态 FX 数据（角色视觉位置、跳跃/受击/突进、飘字、冲击环、
## 敌方分步演出计时），并提供三类操作：
##   1. advance(delta, controller) —— 每帧推进动画与分步敌方回合
##   2. reset_for_encounter(controller) —— 新遭遇清空
##   3. on_event(type, event, controller) —— 战斗事件触发 FX
##   4. snapshot(hover_cell) —— 生成下游 board/hud 视图只读消费的 fx_state 字典
##
## 下游（BoardView / BoardThreatView / BoardObjectsView / HudView）仍按旧字典
## 契约读取，零改动；本类只负责状态的持有与推进，不绘制任何东西。

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const Palette = preload("res://scripts/ui/theme_palette.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")
const BossDialogueCatalogScript = preload("res://scripts/spring/boss_dialogue_catalog.gd")

const PLAYBACK_1X := 1
const PLAYBACK_2X := 2
const PLAYBACK_SKIP := 0
const PARTY_SWITCH_DURATION := 0.36

var attack_tiles_visible: bool = true
var move_actor_id: String = ""
var time: float = 0.0
var party_switch_left: float = 0.0
var party_switch_id: String = ""
var enemy_playback_speed: int = PLAYBACK_1X
var hitstop_left: float = 0.0
var shake_strength: float = 0.0
var shake_offset: Vector2 = Vector2.ZERO
var phase_banner_text: String = ""
var phase_banner_left: float = 0.0
var phase_tint_left: float = 0.0
var actor_visual_pos: Dictionary = {}
var actor_hop_state: Dictionary = {}
var actor_hit_flash: Dictionary = {}
var actor_lunge: Dictionary = {}
var floating_popups: Array = []
var impact_flashes: Array = []
var enemy_step_timer: float = 0.0
var enemy_phase_finishing: bool = false
var acting_enemy_id: String = ""


## 新遭遇开始：清空所有瞬态 FX 并重置角色视觉位置到当前格。
func reset_for_encounter(controller) -> void:
	move_actor_id = ""
	party_switch_left = 0.0
	party_switch_id = ""
	actor_visual_pos.clear()
	actor_hop_state.clear()
	actor_hit_flash.clear()
	actor_lunge.clear()
	floating_popups.clear()
	impact_flashes.clear()
	enemy_step_timer = 0.0
	enemy_phase_finishing = false
	acting_enemy_id = ""
	hitstop_left = 0.0
	shake_strength = 0.0
	shake_offset = Vector2.ZERO
	phase_banner_text = ""
	phase_banner_left = 0.0
	phase_tint_left = 0.0
	for actor_id in controller.actors:
		var actor = controller.actors[actor_id]
		actor_visual_pos[String(actor_id)] = Palette.cell_center(actor.cell)


func cycle_playback_speed() -> int:
	match enemy_playback_speed:
		PLAYBACK_1X: enemy_playback_speed = PLAYBACK_2X
		PLAYBACK_2X: enemy_playback_speed = PLAYBACK_SKIP
		_: enemy_playback_speed = PLAYBACK_1X
	return enemy_playback_speed


func playback_speed_label() -> String:
	match enemy_playback_speed:
		PLAYBACK_2X: return "2×"
		PLAYBACK_SKIP: return "跳过"
		_: return "1×"


## 每帧推进：平滑跳跃插值、受击闪烁衰减、突进衰减、飘字/冲击环老化，
## 以及敌方回合的分步演出。返回是否需要调用方 queue_redraw()。
func advance(delta: float, controller) -> bool:
	hitstop_left = maxf(0.0, hitstop_left - delta)
	phase_banner_left = maxf(0.0, phase_banner_left - delta)
	phase_tint_left = maxf(0.0, phase_tint_left - delta)
	shake_strength = maxf(0.0, shake_strength - delta * 26.0)
	var visual_delta := delta * 0.25 if hitstop_left > 0.0 else delta
	time += visual_delta
	shake_offset = Vector2(sin(time * 74.0) * shake_strength, cos(time * 58.0) * shake_strength * 0.7) if shake_strength > 0.05 else Vector2.ZERO
	party_switch_left = maxf(0.0, party_switch_left - visual_delta)

	# Smooth hop-interpolated movement for every living/downed actor
	for actor_id in controller.actors:
		var key := String(actor_id)
		var actor = controller.actors[actor_id]
		var target_pos: Vector2 = Palette.cell_center(actor.cell)
		if not actor_visual_pos.has(key):
			actor_visual_pos[key] = target_pos
		if actor_hop_state.has(key):
			var hop: Dictionary = actor_hop_state[key]
			hop["age"] = float(hop["age"]) + visual_delta
			var u: float = clampf(float(hop["age"]) / maxf(0.05, float(hop["duration"])), 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 3.0)
			var base: Vector2 = Vector2(hop["from"]).lerp(target_pos, ease_u)
			var arc_y: float = -sin(u * PI) * 14.0
			actor_visual_pos[key] = base + Vector2(0.0, arc_y)
			if u >= 1.0:
				actor_visual_pos[key] = target_pos
				actor_hop_state.erase(key)
		else:
			var cur: Vector2 = actor_visual_pos[key]
			if cur.distance_to(target_pos) > 1.0:
				actor_visual_pos[key] = cur.lerp(target_pos, minf(1.0, visual_delta * 18.0))
			else:
				actor_visual_pos[key] = target_pos

	# Decay hit flashes
	for key in actor_hit_flash.keys():
		var left: float = float(actor_hit_flash[key]) - visual_delta * 3.8
		if left <= 0.0:
			actor_hit_flash.erase(key)
		else:
			actor_hit_flash[key] = left

	# Decay attack lunges
	for key in actor_lunge.keys():
		var vec: Vector2 = actor_lunge[key]
		vec = vec.lerp(Vector2.ZERO, minf(1.0, visual_delta * 14.0))
		if vec.length() < 0.4:
			actor_lunge.erase(key)
		else:
			actor_lunge[key] = vec

	# Advance floating damage/shield popups
	var alive_popups: Array = []
	for item in floating_popups:
		item["age"] = float(item["age"]) + visual_delta
		if float(item["age"]) < float(item["duration"]):
			alive_popups.append(item)
	floating_popups = alive_popups

	# Advance impact flash rings
	var alive_impacts: Array = []
	for item in impact_flashes:
		item["age"] = float(item["age"]) + visual_delta
		if float(item["age"]) < float(item["duration"]):
			alive_impacts.append(item)
	impact_flashes = alive_impacts

	return true


## 敌方分步演出：由调用方在 _process 中按 BattlePhase.ENEMY 条件调用。
## 返回状态栏消息（若攻势结束），否则返回空字符串。
func step_enemy_phase(delta: float, controller) -> String:
	if enemy_playback_speed == PLAYBACK_SKIP:
		var guard := 0
		while guard < 32 and controller.phase == ControllerScript.BattlePhase.ENEMY:
			guard += 1
			if not controller.resolve_next_enemy_intent():
				break
		if controller.phase == ControllerScript.BattlePhase.ENEMY:
			controller.finish_enemy_phase_stepped()
		acting_enemy_id = ""
		enemy_phase_finishing = false
		enemy_step_timer = 0.0
		if controller.phase == ControllerScript.BattlePhase.PLAYER:
			return "敌方攻势结束，轮到你的回合！"
		return ""
	var effective_delta := delta * 2.0 if enemy_playback_speed == PLAYBACK_2X else delta
	enemy_step_timer -= effective_delta
	if enemy_step_timer > 0.0:
		return ""
	if enemy_phase_finishing:
		enemy_phase_finishing = false
		acting_enemy_id = ""
		controller.finish_enemy_phase_stepped()
		if controller.phase == ControllerScript.BattlePhase.PLAYER:
			return "敌方攻势结束，轮到你的回合！"
	else:
		acting_enemy_id = ""
		for it in controller.intents:
			if it.state == BattleIntentScript.IntentState.ACTIVE:
				acting_enemy_id = it.source_actor_id
				break
		var ran: bool = controller.resolve_next_enemy_intent()
		if ran:
			enemy_step_timer = 0.56
		else:
			acting_enemy_id = ""
			enemy_phase_finishing = true
			enemy_step_timer = 0.28
	return ""


## 摄像机旋转后：中断进行中的跳跃并把所有角色视觉位置直接对齐到新投影格。
func snap_actor_positions(controller) -> void:
	actor_hop_state.clear()
	actor_lunge.clear()
	floating_popups.clear()
	for actor_id in controller.actors:
		var actor = controller.actors[actor_id]
		actor_visual_pos[String(actor_id)] = Palette.cell_center(actor.cell)


## 敌方分步回合开始：清除上一轮的收尾标记并设置首步延迟。
func prepare_enemy_step() -> void:
	enemy_phase_finishing = false
	acting_enemy_id = ""
	enemy_step_timer = 0.25


## 生成下游视图消费的只读快照（键名与旧 fx_state 字典完全一致）。
func snapshot(hover_cell: Vector2i) -> Dictionary:
	return {
		"time": time,
		"attack_tiles_visible": attack_tiles_visible,
		"move_actor_id": move_actor_id,
		"party_switch_left": party_switch_left,
		"party_switch_id": party_switch_id,
		"hover_cell": hover_cell,
		"acting_enemy": acting_enemy_id,
		"actor_pos": actor_visual_pos,
		"hit_flash": actor_hit_flash,
		"lunge": actor_lunge,
		"popups": floating_popups,
		"impacts": impact_flashes,
		"shake_offset": shake_offset,
		"phase_banner_text": phase_banner_text,
		"phase_banner_left": phase_banner_left,
		"phase_tint_left": phase_tint_left,
		"playback_speed_label": playback_speed_label(),
	}


## 战斗事件 → FX。返回 true 表示该事件已被处理（调用方无需再处理）。
## status_message 会通过 out_status 传出；selected_skill 通过 out_selected_skill 传出。
func on_event(
	event_type: String,
	event: Dictionary,
	controller,
	out_status: Array,
	out_selected_skill: Array
) -> bool:
	match event_type:
		"party_switched":
			party_switch_id = str(event.actor_id)
			party_switch_left = PARTY_SWITCH_DURATION
			var actor = controller.get_actor(party_switch_id)
			actor_visual_pos[party_switch_id] = Palette.cell_center(actor.cell)
			actor_hop_state.erase(party_switch_id)
			actor_lunge.erase(party_switch_id)
			out_selected_skill.append(-1)
			out_status.append(("前一名角色已退场，%s 自动接替。" if str(event.detail).contains("automatic=true") else "已消耗 1 AP，切换至 %s。") % actor.display_name_zh)
			return true
		"actor_moved":
			var mover_id: String = str(event.get("actor_id", ""))
			var mover = controller.get_actor(mover_id)
			if not mover_id.is_empty() and mover != null:
				var from_pos: Vector2 = actor_visual_pos.get(mover_id, Palette.cell_center(mover.cell))
				actor_hop_state[mover_id] = {"from": from_pos, "age": 0.0, "duration": 0.18}
			BoardThreatViewScript.push_event_callout(controller, event, floating_popups, impact_flashes)
			return true
		"enemy_action_resolved", "counter_resolved":
			var callout: String = BoardThreatViewScript.push_event_callout(controller, event, floating_popups, impact_flashes)
			if not callout.is_empty():
				out_status.append(callout)
			return true
		"boss_enraged":
			var enrage_callout: String = BoardThreatViewScript.push_event_callout(controller, event, floating_popups, impact_flashes)
			var enraged_boss = controller.get_actor(str(event.get("actor_id", "")))
			var boss_line := BossDialogueCatalogScript.phase_line(StringName(enraged_boss.archetype), 2) if enraged_boss != null else ""
			phase_banner_text = boss_line if not boss_line.is_empty() else "强敌进入二阶段狂暴！"
			phase_banner_left = 2.4
			phase_tint_left = 0.45
			shake_strength = maxf(shake_strength, 7.5)
			if not enrage_callout.is_empty():
				out_status.append(enrage_callout)
			return true
		"healing_applied", "mushroom_boss_healed":
			trigger_healing_fx(event, controller)
			return true
		"mushroom_spore_spawned":
			var spawn_cell: Vector2i = event.get("cell", Vector2i(-1, -1))
			impact_flashes.append({"cell": spawn_cell, "color": Color("#9be6b0"), "age": 0.0, "duration": 0.55})
			append_popup(Palette.cell_center(spawn_cell) + Vector2(-26.0, -48.0), "孢子 %d" % int(event.get("spore_index", 0)), Color("#b5f2bd"), 1.0)
			return true
		"mushroom_spore_resolved", "mushroom_spore_canceled":
			var spore = controller.get_actor(str(event.get("actor_id", "")))
			if spore != null:
				impact_flashes.append({"cell": spore.cell, "color": Color("#b5f2bd"), "age": 0.0, "duration": 0.65})
				append_popup(Palette.cell_center(spore.cell) + Vector2(-30.0, -48.0), "孢子消散", Color("#b5f2bd"), 0.9)
			return true
		"mushroom_max_health_eroded":
			var victim = controller.get_actor(str(event.get("target_id", "")))
			if victim != null:
				append_popup(Palette.cell_center(victim.cell) + Vector2(-48.0, -62.0), "最大生命 -%d" % int(event.get("applied", 0)), Color("#d5a7ee"), 1.1)
			return true
		"mushroom_boss_defense_gained":
			var boss = controller.get_actor(str(event.get("target_id", "")))
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-42.0, -138.0), "防御 +%d" % int(event.get("applied", 0)), Color("#9bc9f4"), 1.0)
			return true
		"mushroom_boss_transformed":
			var boss = controller.get_actor(str(event.get("actor_id", "")))
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-78.0, -148.0), "属性转化  攻击 +%d / 防御 -%d" % [int(event.get("attack", 0)), int(event.get("defense_lost", 0))], Color("#ffb36d"), 1.5)
			return true
		"mushroom_slow_applied":
			var target = controller.get_actor(str(event.get("target_id", "")))
			if target != null:
				append_popup(Palette.cell_center(target.cell) + Vector2(-24.0, -60.0), "减速", Color("#a7c9ee"), 0.9)
			return true
		"summer_boss_ready", "autumn_boss_ready", "winter_boss_ready", "finale_boss_ready":
			var ready_boss = controller.get_actor(str(event.get("actor_id", "")))
			if ready_boss != null:
				append_popup(Palette.cell_center(ready_boss.cell) + Vector2(-58.0, -150.0), str(event.get("phase_name", "第一阶段")), Color("#f3cf78"), 1.3)
			return true
		"summer_boss_phase_changed", "autumn_boss_phase_changed", "winter_boss_phase_changed", "finale_boss_phase_changed":
			var boss = controller.get_actor(str(event.get("actor_id", "")))
			var phase_name: String = str(event.get("phase_name", "阶段变化"))
			var boss_label: String = boss.display_name_zh if boss != null else "首领"
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-52.0, -132.0), phase_name, Color("#f3cf78"), 1.7, "heavy")
			var phase_num: int = int(event.get("phase", 2))
			var p_line := BossDialogueCatalogScript.phase_line(StringName(boss.archetype), phase_num) if boss != null else ""
			phase_banner_text = p_line if not p_line.is_empty() else ("%s · %s" % [boss_label, phase_name])
			phase_banner_left = 2.4
			phase_tint_left = 0.45
			shake_strength = maxf(shake_strength, 7.5)
			out_status.append("%s进入%s。" % [boss_label, phase_name])
			return true
		"summer_object_spawned":
			var object_id: String = str(event.get("target_id", ""))
			for cell in controller.beacons:
				if str(controller.beacons[cell].get("id", "")) == object_id:
					var label: String = str(controller.beacons[cell].get("label", "场地目标"))
					append_popup(Palette.cell_center(cell) + Vector2(-28.0, -48.0), label, Color("#c7e18a"), 1.0)
					break
			return true
		"summer_object_spawn_canceled":
			var source = controller.get_actor(str(event.get("actor_id", "")))
			if source != null:
				append_popup(Palette.cell_center(source.cell) + Vector2(-48.0, -112.0), "目标未能生成", Color("#d9b38a"), 1.0)
			out_status.append("场地目标未能生成：位置被占用，或该敌人的同类目标已达到数量上限。")
			return true
		"summer_object_expired":
			var expired_id: String = str(event.get("target_id", ""))
			for cell in controller.beacons:
				var expired_beacon: Dictionary = controller.beacons[cell]
				if str(expired_beacon.get("id", "")) == expired_id:
					append_popup(Palette.cell_center(cell) + Vector2(-28.0, -48.0), str(expired_beacon.get("label", "场地目标")) + " 消散", Color("#b9c2a0"), 1.0)
					break
			return true
		"summer_node_spawned":
			out_status.append("首领场地装置已出现：可攻击并摧毁其节点，削弱对应机制。")
			return true
		"summer_crown_ward":
			var warded = controller.get_actor(str(event.get("target_id", "")))
			if warded != null:
				append_popup(Palette.cell_center(warded.cell) + Vector2(-32.0, -68.0), "护盾 +%d" % int(event.get("shield", 0)), Color("#a9d8f2"), 1.0)
			return true
		"summer_ecology_node_destroyed":
			out_status.append("万物归根的生态节点被摧毁，对应强化效果已解除。")
			return true
		"summer_mycelium_link_broken":
			out_status.append("菌丝链接断裂；腐花母株将在下一敌方阶段承受枯萎反噬。")
			return true
		"summer_mycelium_link_expired":
			out_status.append("腐花母株的一组菌丝链接自然消散。")
			return true
		"summer_wither_recoil":
			var withered = controller.get_actor(str(event.get("actor_id", "")))
			if withered != null:
				append_popup(Palette.cell_center(withered.cell) + Vector2(-48.0, -130.0), "枯萎反噬 -%d" % int(event.get("damage", 0)), Color("#c6a7a0"), 1.25)
			out_status.append("腐花母株受到枯萎反噬，并失去一次腐殖回春次数。")
			return true
		"summer_mycelium_absorb":
			var mother = controller.get_actor(str(event.get("actor_id", "")))
			if mother != null:
				append_popup(Palette.cell_center(mother.cell) + Vector2(-40.0, -118.0), "分担 +%d" % int(event.get("transferred", 0)), Color("#c5e7a5"), 1.0)
			return true
		"summer_mycelium_linked":
			for target_id in event.get("target_ids", []):
				var linked = controller.get_actor(str(target_id))
				if linked != null:
					append_popup(Palette.cell_center(linked.cell) + Vector2(-34.0, -66.0), "菌丝链接", Color("#a9e5a1"), 1.0)
			out_status.append("腐花母株连接了场上的普通敌人；链接目标受到攻击时会分担部分伤害。")
			return true
		"summer_rotbloom_heal":
			var healed = controller.get_actor(str(event.get("target_id", "")))
			if healed != null:
				append_popup(Palette.cell_center(healed.cell) + Vector2(-26.0, -58.0), "+%d" % int(event.get("healed", 0)), Color("#91e2a4"), 1.0)
			return true
		"summer_rotbloom_mend":
			out_status.append("腐花母株完成一次菌丝回春（本场已使用 %d/3 次）。" % int(event.get("uses", 0)))
			return true
		"summer_root_phase_heal":
			var rooted_boss = controller.get_actor(str(event.get("actor_id", "")))
			if rooted_boss != null:
				append_popup(Palette.cell_center(rooted_boss.cell) + Vector2(-36.0, -130.0), "腐殖回生 +%d" % int(event.get("healed", 0)), Color("#a9d18b"), 1.25)
			return true
		"summer_molt_core_destroyed":
			var sun_boss = controller.get_actor(str(event.get("target_id", "")))
			if sun_boss != null:
				append_popup(Palette.cell_center(sun_boss.cell) + Vector2(-46.0, -132.0), "蜕变被打断", Color("#ffd28a"), 1.35)
			out_status.append("逆生之日的蜕变核心被摧毁，下一次逆生日蚀将被削弱。")
			return true
		"summer_reversed_sun_weakened":
			var weakened_boss = controller.get_actor(str(event.get("actor_id", "")))
			if weakened_boss != null:
				append_popup(Palette.cell_center(weakened_boss.cell) + Vector2(-58.0, -142.0), "核心破坏 · 攻击削弱", Color("#ffd28a"), 1.25)
			out_status.append("蜕变核心的破坏效果已消耗，本次逆生日蚀伤害降低。")
			return true
		"summer_boss_objects_cleared":
			out_status.append("夏季首领倒下，属于它的场地装置全部失效。")
			return true
		"summer_molt_lunge_canceled":
			out_status.append("空壳已在突袭结算前被摧毁，空蜕之主的破壳突袭取消，未执行移动。")
			return true
		"summer_husk_burst":
			out_status.append("空壳震裂：四向相邻格受到爆裂伤害。")
			return true
		"summer_reversed_stack_changed":
			var stack_boss = controller.get_actor(str(event.get("actor_id", "")))
			if stack_boss != null:
				append_popup(Palette.cell_center(stack_boss.cell) + Vector2(-38.0, -116.0), "逆生 %d/3" % int(event.get("stacks", 0)), Color("#e8bd80"), 0.9)
			return true
		"summer_reversed_molt_telegraph":
			var boss = controller.get_actor(str(event.get("actor_id", "")))
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-72.0, -150.0), "逆生 3/3 · 蜕变将至", Color("#f2b878"), 1.55)
			out_status.append("逆生之日积累了三层逆生；下一敌方阶段将完成蜕变，先摧毁蜕变核心。")
			return true
		"summer_molt_core_unavailable":
			out_status.append("蜕变核心已被永久摧毁，逆生之日无法再次生成核心。")
			return true
		"summer_molt_core_revealed":
			var boss = controller.get_actor(str(event.get("actor_id", "")))
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-48.0, -132.0), "蜕变核心出现", Color("#ffd28a"), 1.3)
			return true
		"summer_reversed_molt_resolved":
			var boss = controller.get_actor(str(event.get("actor_id", "")))
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-44.0, -138.0), "形态蜕变", Color("#e6b0ff"), 1.3)
			return true
		"summer_root_consumed_remains":
			var boss = controller.get_actor(str(event.get("actor_id", "")))
			if boss != null:
				append_popup(Palette.cell_center(boss.cell) + Vector2(-38.0, -132.0), "吞噬残骸 +%d" % int(event.get("healed", 0)), Color("#a9d18b"), 1.2)
			return true
		"damage_applied":
			trigger_damage_fx(event, controller)
			return true
		"beacon_damaged":
			trigger_beacon_fx(event, controller)
			return true
		"enemy_action_missed":
			trigger_miss_fx(event, controller)
			return true
		"chest_stolen_by_enemy":
			var thief_id: String = str(event.get("actor_id", ""))
			var thief = controller.get_actor(thief_id)
			if thief != null:
				append_popup(
					Palette.cell_center(thief.cell) + Vector2(-46.0, -78.0),
					str(event.get("detail", "夺宝强化!")),
					Palette.GOLD_LIGHT,
					1.35
				)
			return true
		"loot_dropped":
			var dead_id: String = str(event.get("actor_id", ""))
			var dead = controller.get_actor(dead_id)
			if dead != null:
				append_popup(
					Palette.cell_center(dead.cell) + Vector2(-36.0, -56.0),
					str(event.get("detail", "掉落装备!")),
					Palette.GOLD_PALE,
					1.35
				)
			return true
		"loot_picked_up":
			var hero = controller.get_active_character()
			if hero != null:
				var nm: String = str(event.get("detail", "装备"))
				out_status.append("拾取了掉落装备「%s」（按 [%s] 穿戴）！" % [nm, BattleShortcuts.label("echo_inventory")])
				append_popup(
					Palette.cell_center(hero.cell) + Vector2(-36.0, -78.0),
					"拾取 " + nm,
					Palette.GOLD_PALE,
					1.25
				)
			return true
		"player_turn_started":
			out_selected_skill.append(-1)
			return false  # 技能栏重建仍由 view 负责
	return false


func append_popup(pos: Vector2, text: String, color: Color, duration: float, tier: String = "normal") -> void:
	floating_popups.append({
		"pos": pos,
		"text": text,
		"color": color,
		"age": 0.0,
		"duration": duration,
		"tier": tier,
	})


func trigger_beacon_fx(event: Dictionary, controller) -> void:
	var source_id: String = str(event.get("actor_id", ""))
	var applied: int = int(event.get("applied", 0))
	var source = controller.get_actor(source_id)
	for b_cell in controller.beacons:
		if str(controller.beacons[b_cell]["id"]) == str(event.get("target_id", "")):
			var beacon: Dictionary = controller.beacons[b_cell]
			var is_ward := str(beacon.get("kind", "")) == "ward_node"
			var label := "宝箱" if BattleLootService.is_chest(beacon) else str(beacon.get("label", "装置"))
			if is_ward: label = "结界"
			impact_flashes.append({"cell": b_cell, "color": Color("#6ef2c8") if is_ward else Palette.TELEGRAPH_CHARGE_LINE, "age": 0.0, "duration": 0.38})
			append_popup(
				Palette.cell_center(b_cell) + Vector2(-24.0, -54.0),
				"%s -%d" % [label, applied],
				Color("#8ef5d4") if is_ward else Palette.WARN,
				0.95
			)
			if source != null:
				var dir: Vector2 = (Palette.cell_center(b_cell) - Palette.cell_center(source.cell)).normalized()
				actor_lunge[source_id] = dir * 18.0
			break


func trigger_miss_fx(event: Dictionary, controller) -> void:
	var source_id: String = str(event.get("actor_id", ""))
	var source = controller.get_actor(source_id)
	if source != null:
		for intent in controller.intents:
			if intent.source_actor_id == source_id:
				impact_flashes.append({"cell": intent.target_cell, "color": Palette.GOLD_LIGHT, "age": 0.0, "duration": 0.30})
				append_popup(
					Palette.cell_center(intent.target_cell) + Vector2(-14.0, -24.0),
					"落空",
					Palette.TEXT_DIM,
					0.75
				)
				var dir: Vector2 = (Palette.cell_center(intent.target_cell) - Palette.cell_center(source.cell)).normalized()
				actor_lunge[source_id] = dir * 16.0
				break


## Any successful HP restoration event becomes the same green floating number,
## regardless of whether it came from a skill, item, passive, or environment.
func trigger_healing_fx(event: Dictionary, controller) -> void:
	var target_id: String = str(event.get("target_id", ""))
	var applied: int = int(event.get("applied", 0))
	if applied <= 0:
		return
	var target = controller.get_actor(target_id)
	if target == null:
		return
	var pos: Vector2 = actor_visual_pos.get(target_id, Palette.cell_center(target.cell)) + Vector2(-14.0, -56.0)
	append_popup(pos, "+%d" % applied, Palette.HEALING_POPUP, 1.0)


func trigger_damage_fx(event: Dictionary, controller) -> void:
	var source_id: String = str(event.get("actor_id", ""))
	var target_id: String = str(event.get("target_id", ""))
	var applied: int = int(event.get("applied", 0))
	var absorbed: int = int(event.get("absorbed", 0))

	var target = controller.get_actor(target_id)
	var source = controller.get_actor(source_id)
	var was_critical: bool = bool(event.get("critical", false))
	var tier := "normal"
	if was_critical:
		tier = "crit"
	elif applied >= 250 or (target != null and applied * 5 >= maxi(1, target.max_health)):
		tier = "heavy"
	if target != null:
		actor_hit_flash[target_id] = 1.0
		var pos: Vector2 = actor_visual_pos.get(target_id, Palette.cell_center(target.cell)) + Vector2(-14.0, -56.0)
		if applied > 0:
			var label := ("暴击 -%d" % applied) if was_critical else ("-%d" % applied)
			var col := Color("#ffd970") if was_critical else (Palette.WARN if target.team == "player" else Palette.GOLD_PALE)
			append_popup(pos, label, col, 0.95 if tier != "normal" else 0.85, tier)
			if tier == "crit":
				hitstop_left = maxf(hitstop_left, 0.055)
				shake_strength = maxf(shake_strength, 6.5)
			elif tier == "heavy":
				hitstop_left = maxf(hitstop_left, 0.04)
				shake_strength = maxf(shake_strength, 3.8)
		elif absorbed > 0:
			append_popup(
				pos,
				"格挡 %d" % absorbed,
				Palette.CYAN,
				0.85,
				"normal"
			)
	if source != null and target != null and source_id != target_id:
		var src_pos: Vector2 = Palette.cell_center(source.cell)
		var dst_pos: Vector2 = Palette.cell_center(target.cell)
		var dir: Vector2 = (dst_pos - src_pos).normalized()
		actor_lunge[source_id] = dir * 16.0
