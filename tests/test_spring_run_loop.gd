extends "res://tests/framework/test_case.gd"

## 整局冒烟：从开局一路打到首领，中途存读档一次。
##
## Why this suite exists: the other thirty-odd suites each pin one cell of the
## loop. Nothing ran the loop itself - map → fight → settle → next node → boss →
## region closed - so a state machine that deadlocks after the second fight, a
## resource that goes negative only on the fifth, or a node that settles twice
## would pass every existing test. This one walks the whole thing.
##
## The fights are settled through the same handshake the scene uses
## (`prepare` → `last_result` → `settle`), not by poking run fields, so a change
## to the bridge is caught here rather than on a playtest.

const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")


func _run() -> void:
	_test_a_whole_run_reaches_the_boss()
	_test_save_in_the_middle_keeps_the_loop_going()
	_test_resources_never_go_negative()


## 走完一整局：每一步都从「现在能去哪」里挑，战斗用真实握手结算，
## 最后首领必须关掉本区域。
func _test_a_whole_run_reaches_the_boss() -> void:
	var run := SpringRun.begin(7)
	var fought := 0
	var steps := 0
	var boss_settled := false

	while not run.finished and steps < run.map.layer_count() + 2:
		var options: Array[StringName] = run.available_next()
		_check(not options.is_empty(), "每一步都有下一层可走")
		if options.is_empty():
			break
		_check(run.enter_node(options[0]), "前进到第 %d 层" % (steps + 1))
		var place: SpringPlace = run.node_here()
		steps += 1
		if place.is_combat():
			fought += 1
			var kind := _kind_of(place)
			_check(BridgeScript.prepare(run, place.payload, place.id, kind),
				"准备战斗 %s（%s）" % [String(place.id), kind])
			BridgeScript.last_result = _victory(run, place, kind)
			var outcome: Dictionary = BridgeScript.settle(run)
			_check(not bool(outcome.get("needs_revive", false)), "%s 打赢后不需要续行" % String(place.id))
			_check(run.completed.has(place.id), "%s 结算后标记为已完成" % String(place.id))
			if place.kind == SpringPlace.Kind.BOSS:
				boss_settled = true
				_check(bool(outcome.get("finished_run", false)), "击败首领后本区域结束")
				_check(run.finished, "本局被标记为结束")
		else:
			run.complete_node(place.id)

	_check(fought >= 3, "整局至少经过三场战斗（锚定层保证的下限）", "实际 %d 场" % fought)
	_check(boss_settled, "整局走完后首领确实被结算")
	_check(run.battles_won == fought, "每一场都计入战绩：期望 %d，实际 %d" % [fought, run.battles_won])
	_check(run.hero_health > 0 and run.hero_health <= run.effective_max_health(), "通关时血量仍在合法区间")


## 中途存档再接着打：位置、完成项、资源都不能丢，循环要能继续。
func _test_save_in_the_middle_keeps_the_loop_going() -> void:
	var run := SpringRun.begin(11)
	var fights := 0
	while fights < 2 and not run.finished:
		var options: Array[StringName] = run.available_next()
		if options.is_empty():
			break
		run.enter_node(options[0])
		var place: SpringPlace = run.node_here()
		if place.is_combat():
			BridgeScript.prepare(run, place.payload, place.id, _kind_of(place))
			BridgeScript.last_result = _victory(run, place, _kind_of(place))
			BridgeScript.settle(run)
			fights += 1
		else:
			run.complete_node(place.id)

	_check(fights == 2, "打了两场再存档", "实际 %d" % fights)
	var coins_before: int = run.coins
	var won_before: int = run.battles_won
	var node_before: StringName = run.current_node
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored != null, "半途存档能读回来")
	if restored == null:
		return
	_check(restored.battles_won == won_before, "战绩随档保存")
	_check(restored.coins == coins_before, "花钿随档保存")
	_check(restored.current_node == node_before, "当前节点随档保存")
	_check(restored.completed.size() == run.completed.size(), "已完成节点随档保存")
	_check(restored.map.path_count() == run.map.path_count(), "重建出来的还是同一张图")

	# 读档后继续走，确认循环没有卡在旧状态上。
	var moved := false
	var options_after: Array[StringName] = restored.available_next()
	if not options_after.is_empty():
		moved = restored.enter_node(options_after[0])
	_check(moved, "读档后还能继续前进")


func _test_resources_never_go_negative() -> void:
	var run := SpringRun.begin(13)
	for place in run.map.all_nodes():
		if place.kind == SpringPlace.Kind.BATTLE or place.kind == SpringPlace.Kind.ELITE:
			BridgeScript.prepare(run, place.payload, place.id, _kind_of(place))
			BridgeScript.last_result = _victory(run, place, _kind_of(place))
			BridgeScript.settle(run)
	_check(run.coins >= 0, "花钿不会变负")
	_check(run.supplies >= 0, "补给不会变负")
	_check(run.memory_pages >= 0, "记忆页不会变负")


func _kind_of(place) -> String:
	match place.kind:
		SpringPlace.Kind.ELITE:
			return BridgeScript.KIND_ELITE
		SpringPlace.Kind.BOSS:
			return BridgeScript.KIND_BOSS
	return BridgeScript.KIND_BATTLE


## 一场典型的胜仗：掉一部分血、带两个宝箱、无战利品。数值不重要，重要的是
## 形状和真实结算一致，否则这个冒烟测的是我自己编的字典。
func _victory(run, place, kind: String) -> Dictionary:
	return {
		"result": "victory",
		"kind": kind,
		"place": String(place.id),
		"hero_health": maxi(1, run.hero_health - 120),
		"hero_max_health": run.effective_max_health(),
		"carry": {"mods": [], "equipped_weapon": {}, "equipped_armor": {}, "backpack": []},
		"chests_saved": 2,
		"loot": [],
		"seed": run.seed_value,
	}
