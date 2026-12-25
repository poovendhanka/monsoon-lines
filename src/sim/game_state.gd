class_name GameState
extends RefCounted
## Flat, cloneable, deterministic state snapshot for Monsoon Lines.

var map_id: String = ""
var width: int = 8
var grid_height: int = 10
var round_index: int = 1
var rng_seed: int = 0
var actions_per_round_override: int = 0
var max_steps_override: int = 0

var tile_height: PackedByteArray = PackedByteArray()
var base_height: PackedByteArray = PackedByteArray()
var water: PackedInt32Array = PackedInt32Array()
var tile_type: PackedByteArray = PackedByteArray()
var tile_owner: PackedByteArray = PackedByteArray()
var is_outflow: PackedByteArray = PackedByteArray()
var crop_stage: PackedByteArray = PackedByteArray()
var bund_pressure: PackedByteArray = PackedByteArray()

## Index 0 = P1 harvests, Index 1 = P2 harvests.
var harvests: PackedInt32Array = PackedInt32Array([0, 0])
## Index 0 = P1 farmer tile_idx, Index 1 = P2 farmer tile_idx (-1 when absent).
var farmer_pos: PackedInt32Array = PackedInt32Array([-1, -1])

## Visible upcoming rain queue; index 0 falls on the current round.
var rain_queue: Array[RainRound] = []
var rain_mode: String = "seeded_symmetric"
var rain_intensity_curve: PackedInt32Array = PackedInt32Array()
var rain_allow_fields: bool = false
var rain_packet_min: int = 2
var rain_packet_max: int = 3
var authored_rain: Array[RainRound] = []
## 1-based round number to generate/fetch next when replenishing rain_queue.
var next_rain_round: int = 1

## Cumulative accounting for water conservation diagnostics.
var rain_total: int = 0
var drained_water_total: int = 0
var crops_consumed_total: int = 0
var evaporated_water_total: int = 0

var finished: bool = false
var winner: int = SimTypes.PlayerId.NONE
var win_reason: String = ""
var win_tie_break: String = ""


func initialize_arrays(p_width: int, p_grid_height: int) -> void:
	width = p_width
	grid_height = p_grid_height
	var n: int = width * grid_height
	tile_height.resize(n)
	tile_height.fill(0)
	base_height.resize(n)
	base_height.fill(0)
	water.resize(n)
	water.fill(0)
	tile_type.resize(n)
	tile_type.fill(SimTypes.TileType.SOIL)
	tile_owner.resize(n)
	tile_owner.fill(SimTypes.PlayerId.NONE)
	is_outflow.resize(n)
	is_outflow.fill(0)
	crop_stage.resize(n)
	crop_stage.fill(0)
	bund_pressure.resize(n)
	bund_pressure.fill(0)
	harvests = PackedInt32Array([0, 0])
	farmer_pos = PackedInt32Array([-1, -1])


func get_size() -> int:
	return width * grid_height


func get_idx(r: int, c: int) -> int:
	return r * width + c


func get_row(idx: int) -> int:
	return idx / width


func get_col(idx: int) -> int:
	return idx % width


## Returns Vector2i(col, row) matching Godot's (x, y) convention.
func get_rc(idx: int) -> Vector2i:
	return Vector2i(idx % width, idx / width)


func get_mirror_idx(idx: int) -> int:
	return (width * grid_height - 1) - idx


func is_in_bounds(r: int, c: int) -> bool:
	return r >= 0 and r < grid_height and c >= 0 and c < width


func is_bund(idx: int) -> bool:
	return tile_type[idx] == SimTypes.TileType.SOIL and tile_height[idx] > base_height[idx]


func get_surface(idx: int) -> int:
	return int(tile_height[idx]) + water[idx]


func get_actions_per_round(balance: BalanceConfig) -> int:
	if actions_per_round_override > 0:
		return actions_per_round_override
	return balance.actions_per_round


func get_max_steps(balance: BalanceConfig) -> int:
	if max_steps_override > 0:
		return max_steps_override
	return balance.max_steps_per_round


func get_farmer_pos(player: int) -> int:
	if player == SimTypes.PlayerId.P1 and farmer_pos.size() >= 1:
		return farmer_pos[0]
	if player == SimTypes.PlayerId.P2 and farmer_pos.size() >= 2:
		return farmer_pos[1]
	return -1


func set_farmer_pos(player: int, idx: int) -> void:
	if farmer_pos.size() < 2:
		farmer_pos = PackedInt32Array([-1, -1])
	if player == SimTypes.PlayerId.P1:
		farmer_pos[0] = idx
	elif player == SimTypes.PlayerId.P2:
		farmer_pos[1] = idx


func total_water() -> int:
	var total: int = 0
	for w: int in water:
		total += w
	return total


func get_crop_stage_sum(player: int) -> int:
	var total: int = 0
	var n: int = tile_type.size()
	for i: int in range(n):
		if tile_type[i] == SimTypes.TileType.FIELD and tile_owner[i] == player:
			total += int(crop_stage[i])
	return total


func get_watered_field_count(player: int, balance: BalanceConfig) -> int:
	var count: int = 0
	var n: int = tile_type.size()
	for i: int in range(n):
		if tile_type[i] == SimTypes.TileType.FIELD and tile_owner[i] == player:
			var w: int = water[i]
			if w >= balance.field_water_min and w <= balance.field_water_max:
				count += 1
	return count


func get_field_indices(player: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n: int = tile_type.size()
	for i: int in range(n):
		if tile_type[i] == SimTypes.TileType.FIELD and tile_owner[i] == player:
			out.append(i)
	return out


func clone() -> GameState:
	var copy := GameState.new()
	copy.map_id = map_id
	copy.width = width
	copy.grid_height = grid_height
	copy.round_index = round_index
	copy.rng_seed = rng_seed
	copy.actions_per_round_override = actions_per_round_override
	copy.max_steps_override = max_steps_override
	copy.tile_height = tile_height.duplicate()
	copy.base_height = base_height.duplicate()
	copy.water = water.duplicate()
	copy.tile_type = tile_type.duplicate()
	copy.tile_owner = tile_owner.duplicate()
	copy.is_outflow = is_outflow.duplicate()
	copy.crop_stage = crop_stage.duplicate()
	copy.bund_pressure = bund_pressure.duplicate()
	copy.harvests = harvests.duplicate()
	copy.farmer_pos = farmer_pos.duplicate()
	copy.rain_queue = []
	for rr: RainRound in rain_queue:
		copy.rain_queue.append(rr.clone())
	copy.rain_mode = rain_mode
	copy.rain_intensity_curve = rain_intensity_curve.duplicate()
	copy.rain_allow_fields = rain_allow_fields
	copy.rain_packet_min = rain_packet_min
	copy.rain_packet_max = rain_packet_max
	copy.authored_rain = []
	for ar: RainRound in authored_rain:
		copy.authored_rain.append(ar.clone())
	copy.next_rain_round = next_rain_round
	copy.rain_total = rain_total
	copy.drained_water_total = drained_water_total
	copy.crops_consumed_total = crops_consumed_total
	copy.evaporated_water_total = evaporated_water_total
	copy.finished = finished
	copy.winner = winner
	copy.win_reason = win_reason
	copy.win_tie_break = win_tie_break
	return copy


func to_dict() -> Dictionary:
	var rq: Array[Dictionary] = []
	for rr: RainRound in rain_queue:
		rq.append(rr.to_dict())
	var ar: Array[Dictionary] = []
	for r_item: RainRound in authored_rain:
		ar.append(r_item.to_dict())
	return {
		"map_id": map_id,
		"width": width,
		"grid_height": grid_height,
		"round_index": round_index,
		"rng_seed": rng_seed,
		"actions_per_round_override": actions_per_round_override,
		"max_steps_override": max_steps_override,
		"tile_height": Array(tile_height),
		"base_height": Array(base_height),
		"water": Array(water),
		"tile_type": Array(tile_type),
		"tile_owner": Array(tile_owner),
		"is_outflow": Array(is_outflow),
		"crop_stage": Array(crop_stage),
		"bund_pressure": Array(bund_pressure),
		"harvests": Array(harvests),
		"farmer_pos": Array(farmer_pos),
		"rain_queue": rq,
		"rain_mode": rain_mode,
		"rain_intensity_curve": Array(rain_intensity_curve),
		"rain_allow_fields": rain_allow_fields,
		"rain_packet_min": rain_packet_min,
		"rain_packet_max": rain_packet_max,
		"authored_rain": ar,
		"next_rain_round": next_rain_round,
		"rain_total": rain_total,
		"drained_water_total": drained_water_total,
		"crops_consumed_total": crops_consumed_total,
		"evaporated_water_total": evaporated_water_total,
		"finished": finished,
		"winner": winner,
		"win_reason": win_reason,
		"win_tie_break": win_tie_break,
	}


static func _to_packed_byte(raw: Variant) -> PackedByteArray:
	var out := PackedByteArray()
	if raw is Array:
		var arr: Array = raw
		out.resize(arr.size())
		for i: int in range(arr.size()):
			out[i] = clampi(int(arr[i]), 0, 255)
	elif raw is PackedByteArray:
		out = (raw as PackedByteArray).duplicate()
	return out


static func _to_packed_int(raw: Variant) -> PackedInt32Array:
	var out := PackedInt32Array()
	if raw is Array:
		var arr: Array = raw
		out.resize(arr.size())
		for i: int in range(arr.size()):
			out[i] = int(arr[i])
	elif raw is PackedInt32Array:
		out = (raw as PackedInt32Array).duplicate()
	return out


static func from_dict(d: Dictionary) -> GameState:
	var s := GameState.new()
	s.map_id = str(d.get("map_id", ""))
	s.width = int(d.get("width", 8))
	s.grid_height = int(d.get("grid_height", 10))
	s.round_index = int(d.get("round_index", 1))
	s.rng_seed = int(d.get("rng_seed", 0))
	s.actions_per_round_override = int(d.get("actions_per_round_override", 0))
	s.max_steps_override = int(d.get("max_steps_override", 0))
	s.tile_height = _to_packed_byte(d.get("tile_height", []))
	s.base_height = _to_packed_byte(d.get("base_height", []))
	s.water = _to_packed_int(d.get("water", []))
	s.tile_type = _to_packed_byte(d.get("tile_type", []))
	s.tile_owner = _to_packed_byte(d.get("tile_owner", []))
	s.is_outflow = _to_packed_byte(d.get("is_outflow", []))
	s.crop_stage = _to_packed_byte(d.get("crop_stage", []))
	s.bund_pressure = _to_packed_byte(d.get("bund_pressure", []))
	s.harvests = _to_packed_int(d.get("harvests", [0, 0]))
	if s.harvests.size() < 2:
		s.harvests = PackedInt32Array([0, 0])
	s.farmer_pos = _to_packed_int(d.get("farmer_pos", [-1, -1]))
	if s.farmer_pos.size() < 2:
		s.farmer_pos = PackedInt32Array([-1, -1])
	s.rain_queue = []
	var raw_rq: Variant = d.get("rain_queue", [])
	if raw_rq is Array:
		for item: Variant in raw_rq:
			if item is Dictionary:
				s.rain_queue.append(RainRound.from_dict(item))
	s.rain_mode = str(d.get("rain_mode", "seeded_symmetric"))
	s.rain_intensity_curve = _to_packed_int(d.get("rain_intensity_curve", []))
	s.rain_allow_fields = bool(d.get("rain_allow_fields", false))
	s.rain_packet_min = int(d.get("rain_packet_min", 2))
	s.rain_packet_max = int(d.get("rain_packet_max", 3))
	s.authored_rain = []
	var raw_ar: Variant = d.get("authored_rain", [])
	if raw_ar is Array:
		for item: Variant in raw_ar:
			if item is Dictionary:
				s.authored_rain.append(RainRound.from_dict(item))
	s.next_rain_round = int(d.get("next_rain_round", s.round_index + s.rain_queue.size()))
	s.rain_total = int(d.get("rain_total", 0))
	s.drained_water_total = int(d.get("drained_water_total", 0))
	s.crops_consumed_total = int(d.get("crops_consumed_total", 0))
	s.evaporated_water_total = int(d.get("evaporated_water_total", 0))
	s.finished = bool(d.get("finished", false))
	s.winner = int(d.get("winner", SimTypes.PlayerId.NONE))
	s.win_reason = str(d.get("win_reason", ""))
	s.win_tie_break = str(d.get("win_tie_break", ""))
	return s


## Deterministic dual-lane 32-bit FNV-1a hash (packed into non-negative 62-bit int).
## Overflow-free in GDScript 64-bit signed arithmetic.
func state_hash() -> int:
	var h1: int = 2166136261
	var h2: int = 335544323
	h1 = ((h1 ^ width) * 16777619) & 0xFFFFFFFF
	h2 = ((h2 ^ grid_height) * 16777653) & 0xFFFFFFFF
	h1 = ((h1 ^ round_index) * 16777619) & 0xFFFFFFFF
	h2 = ((h2 ^ (rng_seed & 0xFFFFFFFF)) * 16777653) & 0xFFFFFFFF
	h1 = ((h1 ^ harvests[0]) * 16777619) & 0xFFFFFFFF
	h2 = ((h2 ^ harvests[1]) * 16777653) & 0xFFFFFFFF
	h1 = ((h1 ^ ((farmer_pos[0] + 1) & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
	h2 = ((h2 ^ ((farmer_pos[1] + 1) & 0xFFFFFFFF)) * 16777653) & 0xFFFFFFFF
	h1 = ((h1 ^ drained_water_total) * 16777619) & 0xFFFFFFFF
	h2 = ((h2 ^ crops_consumed_total) * 16777653) & 0xFFFFFFFF
	h1 = ((h1 ^ evaporated_water_total) * 16777619) & 0xFFFFFFFF
	h2 = ((h2 ^ (1 if finished else 0)) * 16777653) & 0xFFFFFFFF
	h1 = ((h1 ^ winner) * 16777619) & 0xFFFFFFFF

	var n: int = tile_height.size()
	for i: int in range(n):
		var packed_a: int = (int(tile_height[i]) << 16) | (int(base_height[i]) << 12) | (int(tile_type[i]) << 8) | (int(tile_owner[i]) << 4) | int(is_outflow[i])
		var packed_b: int = (int(crop_stage[i]) << 16) | (int(bund_pressure[i]) << 8) | (water[i] & 0xFFFF)
		h1 = ((h1 ^ packed_a) * 16777619) & 0xFFFFFFFF
		h2 = ((h2 ^ packed_b) * 16777653) & 0xFFFFFFFF

	for rr: RainRound in rain_queue:
		h1 = ((h1 ^ rr.drops.size()) * 16777619) & 0xFFFFFFFF
		for entry: Dictionary in rr.drops:
			var t_idx: int = int(entry["tile_idx"])
			var amt: int = int(entry["amount"])
			h1 = ((h1 ^ t_idx) * 16777619) & 0xFFFFFFFF
			h2 = ((h2 ^ amt) * 16777653) & 0xFFFFFFFF

	return ((h1 & 0x3FFFFFFF) << 32) | (h2 & 0xFFFFFFFF)
