extends RefCounted

## 夏之境事件纯数据表。与春季事件表分离，避免跨季节数据挤在同一模块。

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
	# --- 普通事件（10）：每次选择都带有资源权衡、风险或路线影响 ---
	"summer_well": {
		"title": "井边的凉意", "risk": RISK_SAFE,
		"text": "井口冒着白气，绳子还挂在轱辘上。桶底传来的回响不像水声。",
		"options": [
			{"label": "打一桶，先喝够", "hint": "获得一滴夏辉", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "summer", "amount": 1},
			]},
			{"label": "把水让给同行的人", "hint": "全队恢复 6% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.06},
			]},
			{"label": "拆下井边的铜链", "hint": "获得花钿；可能惊动井下的东西", "effects": [
				{"kind": EFFECT_COINS, "amount": 35},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "井底传来一声撞击", "effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -1},
				]},
			]},
			{"label": "不碰它，继续赶路", "hint": "放弃收益，也避开风险", "effects": []},
		],
	},
	"summer_cicada": {
		"title": "树上的蝉", "risk": RISK_UNKNOWN,
		"text": "蝉声密得像下雨。走近了才听出，里面混着另一种节奏，像有人在树干里敲门。",
		"options": [
			{"label": "循声找过去", "hint": "获得记忆残页；可能遭遇伏击", "effects": [
				{"kind": EFFECT_PAGES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "蝉声里藏着伏击", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S004"},
				]},
			]},
			{"label": "在树荫下歇一会儿", "hint": "全队恢复 4% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.04},
			]},
			{"label": "敲击树干回应", "hint": "获得补给；有东西可能从树上落下", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 1},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "树冠突然剧烈摇晃", "effects": [
					{"kind": EFFECT_HEALTH, "amount": -60},
				]},
			]},
		],
	},
	"summer_downpour": {
		"title": "说来就来的雨", "risk": RISK_SAFE,
		"text": "雨砸在地上，土腥味冲上来。檐下只够站一个人，雨水却在往高处流。",
		"options": [
			{"label": "等雨过去", "hint": "全队恢复 8% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
			]},
			{"label": "冒雨赶路", "hint": "获得 2 份补给，但淋雨会损失生命", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_HEALTH, "amount": -45},
			]},
			{"label": "接些雨水卖掉", "hint": "获得花钿；可能引来雨中的东西", "effects": [
				{"kind": EFFECT_COINS, "amount": 25},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "雨幕里出现追逐的影子", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S002"},
				]},
			]},
		],
	},
	"summer_night_market": {
		"title": "夜市", "risk": RISK_UNKNOWN,
		"text": "天黑了才热闹起来。冰碗、旧书，还有几件说不清来历的东西。摊主似乎认得你。",
		"options": [
			{"label": "买一碗冰", "hint": "花 20 花钿，全队恢复 10% 最大生命", "requires": {EFFECT_COINS: 20}, "effects": [
				{"kind": EFFECT_COINS, "amount": -20},
				{"kind": EFFECT_HEALTH, "fraction": 0.10},
			]},
			{"label": "翻一翻旧书摊", "hint": "获得 3 张记忆残页", "effects": [
				{"kind": EFFECT_PAGES, "amount": 3},
			]},
			{"label": "在人堆里挤一圈", "hint": "可能捡到钱，也可能被扒走更多", "effects": [
				{"kind": EFFECT_COINS, "amount": 40},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "有人撞了你一下", "effects": [
					{"kind": EFFECT_COINS, "amount": -55},
				]},
			]},
			{"label": "买下没有标签的种子", "hint": "花 35 花钿换一件随机藏品", "requires": {EFFECT_COINS: 35}, "effects": [
				{"kind": EFFECT_COINS, "amount": -35},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
		],
	},
	"summer_orchard": {
		"title": "倒悬果园", "risk": RISK_UNKNOWN,
		"text": "果树从悬崖底部倒长上来，枝头的果实却朝着天空。每颗果子里都像封着一段微弱的日光。",
		"options": [
			{"label": "摘下熟透的果实", "hint": "全队恢复 8% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
			]},
			{"label": "收集果核", "hint": "获得 2 张记忆残页；可能遭遇守园者", "effects": [
				{"kind": EFFECT_PAGES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "树根从崖壁中抽出", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S006"},
				]},
			]},
			{"label": "摇落高处的金果", "hint": "获得 50 花钿；可能损失补给", "effects": [
				{"kind": EFFECT_COINS, "amount": 50},
				{"kind": EFFECT_RISK, "chance": 0.35, "label": "落果砸穿了行囊", "effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -2},
				]},
			]},
		],
	},
	"summer_empty_campfire": {
		"title": "无主营火", "risk": RISK_UNKNOWN,
		"text": "火堆里还有温度，却没有灰。旁边摆着三只碗，碗沿都刻着同一个名字。",
		"options": [
			{"label": "坐下休整", "hint": "全队恢复 6% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.06},
			]},
			{"label": "把旧木料卖给路过商贩", "hint": "获得 45 花钿，但失去 1 份补给", "effects": [
				{"kind": EFFECT_COINS, "amount": 45},
				{"kind": EFFECT_SUPPLIES, "amount": -1},
			]},
			{"label": "重新点燃火堆", "hint": "获得补给；火光可能引来巡夜者", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "林中有脚步靠近", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S005"},
				]},
			]},
		],
	},
	"summer_hollow_traveler": {
		"title": "空壳旅人", "risk": RISK_DANGER,
		"text": "一个没有脸的旅人坐在路边，衣服里空空荡荡。它用你的声音问：你愿意拿什么来换一条没走过的路？",
		"options": [
			{"label": "接受它的挑战", "hint": "立即进入特殊遭遇；胜利后按正常战斗规则结算", "effects": [
				{"kind": EFFECT_BATTLE, "encounter": "S008"},
			]},
			{"label": "付 30 花钿买下地图碎片", "hint": "花钱换 2 张记忆残页", "requires": {EFFECT_COINS: 30}, "effects": [
				{"kind": EFFECT_COINS, "amount": -30},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "揭穿它的空壳", "hint": "获得 55 花钿；可能受到反噬", "effects": [
				{"kind": EFFECT_COINS, "amount": 55},
				{"kind": EFFECT_RISK, "chance": 0.40, "label": "空壳里伸出一只手", "effects": [
					{"kind": EFFECT_HEALTH, "amount": -120},
				]},
			]},
		],
	},
	"summer_honey_feast": {
		"title": "腐蜜宴", "risk": RISK_HIGH,
		"text": "盛宴摆在腐烂的花冠下。蜂蜜仍然温热，盘中的果肉却在缓慢蠕动。",
		"options": [
			{"label": "饮下第一杯蜜", "hint": "全队恢复 12% 最大生命；可能被宴席标记", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.12},
				{"kind": EFFECT_RISK, "chance": 0.35, "label": "蜜香引来守宴者", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S007"},
				]},
			]},
			{"label": "带走整罐腐蜜", "hint": "获得 80 花钿，但会损失生命", "effects": [
				{"kind": EFFECT_COINS, "amount": 80},
				{"kind": EFFECT_HEALTH, "amount": -100},
			]},
			{"label": "掀翻宴桌", "hint": "获得补给；可能触发伏击", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 3},
				{"kind": EFFECT_RISK, "chance": 0.50, "label": "花冠下的东西醒了", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S009"},
				]},
			]},
		],
	},
	"summer_broken_bridge": {
		"title": "断桥上的旗", "risk": RISK_UNKNOWN,
		"text": "桥面断在河心，旗帜却仍插在对岸。河水倒流，水面下有影子沿着桥墩攀爬。",
		"options": [
			{"label": "消耗补给修出一段窄桥", "hint": "花 2 份补给，获得 1 滴夏辉", "requires": {EFFECT_SUPPLIES: 2}, "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": -2},
				{"kind": EFFECT_DEW, "dew_kind": "summer", "amount": 1},
			]},
			{"label": "拆下对岸的旗", "hint": "获得 60 花钿；可能遭遇守桥者", "effects": [
				{"kind": EFFECT_COINS, "amount": 60},
				{"kind": EFFECT_RISK, "chance": 0.35, "label": "桥墩下的影子爬了上来", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S003"},
				]},
			]},
			{"label": "不渡河，绕路", "hint": "损失少量生命，换取 2 份补给", "effects": [
				{"kind": EFFECT_HEALTH, "amount": -50},
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
		],
	},
	"summer_reverse_garden": {
		"title": "逆时花圃", "risk": RISK_DANGER,
		"text": "花朵沿着枝条倒着凋谢，花瓣落地后又飞回花心。花圃中央的日晷指针正逆向转动。",
		"options": [
			{"label": "拨动日晷", "hint": "获得 1 滴夏辉；可能引发异变", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "summer", "amount": 1},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "时间在花圃里折返", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "S009"},
				]},
			]},
			{"label": "摘下逆开的花", "hint": "获得 3 张记忆残页，但会被花刺伤", "effects": [
				{"kind": EFFECT_PAGES, "amount": 3},
				{"kind": EFFECT_HEALTH, "amount": -80},
			]},
			{"label": "烧毁花圃边缘", "hint": "获得 2 份补给；可能失去花钿", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.35, "label": "花根从灰烬中抓住了你", "effects": [
					{"kind": EFFECT_COINS, "amount": -35},
				]},
			]},
		],
	},
	# --- 特殊事件（2）：蘑林秘境为高风险探索；盛夏易物为一次性交易界面 ---
	"summer_exchange": {
		"title": "盛夏易物", "risk": RISK_SAFE,
		"text": "摊主没有标价，只把一只空木匣推到你面前。交出一件可交易的被动藏品，换取一件未拥有的同品质或更高品质藏品。特殊奖励与 Boss 专属藏品不参与交易。",
		"options": [],
	},
	"mushroom_secret_realm": {
		"title": "蘑林秘境", "risk": RISK_HIGH,
		"text": "蘑林深处有三处可调查地点。你拥有 3 点独立探索行动，与战斗 AP 分离；每处只能调查一次，也可以提前撤离。",
		"options": [
			{"label": "调查发光菌环", "hint": "获得 35 花钿；40% 概率受到 60 点伤害", "effects": [
				{"kind": "mushroom_ring_choice"},
			]},
			{"label": "深入空心树根", "hint": "获得 2 张记忆残页；30% 概率损失 1 份补给", "effects": [
				{"kind": "mushroom_root_choice"},
			]},
			{"label": "唤醒沉睡菌母", "hint": "消耗 2 份补给，获得蘑林的心脏；35% 概率受到 120 点伤害", "requires": {EFFECT_SUPPLIES: 2}, "effects": [
				{"kind": "mushroom_mother_choice"},
			]},
			{"label": "撤离秘境", "hint": "结束探索，放弃剩余行动", "effects": []},
		],
	},

}
