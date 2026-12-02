class_name SpringBattleBridge
extends RefCounted

const RegionProgressionScript = preload("res://scripts/spring/spring_region_progression.gd")
const SquadLoadoutStoreScript = preload("res://scripts/meta/squad_loadout_store.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")

## Carries one fight between the map scene and the battle scene.
##
## The two scenes never share an object: the map writes `pending`, the battle
## reads it in `_ready`, and the battle writes `last_result` on the way back. Both
## are static fields on purpose - they survive a scene change without an autoload,
## and headless tests can drive the whole handshake without starting a scene.
##
## What crosses in `pending`: which fight, which place it belongs to, and the
## hero's vitals plus the battle-side carry (gear / backpack / mods). What crosses
## back in `last_result`: the outcome and the health the hero is left with.
##
## Settlement itself lives here rather than in the map view, because "what a win
## is worth" is a rule (§16.1, §14, §15.4), not a drawing concern, and the tests
## need to drive it directly.

const BATTLE_SCENE_PATH: String = "res://scenes/main/main.tscn"
const MAP_SCENE_PATH: String = "res://scenes/spring/spring_map.tscn"

## §16.1: a chest that survives the fight pays 10 花钿.
const CHEST_COINS: int = 10
## §11.3: continuing after a loss costs 3 supplies and restores 30% max health.
const CONTINUE_SUPPLY_COST: int = 3
const CONTINUE_HEALTH_FRACTION: float = 0.30

const KIND_BATTLE: String = "battle"
const KIND_ELITE: String = "elite"
const KIND_BOSS: String = "boss"

## Set by the map before it changes scene; read by the battle in _ready.
static var pending: Dictionary = {}
## Captured with a suspended fight, so resuming never depends on a newer map save.
static var suspended_map: Dictionary = {}
static var restore_map: bool = false
## Set by the battle before it changes back; consumed by the map in _ready.
static var last_result: Dictionary = {}
## Optional mode handoff from the Lobby ("normal" / "hard" / "" for resume).
static var requested_mode: String = ""
## Tutorial entry may claim supplies after its first encounter is ready.
static var tutorial_loadout_requested: bool = false
static var last_transition_message: String = ""
## Starting consumables packed at the Atelier hub for the upcoming expedition.
static var starting_loadout: Array[Dictionary] = []


static func consume_tutorial_loadout_request() -> bool:
	var requested := tutorial_loadout_requested
	tutorial_loadout_requested = false
	return requested


static func consume_requested_mode() -> String:
	var mode: String = requested_mode
	requested_mode = ""
	return mode


static func has_pending() -> bool:
	return not pending.is_empty()


static func clear_pending() -> void:
	pending = {}


static func has_result() -> bool:
	return not last_result.is_empty()


static func consume_result() -> Dictionary:
	var result: Dictionary = last_result
	last_result = {}
	return result


## Packs a fight for the battle scene. Returns false when the encounter id has no
## roster, so the map can say so instead of opening an empty board.
static func prepare(run, encounter_id: StringName, place_id: StringName, kind: String = KIND_BATTLE) -> bool:
	if not SpringEncounterCatalog.has_encounter(encounter_id):
		return false
	if run.party_character_ids.is_empty():
		run.party_character_ids = SquadLoadoutStoreScript.active_character_ids()
	if run.party_character_ids.is_empty():
		run.party_character_ids = [SpringRun.HERO_CHARACTER_ID]
	if run.party_character_ids.size() > 3:
		return false
	var seen_party: Dictionary = {}
	for character_id in run.party_character_ids:
		if seen_party.has(character_id) or not CharacterCatalogScript.has_definition(character_id):
			return false
		seen_party[character_id] = true
	var lead = CharacterCatalogScript.get_definition(run.party_character_ids[0])
	if lead == null:
		return false
	# Before rotation, legacy equipment belonged to formation slot zero even if
	# an old map scalar still named the default hero. Migrate that owner once.
	if not run.battle_carry.get("single_active_party", false) and not run.party_vitals.is_empty() and run.hero_character_id != String(lead.character_id):
		run.hero_character_id = String(lead.character_id)
		run.hero_base_max_health = lead.max_health
		run.hero_base_attack = lead.attack
		run.hero_base_defense = lead.defense
		run.hero_base_magic_resistance = lead.magic_resistance
		var vitals: Dictionary = run.party_vitals.get(run.hero_character_id, {})
		run.carry_max_health = int(vitals.get("max_health", lead.max_health))
		run.hero_health = int(vitals.get("health", run.hero_health))
	if run.party_vitals.is_empty():
		var lead_changed: bool = run.hero_character_id != String(lead.character_id)
		var previous_max_health: int = run.effective_max_health()
		var health_ratio: float = clampf(float(run.hero_health) / float(maxi(1, previous_max_health)), 0.0, 1.0)
		run.hero_character_id = String(lead.character_id)
		run.hero_base_max_health = lead.max_health
		run.hero_base_attack = lead.attack
		run.hero_base_defense = lead.defense
		run.hero_base_magic_resistance = lead.magic_resistance
		run.hero_max_health = run.effective_max_health()
		if lead_changed:
			run.hero_health = clampi(roundi(float(run.hero_max_health) * health_ratio), 1, run.hero_max_health)
	run.sync_lead_vitals()
	suspended_map = run.to_dict()
	var collectible_snapshot: Array[String] = []
	for collectible_id in run.collectibles:
		collectible_snapshot.append(String(collectible_id))
	pending = {
		"encounter": encounter_id,
		"character_ids": run.party_character_ids.duplicate(),
		"party_vitals": run.party_vitals.duplicate(true),
		"hero_character_id": run.hero_character_id,
		"hero_base_max_health": run.hero_base_max_health,
		"hero_base_attack": run.hero_base_attack,
		"hero_base_defense": run.hero_base_defense,
		"hero_base_magic_resistance": run.hero_base_magic_resistance,
		"place": place_id,
		"kind": kind,
		"hero_health": run.hero_health,
		"hero_max_health": run.effective_max_health(),
		"bonus_max_health": run.bonus_max_health,
		"collectible_ids": collectible_snapshot,
		"carry": run.battle_carry.duplicate(true),
		"run_coins": run.coins,
		"endless_equation_tags": Array(run.collectible_state.get("endless_equation_tags", [])).duplicate(),
		# Relic bonuses are read here, not in the battle: the battle layer has no
		# idea that relics exist.
		# 键名沿用 relic_*：这是战斗层的入参槽位，改名要连带动 party_loadout 与
		# run_state。春之境这边的概念已经并入藏品，值来自 stat_bonus。
		"relic_max_health": run.stat_bonus("max_health"),
		"relic_attack": run.stat_bonus("attack"),
		"relic_defense": run.stat_bonus("defense"),
		"mushroom_rage": run.has_collectible(&"col_mushroom_rage"),
		"mushroom_war_spirit": run.has_collectible(&"col_mushroom_war_spirit"),
		"ashen_ticket_enemy_health_bonus": _pending_ashen_ticket_bonus(run),
	}
	return true


## Fills a fresh RunState from `pending`. Kept separate from the battle view so a
## test can assert the mapping without touching a scene.
static func apply_payload(run_state, payload: Dictionary) -> void:
	var r_hp: int = int(payload.get("relic_max_health", 0))
	var r_atk: int = int(payload.get("relic_attack", 0))
	var r_def: int = int(payload.get("relic_defense", 0))
	run_state.reset(
		int(payload.get("hero_base_max_health", SpringRun.HERO_BASE_MAX_HEALTH)) + r_hp,
		int(payload.get("hero_base_attack", SpringRun.HERO_BASE_ATTACK)) + r_atk,
		int(payload.get("hero_base_defense", SpringRun.HERO_BASE_DEFENSE)) + r_def,
		int(payload.get("hero_base_magic_resistance", SpringRun.HERO_BASE_MAGIC_RESISTANCE))
	)
	# Kept on the state so a reserve deployed mid-fight gets the same additions.
	run_state.relic_max_health = r_hp
	run_state.relic_attack = r_atk
	run_state.relic_defense = r_def
	run_state.bonus_max_health = int(payload.get("bonus_max_health", 0))
	run_state.mushroom_rage_enabled = bool(payload.get("mushroom_rage", false))
	run_state.mushroom_war_spirit_enabled = bool(payload.get("mushroom_war_spirit", false))
	run_state.mushroom_war_spirit_stacks = 0
	run_state.collectible_ids.clear()
	for collectible_id in payload.get("collectible_ids", []):
		run_state.collectible_ids.append(StringName(str(collectible_id)))
	run_state.hero_max_health = run_state.effective_max_health()
	run_state.hero_health = clampi(int(payload.get("hero_health", run_state.hero_max_health)), 1, run_state.hero_max_health)

	var carry: Dictionary = payload.get("carry", {})
	for mod_id in carry.get("mods", []):
		run_state.mods.append(StringName(mod_id))
	run_state.equipped_weapon = (carry.get("equipped_weapon", {}) as Dictionary).duplicate(true)
	run_state.equipped_armor = (carry.get("equipped_armor", {}) as Dictionary).duplicate(true)
	run_state.party_loadouts = carry.get("party_loadouts", {}).duplicate(true)
	run_state.party_retired.assign(carry.get("party_retired", []))
	run_state.party_owner_id = str(carry.get("party_owner_id", payload.get("hero_character_id", "")))
	run_state.backpack.clear()
	for item in carry.get("backpack", []):
		run_state.backpack.append((item as Dictionary).duplicate(true))


## Restore the prepared party snapshot after encounter actors have been created.
## CONTRACT: _test_party_vitals_enter_the_battle_scene
static func restore_party_vitals(battle, payload: Dictionary) -> void:
	var saved: Dictionary = payload.get("party_vitals", {})
	if battle.single_active_party:
		PartyLoadout.restore_health(battle, saved)
		return
	for character_id in saved:
		var actor = battle.actors.get(str(character_id))
		var vitals: Dictionary = saved[character_id]
		if actor == null or actor.team != "player":
			continue
		actor.max_health = maxi(1, int(vitals.get("max_health", actor.max_health)))
		actor.health = clampi(int(vitals.get("health", actor.health)), 0, actor.max_health)
		actor._is_downed = actor.health <= 0
		actor._is_defeated = false


## Packs what the battle left behind so it can be written onto the run.
static func pack_carry(run_state) -> Dictionary:
	return {
		"single_active_party": not run_state.party_loadouts.is_empty(),
		"party_loadouts": run_state.party_loadouts.duplicate(true),
		"party_retired": run_state.party_retired.duplicate(),
		"party_owner_id": run_state.party_owner_id,
		"mods": run_state.mods.duplicate(),
		"equipped_weapon": run_state.equipped_weapon.duplicate(true),
		"equipped_armor": run_state.equipped_armor.duplicate(true),
		"backpack": run_state.backpack.duplicate(true),
	}


## Applies `last_result` to the run. Returns a player-facing summary.
##
## Every branch keeps §16.1's promise: the place is finished either way (a lost
## fight is greyed out and cannot be retried), a win keeps the map position and
## the remaining stamina untouched, and only a win pays.
static func settle(run) -> Dictionary:
	var outcome := {"message": "", "battle": &"", "finished_run": false, "reward_choices": [], "needs_revive": false}
	if not has_result():
		return outcome
	return settle_result(run, consume_result())


static func settle_result(run, result: Dictionary, unlocked_region_ids: Array = [], next_region_scene_available: bool = false) -> Dictionary:
	last_transition_message = ""
	var outcome := {"message": "", "battle": &"", "finished_run": false, "reward_choices": [], "needs_revive": false, "region_transition": {}}
	var kind: String = str(result.get("kind", KIND_BATTLE))
	var place_id := StringName(str(result.get("place", "")))
	var won: bool = str(result.get("result", "")) == "victory"
	var returned_mirror_tax_coins: int = int(result.get("mirror_tax_coins", -1))
	if returned_mirror_tax_coins >= 0:
		run.coins = maxi(0, returned_mirror_tax_coins)
	if float(result.get("ashen_ticket_enemy_health_bonus_applied", 0.0)) > 0.0:
		run.collectible_state.erase("ashen_ticket_enemy_health_bonus")
		run.collectible_state.erase("ashen_ticket_enemy_health_bonus_region")

	var carry: Dictionary = result.get("carry", run.battle_carry)
	if carry.get("single_active_party", false):
		var owner: String = str(carry.get("party_owner_id", run.hero_character_id))
		var sheet = CharacterCatalogScript.get_definition(owner)
		if sheet != null:
			run.bonus_max_health = maxi(run.bonus_max_health, int(carry.get("party_loadouts", {}).get(owner, {}).get("bonus_max_health", 0)))
			run.hero_character_id = owner
			run.hero_base_max_health = sheet.max_health
			run.hero_base_attack = sheet.attack
			run.hero_base_defense = sheet.defense
			run.hero_base_magic_resistance = sheet.magic_resistance
	var result_vitals: Dictionary = result.get("party_vitals", {}) if result.get("party_vitals", {}) is Dictionary else {}
	var lead_snapshot: Dictionary = result_vitals.get(run.hero_character_id, {})
	run.apply_battle_payload({
		"hero_health": int(result.get("hero_health", run.hero_health)),
		"hero_max_health": int(result.get("hero_max_health", run.effective_max_health())),
		"hero_unscaled_max_health": int(lead_snapshot.get("base_max_health", result.get("hero_max_health", run.effective_max_health()))),
		"carry": result.get("carry", run.battle_carry),
	})
	if result.get("party_vitals", {}) is Dictionary:
		run.party_vitals = result.get("party_vitals", {}).duplicate(true)
	if carry.get("single_active_party", false) and int(result.get("hero_health", 1)) <= 0: run.hero_health = 0

	if place_id != &"":
		run.complete_node(place_id)

	if not won:
		var pity_shards: int = 20
		outcome["atelier_shards"] = pity_shards
		outcome["message"] = "这一处失守了（带回 %d 工坊残晶）。" % pity_shards
		if carry.get("single_active_party", false):
			run.revive_prompt = false
			run.finish_run("defeat")
			outcome["finished_run"] = true
			outcome["message"] += "全员退场，本局不可复用已死亡角色。"
		elif run.revive_used:
			outcome["message"] += "本区域的续行已经用过，冒险到此为止。"
			run.finish_run("defeat")
			outcome["finished_run"] = true
		else:
			run.revive_prompt = true
			outcome["needs_revive"] = true
			outcome["message"] += "可以用 %d 份补给续行一次。" % CONTINUE_SUPPLY_COST
		return outcome

	var win_shards: int = 80 if kind == KIND_BOSS else (55 if kind == KIND_ELITE else 35)
	outcome["atelier_shards"] = win_shards
	run.battles_won += 1
	var chests: int = int(result.get("chests_saved", 0))
	var coins: int = chests * CHEST_COINS
	if coins > 0:
		run.add_coins(coins)

	var loot_names: Array[String] = []
	for item in result.get("loot", []):
		var item_name: String = str((item as Dictionary).get("name", ""))
		if not item_name.is_empty():
			loot_names.append(item_name)

	match kind:
		KIND_BATTLE, KIND_ELITE:
			# 普通战与精英战走同一条路径：差别只在敌人的档位，不在节点类型。
			var drop_note: String = _settle_kill_drops(run, result)
			if not drop_note.is_empty():
				outcome["message"] = drop_note
		KIND_BOSS:
			# §15.4: one random exclusive reward. Drawn once - calling the roll
			# twice would hand out two different answers to the same question.
			# 首领必掉，但**改成三选一**（用户 2026-11-29 定）：终局奖励值得让玩家
			# 自己挑，而不是抽到什么算什么。
			var boss_hand: Array[StringName] = roll_boss_choices(run, int(result.get("seed", run.seed_value)), BOSS_CHOICE_COUNT, place_id)
			if boss_hand.size() >= 2:
				run.reward_choices.assign(boss_hand)
				outcome["reward_choices"] = boss_hand
				outcome["message"] = "击败了首领。挑一件带走。"
			else:
				run.add_coins(60)
				outcome["message"] = "击败了首领。藏品已收集齐全，换得 60 花钿。"
			# Bosses also guarantee one unique relic while the relic pool remains.
			var relic_rng := RandomNumberGenerator.new()
			relic_rng.seed = hash("%d|boss_relic|%d" % [int(result.get("seed", run.seed_value)), run.battles_won])
			var boss_stat: StringName = run.grant_random_stat(relic_rng)
			if boss_stat != &"":
				outcome["message"] += " 获得藏品「%s」。" % run.collectible_name(boss_stat)
			else:
				run.add_coins(80)
				outcome["message"] += " 永久强化藏品已收集齐全，换得 80 花钿。"
			# §3: the next region requires both a persistent unlock and a real scene.
			# 从**本局所在的区域**往后推，而不是写死春之境：跨区域旅行上线后，
			# 写死会让"清完夏之境的首领"算出"下一站夏之境"，原地打转。
			var transition: Dictionary = RegionProgressionScript.resolve_next(
				run.region_id,
				unlocked_region_ids,
				next_region_scene_available,
				run
			)
			outcome["region_transition"] = transition
			# 终章不是一张地图，是集齐四时花露之后的收尾：走到冬季尽头、四味齐了
			# 就以 "finale" 收局，而不是去 travel 一个没有地图的区域。
			if StringName(str(transition.get("next_region", ""))) == RealmContent.FINALE:
				if run.has_all_four_dew():
					transition["status"] = "finale"
					outcome["region_transition"] = transition
					run.finish_run("finale")
					outcome["finished_run"] = true
					outcome["message"] += " 四时花露已集齐，终章开启。"
				else:
					# 提前 return 了，所以下面那条 match 里的 dew_incomplete 文案
					# 走不到——这里必须自己把原因说出来。
					var missing_names: Array[String] = []
					for dew_kind in run.missing_dew_kinds():
						missing_names.append(RealmContent.dew_name_of(str(dew_kind)))
					outcome["message"] += " 终章需要集齐四时花露，还差：%s。" % "、".join(PackedStringArray(missing_names))
					run.finish_run("cleared")
					outcome["finished_run"] = true
				return outcome
			# 「同一局接着走」：能进下一层就把这一局带过去，而不是结束它。`can_enter`
			# 只说明"解锁了且场景存在"，内容档案有没有到位由 `travel_to_region` 再判一次。
			var travelled: bool = false
			if bool(transition.get("can_enter", false)):
				travelled = run.travel_to_region(StringName(str(transition.get("next_region", ""))))
				if not travelled:
					# 场景在、解锁了，但这一层还没有地图与内容：如实收尾，别留一个
					# 已经换过区域却走不下去的局。
					transition["status"] = "content_unavailable"
					transition["can_enter"] = false
					outcome["region_transition"] = transition
			match str(transition.get("status", "locked")):
				"available":
					outcome["message"] += " 下一层：%s，正在前往。" % str(transition.get("next_region_name", ""))
				"content_unavailable":
					outcome["message"] += " %s已解锁，但区域内容尚未开放，本次探索结束。" % str(transition.get("next_region_name", "下一层"))
				"dew_incomplete":
					var missing: Array = transition.get("missing_dew", [])
					var names: Array[String] = []
					for dew_kind in missing:
						names.append(RealmContent.dew_name_of(str(dew_kind)))
					outcome["message"] += " 终章需要集齐四时花露，还差：%s。" % "、".join(PackedStringArray(names))
				_:
					outcome["message"] += " 下一层：%s尚未解锁，当前探索结束。" % str(transition.get("next_region_name", "后续区域"))
			if not travelled:
				run.finish_run("cleared")
				outcome["finished_run"] = not bool(transition.get("can_enter", false))
		_:
			pass

	# Ashen Ticket: one choice after the first victory on each layer. If the
	# boss already opened its own relic hand, queue the ticket choice behind it.
	if won and run.has_collectible(&"col_ashen_ticket"):
		var ticket_place = run.map.node(place_id) if run.map != null else null
		if ticket_place != null:
			var ticket_key: String = "ashen_ticket_%s_layer_%d" % [String(run.region_id), ticket_place.layer]
			if not bool(run.collectible_state.get(ticket_key, false)):
				run.collectible_state[ticket_key] = true
				if run.reward_choices.is_empty():
					run.reward_choices.assign([&"ashen_ticket_coins", &"ashen_ticket_supplies"])
					outcome["reward_choices"] = run.reward_choices.duplicate()
				else:
					run.collectible_state["ashen_ticket_offer_pending"] = true
				outcome["message"] += " 灰烬车票：选择 +50 花钿，或 +1 补给；之后本区域下一场战斗敌人生命 +8%。"

	# The mushroom secret is a bespoke victory reward, not part of the
	# ordinary elite drop pool. Grant it exactly once after this encounter wins.
	if won and StringName(str(result.get("encounter", ""))) == &"MUSHROOM_SECRET":
		var war_spirit_id: StringName = &"col_mushroom_war_spirit"
		if run.grant_collectible(war_spirit_id):
			var reward_text: String = "击败天才少蘑，获得特殊藏品「%s」：%s。" % [
				run.collectible_name(war_spirit_id),
				run.collectible_acquisition_note(war_spirit_id)
			]
			outcome["message"] = (str(outcome["message"]) + " " if not str(outcome["message"]).is_empty() else "") + reward_text
		else:
			run.add_coins(60)
			outcome["message"] += " 已拥有「菌王战意」，重复战利品折合 60 花钿。"

	var parts: Array[String] = []
	parts.append("战斗胜利")
	parts.append("+%d 工坊残晶" % win_shards)
	if chests > 0:
		parts.append("保住 %d 个宝箱 · +%d 花钿" % [chests, coins])
	if not loot_names.is_empty():
		parts.append("战利品：" + "、".join(loot_names))
	if outcome["message"].is_empty():
		outcome["message"] = "；".join(parts) + "。"
	else:
		var extra_parts: Array[String] = []
		if chests > 0:
			extra_parts.append("保住 %d 个宝箱 · +%d 花钿" % [chests, coins])
		if not loot_names.is_empty():
			extra_parts.append("战利品：" + "、".join(loot_names))
		extra_parts.append("+%d 工坊残晶" % win_shards)
		outcome["message"] += "（" + "；".join(extra_parts) + "）"
	if not (outcome.get("region_transition", {}) as Dictionary).is_empty() and bool(outcome.get("finished_run", false)):
		last_transition_message = str(outcome.get("message", ""))
	return outcome


## Draws reward candidates the player does not own yet. Returns [] when every
## candidate is already owned - the caller then falls back to resources rather
## than offering a dead choice (§6.1).
static func roll_reward_choices(run, source: String, count: int, seed_value: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var candidates: Array[String] = []
	for candidate_id in SpringCollectibleCatalog.candidates_for(source):
		var candidate := StringName(candidate_id)
		if SpringCollectibleCatalog.is_consumable(candidate) or not run.has_collectible(candidate):
			candidates.append(candidate_id)
	if candidates.is_empty():
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|%d" % [seed_value, source, run.battles_won])
	var pool: Array[String] = candidates.duplicate()
	# Partial Fisher-Yates: stable for a given seed, no duplicates in the hand.
	for index in range(mini(count, pool.size())):
		var swap: int = rng.randi_range(index, pool.size() - 1)
		var held: String = pool[index]
		pool[index] = pool[swap]
		pool[swap] = held
		result.append(StringName(pool[index]))
	return result


## §6.2: the boss pool may reach a legendary, but only rarely. Rolled as its own
## gate rather than by shelf ratio - with one legendary among a dozen candidates
## the "very low probability" the document asks for would be an eighth, not a
## rarity. Falls back to the ordinary boss pool when the legendary is already
## owned, so a completed collection does not turn the slot into nothing.
const LEGENDARY_CHANCE: float = 0.06

## 击杀掉落概率，按**每个倒下的敌人**独立判定。档位 0 普通 / 1 精英 / 2 首领。
## 2026-11-29 下调过一次：主收益改为由下面那条战斗结束判定承担，击杀掉落只作为
## "打得细"的额外回报，不再承担主要产量。
const KILL_DROP_CHANCE := {0: 0.08, 1: 0.25, 2: 1.0}
## 战斗结束的随机藏品判定，与击杀掉落独立。这是当前的主要产出通道。
const BATTLE_END_DROP_CHANCE: float = 0.30
const BOSS_CHOICE_COUNT: int = 3


## 从战斗控制器里取出击杀名单。春之境按"每个敌人"判定掉落，所以需要每个倒下
## 敌人的档位（0 普通 / 1 精英 / 2 首领）——只报数量不够，档位不同概率不同。
static func kills_from(controller) -> Array[Dictionary]:
	var kills: Array[Dictionary] = []
	for actor_id in controller.actors:
		var actor = controller.actors[actor_id]
		if actor.team != "player" and actor._is_defeated:
			kills.append({"id": str(actor_id), "tier": actor.tier})
	return kills


## 按击杀名单逐个体判定掉落，返回一句给玩家看的说明（没掉就返回空串）。
## 种子按（战斗种子, 序号, 档位）固定，所以同一场仗重放得到同一批掉落。
static func _settle_kill_drops(run, result: Dictionary) -> String:
	var seed_value: int = int(result.get("seed", run.seed_value))
	var kills: Array = result.get("kills", [])
	var names: Array[String] = []
	for index in range(kills.size()):
		var kill: Dictionary = kills[index] if kills[index] is Dictionary else {}
		var tier: int = int(kill.get("tier", 0))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d|kill|%d|%d" % [seed_value, index, tier])
		if rng.randf() >= float(KILL_DROP_CHANCE.get(tier, 0.0)):
			continue
		var source: String = "elite" if tier >= 1 else "normal"
		var gained: StringName = _drop_one(run, source, seed_value + index)
		if gained != &"":
			names.append(run.collectible_name(gained))
	# 战斗结束的额外一次判定，和击杀掉落分开算。
	var end_rng := RandomNumberGenerator.new()
	end_rng.seed = hash("%d|battle_end|%d" % [seed_value, run.battles_won])
	if end_rng.randf() < BATTLE_END_DROP_CHANCE:
		# 用"普通+稀有"的通用池，而不是首领池——结束判定是常规产出，不该白送史诗。
		var extra: StringName = _drop_one(run, "elite", seed_value + 997)
		if extra != &"":
			names.append(run.collectible_name(extra))
	if names.is_empty():
		return ""
	return "战斗结束，获得藏品：" + "、".join(PackedStringArray(names)) + "。"


static func _drop_one(run, source: String, seed_value: int) -> StringName:
	var pool: Array[StringName] = roll_reward_choices(run, source, 1, seed_value)
	if pool.is_empty():
		return &""
	return pool[0] if run.grant_collectible(pool[0]) else &""


## 首领的三选一。传说仍然走独立闸：中了就把它放进候选，其余两件从普通首领
## 池里补——不中的话三件都来自首领池。
static func roll_boss_choices(run, seed_value: int, count: int = BOSS_CHOICE_COUNT, place_id: StringName = &"") -> Array[StringName]:
	var boss_place = run.map.node(place_id) if run != null and run.map != null and not String(place_id).is_empty() else (run.node_here() if run != null else null)
	if run != null and boss_place != null and boss_place.kind == SpringPlace.Kind.BOSS and run.has_collectible(&"col_unwritten_route"):
		var route_key: String = "unwritten_route_boss_%s_layer_%d" % [String(run.region_id), boss_place.layer]
		if not bool(run.collectible_state.get(route_key, false)):
			count = maxi(1, count - 1)
			run.collectible_state[route_key] = true
	var hand: Array[StringName] = []
	var tier_rng := RandomNumberGenerator.new()
	tier_rng.seed = hash("%d|boss_tier|%d" % [seed_value, run.battles_won])
	if tier_rng.randf() < LEGENDARY_CHANCE:
		var legendary: Array[StringName] = roll_reward_choices(run, "legendary", 1, seed_value)
		if not legendary.is_empty():
			hand.append(legendary[0])
	# §6.2 + 用户 2026-11-29：首领的候选**不低于史诗**，所以从 epic 起步的池子抽。
	var pool: Array[StringName] = roll_reward_choices(run, "boss_epic", count, seed_value)
	for candidate in pool:
		if hand.size() >= count:
			break
		if not hand.has(candidate):
			hand.append(candidate)
	return hand


## §11.3: one continuation per area, paid in supplies, health restored to 30%.
## Atomic: supplies leave only when the heal actually applies.
static func can_continue(run) -> bool:
	return run != null and not run.battle_carry.get("single_active_party", false) and not run.revive_used and not run.finished and run.supplies >= CONTINUE_SUPPLY_COST


static func continue_run(run) -> Dictionary:
	var outcome := {"ok": false, "message": ""}
	if run == null or run.finished or run.battle_carry.get("single_active_party", false):
		outcome["message"] = "本次探索已经结束。"
		return outcome
	if run.revive_used:
		outcome["message"] = "本区域的续行已经用过了。"
		return outcome
	if run.supplies < CONTINUE_SUPPLY_COST:
		outcome["message"] = "补给不足：续行需要 %d 份，现有 %d 份。" % [CONTINUE_SUPPLY_COST, run.supplies]
		return outcome
	if not run.spend_supplies(CONTINUE_SUPPLY_COST):
		outcome["message"] = "补给不足。"
		return outcome
	# Member maxima already include module scaling; make the lead scalar follow the
	# same source instead of recomputing 30% from the unscaled cap.
	run.hero_health = maxi(1, int(round(float(run.effective_max_health()) * CONTINUE_HEALTH_FRACTION)))
	for character_id in run.party_vitals:
		var vitals: Dictionary = run.party_vitals[character_id]
		var member_max: int = maxi(1, int(vitals.get("max_health", 1)))
		vitals["health"] = maxi(1, int(round(float(member_max) * CONTINUE_HEALTH_FRACTION)))
		run.party_vitals[character_id] = vitals
		if String(character_id) == run.hero_character_id:
			run.hero_health = int(vitals["health"])
	var lead_vitals: Dictionary = run.party_vitals.get(run.hero_character_id, {})
	var lead_max: int = int(lead_vitals.get("max_health", run.effective_max_health()))
	run.revive_used = true
	outcome["ok"] = true
	outcome["message"] = "消耗 %d 份补给续行，回复至 %d / %d。" % [CONTINUE_SUPPLY_COST, run.hero_health, lead_max]
	return outcome



static func _pending_ashen_ticket_bonus(run) -> float:
	if run == null:
		return 0.0
	var bonus_region: String = str(run.collectible_state.get("ashen_ticket_enemy_health_bonus_region", ""))
	if bonus_region.is_empty() or bonus_region != String(run.region_id):
		run.collectible_state.erase("ashen_ticket_enemy_health_bonus")
		run.collectible_state.erase("ashen_ticket_enemy_health_bonus_region")
		return 0.0
	return float(run.collectible_state.get("ashen_ticket_enemy_health_bonus", 0.0))
