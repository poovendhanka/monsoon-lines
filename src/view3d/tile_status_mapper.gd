class_name TileStatusMapper
extends RefCounted
## Pure helper converting GameState tile fields into shader status parameters.
## Zero simulation changes — reads existing deterministic arrays only.

enum TileVisualMode {
	DRY_SOIL = 0,
	DAMP_SOIL = 1,
	SUBMERGED = 2,
	ERODED = 3,
	BUND_HEALTHY = 4,
	BUND_STRESSED = 5,
	FIELD_TILLED = 6,
	FIELD_GROWING = 7,
	FIELD_DRY = 8,
	FIELD_FLOODED = 9,
	ROCK = 10,
	OUTFLOW = 11,
}

const SOIL_TOP_PALETTE: Array[Color] = [
	Color("#D8B489"), # h=0 warm sand-loam
	Color("#CE9C6F"), # h=1 pale clay
	Color("#C18456"), # h=2 warm terracotta
	Color("#AE6E43"), # h=3 rich sienna
	Color("#945A38"), # h=4 high ridge umber
]


static func neighbor_water_factor(idx: int, state: GameState) -> float:
	var r: int = idx / state.width
	var c: int = idx % state.width
	var best: int = 0
	var dirs: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	for d: Vector2i in dirs:
		var nr: int = r + d.y
		var nc: int = c + d.x
		if state.is_in_bounds(nr, nc):
			var nidx: int = state.get_idx(nr, nc)
			if state.water[nidx] > best:
				best = state.water[nidx]
	return clampf(float(best) / 2.5, 0.0, 1.0)


static func compute_tile_params(idx: int, state: GameState) -> Dictionary:
	var h_val: int = int(state.tile_height[idx])
	var base_h: int = int(state.base_height[idx])
	var w_val: int = int(state.water[idx])
	var t_type: int = int(state.tile_type[idx])
	var stage: int = int(state.crop_stage[idx])
	var pressure: int = int(state.bund_pressure[idx])
	var is_b: bool = state.is_bund(idx)
	var is_out: bool = (state.is_outflow[idx] == 1)
	var n_water: float = neighbor_water_factor(idx, state)

	var wetness: float = clampf(float(w_val) * 0.48 + n_water * 0.28, 0.0, 1.0)
	var erosion_depth: float = clampf(float(maxi(0, base_h - h_val)) / 2.0, 0.0, 1.0)
	var bund_amt: float = 1.0 if is_b else 0.0
	var crack_amt: float = 0.0
	if is_b and pressure > 0:
		crack_amt = clampf(0.58 + float(pressure - 1) * 0.42, 0.0, 1.0)

	var mode: int = TileVisualMode.DRY_SOIL
	if t_type == SimTypes.TileType.ROCK:
		mode = TileVisualMode.ROCK
	elif is_out:
		mode = TileVisualMode.OUTFLOW
	elif t_type == SimTypes.TileType.FIELD:
		if w_val >= 3:
			mode = TileVisualMode.FIELD_FLOODED
		elif w_val == 0 and stage >= 1:
			mode = TileVisualMode.FIELD_DRY
		elif w_val >= 1:
			mode = TileVisualMode.FIELD_GROWING
		else:
			mode = TileVisualMode.FIELD_TILLED
	else:
		if is_b and pressure > 0:
			mode = TileVisualMode.BUND_STRESSED
		elif is_b:
			mode = TileVisualMode.BUND_HEALTHY
		elif erosion_depth > 0.05:
			mode = TileVisualMode.ERODED
		elif w_val >= 1:
			mode = TileVisualMode.SUBMERGED
		elif n_water > 0.25:
			mode = TileVisualMode.DAMP_SOIL
		else:
			mode = TileVisualMode.DRY_SOIL

	var col_i: int = clampi(h_val, 0, SOIL_TOP_PALETTE.size() - 1)
	return {
		"mode": mode,
		"top_color": SOIL_TOP_PALETTE[col_i],
		"wetness": wetness,
		"seepage": n_water,
		"erosion_depth": erosion_depth,
		"bund_amount": bund_amt,
		"crack_amount": crack_amt,
		"field_drought": 1.0 if mode == TileVisualMode.FIELD_DRY else 0.0,
		"field_flood": 1.0 if mode == TileVisualMode.FIELD_FLOODED else 0.0,
		"field_wet": clampf(float(w_val) * 0.52, 0.0, 1.0),
		"field_tilled": 1.0 if mode == TileVisualMode.FIELD_TILLED else 0.0,
		"grass_lip": 1.0 if (t_type == SimTypes.TileType.SOIL and not is_out and not is_b and h_val <= 1 and w_val == 0 and erosion_depth < 0.05) else 0.0,
	}
