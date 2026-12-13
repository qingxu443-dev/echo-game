extends RefCounted

## 冬之境事件纯数据表。保留原四条冬季事件 ID（winter_shelter / winter_frozen_spring /
## winter_bell / winter_last_light）兼容既有测试与存档，扩充为 8 条常规事件 + 2 条双保底事件。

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
	"winter_shelter": {
		"title": "雪中的空屋",
		"risk": RISK_UNKNOWN,
		"text": "屋顶塌了一角，雪从缺口漏进来。屋主不知道去了哪里，灶台边还剩半捆干柴。",
		"options": [
			{"label": "生火过一夜", "hint": "恢复较多生命", "effects": [
				{"kind": EFFECT_HEALTH, "amount": 110},
			]},
			{"label": "搜一搜屋里的东西", "hint": "能拿到花钿与补给，但房梁不稳", "effects": [
				{"kind": EFFECT_COINS, "amount": 40},
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "梁木塌下来", "effects": [
					{"kind": EFFECT_HEALTH, "amount": -40},
				]},
			]},
			{"label": "修补屋檐留给后人", "hint": "补给 -1，获得 3 页记忆残页", "requires": {EFFECT_SUPPLIES: 1}, "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": -1},
				{"kind": EFFECT_PAGES, "amount": 3},
			]},
		],
	},
	"winter_frozen_spring": {
		"title": "冻住的泉",
		"risk": RISK_SAFE,
		"text": "泉眼结了厚冰，冰层下仍有活水涌动。凿开冰面要费些力气。",
		"options": [
			{"label": "凿开取水", "hint": "得到一滴冬霜", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "winter", "amount": 1},
			]},
			{"label": "绕开，省下力气", "hint": "换补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
			{"label": "融冰净手小憩", "hint": "全队恢复 8% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
			]},
		],
	},
	"winter_bell": {
		"title": "雪里的钟",
		"risk": RISK_UNKNOWN,
		"text": "半口古钟埋在深雪里，钟舌还挂着。敲一下，声音会在山谷间传得很远。",
		"options": [
			{"label": "敲响它", "hint": "会记下一些东西；也可能引来什么", "effects": [
				{"kind": EFFECT_PAGES, "amount": 3},
				{"kind": EFFECT_RISK, "chance": 0.25, "label": "回声引来了东西", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "W005"},
				]},
			]},
			{"label": "不敲", "hint": "什么也不会发生", "effects": []},
			{"label": "拓下钟壁铭文", "hint": "获得 25 花钿与 1 页残页", "effects": [
				{"kind": EFFECT_COINS, "amount": 25},
				{"kind": EFFECT_PAGES, "amount": 1},
			]},
		],
	},
	"winter_last_light": {
		"title": "最后一盏灯",
		"risk": RISK_SAFE,
		"text": "风雪驿路尽头的石灯里还剩一点油。天亮之前，它也许是这条路上唯一的光。",
		"options": [
			{"label": "添上自己的油", "hint": "换花钿与残页", "effects": [
				{"kind": EFFECT_COINS, "amount": 20},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "留着油，走自己的路", "hint": "换补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
			{"label": "借灯火暖手整备", "hint": "全队恢复 10% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.10},
			]},
		],
	},
	"winter_ice_bridge": {
		"title": "冰封断桥",
		"risk": RISK_DANGER,
		"text": "峡谷间的木桥早已折断，唯有两侧凝结的冰梁勉强相连，桥下冰缝中闪着旧遗物的微光。",
		"options": [
			{"label": "系绳探入冰缝取物", "hint": "补给 -1，获得 1 件随机藏品", "requires": {EFFECT_SUPPLIES: 1}, "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": -1},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
			{"label": "踏过薄冰搜寻商囊", "hint": "获得 50 花钿；薄冰碎裂会冻伤队伍", "effects": [
				{"kind": EFFECT_COINS, "amount": 50},
				{"kind": EFFECT_RISK, "chance": 0.35, "label": "冰面骤裂，寒水浸骨", "effects": [
					{"kind": EFFECT_HEALTH, "amount": -90},
				]},
			]},
			{"label": "沿崖壁稳妥绕行", "hint": "获得 1 份补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 1},
			]},
		],
	},
	"winter_watchtower": {
		"title": "极夜哨塔",
		"risk": RISK_UNKNOWN,
		"text": "荒废的石砌哨塔顶层架着结霜的铜望镜，塔下雪地里留着巡逻队的脚印。",
		"options": [
			{"label": "登塔校准铜望镜", "hint": "较大概率揭示本层隐藏地点并得 1 页残页", "effects": [
				{"kind": EFFECT_PAGES, "amount": 1},
				{"kind": EFFECT_REVEAL_HIDDEN, "chance": 0.65, "label": "望镜中映出雪谷深处的隐秘灯火"},
			]},
			{"label": "伏击塔下巡逻哨队", "hint": "进入战斗，赢得 55 花钿与 2 页残页", "effects": [
				{"kind": EFFECT_COINS, "amount": 55},
				{"kind": EFFECT_PAGES, "amount": 2},
				{"kind": EFFECT_BATTLE, "encounter": "W004"},
			]},
			{"label": "取走哨塔备用干粮", "hint": "获得 2 份补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
		],
	},
	"winter_abandoned_sled": {
		"title": "雪线弃橇",
		"risk": RISK_SAFE,
		"text": "一辆折断滑板的货橇半掩在雪坡旁，帆布下压着行商留下的路引与密封木匣。",
		"options": [
			{"label": "带上行商路引", "hint": "下一家商店 8 折并获得 20 花钿", "effects": [
				{"kind": EFFECT_COINS, "amount": 20},
				{"kind": EFFECT_SHOP_PRICE, "multiplier": 0.80, "note": "雪线路引让冬境行商格外敬重"},
			]},
			{"label": "撬开密封补给木匣", "hint": "获得 2 份补给与 1 件随机道具", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_ITEM},
			]},
			{"label": "收集橇檐凝结的霜晶", "hint": "获得 1 滴冬霜", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "winter", "amount": 1},
			]},
		],
	},
	"winter_starlit_shrine": {
		"title": "星雪冰龛",
		"risk": RISK_UNKNOWN,
		"text": "晴夜星光映在透明冰龛上，龛内封着一枚古旧护符与半截未燃尽的香烛。",
		"options": [
			{"label": "献出 40 花钿请出护符", "hint": "花钿 -40，获得 1 件随机藏品", "requires": {EFFECT_COINS: 40}, "effects": [
				{"kind": EFFECT_COINS, "amount": -40},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
			{"label": "续燃香烛祈求庇佑", "hint": "全队恢复 10% 最大生命并得 2 页残页", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.10},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "凿冰强取龛中供金", "hint": "获得 45 花钿；可能惊醒寒灯守卫", "effects": [
				{"kind": EFFECT_COINS, "amount": 45},
				{"kind": EFFECT_RISK, "chance": 0.30, "label": "冰龛寒光乍起，引来守卫", "effects": [
					{"kind": EFFECT_BATTLE, "encounter": "W006"},
				]},
			]},
		],
	},

	# --- 冬之境双保底特殊事件（由 SpringMapContent 独立 RNG 分层落位，不进随机池） ---
	"winter_glacier_sanctuary": {
		"title": "冰川避难所",
		"risk": RISK_HIGH,
		"text": "冰川裂隙深处藏着一座古代守望者的避难石厅，中央冰柱内封存着纯净的冬霜与遗珍。",
		"options": [
			{"label": "萃出冰心冬霜并休整", "hint": "获得 1 滴冬霜，全队恢复 10% 最大生命", "effects": [
				{"kind": EFFECT_DEW, "dew_kind": "winter", "amount": 1},
				{"kind": EFFECT_HEALTH, "fraction": 0.10},
			]},
			{"label": "击破冰柱迎战极夜守卫", "hint": "进入高危战斗，赢得 60 花钿与 1 件藏品", "effects": [
				{"kind": EFFECT_COINS, "amount": 60},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_BATTLE, "encounter": "W007"},
			]},
			{"label": "消耗 2 份补给融冰取宝", "hint": "补给 -2，安全获得 1 件藏品与 2 页残页", "requires": {EFFECT_SUPPLIES: 2}, "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": -2},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
		],
	},
	"winter_hearth_exchange": {
		"title": "寒炉易物",
		"risk": RISK_SAFE,
		"text": "避风岩洞里围坐着几位即将收摊的冬境匠人，炉火正旺，愿在终程前与旅人置换旧物。",
		"options": [
			{"label": "以 45 花钿购铸一件冬境藏品", "hint": "花钿 -45，获得 1 件随机藏品", "requires": {EFFECT_COINS: 45}, "effects": [
				{"kind": EFFECT_COINS, "amount": -45},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
			{"label": "交出一件已有藏品重铸", "hint": "消耗 1 件藏品，换取 2 件新藏品", "requires": {"collectible": 1}, "effects": [
				{"kind": EFFECT_COLLECTIBLE, "count": 2, "consume_one": true},
			]},
			{"label": "以 35 花钿换取冬霜与炉火休整", "hint": "花钿 -35，得 1 滴冬霜并恢复 8% 生命", "requires": {EFFECT_COINS: 35}, "effects": [
				{"kind": EFFECT_COINS, "amount": -35},
				{"kind": EFFECT_DEW, "dew_kind": "winter", "amount": 1},
				{"kind": EFFECT_HEALTH, "fraction": 0.08},
			]},
			{"label": "烤火片刻后辞行", "hint": "全队恢复 5% 最大生命", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.05},
			]},
		],
	},
}
