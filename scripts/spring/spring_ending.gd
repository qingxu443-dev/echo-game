class_name SpringEnding
extends RefCounted

## 春之境的收束文案（设计汇总 2026-11-26 §2 / §3）。
##
## 设计明确要求「暂不锁定结局」：曾讨论的三个方向——让时间重新流动、留下
## 守护、迎来新的春天——都还没有被选定，玩家陪伴樱而不是替她决定。因此这里
## 呈现的是**留白的收束**：承认这一程走到终点，把选择留在樱自己手里。
##
## 文案与表现分离：本脚本只持有可测试的数据，spring_map_view 仅负责绘制。
## 本脚本不创建场景。SpringOutro 负责版本收尾过场；候选结局与区域解锁规则不变。

const MemoryThreadScript = preload("res://scripts/spring/spring_memory_thread.gd")

## finish_reason → 收束文案。三种结束各有不同语气：平定是成就、失守是失败、
## 主动收起脚步是平静。体力系统在分层图重设计里已经取消，所以没有"耗尽"这一档——
## 留一条永不触发的分支只会让人以为还有别的结束方式。
const ENDINGS := {
	"cleared": {
		"title": "未尽之春 · 归乡",
		"lines": [
			"故园的信，终于送到了它该去的地方。",
			"旧日的回声在花下散去，你陪她走到花落之前。",
			"春天还停在这里，樱花没有谢。",
			"樱望着三条都没有走过的路，还没有决定要不要让时间重新开始。",
			"这一趟先陪她站到这里。剩下的选择，留给她自己。",
		],
		"footer": "四季未走完 · 终章尚未开启",
	},
	"defeat": {
		"title": "本局结束 · 失守",
		"lines": [
			"失守的节点留在了地图上，来路被落花掩住。",
			"这一趟走不下去了，但春天还会再来。",
		],
		"footer": "四季未竟 · 终章尚未开启",
	},
	"ended_by_player": {
		"title": "本局结束 · 主动结束",
		"lines": [
			"你收起脚步，把这一程留在了春天里。",
		],
		"footer": "四季未竟 · 终章尚未开启",
	},
	# 集齐四时花露、走到冬季尽头的收束。门开了，但门后还没有被写下来——和其余
	# 几档一样"不锁定结局"，只是这一档承认四季真的走完了。
	"summer_cleared": {
		"title": "未尽之春 · 夏境暂歇",
		"lines": [
			"你走过春日，也走到了盛夏的尽头。",
			"最后一场战斗已经落幕，沿途的收获都留在了这一程。",
			"秋之境尚未开放，这次旅程便在夏日的余晖中暂时结束。",
		],
		"footer": "春之境与夏之境已完成 · 秋之境尚未开放",
	},
	"autumn_cleared": {
		"title": "未尽之春 · 秋境暂歇",
		"lines": [
			"你走过春日与盛夏，也走到了深秋的尽头。",
			"霜落之前的最后一战已经落幕，沿途的收获都留在了这一程。",
			"冬之境尚未开放，这次旅程便在秋日的余晖中暂时结束。",
		],
		"footer": "春、夏、秋之境已完成 · 冬之境尚未开放",
	},
	"finale": {
		"title": "四时之尽 · 终章",
		"lines": [
			"四味露都收齐了，冬季尽头的那道门自己开了。",
			"你走过四季，把每一季最后的一点都带在了身上。",
			"门后是什么，还没有人写下来。",
		],
		"footer": "四季走完 · 终章在此收束",
	},
}

const DEFAULT_REASON: String = "ended_by_player"


static func has_ending(reason: String) -> bool:
	return ENDINGS.has(reason)


## 未知 finish_reason 一律回落到通用文案，不让面板空白。
##
## `event_log` 可选：平定一局时，若玩家拼到过归乡记忆碎片（§10.4 记忆拼合），
## 追加一句留白回顾，让串起来的事件在收束处呼应。没有碎片就不加——「没遇到
## 后续事件不应受惩罚」；这句也不解锁任何内容、不指向任何候选结局。
static func ending_for(reason: String, event_log: Dictionary = {}) -> Dictionary:
	var key: String = reason if ENDINGS.has(reason) else DEFAULT_REASON
	var ending: Dictionary = ENDINGS[key].duplicate(true)
	if reason == "cleared":
		var echo: String = MemoryThreadScript.reflection_for(event_log)
		if not echo.is_empty():
			ending["lines"].append(echo)
	return ending


## 三个候选结局方向都没有被选定——这是「暂不锁定结局」最直接的可测断言。
static func leaves_choice_open(reason: String) -> bool:
	var ending: Dictionary = ending_for(reason)
	var joined: String = " ".join(PackedStringArray(ending.get("lines", [])))
	return joined.contains("还没有决定") or joined.contains("留给她自己")
