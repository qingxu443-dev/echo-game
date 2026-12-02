class_name SpringCollectibleCatalog
extends RefCounted

## 春之境 collectible definitions. Passive collectibles are unique per run;
## active consumables are stackable and are only applied when the player uses them.

const RARITY_COMMON: String = "普通"
const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
## §6.2 允许 Boss 池极低概率开出传说；精英与普通池永远不碰它。
const RARITY_LEGENDARY: String = "传说"

const COLLECTIBLES := {
	"col_petal_purse": {
		"name": "落樱钱袋", "desc": "获得 60 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "coins", "amount": 60},
	},
	"col_dried_ration": {
		"name": "风干干粮", "desc": "获得 3 份补给。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "supplies", "amount": 3},
	},
	"col_memory_scrap": {
		"name": "残页抄本", "desc": "获得 2 页记忆残页。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "pages", "amount": 2},
	},
	"col_spring_vial": {
		"name": "凝春小瓶", "desc": "获得 1 滴春露（尚未持有春露时）。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "dew", "dew_kind": "spring", "amount": 1},
	},
	"col_old_map": {
		"name": "褪色旧图", "desc": "在地图上标出一处从未留意的地方。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "reveal_hidden"},
	},
	"col_keeper_seal": {
		"name": "守庭印", "desc": "本局最大生命 +250。", "rarity": RARITY_EPIC,
		"pool": "boss", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 250},
	},
	"col_traveler_coin": {
		"name": "旅人铜板", "desc": "获得 40 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "coins", "amount": 40},
	},
	"col_herb_bundle": {
		"name": "成束药草", "desc": "恢复 200 点生命。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "heal", "amount": 200},
	},
	"col_ink_stone": {
		"name": "残砚", "desc": "获得 3 页记忆残页。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "pages", "amount": 3},
	},
	"col_petalfall_crown": {
		"name": "凋樱冠冕", "desc": "本局最大生命 +400。", "rarity": RARITY_EPIC,
		"pool": "boss", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 400},
	},
	"col_eternal_spring": {
		"name": "不谢之春", "desc": "本局最大生命 +600。", "rarity": RARITY_LEGENDARY,
		"pool": "boss", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 600},
	},
	"col_mushroom_rage": {
		"name": "暴怒蘑菇", "desc": "本场战斗中，每次成功移动或攻击行动，失去最大生命值 5% 的当前生命，并等量提高攻击力；战斗结束后攻击加成清空。",
		"rarity": RARITY_EPIC, "pool": "special", "type": "passive", "effect": {"kind": "mushroom_rage"},
	},
	"col_mushroom_war_spirit": {
		"name": "菌王战意", "desc": "每场战斗中，每完成一次有效攻击行动，获得 1 层战意；每层使造成的伤害提高 3%，最多 10 层。层数在战斗结束后清空。",
		"rarity": RARITY_EPIC, "pool": "special", "type": "passive", "effect": {"kind": "mushroom_war_spirit"},
	},

	# --- 原「遗物」并入藏品（2026-11-29）-------------------------------------
	# 遗物原本是另一套并行系统：独立的目录、独立的存档字段、独立的授予入口，
	# 效果却和藏品的 stat 类完全同构。两套并存的结果是同一个「永久强化」概念
	# 有两个名字、两个池子、两套稀有度规则（遗物干脆没有档位）。合并后只有
	# 一种东西：藏品。`stat` 效果按需累加，不做持久字段，所以不会和
	# `bonus_max_health` 这种战斗回传值重复计算。
	"relic_spring_charm": {
		"name": "春痕护符", "desc": "本局最大生命 +300。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 300},
	},
	"relic_old_hairpin": {
		"name": "旧日发簪", "desc": "本局攻击 +80。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "attack", "amount": 80},
	},
	"relic_fallen_petal_sachet": {
		"name": "落樱香囊", "desc": "本局防御 +60。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "defense", "amount": 60},
	},
	"relic_homeward_bell": {
		"name": "归乡铃", "desc": "记忆残页上限 +2。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "page_cap", "amount": 2},
	},
	"relic_vigil_lamp": {
		"name": "守夜灯", "desc": "本局最大生命 +180。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "max_health", "amount": 180},
	},
	"relic_battle_wrist": {
		"name": "旧战护腕", "desc": "本局防御 +40。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "defense", "amount": 40},
	},
	"relic_sakura_wand": {
		"name": "樱枝短杖", "desc": "本局攻击 +50。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "attack", "amount": 50},
	},
	"relic_gathering_basket": {
		"name": "拾花篮", "desc": "记忆残页上限 +1。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "effect": {"kind": "stat", "stat": "page_cap", "amount": 1},
	},

	# --- 春之境 100 藏品扩充：普通批次（第一批 25 件） -----------------------
	"col_spring_coin_knot": {
		"name": "春绳钱结", "desc": "获得 50 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "economy", "effect": {"kind": "coins", "amount": 50},
	},
	"col_wayfarer_map_scrap": {
		"name": "旅图碎角", "desc": "获得 1 页记忆残页。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "exploration", "effect": {"kind": "pages", "amount": 1},
	},
	"col_dried_pear": {
		"name": "蜜渍梨干", "desc": "恢复 160 点生命。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "survival", "effect": {"kind": "heal", "amount": 160},
	},
	"col_clean_water_skin": {
		"name": "清水皮囊", "desc": "获得 1 份补给。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "economy", "effect": {"kind": "supplies", "amount": 1},
	},
	"col_mossy_compass": {
		"name": "苔纹罗盘", "desc": "揭示一处隐藏地点；若无可揭示地点，改得 30 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "exploration", "effect": {"kind": "reveal_hidden", "fallback_coins": 30},
	},
	"col_warm_ash": {
		"name": "温炉余灰", "desc": "获得 1 滴夏露。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "ember", "effect": {"kind": "dew", "dew_kind": "summer", "amount": 1},
	},
	"col_blunt_training_ring": {
		"name": "钝口练习环", "desc": "本局攻击 +20。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "blade", "effect": {"kind": "stat", "stat": "attack", "amount": 20},
	},
	"col_guard_thread": {
		"name": "守门红线", "desc": "本局防御 +20。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "oath", "effect": {"kind": "stat", "stat": "defense", "amount": 20},
	},
	"col_scorched_seed": {
		"name": "焦籽", "desc": "本局最大生命 +80。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "ember", "effect": {"kind": "stat", "stat": "max_health", "amount": 80},
	},
	"col_broken_arrowhead": {
		"name": "断箭镞", "desc": "本局攻击 +25。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "mark", "effect": {"kind": "stat", "stat": "attack", "amount": 25},
	},
	"col_silk_step": {
		"name": "软底布鞋", "desc": "本局防御 +15。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "mobility", "effect": {"kind": "stat", "stat": "defense", "amount": 15},
	},
	"col_stone_button": {
		"name": "青石纽扣", "desc": "本局最大生命 +100。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "survival", "effect": {"kind": "stat", "stat": "max_health", "amount": 100},
	},
	"col_petal_ink": {
		"name": "花瓣墨", "desc": "获得 2 页记忆残页。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "blade", "effect": {"kind": "pages", "amount": 2},
	},
	"col_cinder_glove": {
		"name": "灰烬手套", "desc": "本局攻击 +30。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "ember", "effect": {"kind": "stat", "stat": "attack", "amount": 30},
	},
	"col_oath_scrap": {
		"name": "誓词残页", "desc": "本局防御 +25。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "oath", "effect": {"kind": "stat", "stat": "defense", "amount": 25},
	},
	"col_dull_bell": {
		"name": "哑铃铛", "desc": "获得 2 份补给。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "control", "effect": {"kind": "supplies", "amount": 2},
	},
	"col_medicinal_sachet": {
		"name": "药香小袋", "desc": "恢复 160 点生命。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "survival", "effect": {"kind": "heal", "amount": 160},
	},
	"col_rain_thread": {
		"name": "雨丝", "desc": "获得 45 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "mobility", "effect": {"kind": "coins", "amount": 45},
	},
	"col_enemy_notebook": {
		"name": "敌情札记", "desc": "揭示一处隐藏地点；若无可揭示地点，改得 30 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "mark", "effect": {"kind": "reveal_hidden", "fallback_coins": 30},
	},
	"col_bamboo_token": {
		"name": "竹节令", "desc": "获得 1 份补给和 30 花钿。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "economy", "effect": {"kind": "supplies", "amount": 1, "bonus_coins": 30},
	},
	"col_faded_ribbon": {
		"name": "褪色缎带", "desc": "本局最大生命 +120。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "oath", "effect": {"kind": "stat", "stat": "max_health", "amount": 120},
	},
	"col_sakura_seed": {
		"name": "樱种", "desc": "本局攻击 +35。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "blade", "effect": {"kind": "stat", "stat": "attack", "amount": 35},
	},
	"col_black_salt": {
		"name": "黑盐", "desc": "获得 1 滴春露。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "ember", "effect": {"kind": "dew", "dew_kind": "spring", "amount": 1},
	},
	"col_guardian_chalk": {
		"name": "守阵粉笔", "desc": "本局防御 +30。", "rarity": RARITY_COMMON,
		"pool": "any", "type": "passive", "branch": "formation", "effect": {"kind": "stat", "stat": "defense", "amount": 30},
	},
	"col_empty_vial": {
		"name": "空花露瓶", "desc": "获得 1 滴秋露。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "harmony", "effect": {"kind": "dew", "dew_kind": "autumn", "amount": 1},
	},
	"col_stopped_watch": {
		"name": "停摆的怀表", "desc": "每场首次成功打断敌方公开意图时，若临时 AP 未达上限，获得 +1 临时 AP。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "tempo",
		"effect": {"kind": "battle_rule", "rule": "stopped_watch"},
		"interaction": {
			"triggers": ["enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.ap.current"], "stack_policy": "bounded_additive", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false,
		},
	},
	"col_pierced_coin": {
		"name": "穿钉银币", "desc": "玩家回合开始前剩余 AP 恰为 0，下回合获得 +1 临时 AP；再下一回合 AP -1。每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "tempo",
		"effect": {"kind": "battle_rule", "rule": "pierced_coin"},
		"interaction": {
			"triggers": ["turn_ended", "player_turn_started"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.ap.current"], "stack_policy": "bounded_additive", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false,
		},
	},
	"col_shared_cup": {
		"name": "共饮杯", "desc": "队友获得有效治疗后，生命比例最低的另一名存活队友恢复最大生命 5%，单次上限 110；每回合 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "healing",
		"effect": {"kind": "battle_rule", "rule": "shared_cup"},
		"interaction": {
			"triggers": ["healing_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.hp"], "stack_policy": "bounded_additive", "phase": 40,
			"max_triggers": 1, "trigger_scope": "per_turn", "recursive": false,
		},
	},
	"col_moon_bandage": {
		"name": "月照绷带", "desc": "胜利结算时若无人倒地，每名存活队员恢复最大生命 8%，每人上限 160；有人倒地则全队不触发。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "healing",
		"effect": {"kind": "battle_rule", "rule": "moon_bandage"},
		"interaction": {
			"triggers": ["battle_victory"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.hp"], "stack_policy": "bounded_additive", "phase": 50,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false,
		},
	},
	"col_undying_stoneheart": {
		"name": "不朽石心", "desc": "每场首次有效治疗，将实际治疗量 40% 转为目标护盾；若该次治疗有溢出则比例改为 60%；护盾上限 260；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "type": "passive", "branch": "healing",
		"effect": {"kind": "battle_rule", "rule": "undying_stoneheart"},
		"interaction": {
			"triggers": ["healing_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.shield"], "stack_policy": "capped_additive", "phase": 40,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false,
		},
	},
	"col_cracked_porcelain": {
		"name": "裂面的白瓷", "desc": "每场首次受到单次最终伤害达到最大生命 20% 时，该次伤害降低 30%（最多 300）；触发后本场后续治疗效果降低 8%。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "survival",
		"effect": {"kind": "battle_rule", "rule": "cracked_porcelain"},
		"interaction": {"triggers": ["damage_incoming", "healing_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.damage", "battle.hp"], "stack_policy": "bounded_additive", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_rootbound_stone": {
		"name": "盘根石", "desc": "玩家回合开始时未移动的队员受到伤害降低 15%，单人每回合最多减免 180；移动或回合结束即失效。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "formation",
		"effect": {"kind": "battle_rule", "rule": "rootbound_stone"},
		"interaction": {"triggers": ["player_turn_started", "actor_moved", "damage_incoming"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.damage"], "stack_policy": "bounded_additive", "phase": 30,
			"max_triggers": 99, "trigger_scope": "per_turn", "recursive": false},
	},
	"col_key_of_forgetting": {
		"name": "遗忘之钥", "desc": "消耗 1 页记忆残页揭示本层隐藏地点；每局 1 次。残页不足或没有可揭示地点时不消耗资源。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "exploration",
		"effect": {"kind": "reveal_hidden", "page_cost": 1},
	},
	"col_route_ledger": {
		"name": "路线账册", "desc": "每层完成第一个非战斗节点（事件、隐秘地点或休整）后获得 35 花钿；每层 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "economy",
		"effect": {"kind": "battle_rule", "rule": "route_ledger"},
		"interaction": {"triggers": ["map_node_completed"], "emits": ["collectible_effect_resolved"],
			"writes": ["run.coins"], "stack_policy": "additive", "phase": 20,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
	"col_memory_lens": {
		"name": "记忆透镜", "desc": "记忆残页上限 +1；本局首次成功购买藏品返还 30 花钿。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "economy",
		"effect": {"kind": "stat", "stat": "page_cap", "amount": 1, "purchase_refund_coins": 30},
		"interaction": {"triggers": ["collectible_purchased"], "emits": ["collectible_effect_resolved"],
			"writes": ["run.coins"], "stack_policy": "additive", "phase": 20,
			"max_triggers": 1, "trigger_scope": "per_run", "recursive": false},
	},
	"col_four_season_thread": {
		"name": "四时丝线", "desc": "本局首次获得一种此前未拥有的花露时，全队各恢复最大生命 4%，每人上限 90；每种花露最多触发 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "harmony",
		"effect": {"kind": "battle_rule", "rule": "four_season_thread"},
		"interaction": {"triggers": ["dew_gained"], "emits": ["collectible_effect_resolved"],
			"writes": ["hero.health", "party.health"], "stack_policy": "capped_additive", "phase": 20,
			"max_triggers": 4, "trigger_scope": "per_run", "recursive": false},
	},
	"col_blood_contract": {
		"name": "血色契据", "desc": "战斗开始时当前出战队员获得 280 护盾；护盾完全耗尽时受到 120 点真实伤害（不能致死）；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "survival",
		"effect": {"kind": "battle_rule", "rule": "blood_contract"},
		"interaction": {"triggers": ["battle_started", "damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.shield", "battle.hp"], "stack_policy": "independent",
			"write_policies": {"battle.shield": "capped_additive", "battle.hp": "bounded_additive"},
			"phase": 30, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_reverse_compass": {
		"name": "逆针罗盘", "desc": "每层首次进入未探索节点时额外显示 1 项信息：战斗显示敌人数、事件显示风险类别、商店显示藏品稀有度；每层 1 次，不揭示具体奖励。",
		"rarity": RARITY_RARE, "pool": "any", "type": "passive", "branch": "exploration",
		"effect": {"kind": "battle_rule", "rule": "reverse_compass"},
		"interaction": {"triggers": ["map_node_entered"], "emits": ["collectible_effect_resolved"],
			"writes": ["map.exploration_intel"], "stack_policy": "independent", "phase": 20,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
}

static func all_ids() -> Array[String]:
	var result: Array[String] = []
	for key in COLLECTIBLES.keys():
		result.append(String(key))
	result.sort()
	return result

static func has_collectible(collectible_id: StringName) -> bool:
	return COLLECTIBLES.has(String(collectible_id))

static func is_consumable(collectible_id: StringName) -> bool:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("type", "passive")) == "consumable"

static func name_of(collectible_id: StringName) -> String:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("name", String(collectible_id)))

static func desc_of(collectible_id: StringName) -> String:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("desc", ""))

static func rarity_of(collectible_id: StringName) -> String:
	return str(COLLECTIBLES.get(String(collectible_id), {}).get("rarity", RARITY_COMMON))

## 某件藏品提供的永久属性加成；非 stat 效果返回 0。四时花露容量走这里，
## 所以容量不再需要一条独立的遗物求和。
static func stat_amount(collectible_id: StringName, stat: String) -> int:
	var effect: Dictionary = effect_of(collectible_id)
	if str(effect.get("kind", "")) != "stat" or str(effect.get("stat", "")) != stat:
		return 0
	return int(effect.get("amount", 0))


static func is_stat(collectible_id: StringName) -> bool:
	return str(effect_of(collectible_id).get("kind", "")) == "stat"


static func effect_of(collectible_id: StringName) -> Dictionary:
	return COLLECTIBLES.get(String(collectible_id), {}).get("effect", {}).duplicate(true)

## Normal battles draw common items; elites exclude epic; bosses may draw the full pool.
static func candidates_for(source: String) -> Array[String]:
	var result: Array[String] = []
	for key in COLLECTIBLES.keys():
		var entry: Dictionary = COLLECTIBLES[key]
		var rarity: String = str(entry.get("rarity", RARITY_COMMON))
		var boss_only: bool = str(entry.get("pool", "any")) == "boss"
		var special_only: bool = str(entry.get("pool", "any")) == "special"
		if special_only and source != "special":
			continue
		match source:
			"shop", "event":
				# Boss-gated and legendary entries have dedicated reward gates; they
				# must not leak into ordinary shop/event rolls.
				if boss_only or rarity == RARITY_LEGENDARY:
					continue
			"normal":
				if boss_only or rarity != RARITY_COMMON:
					continue
			"elite":
				# §6.2: the elite pool opens neither epic nor legendary.
				if boss_only or rarity in [RARITY_EPIC, RARITY_LEGENDARY]:
					continue
			"boss_epic":
				# 首领候选的品质下限：只出史诗。传说不在这里，它走独立的低概率闸。
				if rarity != RARITY_EPIC:
					continue
			"legendary":
				# Rolled on its own very low chance, never mixed into the boss pool.
				if rarity != RARITY_LEGENDARY:
					continue
			_:
				# Boss pool: common through epic. Legendary is a separate draw so
				# its rarity is a real probability instead of a shelf ratio.
				if rarity == RARITY_LEGENDARY or (source != "boss" and boss_only):
					continue
		result.append(String(key))
	result.sort()
	return result
