class_name SpringRarityStyle
extends RefCounted

## 稀有度的统一外观（藏品 §6.2 的四档）。
##
## 稀有度原本只是列表里的一行灰字，四档长得一模一样——玩家要读完"史诗"两个字
## 才知道它比"普通"值钱。这里把它变成一眼能认的信号：颜色 + 短标签 + 卡片描边，
## 三处界面（图鉴列表、图鉴详情、精英三选一）共用同一张表。
##
## 为什么单独一个模块：颜色散在三个 view 里各写一遍，改一档就要改三处，而且
## 很容易只改两处。集中在这里以后，加一档只需动 `ORDER` 和 `COLORS`。

const P = preload("res://scripts/ui/theme_palette.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")

## 由低到高。顺序本身就是信息：列表按它排序时高档在上。
const ORDER: Array[String] = [
	CollectibleCatalogScript.RARITY_COMMON,
	CollectibleCatalogScript.RARITY_RARE,
	CollectibleCatalogScript.RARITY_EPIC,
	CollectibleCatalogScript.RARITY_LEGENDARY,
]

## 四档必须互相可辨。普通刻意压低到接近背景，让高档自己跳出来。
const COLORS := {
	"普通": Color("#b9b2a8"),
	"稀有": Color("#7fc9d8"),
	"史诗": Color("#c8a0d8"),
	"传说": Color("#e8c46a"),
}


static func is_known(rarity: String) -> bool:
	return COLORS.has(rarity)


## 未知稀有度（例如遗物在图鉴里挂的"遗物"分类）落到中性色，而不是撞成某一档。
static func color_of(rarity: String) -> Color:
	return COLORS.get(rarity, P.TEXT_MUTED)


static func rank_of(rarity: String) -> int:
	var index: int = ORDER.find(rarity)
	return index if index >= 0 else -1


## 一档以上的稀有度才有资格在卡片上加描边。普通不加，免得每张卡都在喊。
static func is_above_common(rarity: String) -> bool:
	return rank_of(rarity) > 0


## 列表行左侧的小色点。没有稀有度的条目（遗物）不画点，只靠文字区分。
static func draw_dot(view, center: Vector2, rarity: String, radius: float = 3.5) -> void:
	if not is_known(rarity):
		return
	view.draw_circle(center, radius, color_of(rarity))


## 卡片/面板的稀有度描边。普通返回 null 让调用方跳过绘制。
static func border_of(rarity: String) -> Variant:
	if not is_above_common(rarity):
		return null
	return color_of(rarity)
