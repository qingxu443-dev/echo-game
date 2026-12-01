extends "res://tests/framework/test_case.gd"

const RICE := "item_enchanted_rice"
const MUSHROOM := "item_angry_mushroom"

func _run() -> void:
	_test_shop_and_layout()
	_test_five_turn_clock_and_ap()
	_test_damage_and_lethal_immunity()
	_test_movement_and_gear()
	_test_real_attacks_and_rotation()
	await _test_json_resume()

func _battle(character: String = "sevrin") -> BattleController:
	var battle := BattleController.new()
	battle.run_state = RunState.new()
	root.add_child(battle)
	_check(battle.start_encounter(Vector2i(1, 1), [Vector2i(5, 5)], [], [], [character]), "food fixture starts")
	battle.beacons.clear()
	return battle

func _use(battle, id: String) -> void:
	var item: Dictionary = AtelierStash.recipe_by_id(id).payload.duplicate(true)
	battle.run_state.add_to_backpack(item)
	var count: int = battle.run_state.backpack.size()
	var message: String = battle.run_state.use_backpack_item(count - 1, battle, battle.get_active_character())
	_check(message.contains("已使用") and battle.run_state.backpack.size() == count - 1, id + " is used once from backpack")

func _test_shop_and_layout() -> void:
	var path := "user://food_shop_%d.json" % OS.get_process_id()
	var state := {"shards": 100, "loadout": []}
	for id in [RICE, MUSHROOM]:
		_check(AtelierStash.recipe_by_id(id).cost == 50, id + " costs 50 shards")
		_check(AtelierStash.buy_and_pack(state, id, path).ok, id + " can be bought and packed")
		_check(ItemArtView.texture_for(id) != null, id + " supplied texture loads")
	_check(state.shards == 0 and AtelierStash.packed_items(state).size() == 2, "two foods deduct exactly 100 and arrive in loadout")
	_check(not AtelierStash.buy_and_pack(state, RICE, path).ok and state.loadout.size() == 2, "insufficient shards never add an item")
	_check(AtelierStash.unpack_and_refund(state, RICE, path).ok and state.shards == 50, "rice refund returns exactly 50")
	_check(AtelierStash.unpack_and_refund(state, MUSHROOM, path).ok and state.shards == 100, "mushroom refund returns exactly 50")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for size in [Vector2(1280, 720), Vector2(960, 540)]:
		for i in range(AtelierStash.RECIPES.size()):
			var card := AtelierPrepOverlay.shelf_card_rect(size, i)
			_check(Rect2(Vector2.ZERO, size).encloses(card) and not card.intersects(AtelierPrepOverlay.sidebar_rect(size)), "all eight shelf cards stay visible: %d" % i)
			for j in range(i):
				_check(not card.intersects(AtelierPrepOverlay.shelf_card_rect(size, j)), "shelf cards do not overlap: %d/%d" % [i, j])
			_check(AtelierPrepOverlay.sidebar_rect(size).encloses(AtelierPrepOverlay.bag_row_refund_rect(size, i)), "all eight refund rows fit")

func _test_five_turn_clock_and_ap() -> void:
	var battle := _battle()
	var hero = battle.get_active_character()
	var base_attack: int = hero.attack
	_use(battle, MUSHROOM)
	_check(hero.combat_attack() == base_attack * 2 and hero.attack == base_attack, "mushroom doubles effective attack without altering base")
	_check(battle.ap.current == battle.ap.maximum + 5, "full pool still receives all five AP immediately")
	_use(battle, MUSHROOM)
	_check(battle.ap.current == battle.ap.maximum + 5 and hero.angry_mushroom_turns == 5, "refresh neither stacks attack nor grants repeated AP in the same turn")
	_use(battle, "item_echo_hourglass")
	_check(battle.ap.current == battle.ap.maximum + 6, "other AP consumables do not truncate mushroom AP")
	_use(battle, RICE)
	for remaining in [4, 3, 2, 1]:
		battle.ap.current = 0
		BattleFlow.begin_player_turn(battle)
		_check(hero.angry_mushroom_turns == remaining and hero.enchanted_rice_turns == remaining, "both food clocks decrement once per round")
		_check(battle.ap.current == battle.ap.maximum + 5, "each future active round grants exactly five AP after reset")
		_check(hero.combat_attack() == base_attack * 2 and hero.movement_locked(), "food effects remain through the fifth round")
	BattleFlow.begin_player_turn(battle)
	_check(hero.angry_mushroom_turns == 0 and hero.enchanted_rice_turns == 0, "foods expire after exactly five rounds including use")
	_check(battle.ap.current == battle.ap.maximum and battle.ap.food_bonus == 0 and hero.combat_attack() == base_attack and not hero.movement_locked(), "expiry restores AP, attack and movement")
	_use(battle, MUSHROOM)
	BattleFlow.begin_player_turn(battle)
	_use(battle, MUSHROOM)
	_check(hero.angry_mushroom_turns == 5 and battle.ap.current == battle.ap.maximum + 5, "later refresh resets duration without a second grant")
	battle.queue_free()

func _test_damage_and_lethal_immunity() -> void:
	var hero := BattleActor.new("food", "player", Vector2i.ZERO, 1000, "test", 100, 100, 0)
	hero.angry_mushroom_turns = 5
	_check(hero.apply_damage(100, "magical") == 120, "mushroom increases received magical damage by 20 percent")
	hero.enchanted_rice_turns = 5
	_check(hero.combat_defense() == 200, "rice doubles defense")
	_check(hero.apply_damage(100, "true") == 36, "both foods multiply together, including received true damage")
	hero.angry_mushroom_turns = 0
	hero.health = 1000
	var expected := roundi(float(CombatMath.calculate_damage(100, 200, hero.attenuation_k)) * 0.3)
	_check(hero.apply_damage(100, "physical") == expected, "physical hit uses doubled defense then 0.3 multiplier")
	hero.health = 30
	hero.shield = 10
	_check(hero.preview_damage(200, "true") == 0, "preview reports lethal immunity")
	for _i in range(3):
		_check(hero.apply_damage(200, "true") == 0 and hero.health == 30 and hero.shield == 10 and hero.is_alive(), "lethal hits are wholly immune without consuming rice or shield")
	# 被免死整个抵消的那一击不该记成"命中"：守护记账与誓约叠加以 `hit` 为准，
	# 记成命中会让一次完全没造成伤害的攻击消耗守护、叠一层誓约。
	var immune_hit: Dictionary = hero.apply_damage_with_result(200, "true")
	_check(not bool(immune_hit.get("hit", true)) and bool(immune_hit.get("immune", false)),
		"a wholly immune hit is not reported as a hit", str(immune_hit))
	_check(int(immune_hit.get("final_damage", -1)) == 0 and int(immune_hit.get("health_damage", -1)) == 0,
		"and it carries no damage at all")
	_check(hero.health == 30 and hero.shield == 10, "the immune hit still costs no HP or shield")
	_check(hero.apply_damage(50, "true") == 5 and hero.health == 25 and hero.shield == 0, "nonlethal hit still applies after shield absorption")
	hero.enchanted_rice_turns = 0
	_check(hero.apply_damage(200, "true") == 25 and hero.is_defeated(), "lethal protection ends with its duration")

func _test_movement_and_gear() -> void:
	var battle := _battle("sakura")
	var hero = battle.get_active_character()
	_use(battle, RICE)
	var origin: Vector2i = hero.cell
	var ap: int = battle.ap.current
	_check(not battle.request_player_move([Vector2i(2, 1)]) and hero.cell == origin and battle.ap.current == ap, "rice blocks walking before AP spending")
	_check(BoardMoveRange.cells(battle).is_empty(), "rooted hero shows no legal move range")
	_check(not battle.request_skill(&"sakura_flowing_wind", "", Vector2i(2, 1)) and hero.cell == origin and battle.ap.current == ap, "rice blocks dash before AP spending")
	KnockbackService.apply(battle, battle.actors.values().back(), hero, Vector2i.RIGHT, 100)
	_check(hero.cell == origin, "rice also anchors forced displacement")
	_use(battle, MUSHROOM)
	battle.run_state.add_to_backpack({"id": &"test_food_weapon", "kind": "weapon", "name": "food weapon", "attack": 100})
	battle.run_state.equip_from_backpack(battle.run_state.backpack.size() - 1, hero)
	_check(hero.combat_attack() == hero.attack * 2 and hero.combat_defense() == hero.defense * 2, "equipment recalculation preserves food multipliers")
	var clone := BattleThreatPreview.defender_at(battle, hero.cell)
	_check(clone != null and clone.enchanted_rice_turns == 5 and clone.angry_mushroom_turns == 5 and clone.preview_damage(100, "physical") == hero.preview_damage(100, "physical"), "threat simulation copies both food effects")
	battle.queue_free()

func _test_real_attacks_and_rotation() -> void:
	var damages: Array[int] = []
	for boosted in [false, true]:
		var battle := _battle("sakura")
		var enemy = battle.get_actor("vanguard_00")
		enemy.cell = Vector2i(2, 1)
		enemy.max_health = 100000
		enemy.health = 100000
		enemy.armor_layers = 0
		if boosted: _use(battle, MUSHROOM)
		_check(battle.request_skill(&"sakura_pierce_blossom", enemy.actor_id), "real Sakura basic attack resolves with food")
		damages.append(100000 - enemy.health)
		battle.queue_free()
	_check(absi(damages[1] - damages[0] * 2) <= 1, "mushroom doubles actual attack-based skill damage through the full pipeline")
	var battle := BattleController.new()
	battle.single_active_party = true
	battle.run_state = RunState.new()
	root.add_child(battle)
	_check(battle.start_encounter(Vector2i(1, 1), [Vector2i(5, 5)], [], [], ["sevrin", "sakura"], [Vector2i(1, 2)]), "rotation food fixture starts")
	var owner = battle.get_active_character()
	_use(battle, RICE)
	_use(battle, MUSHROOM)
	owner.health = 1
	battle._apply_damage(owner.actor_id, 100000, "vanguard_00", "food_lethal", "true")
	_check(owner.health == 1 and not owner.is_defeated() and not battle.run_state.party_retired.has(owner.actor_id), "pipeline lethal immunity prevents defeat cleanup and retirement")
	_check(battle.request_switch_character("sakura"), "food owner can rotate out without moving position")
	var reserve = battle.get_actor("sakura")
	_check(reserve.angry_mushroom_turns == 0 and reserve.enchanted_rice_turns == 0 and not reserve.movement_locked(), "food stats and root never transfer to next role")
	BattleFlow.begin_player_turn(battle)
	_check(owner.angry_mushroom_turns == 4 and owner.enchanted_rice_turns == 4 and battle.ap.current == battle.ap.maximum + 5, "reserve clock advances and its mushroom grants shared AP once")
	_check(battle.request_switch_character("sevrin") and owner.movement_locked() and owner.combat_attack() == owner.attack * 2, "switching back preserves remaining duration and effective stats")
	battle.queue_free()

func _test_json_resume() -> void:
	SpringBattleBridge.clear_pending()
	var view = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(view)
	await process_frame
	_use(view.controller, RICE)
	_use(view.controller, MUSHROOM)
	var data := BattleSession.capture(view)
	_check(SessionSave.valid(data), "food AP overflow is a valid suspend snapshot")
	SessionSave.path_override = "user://food_resume_%d.json" % OS.get_process_id()
	_check(SessionSave.write(data), "food snapshot persists to real JSON")
	var loaded := SessionSave.read()
	_check(not loaded.is_empty(), "food snapshot validates after JSON decode")
	var bad := data.duplicate(true)
	bad.ap.food_bonus = 100
	_check(not SessionSave.valid(bad), "reject forged food AP allowance")
	bad = data.duplicate(true)
	bad.actors[0].enchanted_rice_turns = 6
	_check(not SessionSave.valid(bad), "reject invalid duration")
	view.queue_free()
	await process_frame
	var resumed = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(resumed)
	await process_frame
	_check(BattleSession.restore(resumed, loaded), "restore food battle into fresh scene")
	var hero = resumed.controller.get_active_character()
	var before: int = resumed.controller.ap.current
	_check(hero.enchanted_rice_turns == 5 and hero.angry_mushroom_turns == 5 and before == resumed.controller.ap.maximum + 5, "resume preserves both clocks and overflow AP")
	_use(resumed.controller, MUSHROOM)
	_check(resumed.controller.ap.current == before, "resume does not allow repeated AP from same-turn refresh")
	BattleFlow.begin_player_turn(resumed.controller)
	_check(hero.enchanted_rice_turns == 4 and hero.angry_mushroom_turns == 4 and resumed.controller.ap.current == resumed.controller.ap.maximum + 5, "resumed next round ticks once and grants five AP")
	SessionSave.clear()
	SessionSave.path_override = ""
	resumed.queue_free()
	await process_frame
