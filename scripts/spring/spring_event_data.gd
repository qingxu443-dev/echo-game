class_name SpringEventData
extends RefCounted

## 春之境事件表（设计汇总 2026-11-26 §10.2）。纯数据，不含任何结算逻辑——
## 结算在 `spring_event_catalog.gd`。分成两个文件是因为这张表有三百多行，
## 和数据一起放着会让"这张表长什么样"淹没在"事件怎么结算"里。

const RISK_SAFE: String = "安全"
const RISK_UNKNOWN: String = "未知"
const RISK_DANGER: String = "危险"
const RISK_HIGH: String = "高风险"

## Effect kinds. Anything that is not listed here is a data error and is skipped
## with a log line, so a typo cannot silently eat a player's resources.
const EFFECT_COINS: String = "coins"
const EFFECT_SUPPLIES: String = "supplies"
const EFFECT_PAGES: String = "pages"
const EFFECT_DEW: String = "dew"
const EFFECT_HEALTH: String = "health"
const EFFECT_SHOP_PRICE: String = "shop_price"
const EFFECT_COLLECTIBLE: String = "collectible"
## 原「遗物」效果。遗物已并入藏品，所以它现在就是"发一件永久强化藏品"。
const EFFECT_STAT_COLLECTIBLE: String = "stat"
## 一次性道具（v8 起与藏品分家）。给了具体的 `item_id` 就发那件，否则随机一件。
const EFFECT_ITEM: String = "item"
const EFFECT_BATTLE: String = "battle"
const EFFECT_REVEAL_HIDDEN: String = "reveal_hidden"
const EFFECT_RISK: String = "risk"
const EFFECT_NOTHING: String = "nothing"

const EVENTS := {
	"stranded_caravan": {
		"title": "受困的商队",
		"risk": RISK_UNKNOWN,
		"text": "车轮陷在软土里，货箱歪斜。领队看见你，先护住了箱子。",
		"options": [
			{
				"label": "帮着把车推出来",
				"hint": "会耽误时间，但他们记得这份人情",
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": 2},
					{"kind": EFFECT_SHOP_PRICE, "multiplier": 0.85, "note": "商队替你说了话"},
				],
			},
			{
				"label": "婉拒，继续赶路",
				"hint": "什么也不会发生",
				"effects": [],
			},
			{
				"label": "趁乱翻检散落的货箱",
				"hint": "能拿到花钿；被撞见会很难看",
				"effects": [
					{"kind": EFFECT_COINS, "amount": 30},
					{"kind": EFFECT_SHOP_PRICE, "multiplier": 1.15, "note": "商队记住了你的手"},
					{"kind": EFFECT_RISK, "chance": 0.35, "label": "被护卫扭住", "effects": [
						{"kind": EFFECT_SUPPLIES, "amount": -2},
					]},
				],
			},
		],
	},
	"unworshipped_shrine": {
		"title": "无人祭拜的神龛",
		"risk": RISK_DANGER,
		"text": "石龛里积着去年的落花，供台上还摆着没人收走的东西。",
		"options": [
			{
				"label": "献上一份花钿",
				"hint": "花钿 -20，换一页记不全的旧事",
				"requires": {EFFECT_COINS: 20},
				"effects": [
					{"kind": EFFECT_COINS, "amount": -20},
					{"kind": EFFECT_PAGES, "amount": 1},
				],
			},
			{
				"label": "献上一份补给",
				"hint": "补给 -1，换一滴春露",
				"requires": {EFFECT_SUPPLIES: 1},
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -1},
					{"kind": EFFECT_DEW, "dew_kind": "spring", "amount": 1},
				],
			},
			{
				"label": "取走供品",
				"hint": "拿到花钿；神龛不一定愿意",
				"effects": [
					{"kind": EFFECT_COINS, "amount": 25},
					{"kind": EFFECT_RISK, "chance": 0.45, "label": "有什么东西抓住了你的手腕", "effects": [
						{"kind": EFFECT_HEALTH, "amount": -300},
					]},
				],
			},
		],
	},
	"sealed_chest": {
		"title": "被封存的箱子",
		"risk": RISK_HIGH,
		"text": "箱盖被蜡封死，缝隙里透出一点不属于这里的气味。",
		"options": [
			{
				"label": "按规矩开封",
				"hint": "花钿 -30，箱里的东西归你",
				"requires": {EFFECT_COINS: 30},
				"effects": [
					{"kind": EFFECT_COINS, "amount": -30},
					{"kind": EFFECT_COLLECTIBLE, "count": 1},
				],
			},
			{
				"label": "用补给换一把撬棍硬开",
				"hint": "补给 -2；动静可能招来东西",
				"requires": {EFFECT_SUPPLIES: 2},
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -2},
					{"kind": EFFECT_COLLECTIBLE, "count": 1},
					{"kind": EFFECT_RISK, "chance": 0.30, "label": "箱子底下是空的，下面是巢", "effects": [
						{"kind": EFFECT_BATTLE, "encounter": "B005"},
					]},
				],
			},
			{
				"label": "砸开",
				"hint": "不花任何东西；代价写在箱子的封蜡上",
				"effects": [
					{"kind": EFFECT_RISK, "chance": 0.60, "label": "封蜡是封印", "effects": [
						{"kind": EFFECT_BATTLE, "encounter": "B005"},
					]},
					{"kind": EFFECT_RISK, "chance": 0.20, "label": "碎片划伤了手", "effects": [
						{"kind": EFFECT_HEALTH, "amount": -250},
					]},
				],
			},
		],
	},
	"empty_camp": {
		"title": "无人的营地",
		"risk": RISK_UNKNOWN,
		"text": "火堆还有余温，铺盖上落了一层花瓣，主人像是刚刚走开。",
		"options": [
			{
				"label": "借火堆歇一会儿",
				"hint": "补给 -2，回复四成生命",
				"requires": {EFFECT_SUPPLIES: 2},
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -2},
					{"kind": EFFECT_HEALTH, "fraction": 0.40},
				],
			},
			{
				"label": "翻找留下的物资",
				"hint": "能补上补给和花钿；营地也许不是无人的",
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": 2},
					{"kind": EFFECT_COINS, "amount": 15},
					{"kind": EFFECT_ITEM},
					{"kind": EFFECT_RISK, "chance": 0.40, "label": "铺盖底下有人醒着", "effects": [
						{"kind": EFFECT_BATTLE, "encounter": "B002"},
					]},
				],
			},
			{
				"label": "不打扰，离开",
				"hint": "什么也不会发生",
				"effects": [],
			},
		],
	},
	"forest_noise": {
		"title": "林间的异响",
		"risk": RISK_DANGER,
		"text": "枝叶在没有人走过的地方分开，又慢慢合上。",
		"options": [
			{
				"label": "走过去看清楚",
				"hint": "会打起来",
				"effects": [
					{"kind": EFFECT_BATTLE, "encounter": "B007"},
				],
			},
			{
				"label": "先布下陷阱（补给 -2）",
				"hint": "仍是同一批东西，但你能挑战场",
				"requires": {EFFECT_SUPPLIES: 2},
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -2},
					{"kind": EFFECT_BATTLE, "encounter": "B001"},
				],
			},
			{
				"label": "绕开",
				"hint": "什么也不会发生",
				"effects": [],
			},
		],
	},
	"beyond_stone_door": {
		"title": "石门之后",
		"risk": RISK_UNKNOWN,
		"text": "门板上没有锁，只有一圈被摸得发亮的旧纹。",
		"options": [
			{
				"label": "顺着旧纹找机关",
				"hint": "也许能让门自己开",
				"effects": [
					{"kind": EFFECT_REVEAL_HIDDEN, "chance": 0.50, "label": "机关轻轻一响"},
				],
			},
			{
				"label": "用补给换一根撬杠（补给 -1）",
				"hint": "门一定会开；开门的方式会疼",
				"requires": {EFFECT_SUPPLIES: 1},
				"effects": [
					{"kind": EFFECT_SUPPLIES, "amount": -1},
					{"kind": EFFECT_REVEAL_HIDDEN},
					{"kind": EFFECT_RISK, "chance": 0.30, "label": "门后的东西先动了", "effects": [
						{"kind": EFFECT_HEALTH, "amount": -350},
					]},
				],
			},
			{
				"label": "放弃",
				"hint": "什么也不会发生",
				"effects": [],
			},
		],
	},
	"lost_traveler": {
		"title": "失落的旅人",
		"risk": RISK_SAFE,
		"text": "她坐在路边，说自己的行囊丢在了来时的方向。",
		"options": [
			{
				"label": "替她找回来",
				"hint": "她会把记得的事写下来给你",
				"effects": [
					{"kind": EFFECT_PAGES, "amount": 1},
				],
			},
			{
				"label": "索要报酬",
				"hint": "拿到花钿，故事就到这里",
				"effects": [
					{"kind": EFFECT_COINS, "amount": 25},
				],
			},
			{
				"label": "趁她不注意拿走行囊",
				"hint": "能拿到藏品；补给会少一些",
				"requires": {EFFECT_SUPPLIES: 2},
				"effects": [
					{"kind": EFFECT_COLLECTIBLE, "count": 1},
					{"kind": EFFECT_SUPPLIES, "amount": -2},
				],
			},
		],
	},
	"old_contract": {
		"title": "旧时代的商契",
		"risk": RISK_SAFE,
		"text": "契书摊在石上，墨迹还是湿的，落款却写着很多年前。",
		"options": [
			{
				"label": "签下名字",
				"hint": "下一家店会给你面子",
				"effects": [
					{"kind": EFFECT_SHOP_PRICE, "multiplier": 0.80, "note": "旧契仍然有效"},
				],
			},
			{
				"label": "不签",
				"hint": "什么也不会发生",
				"effects": [],
			},
			{
				"label": "撕了换钱",
				"hint": "拿到花钿；有人会记得",
				"effects": [
					{"kind": EFFECT_COINS, "amount": 35},
					{"kind": EFFECT_SHOP_PRICE, "multiplier": 1.20, "note": "毁契的名声走得比人快"},
				],
			},
		],
	},
	"mysterious_collector": {
		"title": "神秘收藏家",
		"risk": RISK_SAFE,
		"text": "他摊开一块绒布，上面空着，像是专门留给你的东西。",
		"options": [
			{
				"label": "付他花钿",
				"hint": "花钿 -40，换一件藏品",
				"requires": {EFFECT_COINS: 40},
				"effects": [
					{"kind": EFFECT_COINS, "amount": -40},
					{"kind": EFFECT_COLLECTIBLE, "count": 1},
				],
			},
			{
				"label": "拿一件自己的藏品交换",
				"hint": "他会给你两件更好的",
				"requires": {"collectible": 1},
				"effects": [
					{"kind": EFFECT_COLLECTIBLE, "count": 2, "consume_one": true},
				],
			},
			{
				"label": "拒绝",
				"hint": "什么也不会发生",
				"effects": [],
			},
		],
	},
	"hidden_hoard": {
		"title": "隐秘之地",
		"risk": RISK_SAFE,
		"text": "地图上本来没有这一格。土里埋着一只没有被写进任何记录的匣子。",
		"options": [
			{
				"label": "打开它",
				"hint": "这里的东西只有你看见过",
				"effects": [
					{"kind": EFFECT_COINS, "amount": 40},
					{"kind": EFFECT_COLLECTIBLE, "count": 1},
					{"kind": EFFECT_STAT_COLLECTIBLE, "random": true},
				],
			},
			{
				"label": "不动它，记住位置",
				"hint": "什么也不会发生",
				"effects": [],
			},
		],
	},
	"unsent_letter": {
		"title": "没有寄出的信",
		"risk": RISK_SAFE,
		"text": "信纸压在石下，收信人一栏写着你的名字，笔迹是很多年前的。",
		"options": [
			{
				"label": "读下去",
				"hint": "记住它写下的东西",
				"effects": [
					{"kind": EFFECT_PAGES, "amount": 2},
					{"kind": EFFECT_NOTHING, "note": "这段记忆被记下了"},
				],
			},
			{
				"label": "收进衣襟，暂时不看",
				"hint": "什么也不会发生",
				"effects": [],
			},
			{
				"label": "烧掉",
				"hint": "只剩一页能记住的",
				"effects": [
					{"kind": EFFECT_PAGES, "amount": 1},
				],
			},
		],
	},
}


## 季节表也算"已知事件"：查询只认主表的话，秋/冬/夏的事件会被判成不存在，
## 和 `has_encounter` 漏掉季节遭遇表是同一类错。
static func has_event(event_id: StringName) -> bool:
	return not get_event(event_id).is_empty()


static func get_event(event_id: StringName) -> Dictionary:
	for table in [EVENTS, SUMMER_EVENTS, AUTUMN_EVENTS, WINTER_EVENTS]:
		var entry: Variant = table.get(String(event_id), {})
		if entry is Dictionary and not entry.is_empty():
			return entry
	return {}

## 夏之境：热、虫鸣与骤雨。这一季给得最多，也最容易被晒伤；井水是它那一味露的
## 稳定来源（另一条是行商货架）。
const SUMMER_EVENTS := {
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
		"text": "旅途中，你忽然一阵眩晕。再睁开眼时，四周只剩下高耸入云的巨大蘑菇。三条菌丝小径通向不同的深处：红色菌核仍在搏动，青色菌环传来低语，粉色孢雾则吞没了来路。",
		"options": [
			{"label": "沿红色菌丝追踪菌王", "hint": "六成概率遭遇特殊首领；否则获得特殊战斗藏品", "effects": [
				{"kind": "mushroom_red_choice"},
			]},
			{"label": "循青色菌环收集孢子", "hint": "获得 50 花钿与两件普通藏品", "effects": [
				{"kind": "mushroom_green_choice"},
			]},
			{"label": "穿过粉色孢雾", "hint": "失去全部补给，并尝试取得秘境核心", "effects": [
				{"kind": "mushroom_pink_choice"},
			]},
			{"label": "记录菌丝纹路后撤离", "hint": "获得 2 张记忆残页；可能被秘境留下标记", "effects": [
				{"kind": EFFECT_PAGES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "菌丝沿着脚印追来", "effects": [
					{"kind": EFFECT_HEALTH, "amount": -90},
				]},
			]},
		],
	},
}

## 秋之境：收成、落叶与告别。四件事，每一件都只有"拿一点"或"留一点"。
const AUTUMN_EVENTS := {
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
			{"label": "生火暖一暖", "hint": "恢复一些生命", "effects": [
				{"kind": EFFECT_HEALTH, "amount": 60},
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
}

## 冬之境：寒、绝境与守望。这里的每一件事都更贵。
const WINTER_EVENTS := {
	"winter_shelter": {
		"title": "雪中的空屋",
		"risk": RISK_UNKNOWN,
		"text": "屋顶塌了一角，雪从缺口漏进来。屋主不知道去了哪里。",
		"options": [
			{"label": "生火过一夜", "hint": "恢复较多生命", "effects": [
				{"kind": EFFECT_HEALTH, "amount": 90},
			]},
			{"label": "搜一搜屋里的东西", "hint": "能拿到花钿与补给", "effects": [
				{"kind": EFFECT_COINS, "amount": 40},
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "梁木塌下来", "effects": [
					{"kind": EFFECT_HEALTH, "amount": -40},
				]},
			]},
		],
	},
	"winter_frozen_spring": {
		"title": "冻住的泉",
		"risk": RISK_SAFE,
		"text": "泉眼结了冰，冰下还有水在动。凿开要费些力气。",
		"options": [
			{"label": "凿开取水", "hint": "得到一滴冬霜", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "winter", "amount": 1},
			]},
			{"label": "绕开，省下力气", "hint": "换补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
		],
	},
	"winter_bell": {
		"title": "雪里的钟",
		"risk": RISK_UNKNOWN,
		"text": "半口钟埋在雪里，钟舌还挂着。敲一下，声音传得很远。",
		"options": [
			{"label": "敲响它", "hint": "会记下一些东西；也可能引来什么", "effects": [
				{"kind": EFFECT_PAGES, "amount": 3},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "回声引来了东西", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "W005"},
				]},
			]},
			{"label": "不敲", "hint": "什么也不会发生", "effects": []},
		],
	},
	"winter_last_light": {
		"title": "最后一盏灯",
		"risk": RISK_SAFE,
		"text": "灯里还剩一点油。天亮之前，它也许是这条路上唯一的光。",
		"options": [
			{"label": "添上自己的油", "hint": "换花钿与残页", "effects": [
				{"kind": EFFECT_COINS, "amount": 20},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "留着油，走自己的路", "hint": "换补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
		],
	},
}
