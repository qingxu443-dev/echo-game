class_name ActorArtLayout
extends RefCounted

## Artwork facing metadata: the archer's rear view faces right, while Dest Lee's
## existing rear view faces left. The rest follow the original team convention.
static func source_faces_right(actor, rear: bool) -> bool:
	if actor.team == "player": return not (rear and actor.character_id == &"dest_lee")
	return rear and actor.archetype == "petal_archer"

## Rank changes presentation only; grid occupancy, reach and hit testing stay
## anchored to the actor's single cell. Wide quadrupeds keep their proportions.
static func standee_size(actor, texture_size: Vector2, breathe: float = 1.0) -> Vector2:
	var height := UiPalette.STANDEE_HEIGHT
	var width_limit := 160.0
	if actor.team == "enemy":
		if actor.tier >= 2:
			height = 148.0
			width_limit = 148.0
		elif actor.tier == 1:
			height = 114.0
			width_limit = 118.0
	var aspect := texture_size.x / maxf(1.0, texture_size.y)
	var result := Vector2(height * aspect * (2.0 - breathe), height * breathe)
	if actor.team == "enemy" and result.x > width_limit:
		result *= width_limit / result.x
	return result
