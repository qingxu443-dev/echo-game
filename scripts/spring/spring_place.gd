class_name SpringPlace
extends RefCounted

## One node on the 春之境 map (分层图重设计 2026-11-29 §1.3).
##
## A place carries only what the map itself needs: where it sits on the graph and
## what kind of thing it is. Which battle, which event or which shop stock it
## holds is a `payload` assigned by `spring_map_content.gd` from the run seed, so
## the same seed always puts the same thing on the same node - that is what lets
## the save record a seed instead of a board.
##
## The only coordinate is the graph position: `layer` is the column, `slot` the
## row inside it. The 5x5 grid's `cell` was retired along with the templates.

enum Kind { BATTLE, ELITE, BOSS, EVENT, SHOP, HIDDEN, REST }

var id: StringName
var kind: Kind
## Generated-graph position. `layer` is the column (0..LAYER_COUNT-1), `slot` the
## row inside it. Both stay -1 until `create_in_layer` sets them.
var layer: int = -1
var slot: int = -1
var title_zh: String
## For BATTLE / ELITE: the encounter id (B001, E-B001). For EVENT: the event id.
## Empty until `spring_map_content.gd` fills the map.
var payload: StringName
## §9.4: one-shot places stay on the map with a finished marker; shops may be
## entered again with their stock and purchase records intact.
var one_shot: bool = true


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
