class_name RainRound
extends RefCounted
## Ordered list of rain drop packets scheduled for a single round.

## Each element is a Dictionary: {"tile_idx": int, "amount": int}
var drops: Array[Dictionary] = []


func _init(p_drops: Array[Dictionary] = []) -> void:
	for entry: Dictionary in p_drops:
		drops.append({
			"tile_idx": int(entry.get("tile_idx", -1)),
			"amount": int(entry.get("amount", 0)),
		})


func add_drop(tile_idx: int, amount: int) -> void:
	if amount <= 0:
		return
	for entry: Dictionary in drops:
		if int(entry["tile_idx"]) == tile_idx:
			entry["amount"] = int(entry["amount"]) + amount
			return
	drops.append({"tile_idx": tile_idx, "amount": amount})


func get_drop_at(tile_idx: int) -> int:
	var total: int = 0
	for entry: Dictionary in drops:
		if int(entry["tile_idx"]) == tile_idx:
			total += int(entry["amount"])
	return total


func total_water() -> int:
	var total: int = 0
	for entry: Dictionary in drops:
		total += int(entry["amount"])
	return total


func clone() -> RainRound:
	var copy := RainRound.new()
	for entry: Dictionary in drops:
		copy.drops.append({
			"tile_idx": int(entry["tile_idx"]),
			"amount": int(entry["amount"]),
		})
	return copy


func to_dict() -> Dictionary:
	var arr: Array[Dictionary] = []
	for entry: Dictionary in drops:
		arr.append({
			"tile_idx": int(entry["tile_idx"]),
			"amount": int(entry["amount"]),
		})
	return {"drops": arr}


static func from_dict(d: Dictionary) -> RainRound:
	var rr := RainRound.new()
	var raw_drops: Variant = d.get("drops", [])
	if raw_drops is Array:
		for item: Variant in raw_drops:
			if item is Dictionary:
				var entry: Dictionary = item
				rr.drops.append({
					"tile_idx": int(entry.get("tile_idx", -1)),
					"amount": int(entry.get("amount", 0)),
				})
	return rr
