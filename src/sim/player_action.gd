class_name PlayerAction
extends RefCounted
## Single player terraforming action: DIG (-1) or RAISE (+1) on a soil tile.

var tile_idx: int = -1
var kind: int = SimTypes.ActionKind.DIG


func _init(p_tile_idx: int = -1, p_kind: int = SimTypes.ActionKind.DIG) -> void:
	tile_idx = p_tile_idx
	kind = p_kind


static func create(row: int, col: int, grid_width: int, p_kind: int) -> PlayerAction:
	return PlayerAction.new(row * grid_width + col, p_kind)


static func from_dict(d: Dictionary) -> PlayerAction:
	return PlayerAction.new(int(d.get("tile_idx", -1)), int(d.get("kind", SimTypes.ActionKind.DIG)))


func to_dict() -> Dictionary:
	return {
		"tile_idx": tile_idx,
		"kind": kind,
	}


func clone() -> PlayerAction:
	return PlayerAction.new(tile_idx, kind)
