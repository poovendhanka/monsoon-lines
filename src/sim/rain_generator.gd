class_name RainGenerator
extends RefCounted
## Deterministic, 180-degree rotationally symmetric monsoon rain scheduler.

const DEFAULT_CURVE: Array[int] = [4, 4, 5, 5, 6, 6, 6, 7, 7, 8, 8, 7, 6, 6, 5]


static func next_round_for_state(state: GameState) -> RainRound:
	var r_idx: int = state.next_rain_round
	if state.rain_mode == "authored":
		var zero_idx: int = r_idx - 1
		if zero_idx >= 0 and zero_idx < state.authored_rain.size():
			return state.authored_rain[zero_idx].clone()
		return RainRound.new()
	return generate_round(state, r_idx)


static func generate_round(state: GameState, round_idx: int) -> RainRound:
	var rr := RainRound.new()
	var n: int = state.get_size()
	var half_n: int = n / 2
	if half_n <= 0:
		return rr

	var intensity: int = _intensity_for_round(state, round_idx)
	if intensity <= 0:
		return rr

	# Collect eligible tiles in the north half (0..half_n - 1); each chosen tile
	# is paired with its exact 180-degree rotational mirror (n - 1 - idx).
	# Uses immutable base_height & tile_type so terraforming does NOT alter storm fairness.
	var candidates: PackedInt32Array = PackedInt32Array()
	var weights: PackedInt32Array = PackedInt32Array()
	var total_weight: int = 0
	for i: int in range(half_n):
		var mirror_i: int = (n - 1) - i
		if i == mirror_i:
			continue
		if state.tile_type[i] == SimTypes.TileType.ROCK or state.tile_type[mirror_i] == SimTypes.TileType.ROCK:
			continue
		if state.is_outflow[i] == 1 or state.is_outflow[mirror_i] == 1:
			continue
		var is_field: bool = (state.tile_type[i] == SimTypes.TileType.FIELD or state.tile_type[mirror_i] == SimTypes.TileType.FIELD)
		if is_field and not state.rain_allow_fields:
			continue
		var w: int = 1 + int(state.base_height[i]) * 2
		if is_field:
			w = maxi(1, w / 2)
		candidates.append(i)
		weights.append(w)
		total_weight += w

	if candidates.is_empty() or total_weight <= 0:
		return rr

	var rng := RandomNumberGenerator.new()
	var s_lo: int = state.rng_seed & 0x7FFFFFFF
	var r_lo: int = round_idx & 0xFFFF
	rng.seed = (s_lo * 1103515245 + r_lo * 2654435761) & 0x7FFFFFFFFFFFFFFF

	var remaining: int = intensity
	var min_pkt: int = maxi(1, state.rain_packet_min)
	var max_pkt: int = maxi(min_pkt, state.rain_packet_max)
	var used_tiles: Dictionary = {}

	while remaining > 0:
		var pkt: int = remaining
		if remaining > max_pkt:
			pkt = rng.randi_range(min_pkt, max_pkt)
			# Avoid stranding a tiny remainder of 1 if min_pkt >= 2.
			if remaining - pkt > 0 and remaining - pkt < min_pkt:
				pkt = maxi(min_pkt, remaining - min_pkt)

		var pick_idx: int = _pick_weighted(rng, candidates, weights, total_weight, used_tiles)
		if pick_idx < 0:
			# Fallback if intensity requires more packets than distinct candidates.
			used_tiles.clear()
			pick_idx = _pick_weighted(rng, candidates, weights, total_weight, used_tiles)
		used_tiles[pick_idx] = true

		var mirror_idx: int = (n - 1) - pick_idx
		rr.add_drop(pick_idx, pkt)
		rr.add_drop(mirror_idx, pkt)
		remaining -= pkt

	return rr


static func _intensity_for_round(state: GameState, round_idx: int) -> int:
	if state.rain_intensity_curve.size() > 0:
		var idx: int = clampi(round_idx - 1, 0, state.rain_intensity_curve.size() - 1)
		return maxi(0, state.rain_intensity_curve[idx])
	var def_idx: int = clampi(round_idx - 1, 0, DEFAULT_CURVE.size() - 1)
	return DEFAULT_CURVE[def_idx]


static func _pick_weighted(
	rng: RandomNumberGenerator,
	candidates: PackedInt32Array,
	weights: PackedInt32Array,
	total_weight: int,
	used_tiles: Dictionary
) -> int:
	var avail_weight: int = 0
	if used_tiles.is_empty():
		avail_weight = total_weight
	else:
		for i: int in range(candidates.size()):
			if not used_tiles.has(candidates[i]):
				avail_weight += weights[i]
	if avail_weight <= 0:
		return -1

	var roll: int = rng.randi_range(0, avail_weight - 1)
	var acc: int = 0
	for i: int in range(candidates.size()):
		var tile_idx: int = candidates[i]
		if used_tiles.has(tile_idx):
			continue
		acc += weights[i]
		if roll < acc:
			return tile_idx
	return candidates[candidates.size() - 1]
