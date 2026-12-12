extends RefCounted

## 秋之境事件纯数据表。与春/夏事件表分离，保留原四条秋季事件 ID 兼容旧引用，
## 扩充为 8 条常规事件 + 2 条独立保底事件（霜仓秘境、秋秤遗坛）。

const RISK_SAFE: String = "安全"
const RISK_UNKNOWN: String = "未知"
const RISK_DANGER: String = "危险"
const RISK_HIGH: String = "高风险"

const EFFECT_COINS: String = "coins"
const EFFECT_SUPPLIES: String = "supplies"
const EFFECT_PAGES: String = "pages"
const EFFECT_DEW: String = "dew"
const EFFECT_HEALTH: String = "health"
const EFFECT_SHOP_PRICE: String = "shop_price"
const EFFECT_COLLECTIBLE: String = "collectible"
const EFFECT_STAT_COLLECTIBLE: String = "stat"
const EFFECT_ITEM: String = "item"
const EFFECT_BATTLE: String = "battle"
const EFFECT_REVEAL_HIDDEN: String = "reveal_hidden"
const EFFECT_RISK: String = "risk"
const EFFECT_NOTHING: String = "nothing"

const EVENTS := {
	# --- 常规事件（8） ---
	"autumn_harvest": {
		"title": "秋收的田",
		"risk": RISK_SAFE,
		"text": "田里的人手不够，稻束还立在雨里。有人朝你喊了一声。",
		"options": [
			{"label": "帮着收完", "hint": "换几份补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 3},
			]},
			{"label": "趁天还没黑赶路", "hint": "什么也不会发生", "effects": []},
			{"label": "拿走一捆没人看管的", "hint": "能换花钿；被撞见会很难看", "effects": [
				{"kind": EFFECT_COINS, "amount": 35},
				{"kind": EFFECT_RISK, "chance": 0.35, "label": "被田主拦住", "effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -2},
				]},
			]},
		],
	},
	"autumn_lantern": {
		"title": "引路灯",
		"risk": RISK_UNKNOWN,
		"text": "一盏灯挂在枯枝上，油快尽了。灯下的石板上刻着字，被霜盖住。",
		"options": [
			{"label": "添油，把字读清", "hint": "会记下一些东西", "effects": [
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "把灯取下来带走", "hint": "能换花钿", "effects": [
				{"kind": EFFECT_COINS, "amount": 25},
			]},
			{"label": "让它亮着，继续走", "hint": "什么也不会发生", "effects": []},
		],
	},
	"autumn_frost": {
		"title": "初霜的早晨",
		"risk": RISK_SAFE,
		"text": "草叶上结了一层白。手指冻得不太听话，火折子还能用。",
		"options": [
			{"label": "生火暖一暖", "hint": "全队恢复 8% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
			]},
			{"label": "趁霜还没化赶路", "hint": "省下时间换补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 1},
			]},
		],
	},
	"autumn_last_grain": {
		"title": "最后一捧谷",
		"risk": RISK_SAFE,
		"text": "有人在分最后一捧谷子。轮到你时，筐底已经见了光。",
		"options": [
			{"label": "取一份", "hint": "得到一滴秋实", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "autumn", "amount": 1},
			]},
			{"label": "让给后面的人", "hint": "换花钿", "effects": [
				{"kind": EFFECT_COINS, "amount": 30},
			]},
		],
	},
	"autumn_maple_shrine": {
		"title": "霜枫旧龛",
		"risk": RISK_UNKNOWN,
		"text": "红叶盖住了半座石龛，供盘里放着几枚早已退色的旧铜币与一卷霜渍诗笺。",
		"options": [
			{"label": "扫净落叶歇脚", "hint": "全队恢复 8% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
			]},
			{"label": "抄录霜渍诗笺", "hint": "获得 2 页记忆残页；可能惊动守林者", "effects": [
				{"kind": EFFECT_PAGES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "枫林深处响起冷镰拖地声", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "A004"},
				]},
			]},
			{"label": "取走供盘铜币", "hint": "获得 35 花钿；下一家商店可能加价", "effects": [
				{"kind": EFFECT_COINS, "amount": 35},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "商队认出了旧龛铜印", "effects": [
					{"kind": EFFECT_SHOP_PRICE, "multiplier": 1.15, "note": "旧龛失物让人心存戒备"},
				]},
			]},
		],
	},
	"autumn_wind_mill": {
		"title": "停转的风磨",
		"risk": RISK_SAFE,
		"text": "木叶卡在旧风磨的齿轮之间，磨坊门半掩，里面还堆着几袋干粮。",
		"options": [
			{"label": "清掉枯叶修好磨轮", "hint": "获得 2 份补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
			{"label": "拆下黄铜主轴", "hint": "获得 40 花钿，但下一家商店价格上浮", "effects": [
				{"kind": EFFECT_COINS, "amount": 40},
				{"kind": EFFECT_SHOP_PRICE, "multiplier": 1.15, "note": "拆毁磨坊的消息先传到了行商耳中"},
			]},
			{"label": "在背风处小憩", "hint": "全队恢复 6% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.06},
			]},
		],
	},
	"autumn_scarecrow_path": {
		"title": "稻草人小径",
		"risk": RISK_DANGER,
		"text": "荒径两侧插着七具披着旧披风的稻草人，其中一具的袖口露出一角亮色布囊。",
		"options": [
			{"label": "付 35 花钿换取布囊里的藏品", "hint": "花钿 -35，获得 1 件随机藏品", "requires": {EFFECT_COINS: 35}, "effects": [
				{"kind": EFFECT_COINS, "amount": -35},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
			{"label": "迎战埋伏的猎队", "hint": "立刻进入战斗，换取 50 花钿与 2 页残页", "effects": [
				{"kind": EFFECT_COINS, "amount": 50},
				{"kind": EFFECT_PAGES, "amount": 2},
				{"kind": EFFECT_BATTLE, "encounter": "A005"},
			]},
			{"label": "绕开小径", "hint": "什么也不会发生", "effects": []},
		],
	},
	"autumn_amber_orchard": {
		"title": "余果坡",
		"risk": RISK_UNKNOWN,
		"text": "晚秋的坡地只剩最后几颗挂霜的晚熟果，石墙缝里隐约有旧径通向林下。",
		"options": [
			{"label": "买下护林人的晚熟果", "hint": "花钿 -15，全队恢复 10% 最大生命", "requires": {EFFECT_COINS: 15}, "effects": [
				{"kind": EFFECT_COINS, "amount": -15},
				{"kind": EFFECT_HEALTH, "fraction": 0.10},
			]},
			{"label": "收集霜落果核", "hint": "获得 1 滴秋实", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "autumn", "amount": 1},
			]},
			{"label": "探查石墙旧径", "hint": "有概率揭示本层隐藏地点", "effects": [
				{"kind": EFFECT_REVEAL_HIDDEN, "chance": 0.50, "label": "拨开枯藤后露出一条隐秘石阶"},
			]},
		],
	},

	# --- 秋之境双保底特殊事件（由 SpringMapContent 独立 RNG 分层落位，不进随机池） ---
	"autumn_frost_granary": {
		"title": "霜仓秘境",
		"risk": RISK_HIGH,
		"text": "半埋在落叶下的旧季粮仓仍封着霜印，门栓后传来金属与寒风摩擦的低鸣。",
		"options": [
			{"label": "强行破门迎战守卫", "hint": "进入高危战斗，赢得 55 花钿与 1 件藏品", "effects": [
				{"kind": EFFECT_COINS, "amount": 55},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_BATTLE, "encounter": "A007"},
			]},
			{"label": "投入补给换取仓底秘藏", "hint": "补给 -2，获得 1 件藏品与 2 页残页", "requires": {EFFECT_SUPPLIES: 2}, "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": -2},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "只带走门边余粮", "hint": "全队恢复 8% 最大生命并获得 1 份补给", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
				{"kind": EFFECT_SUPPLIES, "amount": 1},
			]},
			{"label": "深入霜心盗取封存藏品", "hint": "生命 -240，必得 1 件藏品与 40 花钿（高概率惊动守卫）", "effects": [
				{"kind": EFFECT_HEALTH, "amount": -240},
				{"kind": EFFECT_COINS, "amount": 40},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_RISK, "chance": 0.40, "label": "霜锁断裂，惊醒了沉睡守卫", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "A007"},
				]},
			]},
		],
	},
	"autumn_scale_exchange": {
		"title": "秋秤遗坛",
		"risk": RISK_SAFE,
		"text": "石台中央悬着一杆黄铜双盘古秤。秤梁刻着一行小字：欲取秋实，必先称重。",
		"options": [
			{"label": "以 45 花钿称换一件秋季藏品", "hint": "花钿 -45，获得 1 件随机藏品", "requires": {EFFECT_COINS: 45}, "effects": [
				{"kind": EFFECT_COINS, "amount": -45},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
			{"label": "献上一件已有藏品重称", "hint": "消耗 1 件藏品，换取 2 件新藏品", "requires": {"collectible": 1}, "effects": [
				{"kind": EFFECT_COLLECTIBLE, "count": 2, "consume_one": true},
			]},
			{"label": "以 2 页记忆残页换取秋实与商契", "hint": "残页 -2，得 1 滴秋实且下一家商店 8 折", "requires": {EFFECT_PAGES: 2}, "effects": [
				{"kind": EFFECT_PAGES, "amount": -2},
				{"kind": EFFECT_DEW, "dew_kind": "autumn", "amount": 1},
				{"kind": EFFECT_SHOP_PRICE, "multiplier": 0.80, "note": "秋秤的公信在商队间仍有分量"},
			]},
			{"label": "收手离开", "hint": "什么也不会发生", "effects": []},
		],
	},
}
