class_name SpringEventCatalog
extends RefCounted

const MemoryThreadScript = preload("res://scripts/spring/spring_memory_thread.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")

## The ten 春之境 events (设计汇总 2026-11-26 §10.2) and their resolution.
##
## The document fixes each event's options and the *direction* of their effects
## ("影响下一家商店价格", "可能触发陷阱战斗", "获得随机藏品但可能损失补给"). It does
## not fix the numbers, so every amount below is a draft held in one table -
## change a number here and every place it touches follows.
##
## Two rules from §10.1 shape the code:
##   - risk is announced, never fully spoiled: each event carries one of the four
##     risk labels and the option text says what could go wrong, not the odds;
##   - important progress is never permanently destroyed: no event can take a
##     relic, a collectible or the run itself, only resources and health.
##
## Rolls are seeded from (run seed, event id, option index), so resolving the same
## choice twice on the same run gives the same outcome. That is what lets a save
## record "resolved" without storing a roll history.

## 常量与事件表在 `spring_event_data.gd`；这里只保留结算逻辑。别名是为了让
## 下面的 match 分支继续用裸名字，读起来和表里一致。
const EventDataScript = preload("res://scripts/spring/spring_event_data.gd")

const RISK_SAFE: String = EventDataScript.RISK_SAFE
const RISK_UNKNOWN: String = EventDataScript.RISK_UNKNOWN
const RISK_DANGER: String = EventDataScript.RISK_DANGER
const RISK_HIGH: String = EventDataScript.RISK_HIGH
const EFFECT_COINS: String = EventDataScript.EFFECT_COINS
const EFFECT_SUPPLIES: String = EventDataScript.EFFECT_SUPPLIES
const EFFECT_PAGES: String = EventDataScript.EFFECT_PAGES
const EFFECT_DEW: String = EventDataScript.EFFECT_DEW
const EFFECT_HEALTH: String = EventDataScript.EFFECT_HEALTH
const EFFECT_SHOP_PRICE: String = EventDataScript.EFFECT_SHOP_PRICE
const EFFECT_COLLECTIBLE: String = EventDataScript.EFFECT_COLLECTIBLE
const EFFECT_STAT_COLLECTIBLE: String = EventDataScript.EFFECT_STAT_COLLECTIBLE
const EFFECT_ITEM: String = EventDataScript.EFFECT_ITEM
const EFFECT_BATTLE: String = EventDataScript.EFFECT_BATTLE
const EFFECT_REVEAL_HIDDEN: String = EventDataScript.EFFECT_REVEAL_HIDDEN
const EFFECT_RISK: String = EventDataScript.EFFECT_RISK
const EFFECT_NOTHING: String = EventDataScript.EFFECT_NOTHING
## `_apply` 认识的每一种效果。未知效果会在资源扣除前拒绝整条选项。
const KNOWN_EFFECTS: Array[String] = [
	EFFECT_COINS, EFFECT_SUPPLIES, EFFECT_PAGES, EFFECT_DEW, EFFECT_HEALTH,
	EFFECT_SHOP_PRICE, EFFECT_COLLECTIBLE, EFFECT_STAT_COLLECTIBLE, EFFECT_ITEM,
	EFFECT_BATTLE, EFFECT_REVEAL_HIDDEN, EFFECT_RISK, EFFECT_NOTHING,
	"mushroom_red_choice", "mushroom_green_choice", "mushroom_pink_choice",
	"mushroom_ring_choice", "mushroom_root_choice", "mushroom_mother_choice",
]

## 表本身留一个同名转发，调用方（界面、测试）不用改。
const EVENTS := EventDataScript.EVENTS


## 三张表合一：春/秋/冬各自一份。查表统一走 `get_event`，否则新区域的事件
## 会"存在但查不到"——resolve 拿不到条目，玩家点了没反应。
static func get_event(event_id: StringName) -> Dictionary:
	# 表越来越多（主表 + 三季），逐张手写分支迟早在加新一季时漏掉一张；数据类
	# 自己知道全部表，这里只转发。
	return EventDataScript.get_event(event_id)


## 某个区域自己那一份事件表。春之境是主表，秋/冬各有一份。
static func seasonal_events(kind: String) -> Dictionary:
	match kind:
		"summer":
			return EventDataScript.SUMMER_EVENTS
		"autumn":
			return EventDataScript.AUTUMN_EVENTS
		"winter":
			return EventDataScript.WINTER_EVENTS
		"finale":
			return EventDataScript.FINALE_EVENTS
	return EVENTS


static func has_event(event_id: StringName) -> bool:
	return not get_event(event_id).is_empty()


static func title_of(event_id: StringName) -> String:
	var entry: Dictionary = get_event(event_id)
	return str(entry.get("title", String(event_id)))


static func risk_of(event_id: StringName) -> String:
	var entry: Dictionary = get_event(event_id)
	return str(entry.get("risk", RISK_UNKNOWN))


static func body_of(event_id: StringName) -> String:
	var entry: Dictionary = get_event(event_id)
	return str(entry.get("text", ""))


static func option_count(event_id: StringName) -> int:
	var entry: Dictionary = get_event(event_id)
	return (entry.get("options", []) as Array).size()


static func option_label(event_id: StringName, index: int) -> String:
	var option: Dictionary = _option(event_id, index)
	return str(option.get("label", ""))


static func option_hint(event_id: StringName, index: int) -> String:
	var option: Dictionary = _option(event_id, index)
	return str(option.get("hint", ""))

static func ensure_mushroom_exploration(run) -> Dictionary:
	var state: Dictionary = run.collectible_state.get("summer_mushroom_exploration", {})
	if state.is_empty():
		state = {"actions_left": 3, "visited": [], "log": [], "completed": false}
		run.collectible_state["summer_mushroom_exploration"] = state
	return state


static func option_label_for(run, event_id: StringName, index: int) -> String:
	var label := option_label(event_id, index)
	if event_id != &"mushroom_secret_realm" or index >= 3:
		return label
	var state := ensure_mushroom_exploration(run)
	var visited: Array = state.get("visited", [])
	return "已调查 · " + label if visited.has(index) else label


static func option_hint_for(run, event_id: StringName, index: int) -> String:
	var hint := option_hint(event_id, index)
	if event_id != &"mushroom_secret_realm":
		return hint
	var state := ensure_mushroom_exploration(run)
	var visited: Array = state.get("visited", [])
	if index < 3 and visited.has(index):
		return "此处已经调查，不能重复进入。"
	if index < 3:
		return "%s · 剩余探索行动 %d/3" % [hint, int(state.get("actions_left", 3))]
	return "%s · 剩余探索行动 %d/3" % [hint, int(state.get("actions_left", 3))]


static func _option(event_id: StringName, index: int) -> Dictionary:
	var entry: Dictionary = get_event(event_id)
	var options: Array = entry.get("options", [])
	if index < 0 or index >= options.size():
		return {}
	return options[index]


## Can the player pick this option right now? §10.1 forbids offering a choice the
## player cannot pay for, because a greyed-out "pay 20 花钿" with 12 花钿 in hand
## reads as a bug rather than a rule.
static func can_afford(run, event_id: StringName, index: int) -> bool:
	if event_id == &"mushroom_secret_realm" and index < 3:
		var state := ensure_mushroom_exploration(run)
		var visited: Array = state.get("visited", [])
		if int(state.get("actions_left", 0)) <= 0 or visited.has(index):
			return false
	return _can_afford_option(run, _option(event_id, index))


static func _can_afford_option(run, option: Dictionary) -> bool:
	if option.is_empty():
		return false
	var requires: Dictionary = option.get("requires", {})
	for key in requires:
		var need: int = int(requires[key])
		match String(key):
			EFFECT_COINS:
				if run.coins < need:
					return false
			EFFECT_SUPPLIES:
				if run.supplies < need:
					return false
			"collectible":
				# 只数被动藏品。道具是另一套东西，不能拿来顶"交出藏品"这个条件。
				if run.collectibles.size() < need:
					return false
	return true


## Resolves one option and mutates the run. Returns a log the UI can show and,
## when the choice starts a fight, the encounter id in "battle".
##
## `event_id` is the *event* id, not the place id - template slots keep their own
## identity so the same event can sit in a fixed slot on one board and in the
## random slot on another.
static func resolve(run, event_id: StringName, index: int) -> Dictionary:
	return resolve_option(run, event_id, index, _option(event_id, index))


## Resolve a verified option using the same resource and random-effect rules as
## catalogued encounters. The draft workbench calls this on an in-memory run.
static func resolve_option(run, event_id: StringName, index: int, option: Dictionary) -> Dictionary:
	var result := {"ok": false, "log": [], "battle": &"", "reveal_hidden": false}
	if option.is_empty():
		result["log"].append("这个选项不存在。")
		return result
	if not _can_afford_option(run, option) or (event_id == &"mushroom_secret_realm" and not can_afford(run, event_id, index)):
		result["log"].append("条件不足，无法选择。")
		return result
	# 先整体预检，再动手：一个拼错的效果不该让玩家"付了代价没拿到东西"。
	for effect in option.get("effects", []):
		if not effect is Dictionary or _has_unknown_effect(effect):
			result["log"].append("这个选项的效果暂时无法结算，未消耗任何资源。")
			return result

	var rng := RandomNumberGenerator.new()
	# Seeded so a replayed choice on the same run rolls the same way.
	rng.seed = hash("%d|%s|%d" % [run.seed_value, String(event_id), index])

	var current_place = run.node_here() if run != null else null
	var unwritten_hidden_key: String = "unwritten_route_hidden_%s_layer_%d" % [String(run.region_id), current_place.layer] if current_place != null else ""
	var ctx := {
		"battle": &"",
		"reveal_hidden": false,
		"false_star_active": event_id == &"hidden_hoard" and run.has_collectible(&"col_false_star") and not bool(run.collectible_state.get("false_star_used", false)),
		"unwritten_route_active": event_id == &"hidden_hoard" and run.has_collectible(&"col_unwritten_route") and not unwritten_hidden_key.is_empty() and not bool(run.collectible_state.get(unwritten_hidden_key, false)),
		"unwritten_hidden_key": unwritten_hidden_key,
		"false_star_reward": false,
		"unwritten_route_reward": false,
	}
	var log: Array = []
	for effect in option.get("effects", []):
		_apply(run, effect, rng, log, ctx)

	# "Do nothing" is still an answer: an empty panel reads as a broken event.
	if log.is_empty():
		log.append("你什么也没做。")
	# 归乡记忆线（§10.4 记忆拼合 / 三级剧情延续但不阻断主线）：本次选择若拼上
	# 一片记忆、且此前已有别的可呼应，追加一句留白回响。回响只读 event_log，
	# 此前的选择还没写进去（由地图层在 resolve 之后写入），所以 echo_for 看到的
	# 正是「本次之前」的记忆。回响不写进任何存档字段，纯展示。
	var echo: String = MemoryThreadScript.echo_for(event_id, index, run.event_log)
	if not echo.is_empty():
		log.append(echo)
	if (event_id == &"autumn_wind_mill" or event_id == &"autumn_scale_exchange") and run != null:
		var caravan_log: Variant = run.event_log.get("stranded_caravan", {})
		if caravan_log is Dictionary and int(caravan_log.get("option", -1)) == 0 and not bool(run.collectible_state.get("caravan_chain_paid", false)):
			run.collectible_state["caravan_chain_paid"] = true
			run.add_coins(25)
			log.append("春日受助的商队领队认出了你，顺手塞来 25 花钿酬谢。")
	if (event_id == &"autumn_lantern" or event_id == &"summer_well") and run != null:
		var letter_log: Variant = run.event_log.get("unsent_letter", {})
		if letter_log is Dictionary and int(letter_log.get("option", -1)) == 0 and not bool(run.collectible_state.get("letter_chain_paid", false)):
			run.collectible_state["letter_chain_paid"] = true
			run.add_memory_pages(2)
			run.add_coins(20)
			log.append("你在春日留存的那封旧信在异季等来了回音：残页 +2，花钿 +20。")
	if event_id == &"autumn_maple_shrine" and run != null:
		var shrine_log: Variant = run.event_log.get("unworshipped_shrine", {})
		if shrine_log is Dictionary and int(shrine_log.get("option", -1)) in [0, 1] and not bool(run.collectible_state.get("shrine_chain_paid", false)):
			run.collectible_state["shrine_chain_paid"] = true
			var shrine_heal: int = run.heal_fraction(0.10)
			run.add_supplies(1)
			log.append("旧神龛的香火跨越季节落在枫林石龛上：全队恢复 %d 点生命并获赠 1 份补给。" % shrine_heal)
	if (event_id == &"winter_abandoned_sled" or event_id == &"winter_hearth_exchange") and run != null:
		var w_caravan: Variant = run.event_log.get("stranded_caravan", {})
		if w_caravan is Dictionary and int(w_caravan.get("option", -1)) == 0 and not bool(run.collectible_state.get("winter_caravan_chain_paid", false)):
			run.collectible_state["winter_caravan_chain_paid"] = true
			run.add_supplies(1)
			run.add_coins(30)
			log.append("商队留在雪线驿站的越冬补给箱上写着你的名字：补给 +1，花钿 +30。")
	if (event_id == &"winter_last_light" or event_id == &"winter_glacier_sanctuary") and run != null:
		var w_letter: Variant = run.event_log.get("unsent_letter", {})
		if w_letter is Dictionary and int(w_letter.get("option", -1)) == 0 and not bool(run.collectible_state.get("winter_letter_chain_paid", false)):
			run.collectible_state["winter_letter_chain_paid"] = true
			run.add_memory_pages(2)
			var w_heal: int = run.heal_fraction(0.10)
			log.append("风雪尽头的灯下压着春日旧信的下半页：残页 +2，全队恢复 %d 点生命。" % w_heal)
	if event_id == &"winter_starlit_shrine" and run != null:
		var w_shrine: Variant = run.event_log.get("unworshipped_shrine", {})
		if w_shrine is Dictionary and int(w_shrine.get("option", -1)) in [0, 1] and not bool(run.collectible_state.get("winter_shrine_chain_paid", false)):
			run.collectible_state["winter_shrine_chain_paid"] = true
			run.add_coins(35)
			log.append("春日古龛的祈愿在星雪冰龛凝成回响：额外获赠 35 花钿。")
	if event_id == &"finale_sakura_keepsake" and run != null:
		var f_letter: Variant = run.event_log.get("unsent_letter", {})
		if f_letter is Dictionary and int(f_letter.get("option", -1)) == 0 and not bool(run.collectible_state.get("finale_letter_chain_paid", false)):
			run.collectible_state["finale_letter_chain_paid"] = true
			run.add_coins(50)
			run.add_memory_pages(2)
			log.append("从春日一路带到终焉的那封未寄之信在此完满闭合：花钿 +50，残页 +2。")
	result["ok"] = true
	result["log"] = log
	result["battle"] = ctx["battle"]
	result["reveal_hidden"] = ctx["reveal_hidden"]
	result["false_star_reward"] = bool(ctx.get("false_star_reward", false))
	result["unwritten_route_reward"] = bool(ctx.get("unwritten_route_reward", false))
	return result


static func _apply(run, effect: Dictionary, rng: RandomNumberGenerator, log: Array, ctx: Dictionary) -> void:
	var kind: String = str(effect.get("kind", ""))
	match kind:
		"mushroom_red_choice":
			if rng.randf() < 0.60:
				ctx["battle"] = &"MUSHROOM_SECRET"
				log.append("红色蘑菇骤然发烫，菌丝深处传来沉重的脚步声。")
				log.append("遭遇特殊首领：天才少蘑。")
			else:
				var rage_id: StringName = &"col_mushroom_rage"
				if run.grant_collectible(rage_id):
					log.append("蘑菇的热意留在掌心。获得特殊藏品「暴怒蘑菇」。")
					log.append(run.collectible_acquisition_note(rage_id))
				else:
					run.add_coins(40)
					log.append("暴怒蘑菇的力量已被记录，重复的孢子凝成 40 花钿。")
		"mushroom_green_choice":
			run.add_coins(50)
			log.append("获得 50 花钿。")
			for reward_index in range(2):
				var gained: StringName = run.grant_random_collectible(rng, "normal")
				if gained != &"":
					log.append("获得普通藏品「%s」：%s" % [run.collectible_name(gained), run.collectible_acquisition_note(gained)])
				else:
					run.add_coins(30)
					log.append("普通藏品已收集齐全，折合 30 花钿。")
		"mushroom_ring_choice":
			run.add_coins(35)
			log.append("在发光菌环收集到 35 花钿。")
			if rng.randf() < 0.40:
				_apply(run, {"kind": EFFECT_HEALTH, "amount": -60}, rng, log, ctx)
				log.append("孢子突然爆裂，菌粉灼伤了队伍。")
		"mushroom_root_choice":
			_apply(run, {"kind": EFFECT_PAGES, "amount": 2}, rng, log, ctx)
			if rng.randf() < 0.30:
				_apply(run, {"kind": EFFECT_SUPPLIES, "amount": -1}, rng, log, ctx)
				log.append("空心树根里爬出寄生虫，吞走 1 份补给。")
		"mushroom_mother_choice":
			_apply(run, {"kind": EFFECT_SUPPLIES, "amount": -2}, rng, log, ctx)
			var summer_heart_id: StringName = &"col_summer_mushroom_heart"
			if run.grant_collectible(summer_heart_id):
				log.append("沉睡菌母苏醒，凝出特殊藏品「蘑林的心脏」。")
				log.append(run.collectible_acquisition_note(summer_heart_id))
			else:
				run.add_coins(60)
				log.append("蘑林的心脏已在行囊中，菌母留下 60 花钿。")
			if rng.randf() < 0.35:
				_apply(run, {"kind": EFFECT_HEALTH, "amount": -120}, rng, log, ctx)
				log.append("菌母苏醒时震落孢囊，队伍受到反噬。")
		"mushroom_pink_choice":
			var lost_supplies: int = run.supplies
			run.supplies = 0
			log.append("粉色蘑菇吸走了行囊里的补给，失去 %d 份补给。" % lost_supplies)
			var heart_id: StringName = &"col_summer_mushroom_heart"
			if run.grant_collectible(heart_id):
				log.append("孢雾凝成秘境核心。获得特殊藏品「蘑林的心脏」。")
				log.append(run.collectible_acquisition_note(heart_id))
			else:
				run.add_coins(80)
				log.append("秘境核心已在行囊中，重复的孢子凝成 80 花钿。")
		EFFECT_COINS:
			var coin_delta: int = int(effect.get("amount", 0))
			var coins_before: int = run.coins
			run.add_coins(coin_delta)
			# Report what actually moved: a purse that cannot cover the cost must
			# not read as if the full amount left it.
			log.append("花钿 %s%d。" % ["+" if run.coins > coins_before else "", run.coins - coins_before])
		EFFECT_SUPPLIES:
			var supply_delta: int = int(effect.get("amount", 0))
			var supplies_before: int = run.supplies
			if supply_delta >= 0:
				run.add_supplies(supply_delta)
			else:
				run.spend_supplies(-supply_delta)
			log.append("补给 %s%d。" % ["+" if run.supplies > supplies_before else "", run.supplies - supplies_before])
		EFFECT_PAGES:
			var page_delta: int = int(effect.get("amount", 0))
			var pages_before: int = run.memory_pages
			run.add_memory_pages(page_delta)
			log.append("记忆残页 %s%d。" % ["+" if run.memory_pages > pages_before else "", run.memory_pages - pages_before])
		EFFECT_DEW:
			var dew_kind: String = str(effect.get("dew_kind", "spring"))
			var dew_amount: int = int(effect.get("amount", 0))
			if run.add_dew(dew_kind, dew_amount):
				# 露有四味，写死"春露"会让夏/秋/冬的事件说错话。
				log.append("%s +%d。" % [RealmContent.dew_name_of(dew_kind), dew_amount])
			else:
				# §5.4: full storage must be announced, never silently dropped.
				log.append("四时花露已满，这一份没能收下。")
		EFFECT_HEALTH:
			if effect.has("fraction"):
				var healed: int = run.heal_fraction(float(effect["fraction"]))
				log.append("回复 %d 点生命。" % healed)
			else:
				var hp_delta: int = int(effect.get("amount", 0))
				if hp_delta >= 0:
					var healed: int = run.heal_hero(hp_delta)
					log.append("回复 %d 点生命。" % healed)
				else:
					var lost: int = run.damage_hero(-hp_delta)
					log.append("失去 %d 点生命。" % lost)
		EFFECT_SHOP_PRICE:
			var multiplier: float = float(effect.get("multiplier", 1.0))
			run.apply_shop_price_modifier(multiplier, str(effect.get("note", "")))
			if multiplier < 1.0:
				log.append("下一家商店会便宜一些。")
			elif multiplier > 1.0:
				log.append("下一家商店会贵一些。")
		EFFECT_COLLECTIBLE:
			var wanted: int = int(effect.get("count", 1))
			if bool(effect.get("consume_one", false)):
				# The option reads "trade one of your collectibles", so the log must
				# name what left: the bag is a stack and this is the only record.
				var given: StringName = run.consume_collectible()
				if given != &"":
					log.append("交出藏品「%s」。" % run.collectible_name(given))
			var false_star_handled: bool = false
			if (bool(ctx.get("false_star_active", false)) or bool(ctx.get("unwritten_route_active", false))) and wanted == 1 and not bool(effect.get("consume_one", false)):
				var candidates: Array[StringName] = []
				for raw_id in CollectibleCatalogScript.candidates_for("event", run.region_id):
					var candidate_id: StringName = StringName(raw_id)
					if not run.has_collectible(candidate_id) and not CollectibleCatalogScript.is_consumable(candidate_id):
						candidates.append(candidate_id)
				var choices: Array[StringName] = []
				while not candidates.is_empty() and choices.size() < 3:
					var pick_index: int = rng.randi_range(0, candidates.size() - 1)
					choices.append(candidates[pick_index])
					candidates.remove_at(pick_index)
				if choices.size() >= 2:
					run.reward_choices.assign(choices)
					if bool(ctx.get("unwritten_route_active", false)):
						run.collectible_state[str(ctx.get("unwritten_hidden_key", ""))] = true
						ctx["unwritten_route_active"] = false
						ctx["unwritten_route_reward"] = true
					elif bool(ctx.get("false_star_active", false)):
						run.collectible_state["false_star_used"] = true
						ctx["false_star_active"] = false
						ctx["false_star_reward"] = true
					if run.has_collectible(&"col_endless_equation"):
						var tags: Array = run.collectible_state.get("endless_equation_tags", [])
						if not tags.has("exploration_fate"):
							tags.append("exploration_fate")
							run.collectible_state["endless_equation_tags"] = tags
					log.append("隐藏回响展开 %d 道选择，可从中挑选一件藏品。" % choices.size())
					false_star_handled = true
			if not false_star_handled:
				for _i in range(wanted):
					var gained: StringName = run.grant_random_collectible(rng)
					if gained != &"":
						log.append("获得藏品「%s」：%s" % [run.collectible_name(gained), run.collectible_acquisition_note(gained)])
					else:
						var fallback_coins: int = 20
						run.add_coins(fallback_coins)
						log.append("藏品已收集齐全，换得 %d 花钿。" % fallback_coins)
		EFFECT_ITEM:
			var wanted_item: String = str(effect.get("item_id", ""))
			var gained_item: StringName = StringName(wanted_item) if not wanted_item.is_empty() else _random_item(rng)
			if gained_item != &"":
				# 顺序很重要：`add_item` 对"已带着同一件"和"栏位满"都返回 false，
				# 但只有后者需要玩家做决定。先判重复，否则会弹窗让玩家丢掉一件、
				# 换进一件自己本来就有的，把"不堆叠"直接破坏掉。
				if run.items.has(gained_item):
					log.append("已经带着一件「%s」了。" % ItemCatalogScript.name_of(gained_item))
				elif run.add_item(gained_item):
					log.append("获得道具「%s」。" % ItemCatalogScript.name_of(gained_item))
				else:
					# 满栏不是"没拿到"，是"还欠一个决定"：交给地图界面问玩家丢哪件。
					run.pending_item_pickup = gained_item
					log.append("道具栏已满：「%s」要先丢一件才能带走。" % ItemCatalogScript.name_of(gained_item))
		EFFECT_STAT_COLLECTIBLE:
			var relic_id: StringName = StringName(str(effect.get("relic_id", "")))
			if bool(effect.get("random", false)):
				relic_id = run.grant_random_stat(rng)
			elif relic_id != &"":
				# 显式指定的那一件若已拥有，`grant_collectible` 会拒绝；不能还报
				# "获得藏品"，否则玩家以为拿到了、实际什么都没有。
				if not run.grant_collectible(relic_id):
					relic_id = &""
			if relic_id != &"":
				log.append("获得藏品「%s」。" % run.collectible_name(relic_id))
			else:
				run.add_coins(40)
				log.append("没有其他可直接领取的永久强化，换得 40 花钿。")
		EFFECT_BATTLE:
			var encounter: StringName = StringName(str(effect.get("encounter", "")))
			if encounter != &"":
				ctx["battle"] = encounter
				log.append("有什么挡在了路上。")
		EFFECT_REVEAL_HIDDEN:
			if effect.has("chance") and rng.randf() >= float(effect["chance"]):
				log.append("旧纹没有回应。")
			else:
				ctx["reveal_hidden"] = true
				log.append("地图上多出一处从前没看到的地方。")
		EFFECT_RISK:
			if rng.randf() < float(effect.get("chance", 0.0)):
				var label: String = str(effect.get("label", "意外发生了"))
				log.append("%s。" % label)
				for nested in effect.get("effects", []):
					_apply(run, nested, rng, log, ctx)
		EFFECT_NOTHING:
			var note: String = str(effect.get("note", ""))
			if not note.is_empty():
				log.append("%s。" % note)
		_:
			log.append("（未知效果 %s，已跳过）" % kind)


## 递归检查一个效果（含风险事件的嵌套效果）是否含有 `_apply` 不认识的 kind。
static func _has_unknown_effect(effect: Dictionary) -> bool:
	var kind: String = str(effect.get("kind", ""))
	if not KNOWN_EFFECTS.has(kind):
		return true
	if kind == EFFECT_RISK:
		for nested in effect.get("effects", []):
			if not nested is Dictionary or _has_unknown_effect(nested):
				return true
	return false


## 随机一件道具。事件给道具时通常不指定具体哪件，让掉落有变化。
static func _random_item(rng: RandomNumberGenerator) -> StringName:
	var ids: Array[String] = ItemCatalogScript.all_ids()
	if ids.is_empty():
		return &""
	return StringName(ids[rng.randi_range(0, ids.size() - 1)])
