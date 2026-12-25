class_name MapDefinition
extends RefCounted
## Static map definition loaded from data/maps/*.json or constructed in code for tests/tutorials.

var map_id: String = ""
var display_name: String = ""
var description: String = ""
var width: int = 8
var grid_height: int = 10
var actions_per_round_override: int = 0
var max_steps_override: int = 0
var spawn_p1: int = -1
var spawn_p2: int = -1

var base_height: PackedByteArray = PackedByteArray()
var tile_type: PackedByteArray = PackedByteArray()
var tile_owner: PackedByteArray = PackedByteArray()
var is_outflow: PackedByteArray = PackedByteArray()
var initial_water: PackedInt32Array = PackedInt32Array()
var initial_crop_stage: PackedByteArray = PackedByteArray()

var rain_mode: String = "seeded_symmetric"
var rain_intensity_curve: PackedInt32Array = PackedInt32Array()
var rain_allow_fields: bool = false
var rain_packet_min: int = 2
var rain_packet_max: int = 3
var authored_rain: Array[RainRound] = []


static func from_dict(d: Dictionary) -> MapDefinition:
	var m := MapDefinition.new()
	m.map_id = str(d.get("id", d.get("map_id", "custom")))
	m.display_name = str(d.get("display_name", d.get("title", m.map_id)))
	m.description = str(d.get("description", ""))
	m.width = int(d.get("width", 8))
	m.grid_height = int(d.get("height", d.get("grid_height", 10)))
	m.actions_per_round_override = int(d.get("actions_per_round_override", 0))
	m.max_steps_override = int(d.get("max_steps_override", 0))
	m.spawn_p1 = _resolve_spawn(d.get("spawn_p1", null), m.width, m.grid_height)
	m.spawn_p2 = _resolve_spawn(d.get("spawn_p2", null), m.width, m.grid_height)

	var n: int = m.width * m.grid_height
	m.base_height.resize(n)
	m.base_height.fill(0)
	m.tile_type.resize(n)
	m.tile_type.fill(SimTypes.TileType.SOIL)
	m.tile_owner.resize(n)
	m.tile_owner.fill(SimTypes.PlayerId.NONE)
	m.is_outflow.resize(n)
	m.is_outflow.fill(0)
	m.initial_water.resize(n)
	m.initial_water.fill(0)
	m.initial_crop_stage.resize(n)
	m.initial_crop_stage.fill(0)

	var heights_raw: Variant = d.get("heights", [])
	if heights_raw is Array:
		var rows: Array = heights_raw
		for r: int in range(mini(rows.size(), m.grid_height)):
			var row_v: Variant = rows[r]
			if row_v is Array:
				var row_arr: Array = row_v
				for c: int in range(mini(row_arr.size(), m.width)):
					m.base_height[r * m.width + c] = clampi(int(row_arr[c]), 0, 255)

	var types_raw: Variant = d.get("tiles", [])
	if types_raw is Array:
		var t_rows: Array = types_raw
		for r: int in range(mini(t_rows.size(), m.grid_height)):
			var row_item: Variant = t_rows[r]
			if row_item is String:
				var row_str: String = row_item
				for c: int in range(mini(row_str.length(), m.width)):
					_apply_tile_char(m, r * m.width + c, row_str[c])
			elif row_item is Array:
				var row_cells: Array = row_item
				for c: int in range(mini(row_cells.size(), m.width)):
					_apply_tile_char(m, r * m.width + c, str(row_cells[c]))

	# Optional explicit water / crop overlays (useful for puzzles & tutorials).
	var water_raw: Variant = d.get("initial_water", [])
	if water_raw is Array:
		var w_rows: Array = water_raw
		if w_rows.size() > 0 and w_rows[0] is Array:
			for r: int in range(mini(w_rows.size(), m.grid_height)):
				var row_w: Array = w_rows[r]
				for c: int in range(mini(row_w.size(), m.width)):
					m.initial_water[r * m.width + c] = maxi(0, int(row_w[c]))
		else:
			for entry_v: Variant in w_rows:
				if entry_v is Dictionary:
					var entry: Dictionary = entry_v
					var idx: int = _resolve_idx(entry, m.width)
					if idx >= 0 and idx < n:
						m.initial_water[idx] = maxi(0, int(entry.get("amount", 0)))

	var crops_raw: Variant = d.get("initial_crops", [])
	if crops_raw is Array:
		for entry_v: Variant in crops_raw:
			if entry_v is Dictionary:
				var entry: Dictionary = entry_v
				var idx: int = _resolve_idx(entry, m.width)
				if idx >= 0 and idx < n:
					m.initial_crop_stage[idx] = maxi(0, int(entry.get("stage", 0)))

	m.rain_mode = str(d.get("rain_mode", "seeded_symmetric"))
	m.rain_allow_fields = bool(d.get("rain_allow_fields", false))
	m.rain_packet_min = int(d.get("rain_packet_min", 2))
	m.rain_packet_max = int(d.get("rain_packet_max", 3))

	var curve_raw: Variant = d.get("rain_intensity_curve", [])
	if curve_raw is Array:
		var c_arr: Array = curve_raw
		m.rain_intensity_curve.resize(c_arr.size())
		for i: int in range(c_arr.size()):
			m.rain_intensity_curve[i] = maxi(0, int(c_arr[i]))

	var authored_raw: Variant = d.get("authored_rain", [])
	if authored_raw is Array:
		for round_v: Variant in authored_raw:
			var rr := RainRound.new()
			if round_v is Array:
				for drop_v: Variant in round_v:
					if drop_v is Dictionary:
						var drop_d: Dictionary = drop_v
						var idx: int = _resolve_idx(drop_d, m.width)
						rr.add_drop(idx, int(drop_d.get("amount", 0)))
			elif round_v is Dictionary:
				var round_d: Dictionary = round_v
				var drops_list: Variant = round_d.get("drops", [])
				if drops_list is Array:
					for drop_v: Variant in drops_list:
						if drop_v is Dictionary:
							var drop_d: Dictionary = drop_v
							var idx: int = _resolve_idx(drop_d, m.width)
							rr.add_drop(idx, int(drop_d.get("amount", 0)))
			m.authored_rain.append(rr)

	return m


static func _resolve_spawn(raw: Variant, p_width: int, p_height: int) -> int:
	if raw is Array:
		var arr: Array = raw
		if arr.size() >= 2:
			var r: int = int(arr[0])
			var c: int = int(arr[1])
			if r >= 0 and c >= 0 and r < p_height and c < p_width:
				return r * p_width + c
			return -1
	elif raw is Dictionary:
		var d: Dictionary = raw
		var r: int = int(d.get("r", d.get("row", -1)))
		var c: int = int(d.get("c", d.get("col", -1)))
		if r >= 0 and c >= 0 and r < p_height and c < p_width:
			return r * p_width + c
		return -1
	elif raw is int:
		var idx: int = int(raw)
		if idx >= 0 and idx < p_width * p_height:
			return idx
	return -1


static func _resolve_idx(d: Dictionary, p_width: int) -> int:
	if d.has("tile_idx"):
		return int(d["tile_idx"])
	var r: int = int(d.get("r", d.get("row", -1)))
	var c: int = int(d.get("c", d.get("col", -1)))
	if r < 0 or c < 0:
		return -1
	return r * p_width + c


static func _apply_tile_char(m: MapDefinition, idx: int, ch: String) -> void:
	match ch:
		".", "S", "s":
			m.tile_type[idx] = SimTypes.TileType.SOIL
			m.tile_owner[idx] = SimTypes.PlayerId.NONE
			m.is_outflow[idx] = 0
		"#", "R", "r":
			m.tile_type[idx] = SimTypes.TileType.ROCK
			m.tile_owner[idx] = SimTypes.PlayerId.NONE
			m.is_outflow[idx] = 0
		"1":
			m.tile_type[idx] = SimTypes.TileType.FIELD
			m.tile_owner[idx] = SimTypes.PlayerId.P1
			m.is_outflow[idx] = 0
		"2":
			m.tile_type[idx] = SimTypes.TileType.FIELD
			m.tile_owner[idx] = SimTypes.PlayerId.P2
			m.is_outflow[idx] = 0
		"O", "o", "D", "d":
			m.tile_type[idx] = SimTypes.TileType.SOIL
			m.tile_owner[idx] = SimTypes.PlayerId.NONE
			m.is_outflow[idx] = 1
		_:
			m.tile_type[idx] = SimTypes.TileType.SOIL
			m.tile_owner[idx] = SimTypes.PlayerId.NONE
			m.is_outflow[idx] = 0


func create_initial_state(balance: BalanceConfig, p_rng_seed: int = 12345) -> GameState:
	var s := GameState.new()
	s.map_id = map_id
	s.width = width
	s.grid_height = grid_height
	s.round_index = 1
	s.rng_seed = p_rng_seed
	s.actions_per_round_override = actions_per_round_override
	s.max_steps_override = max_steps_override

	s.tile_height = base_height.duplicate()
	s.base_height = base_height.duplicate()
	s.water = initial_water.duplicate()
	s.tile_type = tile_type.duplicate()
	s.tile_owner = tile_owner.duplicate()
	s.is_outflow = is_outflow.duplicate()
	s.crop_stage = initial_crop_stage.duplicate()
	s.bund_pressure = PackedByteArray()
	s.bund_pressure.resize(width * grid_height)
	s.bund_pressure.fill(0)
	s.harvests = PackedInt32Array([0, 0])
	s.farmer_pos = PackedInt32Array([spawn_p1, spawn_p2])

	s.rain_mode = rain_mode
	s.rain_intensity_curve = rain_intensity_curve.duplicate()
	s.rain_allow_fields = rain_allow_fields
	s.rain_packet_min = rain_packet_min
	s.rain_packet_max = rain_packet_max
	s.authored_rain = []
	for rr: RainRound in authored_rain:
		s.authored_rain.append(rr.clone())

	s.rain_queue = []
	s.next_rain_round = 1
	for _i: int in range(balance.rain_queue_visible):
		if s.next_rain_round > balance.max_rounds and s.rain_mode == "authored" and s.next_rain_round > s.authored_rain.size():
			break
		var rr: RainRound = RainGenerator.next_round_for_state(s)
		s.rain_queue.append(rr)
		s.next_rain_round += 1

	return s
