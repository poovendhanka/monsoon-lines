class_name TurnCommand
extends RefCounted
## One atomic step inside a farmer's interleaved secret turn plan.
## Moves and terraforming actions can be mixed freely within the round budget.

enum Kind {
	MOVE = 0,
	DIG = 1,
	RAISE = 2,
}

var kind: int = Kind.MOVE
var target_idx: int = -1


func _init(p_kind: int = Kind.MOVE, p_target_idx: int = -1) -> void:
	kind = p_kind
	target_idx = p_target_idx


static func move(p_target_idx: int) -> TurnCommand:
	return TurnCommand.new(Kind.MOVE, p_target_idx)


static func dig(p_target_idx: int) -> TurnCommand:
	return TurnCommand.new(Kind.DIG, p_target_idx)


static func raise(p_target_idx: int) -> TurnCommand:
	return TurnCommand.new(Kind.RAISE, p_target_idx)


static func create(r: int, c: int, grid_width: int, p_kind: int) -> TurnCommand:
	return TurnCommand.new(p_kind, r * grid_width + c)


func is_action() -> bool:
	return kind == Kind.DIG or kind == Kind.RAISE


func action_delta() -> int:
	if kind == Kind.DIG:
		return SimTypes.ActionKind.DIG
	if kind == Kind.RAISE:
		return SimTypes.ActionKind.RAISE
	return 0


func clone() -> TurnCommand:
	return TurnCommand.new(kind, target_idx)


func to_dict() -> Dictionary:
	return {
		"kind": kind,
		"target_idx": target_idx,
	}


static func from_dict(d: Dictionary) -> TurnCommand:
	var raw_k: Variant = d.get("kind", Kind.MOVE)
	var k: int = Kind.MOVE
	if raw_k is String:
		var ks: String = (raw_k as String).to_upper()
		if ks == "DIG":
			k = Kind.DIG
		elif ks == "RAISE":
			k = Kind.RAISE
		else:
			k = Kind.MOVE
	else:
		k = int(raw_k)
	return TurnCommand.new(k, int(d.get("target_idx", -1)))
