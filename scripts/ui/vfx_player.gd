class_name VfxPlayer
extends Node2D

## 精灵特效层：把 `VfxPack` 里的 PNG 切成逐帧 AtlasTexture，在格子中心播放一次
## 就释放。挂在 battle_view 下，位于所有自绘内容之上。
##
## 三条约束写在代码里而不是文档里：
##   1. 所有动画都按一次性播放，包括源包标成 loop 的特效（毒云、地火、激光）。
##      循环素材在这场战斗里是「持续两回合的地面效果」，播一遍即可，否则节点
##      永不释放，敌人一多就是内存泄漏。
##   2. 同一个特效落在同一个角色身上有 180ms 节流。多段技能（落英三段、无尽
##      芳华四段）在同一帧结算完毕，不节流就会四张图叠在同一个格子上。
##   3. 同屏上限 32 个，超出时踢掉最早的一个。藏品反应式伤害可以在一帧里打出
##      十几个实例，无上限会拖住低端设备。

const Palette = preload("res://scripts/ui/theme_palette.gd")

const MAX_LIVE: int = 32
const THROTTLE_MS: int = 180

var enabled: bool = true
## 测试用：关掉后同一特效可以在同一毫秒内重复播放，便于断言多段结算。
var throttle_enabled: bool = true

var played_total: int = 0
var dropped_total: int = 0
## 最近一次成功播放的精灵。测试与调试面板用它检查偏移、帧数，避免去翻子节点
## （`clear()` 只是 queue_free，被判死的节点在本帧结束前仍挂在树上）。
var last_sprite: AnimatedSprite2D

var _frames_cache: Dictionary = {}
var _live: Array[AnimatedSprite2D] = []
var _recent: Dictionary = {}


func _ready() -> void:
	z_index = 60
	z_as_relative = true


## 场上还在播的特效数量，供测试与调试面板读取。
func live_count() -> int:
	return _live.size()


## 立刻清空（新遭遇开始时调用），不等待动画结束。
func clear() -> void:
	for sprite in _live:
		if is_instance_valid(sprite):
			sprite.queue_free()
	_live.clear()
	_recent.clear()


func play(effect_id: String, world_pos: Vector2, opts: Dictionary = {}) -> AnimatedSprite2D:
	if not enabled:
		return null
	var frames: SpriteFrames = _frames_for(effect_id)
	if frames == null:
		return null
	var entry: Dictionary = VfxPack.entry(effect_id)
	var size: Vector2i = entry["size"]
	var pivot: Vector2i = entry["pivot"]
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.animation = &"play"
	sprite.centered = true
	# 像素素材必须最近邻，否则放大后糊成一团。
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = world_pos
	var factor: float = float(opts.get("scale", 1.0))
	sprite.scale = Vector2(factor, factor)
	# 把特效自己的 pivot 对齐到目标点，而不是把画布中心对齐——命中点、爆发
	# 中心都在 pivot 上，居中会让每一次打击都偏半格。
	sprite.offset = Vector2(
		float(size.x) * 0.5 - float(pivot.x),
		float(size.y) * 0.5 - float(pivot.y)
	)
	if bool(opts.get("flip_h", false)):
		sprite.flip_h = true
	if opts.has("modulate"):
		sprite.modulate = opts["modulate"]
	add_child(sprite)
	sprite.play(&"play")
	sprite.animation_finished.connect(_release.bind(sprite))
	_live.append(sprite)
	last_sprite = sprite
	played_total += 1
	while _live.size() > MAX_LIVE:
		var oldest: AnimatedSprite2D = _live.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
		dropped_total += 1
	return sprite


func play_at_cell(effect_id: String, cell: Vector2i, opts: Dictionary = {}) -> AnimatedSprite2D:
	return play(effect_id, Palette.cell_center(cell), opts)


## 战斗事件入口。返回是否真的播了东西，方便调用方决定要不要提示。
func on_battle_event(event_type: String, event: Dictionary, controller) -> bool:
	if not enabled or controller == null:
		return false
	match event_type:
		"damage_applied":
			return _on_damage(event, controller)
		"healing_applied":
			return _on_heal(event, controller)
		"mushroom_spore_spawned", "mushroom_max_health_eroded":
			var target = controller.get_actor(str(event.get("target_id", "")))
			if target == null: return false
			var action := "mushroom_summon" if event_type == "mushroom_spore_spawned" else "mushroom_spore_erosion"
			return _try_play(VfxBindings.effect_for_action(action), Palette.cell_center(target.cell), target, {})
		"summer_root_consumed_remains":
			return _play_on_actor(VfxBindings.effect_for_support("root_consume"), event, controller)
		"summer_reversed_molt_resolved":
			return _play_on_actor(VfxBindings.effect_for_support("reversed_molt"), event, controller)
		"enemy_action_resolved":
			return _on_enemy_action(event, controller)
		"skill_resolved":
			return _on_player_skill(event, controller)
	return false


func _on_damage(event: Dictionary, controller) -> bool:
	var target = controller.get_actor(str(event.get("target_id", "")))
	if target == null:
		return false
	var action_id: String = str(event.get("action_id", ""))
	if VfxBindings.is_silent(action_id):
		return false
	var center: Vector2 = Palette.cell_center(target.cell)
	var shown: bool = false

	# 护盾吸收是独立事件：即便伤害被完全吃掉，也要让玩家看见「挡下了」。
	if int(event.get("absorbed", 0)) > 0:
		shown = _try_play(VfxBindings.GUARD_EFFECT, center, target, {}) or shown

	var effect: String = VfxBindings.effect_for_action(action_id)
	if effect.is_empty():
		effect = VfxBindings.effect_for_damage_type(str(event.get("damage_type", "physical")))
	if not effect.is_empty():
		shown = _try_play(effect, center, target, {}) or shown

	if bool(event.get("critical", false)):
		shown = _try_play(VfxBindings.CRIT_EFFECT, center + Vector2(0.0, -14.0), target, {"scale": 1.15}) or shown

	if int(event.get("health", 1)) <= 0:
		shown = _try_play(VfxBindings.DEATH_EFFECT, center, target, {}) or shown
	return shown


func _on_heal(event: Dictionary, controller) -> bool:
	var target = controller.get_actor(str(event.get("target_id", "")))
	if target == null:
		return false
	return _try_play(VfxBindings.HEAL_EFFECT, Palette.cell_center(target.cell), target, {})


## 敌人非伤害招式（护盾、标记、锁定）：挂在施法者身上，而不是命中点。
func _on_enemy_action(event: Dictionary, controller) -> bool:
	var action_id: String = str(event.get("detail", ""))
	if action_id.is_empty():
		action_id = str(event.get("action_id", ""))
	var effect: String = VfxBindings.effect_for_support(action_id)
	if effect.is_empty():
		return false
	return _play_on_actor(effect, event, controller)


## 玩家技能里同样有一批不带伤害的（誓盾庇护）。它们的 action_id 藏在 detail
## 的 `skill=<id> ...` 里，是唯一没有结构化字段的入口。
func _on_player_skill(event: Dictionary, controller) -> bool:
	var action_id: String = _skill_id_from_detail(str(event.get("detail", "")))
	var effect: String = VfxBindings.effect_for_support(action_id)
	if effect.is_empty():
		return false
	return _play_on_actor(effect, event, controller)


func _play_on_actor(effect_id: String, event: Dictionary, controller) -> bool:
	var caster = controller.get_actor(str(event.get("actor_id", "")))
	if caster == null:
		return false
	return _try_play(effect_id, Palette.cell_center(caster.cell), caster, {})


static func _skill_id_from_detail(detail: String) -> String:
	var marker: int = detail.find("skill=")
	if marker < 0:
		return ""
	var rest: String = detail.substr(marker + 6)
	var space: int = rest.find(" ")
	return rest if space < 0 else rest.substr(0, space)


func _try_play(effect_id: String, center: Vector2, actor, opts: Dictionary) -> bool:
	if throttle_enabled and _is_throttled(effect_id, str(actor.actor_id)):
		return false
	return play(effect_id, center, opts) != null


func _is_throttled(effect_id: String, actor_id: String) -> bool:
	var key: String = effect_id + "|" + actor_id
	var now: int = Time.get_ticks_msec()
	var last: int = int(_recent.get(key, -1000000))
	if now - last < THROTTLE_MS:
		return true
	_recent[key] = now
	return false


func _frames_for(effect_id: String) -> SpriteFrames:
	if _frames_cache.has(effect_id):
		return _frames_cache[effect_id]
	var entry: Dictionary = VfxPack.entry(effect_id)
	if entry.is_empty():
		return null
	var sheet: Texture2D = load(String(entry["path"])) as Texture2D
	if sheet == null:
		return null
	var size: Vector2i = entry["size"]
	var count: int = int(entry["frames"])
	# 列数按表宽推导：单行特效的尾部空列会被导包器裁掉，硬编码 8 会让这些表
	# 的 frame 0 之后全部错位。
	var columns: int = VfxPack.columns_for_width(effect_id, int(sheet.get_width()))
	if columns <= 0:
		return null
	var frame_seconds: float = float(entry["frame_ms"]) / 1000.0
	var frames := SpriteFrames.new()
	frames.add_animation(&"play")
	frames.set_animation_loop(&"play", false)
	for index in range(count):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(
			size.x * (index % columns),
			size.y * (index / columns),
			size.x,
			size.y
		)
		frames.add_frame(&"play", atlas, frame_seconds)
	_frames_cache[effect_id] = frames
	return frames


func _release(sprite: AnimatedSprite2D) -> void:
	_live.erase(sprite)
	if is_instance_valid(sprite):
		sprite.queue_free()
