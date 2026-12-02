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

	# --- 完整 100 件体系：剩余稀有、史诗与传说 ---
	"col_warmth_flask": {
		"name": "余温瓶", "desc": "每场首次敌方持续伤害自然结束，对其造成该次原定剩余跳伤总量 50% 的余烬伤害，最多 180；每场 1 次，不因驱散/死亡触发。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "warmth_flask"},
		"interaction": {"triggers": ["statuses_expired"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.warmth_flask"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_silent_spur": {
		"name": "无声马刺", "desc": "单位单次移动≥2 格后，下一次攻击伤害 +12%，额外伤害上限 120；每单位每回合 1 次，攻击后或回合结束消耗。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "silent_spur"},
		"interaction": {"triggers": ["actor_moved","damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.silent_spur"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_hunters_lens": {
		"name": "猎手镜片", "desc": "攻击有公开意图/蓄力标记的敌人时伤害 +12%，额外伤害上限 120；每回合最多 2 次；AOE 同动作只算 1 次。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "hunters_lens"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.hunters_lens"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_broken_mask": {
		"name": "裂面具", "desc": "成功施加控制后，目标受到下一次队伍伤害 +20%，额外伤害上限 160；每回合 1 次；控制免疫/未生效不触发。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "broken_mask"},
		"interaction": {"triggers": ["status_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.broken_mask"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_last_petals": {
		"name": "末瓣", "desc": "任一队员首次降至最大生命 25% 以下时，该队员获得 300 护盾；每场 1 次，不叠加。若同一动作使多人同时达到阈值，按队伍站位顺序选择一人。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "last_petals"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.last_petals"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_scout_pin": {
		"name": "斥候别针", "desc": "进入精英节点前，额外显示 1 项尚未公开信息：敌人数、敌方类型构成、首个公开意图三选一；每层 1 次。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "scout_pin"},
		"interaction": {"triggers": ["node_entered"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.scout_pin"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
	"col_debt_note": {
		"name": "无名债券", "desc": "获得时立即 +150 花钿；之后进入商店时商品与服务价格 +15%，累计额外支出上限 180 花钿，最多影响本局 3 家商店；达到累计上限后后续商店恢复原价，离店也恢复原价。购买前显示涨价后的实际价格。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "debt_note"},
		"interaction": {"triggers": ["shop_entered","shop_purchase"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.debt_note"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
	"col_hungry_blade": {
		"name": "饥饿之刃", "desc": "队伍攻击伤害 +12%；每次击杀后击杀者损失最大生命 3%（按基础最大生命计，基准 63），单次扣血上限 80；每场战斗最多结算 3 次，每个 action_id 最多扣 1 次，不能致死。多目标同一动作击杀仍只支付一次。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "hungry_blade"},
		"interaction": {"triggers": ["actor_defeated"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.hungry_blade"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_empty_throne": {
		"name": "空王座", "desc": "本场首次有队友倒地时，所有存活队员伤害 +12%，最多叠加 2 层（最多 +24%）；本场首次倒地的队员不能复苏，其他队员仍可正常复苏；召唤物倒地不触发、不叠层。每场最多触发 2 层。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "empty_throne"},
		"interaction": {"triggers": ["member_downed"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.empty_throne"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_echo_shell": {
		"name": "回声空壳", "desc": "每场首次施放终极技能后，将其 1 个非伤害附带效果以 50% 强度复制给 1 个随机合法目标；每场 1 次；不复制伤害/复活/首领阶段/召唤，复制不触发藏品。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "echo_shell"},
		"interaction": {"triggers": ["skill_resolved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.echo_shell"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_grave_compass": {
		"name": "墓园罗盘", "desc": "进入首领路线前显示 1 个相邻可选节点的奖励类别；本层下一家商店价格 +10%；每层 1 次；无商店时不追加其他惩罚。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "grave_compass"},
		"interaction": {"triggers": ["boss_route_entered"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.grave_compass"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
	"col_salt_of_mercy": {
		"name": "慈悲之盐", "desc": "治疗生命比例最低队友时额外恢复目标最大生命 6%，上限 120；若目标生命比例高于施法者，原治疗量 -15%；额外治疗每回合 1 次。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "salt_of_mercy"},
		"interaction": {"triggers": ["healing_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.salt_of_mercy"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_copper_choir": {
		"name": "铜合唱", "desc": "同一玩家回合内两名不同队员都完成攻击后，第二名攻击者获得 140 护盾；每回合 1 次；同一队员多段攻击不算两名队员。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "copper_choir"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.copper_choir"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_ashen_ticket": {
		"name": "灰烬车票", "desc": "每层首次战斗胜利后，可选 +50 花钿或 +1 补给；选择后该层下一场战斗敌人最大生命 +8%；每层 1 次；无下一场战斗则不强化敌人。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "ashen_ticket"},
		"interaction": {"triggers": ["battle_victory"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.ashen_ticket"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_false_star": {
		"name": "伪星", "desc": "本局首次进入隐藏节点时，奖励可从 3 项中选 1 项；不增加奖励总价值，只增加选择；固定奖励节点则改为 30 花钿/1 补给二选一；每局 1 次。", "rarity": RARITY_RARE,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "false_star"},
		"interaction": {"triggers": ["hidden_node_entered"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.false_star"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
	"col_myriad_shard": {
		"name": "万象裂晶", "desc": "敌人同时有≥2种不同负面状态时，对其及最多2名相邻敌人造成140真实伤害；每场最多2次；同动作只检查一次，不触发攻击藏品。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "myriad_shard"},
		"interaction": {"triggers": ["status_applied","damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.myriad_shard"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_skewed_astrolabe": {
		"name": "偏轨星盘", "desc": "同一队员一回合内各完成移动、普通攻击、技能后，获得+1临时AP且下一次攻击+20%伤害（上限180）；每场全队最多1次；AP达临时上限不触发。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "skewed_astrolabe"},
		"interaction": {"triggers": ["actor_moved","damage_applied","skill_resolved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.skewed_astrolabe"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_prisoner_chain": {
		"name": "囚徒之链", "desc": "受控制敌人受伤时，将该次最终伤害25%传给最多2名相邻敌人，每个次级目标上限120；每动作最多传递1次；控制结束时原目标伤害+15%，持续1个敌方行动。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "prisoner_chain"},
		"interaction": {"triggers": ["damage_applied","status_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.prisoner_chain"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_disgraced_will": {
		"name": "失冠者的遗嘱", "desc": "首次队友倒地时，存活队员伤害+18%、受到伤害-10%，持续2个玩家回合；胜利后存活队员各损失当前生命6%（不能致死）；失败不追加扣血。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "disgraced_will"},
		"interaction": {"triggers": ["member_downed","battle_victory"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.disgraced_will"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_mirror_tax": {
		"name": "镜面税", "desc": "每回合第一次使用技能前，先预留 12 花钿；成功预留后该技能非伤害效果 +25%、伤害 +15%，回合结束扣除预留花钿。花钿不足时改为预留施法者 60 生命（不能致死）；两种代价均无法支付时，本次技能正常结算但不强化。代价在技能执行前锁定，不能出现强化已生效而代价未支付；每回合 1 次。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "mirror_tax"},
		"interaction": {"triggers": ["skill_resolved","turn_ended"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.mirror_tax"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_iron_weather": {
		"name": "铁雨仪", "desc": "回合开始时检查存活队员的正交相邻关系：若没有任何两名存活队员相邻，全队各得 130 护盾；若所有存活队员构成一个连通的正交相邻队形，全队伤害 +10% 至回合结束；既非完全分散也非单一连通队形时不触发。仅 1 名存活队员时按连通队形处理；每回合 1 次。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "iron_weather"},
		"interaction": {"triggers": ["player_turn_started","actor_moved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.iron_weather"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_red_thread_engine": {
		"name": "赤线引擎", "desc": "同回合两名不同队员命中同一敌人后，该敌人受到下一次队伍攻击伤害+18%，额外伤害上限180；每目标每回合1次；窗口至回合结束。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "red_thread_engine"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.red_thread_engine"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_black_sun_fragment": {
		"name": "黑日残片", "desc": "对已有持续伤害的敌人施加另一种负面状态时，将其剩余持续伤害总量的 35% 转移给最多 2 名相邻敌人，每个次级目标上限 120；转移量从原目标剩余持续伤害中等额扣除，不复制或增加总伤害；每回合 1 次，不复制状态。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "black_sun_fragment"},
		"interaction": {"triggers": ["status_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.black_sun_fragment"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_cinder_rebirth": {
		"name": "灰烬重燃", "desc": "带持续伤害敌人死亡时，将其剩余持续伤害总量40%转为对生命最高敌人的即时伤害，上限240；每回合1次；不递归触发。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "cinder_rebirth"},
		"interaction": {"triggers": ["actor_defeated"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.cinder_rebirth"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_burning_contract": {
		"name": "燃命契约", "desc": "攻击带持续伤害敌人时，支付持有者最大生命4%（基准84）使本次攻击伤害+30%，额外伤害上限240；每回合1次；支付不足则不触发；AOE只支付一次。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "burning_contract"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.burning_contract"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_chain_of_marks": {
		"name": "连环印", "desc": "被标记敌人死亡后，标记转移到生命最高的未标记敌人；第一次使其下一次受击+18%，第二次+10%；每场最多转移2次，每目标只承受一次。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "chain_of_marks"},
		"interaction": {"triggers": ["actor_defeated"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.chain_of_marks"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_opening_theatre": {
		"name": "破绽剧场", "desc": "成功打断蓄力/公开意图后，队伍对该敌人下一次攻击+25%伤害，额外伤害上限220；每回合1次；攻击后或回合结束消耗。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "opening_theatre"},
		"interaction": {"triggers": ["enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.opening_theatre"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_predator_line": {
		"name": "猎杀线", "desc": "同回合从3个不同正交方向攻击同一敌人时，第三次攻击追加220真实伤害；每目标每回合1次；需不同队员或不同起始方向；追加伤害不触发藏品。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "predator_line"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.predator_line"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_stillwater_formation": {
		"name": "静水阵", "desc": "回合开始时全队均未移动，全队各得150护盾；每场最多3次；任一队员移动后，尚未获得护盾者失去本回合资格。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "stillwater_formation"},
		"interaction": {"triggers": ["player_turn_started","actor_moved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.stillwater_formation"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_shared_pulse": {
		"name": "同脉", "desc": "任一队员施放终极技能后，其他每名存活队员获得120护盾；每回合1次、每场最多3次；不因护盾触发藏品。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "shared_pulse"},
		"interaction": {"triggers": ["skill_resolved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.shared_pulse"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_fate_spindle": {
		"name": "命线纺锤", "desc": "每场首次治疗溢出时，将溢出量50%转为全队护盾；全队总上限360；每场1次；只计算真实溢出。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "fate_spindle"},
		"interaction": {"triggers": ["healing_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.fate_spindle"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_borrowed_sun": {
		"name": "借来的太阳", "desc": "战斗开始时全队伤害+20%，持续至第2个玩家回合结束；第3个玩家回合开始时全队各受最大生命10%真实伤害，不能被护盾抵消且不能致死；每场1次。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "borrowed_sun"},
		"interaction": {"triggers": ["battle_started","player_turn_started"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.borrowed_sun"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_gravity_well": {
		"name": "重力井核", "desc": "每场首次击败敌人时，将其曼哈顿距离1格内可移动敌人向最近空位牵引1格；每名敌人最多移动1格；不穿障碍、不造成碰撞伤害。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "gravity_well"},
		"interaction": {"triggers": ["actor_defeated"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.gravity_well"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_second_shadow": {
		"name": "第二道影子", "desc": "每场首次使用单体攻击技能后，对同一目标追加该技能基础伤害35%的影袭伤害，上限260；每场1次；不暴击、不触发攻击藏品；目标死亡则不转移。", "rarity": RARITY_EPIC,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "second_shadow"},
		"interaction": {"triggers": ["skill_resolved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.second_shadow"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_outside_mirror": {
		"name": "镜外之物", "desc": "敌人首次执行公开伤害意图后记录伤害类型；下一玩家回合结束前，首次命中该敌人时，对另一随机合法敌人追加原次伤害35%的镜像伤害，上限300；每场1次；不复制首领阶段/召唤/复活/位移/控制；无次级目标则原目标得150护盾。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "outside_mirror"},
		"interaction": {"triggers": ["enemy_skill_charged","damage_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.outside_mirror"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_scales_of_worlds": {
		"name": "诸界刻度", "desc": "队伍分别完成有效攻击、成功控制、有效治疗、获得护盾四类事件后，全队伤害+18%、受到伤害-12%，持续2个玩家回合；四类须来自不同action_id；每场1次。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "scales_of_worlds"},
		"interaction": {"triggers": ["damage_applied","status_applied","healing_applied"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.scales_of_worlds"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_final_moment": {
		"name": "终末时刻", "desc": "玩家回合开始主动发动：本回合全队伤害+25%，立即获得最多+2临时AP；回合结束全队各损失最大生命12%（不能致死），下一玩家回合AP上限-1；每场1次。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "final_moment"},
		"interaction": {"triggers": ["player_turn_started","turn_ended"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.final_moment"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_crown_of_zero": {
		"name": "零之冠", "desc": "首次队友倒地时，所有存活队员获得360护盾、伤害+25%，持续2个玩家回合；战斗结束后无法获得战后治疗；倒地者不获得效果；每场1次。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "crown_of_zero"},
		"interaction": {"triggers": ["member_downed","battle_victory"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.crown_of_zero"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_unwritten_route": {
		"name": "未书之路", "desc": "每层首次路线选择额外揭示2个可选节点类别；首次进入隐藏节点时可从3项奖励中选1项；本层首领奖励选项减少1项；不改变连线、不生成节点；每层1次。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "unwritten_route"},
		"interaction": {"triggers": ["route_choice","hidden_node_entered"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.unwritten_route"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_layer", "recursive": false},
	},
	"col_clockwork_kingdom": {
		"name": "齿轮王国", "desc": "同一玩家回合完成移动、普通攻击、技能三种动作后获得+1临时AP；每场最多3次、每回合最多1次；藏品复制动作不计入；AP达临时上限则不触发。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "clockwork_kingdom"},
		"interaction": {"triggers": ["actor_moved","damage_applied","skill_resolved"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.clockwork_kingdom"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_black_spring": {
		"name": "黑泉", "desc": "每场战斗开始全队各恢复最大生命6%，并得180护盾；战斗结束时持有者损失本场由其他来源实际恢复生命总量的25%，扣血上限为其最大生命8%；不扣黑泉治疗、不致死；每场1次。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "black_spring"},
		"interaction": {"triggers": ["battle_started","battle_victory"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.black_spring"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_silent_judgment": {
		"name": "无声裁决", "desc": "每场首次成功打断精英/首领可打断强化意图时，取消其下一次非阶段转换强化意图；不能取消阶段转换、召唤阶段或不可打断意图；若无后续强化意图则其下一次攻击伤害-30%；每场1次。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "silent_judgment"},
		"interaction": {"triggers": ["enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.silent_judgment"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_endless_equation": {
		"name": "无尽方程", "desc": "每场首次触发3种不同藏品机制标签后，按最早触发的3类各结算一次：代价交换=全队240护盾；节奏调度=+1临时AP；状态连锁=对负面状态最多敌人造成220真实伤害；空间阵位=全队伤害+12%持续1回合；生死逆转=全队恢复最大生命5%（每人上限100）；探索命运=+60花钿；队伍协同=全队160护盾。每场1次；生成效果不触发其他藏品。", "rarity": RARITY_LEGENDARY,
		"pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "endless_equation"},
		"interaction": {"triggers": ["damage_applied", "status_applied", "healing_applied", "actor_moved", "enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.endless_equation"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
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
