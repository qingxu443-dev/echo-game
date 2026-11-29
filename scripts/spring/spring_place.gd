class_name SpringPlace
extends RefCounted

## One point on the 春之境 map (设计汇总 2026-11-26 §9, 分层图重设计 2026-11-29 §1.3).
##
## A place carries only what the map itself needs: where it sits and what kind
## of thing it is. Which battle, which event or which shop stock it holds is
## resolved by the run, because the same template must put the same things in the
## same cells on every run (「Boss坐标在对应模板中固定，不是每局开局随机」), while the
## identity of the random event is drawn per run.
##
## Two coordinate systems live here while the grid is being replaced by the
## layered graph: `cell` is the old 5x5 template position, `layer`/`slot` are the
## generated graph position. The 2026-11-29 redesign retires `cell`; until the
## map view switches over (P3), both are populated so neither side has to guess.

enum Kind { BATTLE, ELITE, BOSS, EVENT, SHOP, HIDDEN, REST }

var id: StringName
var kind: Kind
var cell: Vector2i
## Generated-graph position. `layer` is the column (0..LAYER_COUNT-1), `slot` the
## row inside it. Both stay -1 on template places, which have no layer.
var layer: int = -1
var slot: int = -1
var title_zh: String
## For BATTLE / ELITE: the encounter id (B001, E-B001). For EVENT: the event id.
## For the random-event slot this stays empty until the run draws one.
var payload: StringName
## §9.4: one-shot places stay on the map with a finished marker; shops may be
## entered again with their stock and purchase records intact.
var one_shot: bool = true


static func create(p_id: StringName, p_kind: Kind, p_cell: Vector2i, p_title: String, p_payload: StringName = &"", p_one_shot: bool = true) -> SpringPlace:
	var place := SpringPlace.new()
	place.id = p_id
	place.kind = p_kind
	place.cell = p_cell
	place.title_zh = p_title
	place.payload = p_payload
	place.one_shot = p_one_shot
	return place


## Builds a node of the generated layered graph (重设计 §2). Shops are the only
## repeatable kind, so `one_shot` is derived instead of passed.
static func create_in_layer(p_id: StringName, p_kind: Kind, p_layer: int, p_slot: int, p_title: String = "", p_payload: StringName = &"") -> SpringPlace:
	var place := SpringPlace.new()
	place.id = p_id
	place.kind = p_kind
	place.layer = p_layer
	place.slot = p_slot
	place.title_zh = p_title if not p_title.is_empty() else place.kind_label_zh()
	place.payload = p_payload
	place.one_shot = p_kind != Kind.SHOP
	return place


func kind_label_zh() -> String:
	match kind:
		Kind.BATTLE:
			return "战斗"
		Kind.ELITE:
			return "精英"
		Kind.BOSS:
			return "首领"
		Kind.EVENT:
			return "事件"
		Kind.SHOP:
			return "商店"
		Kind.HIDDEN:
			return "隐秘"
		Kind.REST:
			return "休整"
	return "未知"


## Single glyph used by the map grid. Kept here rather than in the view so the
## tests can assert what the player will see without loading a scene.
func glyph() -> String:
	match kind:
		Kind.BATTLE:
			return "战"
		Kind.ELITE:
			return "精"
		Kind.BOSS:
			return "王"
		Kind.EVENT:
			return "事"
		Kind.SHOP:
			return "商"
		Kind.HIDDEN:
			return "隐"
		Kind.REST:
			return "整"
	return "?"


func is_combat() -> bool:
	return kind == Kind.BATTLE or kind == Kind.ELITE or kind == Kind.BOSS
