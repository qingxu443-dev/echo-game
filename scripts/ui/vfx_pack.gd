class_name VfxPack
extends RefCounted

## PVFX Foundry 1.3 的接入子集：40 个特效，覆盖全部已实装角色与敌人的招式。
##
## 只收 `lit/grid` 一种排版。行优先、每格是特效自己声明的画布，因此切帧只需
## `size` 与 `frames`，不需要解析 manifest。`pivot` 是特效内部的判定锚点
## （命中点、爆发中心），播放时用它对齐格子，而不是简单居中。
##
## 列数不是恒定的 8：导包器会给单行特效裁掉尾部空列（`melee/dagger-slash`
## 有 7 帧，表宽就是 7 列）。所以切帧按「表宽 ÷ 格宽」推导列数，`COLUMNS`
## 只是上限与文档，不是假设。
##
## 这里的数字与 `assets/vfx/` 下的 PNG 一一对应，测试会按推导出的行列核对
## 每张表，并逐格检查 region 不越界。

const COLUMNS: int = 8
const EFFECTS: Dictionary = {
	"impacts/hit-spark": {"path": "res://assets/vfx/impacts/hit-spark.png", "size": Vector2i(64, 64), "pivot": Vector2i(32, 32), "frames": 8, "frame_ms": 80},
	"impacts/magic-hit": {"path": "res://assets/vfx/impacts/magic-hit.png", "size": Vector2i(48, 48), "pivot": Vector2i(24, 24), "frames": 14, "frame_ms": 60},
	"impacts/crit-hit": {"path": "res://assets/vfx/impacts/crit-hit.png", "size": Vector2i(96, 80), "pivot": Vector2i(48, 40), "frames": 11, "frame_ms": 70},
	"impacts/death-poof": {"path": "res://assets/vfx/impacts/death-poof.png", "size": Vector2i(48, 48), "pivot": Vector2i(24, 28), "frames": 13, "frame_ms": 70},
	"impacts/block-guard": {"path": "res://assets/vfx/impacts/block-guard.png", "size": Vector2i(48, 60), "pivot": Vector2i(22, 26), "frames": 10, "frame_ms": 60},
	"impacts/shockwave-ring": {"path": "res://assets/vfx/impacts/shockwave-ring.png", "size": Vector2i(120, 52), "pivot": Vector2i(60, 30), "frames": 16, "frame_ms": 70},
	"holy/holy-heal": {"path": "res://assets/vfx/holy/holy-heal.png", "size": Vector2i(64, 96), "pivot": Vector2i(32, 86), "frames": 21, "frame_ms": 80},
	"holy/shield-bubble": {"path": "res://assets/vfx/holy/shield-bubble.png", "size": Vector2i(72, 88), "pivot": Vector2i(36, 84), "frames": 16, "frame_ms": 75},
	"holy/halo-crown": {"path": "res://assets/vfx/holy/halo-crown.png", "size": Vector2i(44, 50), "pivot": Vector2i(22, 16), "frames": 24, "frame_ms": 80},
	"melee/quickdraw-slash": {"path": "res://assets/vfx/melee/quickdraw-slash.png", "size": Vector2i(104, 64), "pivot": Vector2i(52, 32), "frames": 11, "frame_ms": 70},
	"wind/petal-gust": {"path": "res://assets/vfx/wind/petal-gust.png", "size": Vector2i(96, 64), "pivot": Vector2i(48, 32), "frames": 15, "frame_ms": 70},
	"melee/spin-slash": {"path": "res://assets/vfx/melee/spin-slash.png", "size": Vector2i(120, 72), "pivot": Vector2i(60, 34), "frames": 14, "frame_ms": 60},
	"melee/greatsword-sweep": {"path": "res://assets/vfx/melee/greatsword-sweep.png", "size": Vector2i(104, 64), "pivot": Vector2i(52, 34), "frames": 15, "frame_ms": 70},
	"fire/fireball-impact": {"path": "res://assets/vfx/fire/fireball-impact.png", "size": Vector2i(96, 64), "pivot": Vector2i(72, 38), "frames": 15, "frame_ms": 70},
	"fire/ground-flames": {"path": "res://assets/vfx/fire/ground-flames.png", "size": Vector2i(64, 40), "pivot": Vector2i(32, 33), "frames": 16, "frame_ms": 75},
	"explosions/big-explosion": {"path": "res://assets/vfx/explosions/big-explosion.png", "size": Vector2i(128, 128), "pivot": Vector2i(64, 113), "frames": 18, "frame_ms": 70},
	"fire/meteor-strike": {"path": "res://assets/vfx/fire/meteor-strike.png", "size": Vector2i(96, 96), "pivot": Vector2i(47, 82), "frames": 26, "frame_ms": 60},
	"melee/sword-combo": {"path": "res://assets/vfx/melee/sword-combo.png", "size": Vector2i(104, 64), "pivot": Vector2i(52, 30), "frames": 14, "frame_ms": 70},
	"holy/holy-smite": {"path": "res://assets/vfx/holy/holy-smite.png", "size": Vector2i(80, 120), "pivot": Vector2i(40, 108), "frames": 14, "frame_ms": 80},
	"holy/holy-nova": {"path": "res://assets/vfx/holy/holy-nova.png", "size": Vector2i(128, 108), "pivot": Vector2i(64, 48), "frames": 25, "frame_ms": 70},
	"melee/dagger-slash": {"path": "res://assets/vfx/melee/dagger-slash.png", "size": Vector2i(48, 40), "pivot": Vector2i(22, 20), "frames": 7, "frame_ms": 60},
	"melee/axe-smear": {"path": "res://assets/vfx/melee/axe-smear.png", "size": Vector2i(128, 104), "pivot": Vector2i(66, 50), "frames": 9, "frame_ms": 80},
	"projectiles/arrow-impact": {"path": "res://assets/vfx/projectiles/arrow-impact.png", "size": Vector2i(64, 32), "pivot": Vector2i(50, 17), "frames": 17, "frame_ms": 60},
	"projectiles/arcane-bolt-impact": {"path": "res://assets/vfx/projectiles/arcane-bolt-impact.png", "size": Vector2i(66, 64), "pivot": Vector2i(40, 32), "frames": 15, "frame_ms": 60},
	"nature/earth-spike": {"path": "res://assets/vfx/nature/earth-spike.png", "size": Vector2i(128, 64), "pivot": Vector2i(62, 54), "frames": 22, "frame_ms": 70},
	"lightning/lightning-strike": {"path": "res://assets/vfx/lightning/lightning-strike.png", "size": Vector2i(96, 128), "pivot": Vector2i(38, 118), "frames": 18, "frame_ms": 80},
	"shadow/shadow-step": {"path": "res://assets/vfx/shadow/shadow-step.png", "size": Vector2i(96, 60), "pivot": Vector2i(48, 50), "frames": 22, "frame_ms": 70},
	"nature/vine-snare": {"path": "res://assets/vfx/nature/vine-snare.png", "size": Vector2i(56, 56), "pivot": Vector2i(28, 46), "frames": 19, "frame_ms": 70},
	"nature/sprout-burst": {"path": "res://assets/vfx/nature/sprout-burst.png", "size": Vector2i(64, 56), "pivot": Vector2i(32, 48), "frames": 30, "frame_ms": 70},
	"nature/poison-cloud": {"path": "res://assets/vfx/nature/poison-cloud.png", "size": Vector2i(64, 48), "pivot": Vector2i(32, 45), "frames": 24, "frame_ms": 80},
	"shadow/void-implosion": {"path": "res://assets/vfx/shadow/void-implosion.png", "size": Vector2i(96, 96), "pivot": Vector2i(48, 48), "frames": 21, "frame_ms": 70},
	"shadow/curse": {"path": "res://assets/vfx/shadow/curse.png", "size": Vector2i(96, 112), "pivot": Vector2i(48, 66), "frames": 28, "frame_ms": 80},
	"nature/bloom-heal": {"path": "res://assets/vfx/nature/bloom-heal.png", "size": Vector2i(56, 64), "pivot": Vector2i(28, 55), "frames": 22, "frame_ms": 70},
	"holy/barrier-block": {"path": "res://assets/vfx/holy/barrier-block.png", "size": Vector2i(40, 56), "pivot": Vector2i(0, 0), "frames": 16, "frame_ms": 55},
	"telegraphs/laser-sightline": {"path": "res://assets/vfx/telegraphs/laser-sightline.png", "size": Vector2i(128, 32), "pivot": Vector2i(14, 16), "frames": 12, "frame_ms": 60},
	"telegraphs/lock-on-reticle": {"path": "res://assets/vfx/telegraphs/lock-on-reticle.png", "size": Vector2i(48, 48), "pivot": Vector2i(24, 24), "frames": 12, "frame_ms": 60},
	"movement/air-dash-burst": {"path": "res://assets/vfx/movement/air-dash-burst.png", "size": Vector2i(76, 56), "pivot": Vector2i(20, 28), "frames": 9, "frame_ms": 60},
	"smoke/smoke-bomb": {"path": "res://assets/vfx/smoke/smoke-bomb.png", "size": Vector2i(64, 56), "pivot": Vector2i(32, 50), "frames": 21, "frame_ms": 70},
	"nature/thorn-wall": {"path": "res://assets/vfx/nature/thorn-wall.png", "size": Vector2i(128, 70), "pivot": Vector2i(64, 60), "frames": 27, "frame_ms": 70},
	"explosions/fire-nova": {"path": "res://assets/vfx/explosions/fire-nova.png", "size": Vector2i(96, 64), "pivot": Vector2i(48, 44), "frames": 19, "frame_ms": 60},
}


static func has(effect_id: String) -> bool:
	return EFFECTS.has(effect_id)


static func entry(effect_id: String) -> Dictionary:
	return EFFECTS.get(effect_id, {})


static func ids() -> Array:
	return EFFECTS.keys()


## 表宽除以格宽就是这张表真实的列数。单行特效会被导包器裁到实际帧数，
## 不能按 `COLUMNS` 硬算。
static func columns_for_width(effect_id: String, texture_width: int) -> int:
	var e: Dictionary = EFFECTS.get(effect_id, {})
	if e.is_empty():
		return 0
	var size: Vector2i = e["size"]
	if size.x <= 0:
		return 0
	return maxi(1, texture_width / size.x)


## 按给定列数，一张表应有的像素尺寸。
static func sheet_size(effect_id: String, columns: int = COLUMNS) -> Vector2i:
	var e: Dictionary = EFFECTS.get(effect_id, {})
	if e.is_empty() or columns <= 0:
		return Vector2i.ZERO
	var size: Vector2i = e["size"]
	var rows: int = int(ceil(float(e["frames"]) / float(columns)))
	return Vector2i(size.x * columns, size.y * rows)


## 帧数不足一行时，其余格子是空白，不能当成动画帧。
static func frame_count(effect_id: String) -> int:
	var e: Dictionary = EFFECTS.get(effect_id, {})
	return int(e.get("frames", 0))
