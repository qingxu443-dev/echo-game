extends RefCounted

## 记忆残页：基础上限 + 藏品加成（归乡铃 +2、拾花篮 +1），进包与读档都夹在
## 上限之内。原先残页不设上限（设计 §5.1），两件容量藏品从"四时花露容量"
## 改挂到这里之后才需要一条天花板。
##
## 单独成文件是因为 `spring_run.gd` 贴着 600 行上限，这一组又只有三个函数。


static func effective_cap(run) -> int:
	return run.PAGE_BASE_CAP + run.stat_bonus("page_cap")


static func add(run, amount: int) -> void:
	run.memory_pages = clampi(run.memory_pages + amount, 0, effective_cap(run))


static func spend(run, amount: int) -> bool:
	if amount < 0 or run.memory_pages < amount:
		return false
	run.memory_pages -= amount
	return true
