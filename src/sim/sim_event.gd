class_name SimEvent
extends RefCounted
## Structured simulation event emitted during round resolution for animation, audio, and logging.

var kind: int = SimTypes.EventKind.WATER_MOVE
var phase_step: int = 0
var from_idx: int = -1
var to_idx: int = -1
var amount: int = 0
var player: int = SimTypes.PlayerId.NONE
var before_val: int = 0
var after_val: int = 0


func _init(
	p_kind: int = SimTypes.EventKind.WATER_MOVE,
	p_phase_step: int = 0,
	p_from_idx: int = -1,
	p_to_idx: int = -1,
	p_amount: int = 0,
	p_player: int = SimTypes.PlayerId.NONE,
	p_before_val: int = 0,
	p_after_val: int = 0
) -> void:
	kind = p_kind
	phase_step = p_phase_step
	from_idx = p_from_idx
	to_idx = p_to_idx
	amount = p_amount
	player = p_player
	before_val = p_before_val
	after_val = p_after_val


func to_dict() -> Dictionary:
	return {
		"kind": kind,
		"kind_name": SimTypes.event_kind_name(kind),
		"phase_step": phase_step,
		"from_idx": from_idx,
		"to_idx": to_idx,
		"amount": amount,
		"player": player,
		"before_val": before_val,
		"after_val": after_val,
	}
