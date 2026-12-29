class_name TutorialLoader
extends RefCounted
## Loads authored tutorial puzzle levels from res://data/tutorials/, creates
## initial GameState snapshots (including optional bund height/pressure presets),
## and evaluates shared win conditions for both UI and headless tests.

const DEFAULT_TUTORIALS_DIR: String = "res://data/tutorials"


static func list_tutorials(dir_path: String = DEFAULT_TUTORIALS_DIR) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return entries
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var full_path: String = dir_path.path_join(fname)
			var raw: Dictionary = _read_json_dict(full_path)
			if not raw.is_empty():
				entries.append({
					"id": str(raw.get("id", fname.get_basename())),
					"order": int(raw.get("order", 999)),
					"title": str(raw.get("title", fname.get_basename())),
					"rule_tag": str(raw.get("rule_tag", "")),
					"subtitle": str(raw.get("subtitle", "")),
					"hint_text": str(raw.get("hint_text", "")),
					"max_rounds": int(raw.get("max_rounds", 1)),
					"actions_per_round_override": int(raw.get("actions_per_round_override", 1)),
					"max_steps_override": int(raw.get("max_steps_override", 6)),
					"fixed_parity": int(raw.get("fixed_parity", 0)),
					"is_live_tour": bool(raw.get("is_live_tour", false)),
					"path": full_path,
				})
		fname = dir.get_next()
	dir.list_dir_end()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa: int = int(a["order"])
		var ob: int = int(b["order"])
		if oa == ob:
			return str(a["id"]) < str(b["id"])
		return oa < ob
	)
	return entries


static func load_tutorial(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "file_not_found: %s" % path}
	var raw: Dictionary = _read_json_dict(path)
	if raw.is_empty():
		return {"ok": false, "error": "invalid_json: %s" % path}

	var map_def: MapDefinition = MapDefinition.from_dict(raw)
	var highlights: Array[Dictionary] = []
	var raw_hl: Variant = raw.get("highlight_tiles", [])
	if raw_hl is Array:
		for item: Variant in raw_hl:
			if item is Dictionary:
				var d: Dictionary = item
				highlights.append({"r": int(d.get("r", 0)), "c": int(d.get("c", 0))})

	var tile_h_overrides: Array[Dictionary] = []
	var raw_th: Variant = raw.get("initial_tile_heights", [])
	if raw_th is Array:
		for item: Variant in raw_th:
			if item is Dictionary:
				var d: Dictionary = item
				tile_h_overrides.append({
					"r": int(d.get("r", 0)),
					"c": int(d.get("c", 0)),
					"height": int(d.get("height", 0)),
				})

	var pressure_overrides: Array[Dictionary] = []
	var raw_bp: Variant = raw.get("initial_bund_pressure", [])
	if raw_bp is Array:
		for item: Variant in raw_bp:
			if item is Dictionary:
				var d: Dictionary = item
				pressure_overrides.append({
					"r": int(d.get("r", 0)),
					"c": int(d.get("c", 0)),
					"pressure": int(d.get("pressure", 0)),
				})

	var demo_beats: Array = []
	var raw_beats: Variant = raw.get("demo_beats", [])
	if raw_beats is Array:
		demo_beats = (raw_beats as Array).duplicate(true)

	var meta: Dictionary = {
		"id": str(raw.get("id", path.get_file().get_basename())),
		"order": int(raw.get("order", 999)),
		"title": str(raw.get("title", "")),
		"rule_tag": str(raw.get("rule_tag", "")),
		"subtitle": str(raw.get("subtitle", "")),
		"hint_text": str(raw.get("hint_text", "")),
		"fail_hint": str(raw.get("fail_hint", "")),
		"math_callout": str(raw.get("math_callout", "")),
		"round_hints": (raw.get("round_hints", []) as Array).duplicate(true) if raw.get("round_hints", []) is Array else [],
		"flow_arrows": (raw.get("flow_arrows", []) as Array).duplicate(true) if raw.get("flow_arrows", []) is Array else [],
		"highlight_tiles": highlights,
		"max_rounds": int(raw.get("max_rounds", 1)),
		"actions_per_round_override": int(raw.get("actions_per_round_override", 1)),
		"max_steps_override": int(raw.get("max_steps_override", 6)),
		"fixed_parity": int(raw.get("fixed_parity", 0)),
		"is_live_tour": bool(raw.get("is_live_tour", false)),
		"path": path,
		"initial_tile_heights": tile_h_overrides,
		"initial_bund_pressure": pressure_overrides,
		"demo_beats": demo_beats,
	}

	var golden: Array = _normalize_solution(raw.get("golden_solution", []))
	var wrong: Array = _normalize_solution(raw.get("wrong_solution", []))
	var golden_plan: Array = _normalize_plan_solution(raw.get("golden_plan", []))
	var wrong_plan: Array = _normalize_plan_solution(raw.get("wrong_plan", []))
	var win_cond: Dictionary = {}
	var raw_wc: Variant = raw.get("win_condition", {})
	if raw_wc is Dictionary:
		win_cond = (raw_wc as Dictionary).duplicate(true)

	return {
		"ok": true,
		"error": "",
		"meta": meta,
		"map_def": map_def,
		"golden_solution": golden,
		"wrong_solution": wrong,
		"golden_plan": golden_plan,
		"wrong_plan": wrong_plan,
		"win_condition": win_cond,
	}


## Builds the starting GameState for a loaded tutorial dictionary, applying
## optional `initial_tile_heights` (so structural bunds can start raised above
## base_height) and `initial_bund_pressure` (so bunds can start cracked at 1/2).
static func create_initial_state(
	tutorial: Dictionary,
	balance: BalanceConfig,
	rng_seed: int = 12345
) -> GameState:
	var map_def: MapDefinition = tutorial["map_def"]
	var state: GameState = map_def.create_initial_state(balance, rng_seed)
	var meta: Dictionary = tutorial.get("meta", {})
	var th_list: Variant = meta.get("initial_tile_heights", [])
	if th_list is Array:
		for entry_v: Variant in th_list:
			if entry_v is Dictionary:
				var entry: Dictionary = entry_v
				var r: int = int(entry.get("r", -1))
				var c: int = int(entry.get("c", -1))
				if state.is_in_bounds(r, c):
					var idx: int = state.get_idx(r, c)
					state.tile_height[idx] = clampi(int(entry.get("height", 0)), balance.min_height, balance.max_height)

	var bp_list: Variant = meta.get("initial_bund_pressure", [])
	if bp_list is Array:
		for entry_v: Variant in bp_list:
			if entry_v is Dictionary:
				var entry: Dictionary = entry_v
				var r: int = int(entry.get("r", -1))
				var c: int = int(entry.get("c", -1))
				if state.is_in_bounds(r, c):
					var idx: int = state.get_idx(r, c)
					state.bund_pressure[idx] = clampi(int(entry.get("pressure", 0)), 0, 255)

	return state


## Converts a single round's solution step (`[{"r", "c", "kind"}]`) into PlayerActions.
static func actions_from_step(step: Array, grid_width: int) -> Array[PlayerAction]:
	var out: Array[PlayerAction] = []
	for item: Variant in step:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var r: int = int(d.get("r", 0))
		var c: int = int(d.get("c", 0))
		var kind_str: String = str(d.get("kind", "DIG")).to_upper()
		var kind: int = SimTypes.ActionKind.RAISE if kind_str == "RAISE" else SimTypes.ActionKind.DIG
		out.append(PlayerAction.create(r, c, grid_width, kind))
	return out


## Converts a single round's plan step (`[{"r", "c", "kind": "MOVE"|"DIG"|"RAISE"}]`) into TurnCommands.
static func plan_from_step(step: Array, grid_width: int) -> Array[TurnCommand]:
	var out: Array[TurnCommand] = []
	for item: Variant in step:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var r: int = int(d.get("r", 0))
		var c: int = int(d.get("c", 0))
		var ks: String = str(d.get("kind", "MOVE")).to_upper()
		var kind: int = TurnCommand.Kind.MOVE
		if ks == "DIG":
			kind = TurnCommand.Kind.DIG
		elif ks == "RAISE":
			kind = TurnCommand.Kind.RAISE
		out.append(TurnCommand.create(r, c, grid_width, kind))
	return out


## Initializes a cumulative progress tracker shared by UI and tutorial tests.
static func create_progress() -> Dictionary:
	return {
		"rounds_seen": 0,
		"erosion_events": 0,
		"erosion_tiles": {},
		"bund_break_events": 0,
		"bund_break_tiles": {},
		"field_grow_events": {1: 0, 2: 0},
		"field_harvest_events": {1: 0, 2: 0},
		"field_harvest_tiles": {},
		"field_flood_tiles": {},
	}


## Accumulates events from one resolved round into `progress` (mutates & returns it).
static func update_progress(
	progress: Dictionary,
	state: GameState,
	events: Array[SimEvent]
) -> Dictionary:
	if progress.is_empty():
		var fresh: Dictionary = create_progress()
		for k: Variant in fresh.keys():
			progress[k] = fresh[k]

	progress["rounds_seen"] = int(progress.get("rounds_seen", 0)) + 1
	var e_tiles: Dictionary = progress["erosion_tiles"]
	var b_tiles: Dictionary = progress["bund_break_tiles"]
	var fg_map: Dictionary = progress["field_grow_events"]
	var fh_map: Dictionary = progress["field_harvest_events"]
	var fh_tiles: Dictionary = progress["field_harvest_tiles"]
	var ff_tiles: Dictionary = progress["field_flood_tiles"]

	for ev: SimEvent in events:
		match ev.kind:
			SimTypes.EventKind.EROSION:
				progress["erosion_events"] = int(progress["erosion_events"]) + 1
				var er_key: int = ev.from_idx if ev.from_idx >= 0 else ev.to_idx
				e_tiles[er_key] = int(e_tiles.get(er_key, 0)) + 1
			SimTypes.EventKind.BUND_BREAK:
				progress["bund_break_events"] = int(progress["bund_break_events"]) + 1
				var bb_key: int = ev.from_idx if ev.from_idx >= 0 else ev.to_idx
				b_tiles[bb_key] = int(b_tiles.get(bb_key, 0)) + 1
			SimTypes.EventKind.FIELD_GROW:
				fg_map[ev.player] = int(fg_map.get(ev.player, 0)) + 1
			SimTypes.EventKind.FIELD_HARVEST:
				fh_map[ev.player] = int(fh_map.get(ev.player, 0)) + 1
				var h_idx: int = ev.to_idx if ev.to_idx >= 0 else ev.from_idx
				fh_tiles[h_idx] = int(fh_tiles.get(h_idx, 0)) + 1
			SimTypes.EventKind.FIELD_FLOOD:
				var f_idx: int = ev.to_idx if ev.to_idx >= 0 else ev.from_idx
				ff_tiles[f_idx] = int(ff_tiles.get(f_idx, 0)) + 1

	# Reference `state` explicitly to keep parameter semantics clear for future checks.
	progress["last_round_index"] = state.round_index
	return progress


## Evaluates a tutorial `win_condition`. Pass cumulative `progress` (from
## `update_progress`) for multi-round tutorials; if omitted, builds a transient
## progress dictionary from `events` alone.
static func evaluate_tutorial_win(
	state: GameState,
	events: Array[SimEvent],
	win_condition: Dictionary,
	balance: BalanceConfig,
	progress: Dictionary = {}
) -> bool:
	var eff_progress: Dictionary = progress
	if eff_progress.is_empty():
		eff_progress = create_progress()
		update_progress(eff_progress, state, events)

	var c_type: String = str(win_condition.get("type", ""))
	match c_type:
		"custom_all":
			var subs: Variant = win_condition.get("conditions", [])
			if not (subs is Array) or (subs as Array).is_empty():
				return false
			for sub_v: Variant in subs:
				if not (sub_v is Dictionary):
					return false
				if not _eval_single(state, eff_progress, sub_v as Dictionary, balance):
					return false
			return true
		_:
			return _eval_single(state, eff_progress, win_condition, balance)


static func _eval_single(
	state: GameState,
	progress: Dictionary,
	cond: Dictionary,
	balance: BalanceConfig
) -> bool:
	var c_type: String = str(cond.get("type", ""))
	match c_type:
		"field_watered_count":
			var player: int = int(cond.get("player", SimTypes.PlayerId.P1))
			var min_req: int = int(cond.get("min", 1))
			return state.get_watered_field_count(player, balance) >= min_req

		"field_grown":
			var player: int = int(cond.get("player", SimTypes.PlayerId.P1))
			var min_req: int = int(cond.get("min", 1))
			var fg_map: Dictionary = progress.get("field_grow_events", {})
			var fh_map: Dictionary = progress.get("field_harvest_events", {})
			var total_grew: int = int(fg_map.get(player, 0)) + int(fh_map.get(player, 0))
			return total_grew >= min_req

		"harvest_count":
			var player: int = int(cond.get("player", SimTypes.PlayerId.P1))
			var min_req: int = int(cond.get("min", 1))
			if player < 1 or player > 2:
				return false
			return state.harvests[player - 1] >= min_req

		"erosion_occurred":
			var min_req: int = int(cond.get("min", 1))
			if cond.has("r") and cond.has("c"):
				var idx: int = state.get_idx(int(cond["r"]), int(cond["c"]))
				var e_tiles: Dictionary = progress.get("erosion_tiles", {})
				return int(e_tiles.get(idx, 0)) >= min_req
			return int(progress.get("erosion_events", 0)) >= min_req

		"bund_broken":
			var min_req: int = int(cond.get("min", 1))
			if cond.has("r") and cond.has("c"):
				var idx: int = state.get_idx(int(cond["r"]), int(cond["c"]))
				var b_tiles: Dictionary = progress.get("bund_break_tiles", {})
				return int(b_tiles.get(idx, 0)) >= min_req
			return int(progress.get("bund_break_events", 0)) >= min_req

		"bund_saved":
			if not cond.has("r") or not cond.has("c"):
				return false
			var idx: int = state.get_idx(int(cond["r"]), int(cond["c"]))
			var b_tiles: Dictionary = progress.get("bund_break_tiles", {})
			if int(b_tiles.get(idx, 0)) > 0:
				return false
			var min_h: int = int(cond.get("min_height", int(state.base_height[idx]) + 1))
			return int(state.tile_height[idx]) >= min_h and int(state.bund_pressure[idx]) == 0

		"crop_survives_round":
			if not cond.has("r") or not cond.has("c"):
				return false
			var idx: int = state.get_idx(int(cond["r"]), int(cond["c"]))
			var ff_tiles: Dictionary = progress.get("field_flood_tiles", {})
			if int(ff_tiles.get(idx, 0)) > 0:
				return false
			var fh_tiles: Dictionary = progress.get("field_harvest_tiles", {})
			return int(state.crop_stage[idx]) > 0 or int(fh_tiles.get(idx, 0)) > 0

		"farmer_reached":
			if not cond.has("r") or not cond.has("c"):
				return false
			var player: int = int(cond.get("player", SimTypes.PlayerId.P1))
			var target_idx: int = state.get_idx(int(cond["r"]), int(cond["c"]))
			return state.get_farmer_pos(player) == target_idx

		"live_tour_complete":
			return int(progress.get("rounds_seen", 0)) >= 1

		_:
			push_warning("TutorialLoader: unknown win_condition type '%s'" % c_type)
			return false


static func _normalize_solution(raw_sol: Variant) -> Array:
	var rounds: Array = []
	if not (raw_sol is Array):
		return rounds
	for round_v: Variant in raw_sol:
		var steps: Array = []
		if round_v is Array:
			for act_v: Variant in round_v:
				if act_v is Dictionary:
					var d: Dictionary = act_v
					steps.append({
						"r": int(d.get("r", 0)),
						"c": int(d.get("c", 0)),
						"kind": str(d.get("kind", "DIG")).to_upper(),
					})
		rounds.append(steps)
	return rounds


static func _normalize_plan_solution(raw_sol: Variant) -> Array:
	var rounds: Array = []
	if not (raw_sol is Array):
		return rounds
	for round_v: Variant in raw_sol:
		var cmds: Array = []
		if round_v is Array:
			for cmd_v: Variant in round_v:
				if cmd_v is Dictionary:
					var d: Dictionary = cmd_v
					cmds.append({
						"r": int(d.get("r", 0)),
						"c": int(d.get("c", 0)),
						"kind": str(d.get("kind", "MOVE")).to_upper(),
					})
		rounds.append(cmds)
	return rounds


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	if parser.parse(text) != OK:
		push_error("TutorialLoader: JSON parse error in %s line %d: %s" % [
			path, parser.get_error_line(), parser.get_error_message()
		])
		return {}
	if not (parser.data is Dictionary):
		return {}
	return parser.data as Dictionary
