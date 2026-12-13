extends Control

const SpringRunScript = preload("res://scripts/spring/spring_run.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const StorageScript = preload("res://scripts/spring/spring_run_storage.gd")
const RegionProgressionScript = preload("res://scripts/spring/spring_region_progression.gd")
const SpringOutroScript = preload("res://scripts/spring/spring_outro.gd")
const OverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")
const CollectibleRulesScript = preload("res://scripts/spring/spring_run_collectible_rules.gd")

const VIEW := Vector2(1280.0, 720.0)
const RETURN_BUTTON := Rect2(936.0, 576.0, 232.0, 54.0)
const MAP_SCENE_PATH := "res://scenes/spring/spring_map.tscn"
const LOBBY_SCENE_PATH := "res://scenes/lobby/lobby.tscn"

static func is_terminal_region_outcome(result: Dictionary) -> bool:
	var transition: Dictionary = result.get("region_transition", {})
	return bool(result.get("finished_run", false)) and not transition.is_empty() and not bool(transition.get("can_enter", false)) and not str(transition.get("next_region", "")).is_empty()


static func terminal_region_notice(result: Dictionary) -> String:
	var transition: Dictionary = result.get("region_transition", {})
	var region_name: String = str(transition.get("next_region_name", "下一地区"))
	if str(transition.get("status", "")) == "dew_incomplete":
		var missing: Array = transition.get("missing_dew", [])
		var names: Array[String] = []
		for dk in missing:
			names.append(RealmContent.dew_name_of(str(dk)))
		var gap := "（尚缺：%s）" % "、".join(PackedStringArray(names)) if not names.is_empty() else ""
		return "未集齐四时花露%s，未能进入%s（达成结局一）。" % [gap, region_name]
	if not bool(transition.get("scene_available", false)):
		return "%s尚未开放，敬请期待。" % region_name
	if not bool(transition.get("is_unlocked", false)):
		return "%s尚未解锁。" % region_name
	return "%s暂时无法进入，请稍后再试。" % region_name


static func post_settlement_scene_path(result: Dictionary) -> String:
	return SpringOutroScript.SCENE_PATH if is_terminal_region_outcome(result) else MAP_SCENE_PATH


## 按钮上的区域名跟着本局走：走到夏/秋/冬之后还写"返回春之境"就是在说错话。
## `run` 可选——给了就用它**现在**所在的区域（交接之后是新区域），没给则退回到
## 交接记录里的 `from_region`，这样纯数据调用方也不用先造一个 run。
static func return_button_label(result: Dictionary, run = null) -> String:
	var transition: Dictionary = result.get("region_transition", {})
	if str(transition.get("status", "")) == "finale":
		return "观看终章"
	var region_name: String = str(run.region_name()) if run != null else ""
	if region_name.is_empty():
		region_name = RegionProgressionScript.display_name_for(StringName(str(transition.get("from_region", ""))))
	if region_name.is_empty():
		# 回退也走区域登记表：`spring_run` 里写着"界面只读这个，不再各自写死春之境"。
		region_name = RegionProgressionScript.display_name_for(SpringRunScript.DEFAULT_REGION)
	return "观看%s收尾" % region_name if is_terminal_region_outcome(result) else "返回%s" % region_name


var run_path: String = SpringRunScript.SAVE_PATH
var atelier_path: String = AtelierStash.SAVE_PATH
var run: SpringRun
var record: Dictionary = {}
var outcome: Dictionary = {}
var status_message := ""
var prepared := false
var leaving := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_or_prepare()


func _load_or_prepare() -> void:
	run = SpringRunScript.load_from_file(run_path)
	if run == null:
		status_message = "无法读取本局存档。原始战果未被覆盖，请返回后重试。"
		queue_redraw()
		return
	record = run.pending_battle_settlement.duplicate(true)
	if record.is_empty():
		status_message = "没有待确认的战斗结算记录。"
		queue_redraw()
		return
	if str(record.get("phase", "pending")) == "prepared":
		outcome = record.get("outcome", {}).duplicate(true)
		prepared = true
		queue_redraw()
		return
	_prepare_once()


func _prepare_once() -> void:
	var result: Dictionary = record.get("result", {})
	if result.is_empty():
		status_message = "战斗结果记录不完整，奖励尚未入账。"
		queue_redraw()
		return
	var scene_available: bool = RegionProgressionScript.next_scene_available(run.region_id)
	var unlocked_regions: Array[StringName] = RegionProgressionScript.get_unlocked_region_ids()
	# 春/夏首领胜利分别解锁下一季（夏之境 / 秋之境）。先把解锁放进本次结算
	# 的临时判定，让玩家能看到并进入下一层；永久解锁在玩家确认结算时提交。
	var is_boss_victory := (
		str(result.get("kind", "")) == BridgeScript.KIND_BOSS
		and str(result.get("result", "")) == "victory"
	)
	if is_boss_victory and run.region_id == &"spring" and not unlocked_regions.has(&"summer"):
		unlocked_regions.append(&"summer")
	elif is_boss_victory and run.region_id == &"summer" and not unlocked_regions.has(&"autumn"):
		unlocked_regions.append(&"autumn")
	elif is_boss_victory and run.region_id == &"autumn" and not unlocked_regions.has(&"winter"):
		unlocked_regions.append(&"winter")
	elif is_boss_victory and run.region_id == &"winter" and run.has_all_four_dew() and not unlocked_regions.has(&"finale"):
		unlocked_regions.append(&"finale")
	outcome = BridgeScript.settle_result(
		run,
		result,
		unlocked_regions,
		scene_available
	)
	if not run.pending_event.is_empty() and run.completed.has(StringName(run.pending_event.get("place", ""))):
		run.pending_event.clear()
	var transition: Dictionary = outcome.get("region_transition", {})
	if run.pending_hidden_reveal:
		run.pending_hidden_reveal = false
		# 交接之后这张图已经是新区域了：把玩家挣到的"标出一处地方"落在新图上，
		# 而不是因为换了地图就静默丢掉。
		run.reveal_hidden()
	record["phase"] = "prepared"
	record["outcome"] = {
		"message": str(outcome.get("message", "")),
		"story": str(outcome.get("story", outcome.get("message", ""))),
		"atelier_shards": int(outcome.get("atelier_shards", 0)),
		"run_summary": str(outcome.get("run_summary", "")),
		"finished_run": bool(outcome.get("finished_run", false)),
		"needs_revive": bool(outcome.get("needs_revive", false)),
		"region_transition": transition.duplicate(true),
		"source_region_id": str(outcome.get("source_region_id", String(run.region_id))),
	}
	run.pending_battle_settlement = record
	prepared = true
	if not run.save_to_file(run_path):
		status_message = "结算内容已生成，但存档写入失败。请点击下方按钮重试保存；奖励不会重复抽取。"
	queue_redraw()


func _confirm_and_return() -> void:
	if leaving: return
	if run == null or record.is_empty():
		_navigate_back()
		return
	if not prepared:
		_prepare_once()
		if not prepared:
			return
	var settlement_id := str(record.get("id", ""))
	if settlement_id.is_empty():
		status_message = "结算记录缺少唯一编号，暂不发放奖励。"
		queue_redraw()
		return
	var shards := int(outcome.get("atelier_shards", 0))
	var already_settled: bool = run.settled_battle_ids.has(settlement_id)
	if not StorageScript.settle(run, run_path, atelier_path, shards, settlement_id):
		status_message = "战后奖励存档未完成。当前结算记录仍被保留，请重试。"
		queue_redraw()
		return
	var transition: Dictionary = outcome.get("region_transition", {})
	var from_region := StringName(str(transition.get("from_region", "")))
	var next_region := StringName(str(transition.get("next_region", "")))
	var should_persist_unlock := (
		bool(transition.get("can_enter", false))
		and (
			(from_region == &"spring" and next_region == &"summer")
			or (from_region == &"summer" and next_region == &"autumn")
			or (from_region == &"autumn" and next_region == &"winter")
			or (from_region == &"winter" and next_region == &"finale")
		)
	)
	if should_persist_unlock and not RegionProgressionScript.unlock_region(next_region):
		status_message = "%s解锁记录暂时无法保存。战后奖励已安全入账，请重试结算。" % RegionProgressionScript.display_name_for(next_region)
		queue_redraw()
		return
	if not already_settled: PlaytestLog.settlement(run, shards)
	if run_path == SpringRun.SAVE_PATH:
		var source_region := StringName(str(outcome.get("source_region_id", "")))
		JourneyArchive.record(run, StringName(str(record.get("result", {}).get("encounter", ""))), JourneyArchive.PATH, source_region)
	var previous_record := run.pending_battle_settlement.duplicate(true)
	run.pending_battle_settlement = {}
	if not run.save_to_file(run_path):
		run.pending_battle_settlement = previous_record
		status_message = "奖励已安全入账，但结算标记清理失败。再次点击不会重复领取。"
		queue_redraw()
		return
	SessionSave.clear()
	if is_terminal_region_outcome(outcome):
		if _change_scene(post_settlement_scene_path(outcome)) == OK:
			leaving = true
		else:
			status_message = "本局已完成，但大厅未能载入，请再次点击重试。"
			queue_redraw()
		return
	if bool(transition.get("can_enter", false)):
		RegionProgressionScript.set_pending_transition(run, transition)
		var next_path := str(transition.get("scene_path", ""))
		if not next_path.is_empty() and ResourceLoader.exists(next_path):
			var next_error := _change_scene(next_path)
			if next_error == OK:
				leaving = true
				return
			RegionProgressionScript.clear_pending_transition()
	_navigate_back()


func _navigate_back() -> void:
	var target := SpringOutroScript.SCENE_PATH if SpringOutroScript.is_complete(run) else MAP_SCENE_PATH
	if _change_scene(target) == OK: leaving = true
	else:
		status_message = "结算已保留，但返回界面未能载入，请再次点击重试。"
		queue_redraw()


func _change_scene(path: String) -> Error:
	return get_tree().change_scene_to_file(path)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and run != null and not run.reward_choices.is_empty():
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION: return
		var mouse := event as InputEventMouseButton
		if mouse.pressed and not mouse.double_click and mouse.button_index == MOUSE_BUTTON_LEFT:
			_handle_confirm(mouse.position)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_handle_confirm(touch.position)


func _handle_confirm(point: Vector2) -> void:
	# 待选的三张卡片先于返回按钮：没挑之前离开等于把首领奖励丢掉。
	if run != null and not run.reward_choices.is_empty():
		_pick_reward(point)
		return
	if RETURN_BUTTON.has_point(point):
		_confirm_and_return()


## 取走一张卡片。和地图上的同名流程共用 `resolve_reward_choice`：藏品与资源型
## 选择项（灰烬车票二选一）都在那里结算，这里不再另写一份。授予失败（已经拥有
## 之类）也清空，避免玩家对着一个再也领不到的选项反复点。
##
## 成功时**不留** `status_message`：这一栏是用错误色画的，返回按钮也按它切换成
## 「重试保存并返回」，留着成功文案等于把一次正常领奖画成失败。失败才需要原因。
func _pick_reward(point: Vector2) -> void:
	if OverlayViewScript.SKIP_REWARD_BTN.has_point(point) and CollectibleRulesScript.can_skip_reward(run):
		var offered_skip: Array = run.reward_choices.duplicate()
		var skipped: Dictionary = CollectibleRulesScript.skip_reward_choice(run)
		status_message = "" if bool(skipped.get("ok", false)) else str(skipped.get("message", ""))
		if bool(skipped.get("ok", false)):
			PlaytestLog.reward_choice(run, offered_skip, "skip")
			var receipt := str(outcome.get("receipt", ""))
			var label := str(skipped.get("message", ""))
			outcome["receipt"] = label if receipt.is_empty() else receipt + "\n" + label
			if run.pending_battle_settlement.has("outcome"):
				run.pending_battle_settlement.outcome["receipt"] = outcome.receipt
		var pending_skip: Array[StringName] = CollectibleRulesScript.take_pending_choices(run)
		if not pending_skip.is_empty():
			run.reward_choices.assign(pending_skip)
		if not run.save_to_file(run_path):
			status_message = "奖励已跳过，但存档写入失败，请稍后重试。"
		queue_redraw()
		return
	for index in range(run.reward_choices.size()):
		if not OverlayViewScript.reward_card_rect(index, run.reward_choices.size()).has_point(point):
			continue
		var offered: Array = run.reward_choices.duplicate()
		var collectible_id: StringName = run.reward_choices[index]
		var resolved: Dictionary = CollectibleRulesScript.resolve_reward_choice(run, collectible_id)
		status_message = "" if bool(resolved.get("ok", false)) else str(resolved.get("message", ""))
		if bool(resolved.get("ok", false)):
			PlaytestLog.reward_choice(run, offered, String(collectible_id))
			var receipt := str(outcome.get("receipt", ""))
			var label := str(resolved.get("message", ""))
			if SpringCollectibleCatalog.effect_of(collectible_id).get("kind", "") == "battle_rule" and str(resolved.get("synergy", "")).is_empty():
				label = "已获得「%s」  %s" % [SpringCollectibleCatalog.name_of(collectible_id), SpringCollectibleCatalog.desc_of(collectible_id)]
			outcome["receipt"] = label if receipt.is_empty() else receipt + "\n" + label
			if run.pending_battle_settlement.has("outcome"):
				run.pending_battle_settlement.outcome["receipt"] = outcome.receipt
		run.reward_choices.clear()
		# 首领三选一会把灰烬车票的二选一挤进 pending，而首领胜利即 `finish_run`，
		# 结算页就是本局最后一面——不在这里接着摆出候选，这份奖励永远轮不到。
		var pending_choices: Array[StringName] = CollectibleRulesScript.take_pending_choices(run)
		if not pending_choices.is_empty():
			run.reward_choices.assign(pending_choices)
		# 褪色旧图这类藏品只是把"欠一次揭示"记在 run 上；地图上的领奖路径会立刻
		# 兑现，结算页这条也得兑，否则它要等到下一次事件或战斗才生效。
		if run.pending_hidden_reveal:
			run.pending_hidden_reveal = false
			run.reveal_hidden()
		if not run.save_to_file(run_path):
			status_message = "奖励已选定，但存档写入失败，请稍后重试。"
		queue_redraw()
		return


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#101923"), true)
	draw_rect(Rect2(72.0, 54.0, 1136.0, 600.0), Color("#192733"), true)
	draw_rect(Rect2(72.0, 54.0, 1136.0, 600.0), Color("#425968"), false, 2.0)
	draw_line(Vector2(112.0, 160.0), Vector2(1168.0, 160.0), Color("#526a73"), 1.0)
	var font := ThemeDB.fallback_font
	var battle_result: Dictionary = record.get("result", {})
	var won := str(battle_result.get("result", "")) == "victory"
	var title := "战斗胜利" if won else "战斗失败"
	draw_string(font, Vector2(120.0, 122.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("#f0dfb8"))
	var region_label := run.region_name() if run != null else RegionProgressionScript.display_name_for(SpringRunScript.DEFAULT_REGION)
	if not str(outcome.get("source_region_id", "")).is_empty():
		region_label = RegionProgressionScript.display_name_for(StringName(str(outcome.source_region_id)))
	draw_string(font, Vector2(120.0, 148.0), "%s · 战后结算" % region_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#a9c1c7"))
	if prepared:
		var shards := int(outcome.get("atelier_shards", 0))
		var summary := "工坊残晶  +%d" % shards
		var saved := int(battle_result.get("chests_saved", 0))
		if won and saved > 0:
			summary += "      保住 %d 个宝箱  ·  花钿 +%d" % [saved, saved * BridgeScript.CHEST_COINS]
		draw_string(font, Vector2(124, 202), summary, HORIZONTAL_ALIGNMENT_LEFT, 1032, 21, Color("#d9bd82"))
		WrappedText.draw(self, font, str(outcome.get("story", outcome.get("message", ""))), Vector2(124, 239), 1032, 17, Color("#e5e9e4"), 4)
		if not won and not str(outcome.get("run_summary", "")).is_empty():
			draw_string(font, Vector2(124, 336), str(outcome.get("run_summary", "")), HORIZONTAL_ALIGNMENT_LEFT, 1032, 16, Color("#bdcfd0"))
		var loot: Array = battle_result.get("loot", [])
		var loot_names: Array[String] = []
		for item in loot:
			if item is Dictionary and not str(item.get("name", "")).is_empty():
				loot_names.append(str(item.get("name", "")))
		if not loot_names.is_empty():
			WrappedText.draw(self, font, "战利品  " + "、".join(loot_names), Vector2(124, 338), 1032, 16, Color("#bdcfd0"), 2)
		var contrib_lines: Array = battle_result.get("collectible_summary", [])
		if not str(outcome.get("receipt", "")).is_empty():
			var room := 4 if contrib_lines.is_empty() else 3
			WrappedText.draw(self, font, str(outcome.receipt), Vector2(124, 384), 1032, 15, Color("#92dcb8"), room)
		if not contrib_lines.is_empty():
			var contrib_parts: Array[String] = []
			for line in contrib_lines:
				contrib_parts.append(str(line))
			var contrib_y: float = 388.0 if str(outcome.get("receipt", "")).is_empty() else 448.0
			draw_string(font, Vector2(124, contrib_y), "构筑贡献  " + "  ·  ".join(PackedStringArray(contrib_parts)), HORIZONTAL_ALIGNMENT_LEFT, 1032, 14, Color("#a9c1c7"))
		if is_terminal_region_outcome(outcome):
			draw_rect(Rect2(124.0, 466.0, 980.0, 76.0), Color("#263a40"), true)
			draw_rect(Rect2(124.0, 466.0, 980.0, 76.0), Color("#d9bd82"), false, 1.5)
			# 标题必须和下面那句提示指同一个区域：写死"夏之境"的话，等到夏之境开放、
			# 玩家在夏之境收尾时，标题会说夏之境、提示却说秋之境。
			var next_label: String = str(outcome.get("region_transition", {}).get("next_region_name", ""))
			if next_label.is_empty():
				next_label = "下一地区"
			draw_string(font, Vector2(148.0, 496.0), "下一地区：%s" % next_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#f0dfb8"))
			draw_string(font, Vector2(148.0, 524.0), terminal_region_notice(outcome), HORIZONTAL_ALIGNMENT_LEFT, 900.0, 16, Color("#bdcfd0"))
		if not run.reward_choices.is_empty():
			# 首领的三选一只能在这里挑：打赢首领同时 `finish_run("cleared")`，结算页
			# 的返回目标会是收尾演出而不是地图，地图上的选择界面永远轮不到。把卡片
			# 直接画在结算页上，挑完才允许离开。
			OverlayViewScript.draw_reward_choices(self, get_local_mouse_position())
			return
	else:
		draw_multiline_string(font, Vector2(124.0, 230.0), status_message, HORIZONTAL_ALIGNMENT_LEFT, 980.0, 20, 5, Color("#e5e9e4"))
	if not status_message.is_empty() and prepared:
		draw_multiline_string(font, Vector2(124.0, 574.0), status_message, HORIZONTAL_ALIGNMENT_LEFT, 780.0, 15, 2, Color("#d99a86"))
	draw_rect(RETURN_BUTTON, Color("#8c7150"), true)
	draw_rect(RETURN_BUTTON, Color("#d9bd82"), false, 2.0)
	var button_label := return_button_label(outcome, run) if prepared and status_message.is_empty() else ("重试保存并返回" if prepared else "返回")
	if prepared and run != null and status_message.is_empty() and not is_terminal_region_outcome(outcome) and SpringOutroScript.is_complete(run): button_label = "观看%s收尾" % run.region_name()
	draw_string(font, RETURN_BUTTON.position + Vector2(0, 34), button_label, HORIZONTAL_ALIGNMENT_CENTER, RETURN_BUTTON.size.x, 20, Color("#fff7e7"))
