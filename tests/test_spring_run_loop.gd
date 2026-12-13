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
const RegionScript = preload("res://scripts/spring/spring_region_progression.gd")


func _run() -> void:
	_test_a_whole_run_reaches_the_boss()
	_test_save_in_the_middle_keeps_the_loop_going()
	_test_four_season_dew_is_collectable_and_gates_the_finale()
	_test_the_chain_runs_through_four_seasons_into_the_finale()
	_test_the_handoff_checks_the_next_stops_own_scene()
	_test_the_handoff_context_is_consumed_once()
	_test_reaching_the_finale_needs_all_four_dew()
	_test_one_kind_cannot_fill_the_whole_store()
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


## 四时花露是进终章的门槛，所以它必须真的装得下、拿得到。基础容量曾经是 0，
## 那时任何一滴露都进不来，「凝春小瓶」和换露事件全是废牌。
func _test_four_season_dew_is_collectable_and_gates_the_finale() -> void:
	var run := SpringRun.begin(77)
	_check(run.effective_dew_cap() == SpringRun.DEW_BASE_CAP, "a fresh run can hold dew at all")
	_check(run.dew_total() == 0, "and starts empty")
	_check(not run.has_all_four_dew(), "an empty run has not collected the four seasons")
	_check(run.missing_dew_kinds().size() == 4, "all four are reported missing")

	# 每一种都要能放进来——四种共享一个总上限，所以基础容量至少得容得下四滴。
	var kinds: Array[String] = ["spring", "summer", "autumn", "winter"]
	for kind in kinds:
		_check(run.add_dew(kind, 1), "the %s dew fits" % kind)
	_check(run.has_all_four_dew(), "one drop of each opens the finale gate")
	_check(run.missing_dew_kinds().is_empty(), "nothing is missing once all four are held")

	# 共享上限：再多就不收了，而且不会部分接收。
	var total: int = run.dew_total()
	_check(total == 4, "four drops, one per season", "got %d" % total)
	while run.dew_total() < run.effective_dew_cap():
		run.add_dew("spring", 1)
	_check(not run.add_dew("spring", 1), "a full shared cap refuses the next drop")
	_check(run.dew_total() == run.effective_dew_cap(), "and the refusal leaves the total untouched")
	_check(run.has_all_four_dew(), "filling up does not lose the gate")

	# 每个区域产自己那一味：春之境给春露，终章没有露。
	_check(RealmContent.dew_kind_of(&"spring") == "spring", "春之境 yields 春露")
	_check(RealmContent.dew_kind_of(&"winter") == "winter", "冬之境 yields 冬霜")
	_check(RealmContent.dew_kind_of(RealmContent.FINALE).is_empty(), "the finale yields no dew of its own")
	_check(RealmContent.dew_name_of("autumn") == "秋实", "dew kinds have display names")


## 四季的顺序固定，冬季之后是终章；终章的闸排在"场景在不在"之前，否则玩家会
## 被告知"内容尚未开放"，而真正的原因是差两滴露。
func _test_the_chain_runs_through_four_seasons_into_the_finale() -> void:
	var chain: Array[StringName] = [&"spring", &"summer", &"autumn", &"winter"]
	var all_regions: Array = [&"spring", &"summer", &"autumn", &"winter", &"finale"]
	for index in range(chain.size()):
		var expected: StringName = chain[index + 1] if index + 1 < chain.size() else RealmContent.FINALE
		var step: Dictionary = RegionScript.resolve_next(chain[index], all_regions, true)
		_check(String(step["next_region"]) == String(expected),
			"%s leads to %s" % [chain[index], expected])

	# 每一季产自己那一味，四种不重样。
	var seen: Dictionary = {}
	for region in chain:
		var dew_kind: String = RealmContent.dew_kind_of(region)
		_check(not dew_kind.is_empty(), "%s yields a dew kind" % region)
		_check(not seen.has(dew_kind), "each season yields its own dew: " + dew_kind)
		seen[dew_kind] = true
	_check(seen.size() == 4, "four seasons, four kinds")

	# 空手走到冬季：终章被拦下，并且说得出缺哪几味。
	var run := SpringRun.begin(31)
	var blocked: Dictionary = RegionScript.resolve_next(&"winter", all_regions, true, run)
	_check(str(blocked["status"]) == "dew_incomplete", "the finale is gated on the four seasons")
	_check(not bool(blocked["can_enter"]), "and cannot be entered without them")
	_check((blocked["missing_dew"] as Array).size() == 4, "all four are reported missing")

	# 集齐之后闸让开：剩下的是"终章还没做"，那是另一回事。
	for dew_kind in ["spring", "summer", "autumn", "winter"]:
		run.add_dew(dew_kind, 1)
	var cleared: Dictionary = RegionScript.resolve_next(&"winter", all_regions, true, run)
	_check(str(cleared["status"]) != "dew_incomplete", "collecting all four clears the dew gate")


## 交接上下文跨场景传过来，必须"读一次就清"：一直挂着的话，下一次交接会读到
## 上一次的旧值；而且它此前根本没有调用方——只在写入端存在的状态，等于没有。
func _test_the_handoff_context_is_consumed_once() -> void:
	var run := SpringRun.begin(3)
	RegionScript.set_pending_transition(run, {
		"next_region": "summer", "next_region_name": "夏之境", "can_enter": true,
	})
	var first: Dictionary = RegionScript.consume_pending_transition()
	_check(not first.is_empty(), "the handoff context comes back once")
	_check(str((first.get("region_transition", {}) as Dictionary).get("next_region_name", "")) == "夏之境",
		"and carries the region the player just reached")
	_check(RegionScript.consume_pending_transition().is_empty(), "reading it clears it")

## 交接要看"下一站"自己的场景。调用方写死夏之境时，夏→秋会去检查夏之境的门
## （存在），于是放行，然后载入夏之境的场景——链在第二季就断了，而且不会报错。
func _test_the_handoff_checks_the_next_stops_own_scene() -> void:
	_check(RegionScript.next_scene_available(&"spring"), "spring's next stop is summer, whose scene exists")
	_check(RegionScript.next_scene_available(&"summer"), "summer's next stop is autumn, whose scene exists")
	_check(RegionScript.next_scene_available(&"autumn"), "autumn's next stop is winter, whose scene exists")
	_check(RegionScript.next_scene_available(&"winter"), "winter's next stop is the 5th realm finale_map.tscn, whose scene exists")
	_check(not RegionScript.next_scene_available(&"finale"), "the finale has no next stop")

	var run := SpringRun.begin(5, false, &"summer")
	var boss: SpringPlace = run.map.boss()
	var outcome: Dictionary = BridgeScript.settle_result(
		run, _victory(run, boss, BridgeScript.KIND_BOSS),
		[&"spring", &"summer", &"autumn"], RegionScript.next_scene_available(&"summer")
	)
	var transition: Dictionary = outcome.get("region_transition", {})
	_check(String(transition.get("next_region", "")) == "autumn", "summer's configured next region remains autumn")
	_check(str(transition.get("status", "")) == "available" and bool(transition.get("can_enter", false)),
		"defeating the summer boss opens the handoff into autumn")
	_check(not bool(outcome.get("finished_run", true)) and not run.finished, "the summer boss continues the run into autumn")
	_check(String(run.region_id) == "autumn", "the run advances to autumn in the same expedition")

	var autumn_boss: SpringPlace = run.map.boss()
	var autumn_outcome: Dictionary = BridgeScript.settle_result(
		run, _victory(run, autumn_boss, BridgeScript.KIND_BOSS),
		[&"spring", &"summer", &"autumn", &"winter"], RegionScript.next_scene_available(&"autumn")
	)
	var autumn_transition: Dictionary = autumn_outcome.get("region_transition", {})
	_check(String(autumn_transition.get("next_region", "")) == "winter", "autumn's configured next region remains winter")
	_check(str(autumn_transition.get("status", "")) == "available" and bool(autumn_transition.get("can_enter", false)),
		"defeating the autumn boss opens the handoff into winter")
	_check(not bool(autumn_outcome.get("finished_run", true)) and not run.finished,
		"the autumn boss continues the current run into winter")
	_check(String(run.region_id) == "winter", "the run advances into winter in the same expedition")
	_check(str(autumn_outcome.get("message", "")).contains("冬之境"), "the player is told they are travelling to winter")

## 冬季尽头是第五区域「终焉之境」：未齐四味露以结局一（winter_cleared）止步冬末；
## 集齐四味露则踏入终焉之境，击败终焉最终首领后达成结局二（finale）。
func _test_reaching_the_finale_needs_all_four_dew() -> void:
	var unlocked: Array = [&"spring", &"summer", &"autumn", &"winter", &"finale"]

	var bare := SpringRun.begin(41, false, RealmContent.WINTER)
	_check(bare != null, "a winter run can start")
	var bare_boss: SpringPlace = bare.map.boss()
	var bare_result: Dictionary = {"result": "victory", "kind": BridgeScript.KIND_BOSS,
		"place": String(bare_boss.id), "seed": 1234, "loot": []}
	var bare_outcome: Dictionary = BridgeScript.settle_result(bare, bare_result, unlocked, true)
	var bare_transition: Dictionary = bare_outcome.get("region_transition", {})
	_check(str(bare_transition.get("status", "")) == "dew_incomplete",
		"an empty run is stopped at the finale gate")
	_check(str(bare.finish_reason) == "winter_cleared", "missing dew closes the run with Ending 1 (winter_cleared)", bare.finish_reason)
	_check(str(bare_outcome.get("message", "")).contains("四时花露"), "the player is told why")

	var ready := SpringRun.begin(41, false, RealmContent.WINTER)
	for dew_kind in ["spring", "summer", "autumn", "winter"]:
		ready.add_dew(dew_kind, 1)
	var ready_boss: SpringPlace = ready.map.boss()
	var ready_result: Dictionary = {"result": "victory", "kind": BridgeScript.KIND_BOSS,
		"place": String(ready_boss.id), "seed": 1234, "loot": []}
	var ready_outcome: Dictionary = BridgeScript.settle_result(ready, ready_result, unlocked, true)
	_check(not ready.finished and ready.region_id == RealmContent.FINALE, "all four drops advance the run into the 5th realm Finale", String(ready.region_id))
	_check(not bool(ready_outcome.get("finished_run", true)), "entering Finale continues the expedition")
	_check(str(ready_outcome.get("message", "")).contains("终焉之境"), "the player is told Finale opened")

	var finale_boss: SpringPlace = ready.map.boss()
	var finale_result: Dictionary = {"result": "victory", "kind": BridgeScript.KIND_BOSS,
		"place": String(finale_boss.id), "seed": 5678, "loot": []}
	var finale_outcome: Dictionary = BridgeScript.settle_result(ready, finale_result, unlocked, false)
	_check(ready.finished and str(ready.finish_reason) == "finale", "defeating the Finale boss triggers Ending 2 (finale)")
	_check(bool(finale_outcome.get("finished_run", false)), "and the expedition completes there")


## 回归：容量曾是 6 且没有单味上限，玩家可以在春之境拿满 6 滴春露——然后夏辉
## 再也取不到，终章永久锁死，而且没有任何丢弃手段。现在每种封顶 1，四味刚好
## 占满容量，锁死在结构上不可能发生。
func _test_one_kind_cannot_fill_the_whole_store() -> void:
	var run := SpringRun.begin(5)
	for _i in range(10):
		run.add_dew("spring", 1)
	_check(int(run.dew["spring"]) == 1, "the same kind never stacks past one")
	_check(run.dew_total() == 1, "and it only ever takes one slot")

	for kind in ["summer", "autumn", "winter"]:
		_check(run.add_dew(kind, 1), "the other three still fit: " + kind)
	_check(run.dew_total() == 4, "four kinds fill exactly four slots")
	_check(run.effective_dew_cap() == 4, "which is the whole capacity")
	_check(run.has_all_four_dew(), "so the finale gate stays reachable")
