extends RefCounted

## 四时花露的规则：四种共享一个总上限，满了整笔拒绝（§5.4 不允许无声丢弃），
## 集齐四味是进终章的门槛（2026-11-29 定）。
##
## 单独成文件是因为 `spring_run.gd` 已经贴着 600 行上限，而这一组方法和
## 花钿、补给那些单值资源不同——它要跨四个计数器求和，本来就该独立。


static func total(run) -> int:
	var sum: int = 0
	for key in run.dew:
		sum += int(run.dew[key])
	return sum


## 单一味道封顶 1：四时花露是"走完四季"的凭证，不是可以囤的货币。没有这条，
## 玩家能把四个格子全塞成春露，然后在夏之境再也取不到夏辉——终章永久锁死，
## 而且没有任何丢弃手段。
const PER_KIND_CAP: int = 1


## §5.4: when the storage is full the player must be told, never silently
## dropped. Returning false is that signal.
static func add(run, kind: String, amount: int) -> bool:
	if amount <= 0 or not run.dew.has(kind):
		return false
	if int(run.dew[kind]) + amount > PER_KIND_CAP:
		return false
	if total(run) + amount > run.effective_dew_cap():
		return false
	run.dew[kind] = int(run.dew[kind]) + amount
	return true


## 集齐四时花露——进终章的门槛。每种至少一滴，不要求具体数量。
static func has_all_four(run) -> bool:
	for kind in run.dew:
		if int(run.dew[kind]) <= 0:
			return false
	return true


## 还缺哪几味，界面用来告诉玩家差什么。
static func missing_kinds(run) -> Array[String]:
	var missing: Array[String] = []
	for kind in run.dew:
		if int(run.dew[kind]) <= 0:
			missing.append(str(kind))
	return missing


## Add the dew and resolve the four-season thread on the first acquisition of each kind.
## The one-shot key is stored on the run, so loading a save cannot replay the heal.
static func add_with_collectible_effect(run, kind: String, amount: int) -> bool:
	var had_kind: bool = int(run.dew.get(kind, 0)) > 0
	if not add(run, kind, amount):
		return false
	if not had_kind and run.has_collectible(&"col_four_season_thread"):
		var key: String = "four_season_thread_%s" % kind
		if not bool(run.collectible_state.get(key, false)):
			run.collectible_state[key] = true
			SpringVitality.heal_team_fraction_capped(run, 0.04, 90)
	return true


## 四时花露被动祈福：携带对应季节花露进入战斗时，按季节赋予全队轻量基础属性加成。
static func battle_bonuses(dew: Dictionary) -> Dictionary:
	var bonuses := {"hp_pct": 0.0, "atk_pct": 0.0, "def_pct": 0.0, "mres_pct": 0.0}
	if int(dew.get("spring", 0)) > 0:
		bonuses["hp_pct"] = 0.05
	if int(dew.get("summer", 0)) > 0:
		bonuses["atk_pct"] = 0.05
	if int(dew.get("autumn", 0)) > 0:
		bonuses["def_pct"] = 0.08
	if int(dew.get("winter", 0)) > 0:
		bonuses["mres_pct"] = 0.10
	return bonuses


static func blessing_summary(run) -> String:
	if run == null:
		return ""
	var parts: Array[String] = []
	if int(run.dew.get("spring", 0)) > 0: parts.append("春露(生命+5%)")
	if int(run.dew.get("summer", 0)) > 0: parts.append("夏辉(攻击+5%)")
	if int(run.dew.get("autumn", 0)) > 0: parts.append("秋实(防御+8%)")
	if int(run.dew.get("winter", 0)) > 0: parts.append("冬霜(魔抗+10%)")
	return " · ".join(PackedStringArray(parts))
