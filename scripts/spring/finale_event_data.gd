extends RefCounted

## 第五区域「终焉之境」事件纯数据表：2 条常规事件 + 2 条保底整备事件（四时共鸣台、残响熔炉）。

const RISK_SAFE: String = "安全"
const RISK_UNKNOWN: String = "未知"
const RISK_DANGER: String = "危险"
const RISK_HIGH: String = "高风险"

const EFFECT_COINS: String = "coins"
const EFFECT_SUPPLIES: String = "supplies"
const EFFECT_PAGES: String = "pages"
const EFFECT_HEALTH: String = "health"
const EFFECT_SHOP_PRICE: String = "shop_price"
const EFFECT_COLLECTIBLE: String = "collectible"
const EFFECT_BATTLE: String = "battle"
const EFFECT_REVEAL_HIDDEN: String = "reveal_hidden"
const EFFECT_RISK: String = "risk"

const EVENTS := {
	"finale_stilled_clock": {
		"title": "停滞之钟",
		"risk": RISK_UNKNOWN,
		"text": "庭院中央伫立着一座指针停在春末午后的石钟，钟盘缝隙里流淌着金色的旧日微光。",
		"options": [
			{"label": "轻抚停摆的钟针", "hint": "全队恢复 15% 最大生命并得 2 页残页", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.15},
				{"kind": EFFECT_PAGES, "amount": 2},
			]},
			{"label": "拨动钟摆唤醒守卫", "hint": "进入战斗，赢得 1 件藏品与 50 花钿", "effects": [
				{"kind": EFFECT_COINS, "amount": 50},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_BATTLE, "encounter": "F003"},
			]},
			{"label": "在钟影下整备行囊", "hint": "获得 2 份补给并有概率揭示隐藏地点", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 2},
				{"kind": EFFECT_REVEAL_HIDDEN, "chance": 0.70, "label": "钟影偏转，映出回廊暗门"},
			]},
		],
	},
	"finale_sakura_keepsake": {
		"title": "樱的旧信匣",
		"risk": RISK_SAFE,
		"text": "永春庭前的石阶上放着一只熟悉的漆木信匣，四季途中收集的记忆残页与匣内字迹彼此呼应。",
		"options": [
			{"label": "打开信匣拼合记忆", "hint": "获得 3 页记忆残页并恢复 12% 最大生命", "effects": [
				{"kind": EFFECT_PAGES, "amount": 3},
				{"kind": EFFECT_HEALTH, "fraction": 0.12},
			]},
			{"label": "收好信匣留给归途之后", "hint": "获得 45 花钿且下一家商店 8 折", "effects": [
				{"kind": EFFECT_COINS, "amount": 45},
				{"kind": EFFECT_SHOP_PRICE, "multiplier": 0.80, "note": "旧日信物令终焉行商肃然礼让"},
			]},
			{"label": "取用匣底封存的应急物资", "hint": "获得 3 份补给", "effects": [
				{"kind": EFFECT_SUPPLIES, "amount": 3},
			]},
		],
	},
	"finale_season_altar": {
		"title": "四时共鸣台",
		"risk": RISK_SAFE,
		"text": "四座石盏围绕庭心祭台依次排开，你携来的春露、夏辉、秋实与冬霜在盏中同时泛起清光。",
		"options": [
			{"label": "倾注四露共鸣余韵", "hint": "获得 1 件终焉藏品并恢复全队 15% 生命（不消耗已持花露）", "effects": [
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
				{"kind": EFFECT_HEALTH, "fraction": 0.15},
			]},
			{"label": "引四时清光淬炼体魄", "hint": "全队恢复 25% 最大生命并得 40 花钿", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.25},
				{"kind": EFFECT_COINS, "amount": 40},
			]},
			{"label": "收敛余辉化作决战军资", "hint": "获得 65 花钿与 2 份补给", "effects": [
				{"kind": EFFECT_COINS, "amount": 65},
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
		],
	},
	"finale_echo_forge": {
		"title": "残响熔炉",
		"risk": RISK_SAFE,
		"text": "通往时停之核的最后回廊旁，一座无名工匠遗下的银白熔炉仍在静静燃烧。",
		"options": [
			{"label": "投入 50 花钿铸造终焉遗珍", "hint": "花钿 -50，获得 1 件随机藏品", "requires": {EFFECT_COINS: 50}, "effects": [
				{"kind": EFFECT_COINS, "amount": -50},
				{"kind": EFFECT_COLLECTIBLE, "count": 1},
			]},
			{"label": "献出一件旧藏品重铸升华", "hint": "消耗 1 件藏品，换取 2 件新藏品", "requires": {"collectible": 1}, "effects": [
				{"kind": EFFECT_COLLECTIBLE, "count": 2, "consume_one": true},
			]},
			{"label": "借炉温作决战前整备", "hint": "全队恢复 18% 最大生命并获得 2 份补给", "effects": [
				{"kind": EFFECT_HEALTH, "fraction": 0.18},
				{"kind": EFFECT_SUPPLIES, "amount": 2},
			]},
		],
	},
}
