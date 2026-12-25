class_name PlanController
extends RefCounted
## Interleaved TurnPlan controller for Monsoon Lines 2.0 (playable farmers).
## Pure RefCounted logic keeping all rules & validation out of the playful UI.

const MODE_PASS_AND_PLAY: String = "pass_and_play"
const MODE_SOLO_AI: String = "solo_ai"
const MODE_TUTORIAL: String = "tutorial"

var balance: BalanceConfig = BalanceConfig.new()
var state: GameState = null
var mode: String = MODE_PASS_AND_PLAY
var difficulty: String = "easy"
var map_id: String = ""
var map_path: String = ""
var rng_seed: int = 12345

var current_player: int = SimTypes.PlayerId.P1
var draft_plan: Array[TurnCommand] = []
var p1_locked_plan: Array[TurnCommand] = []

var handover_active: bool = false
var handover_target_player: int = SimTypes.PlayerId.P1
var preview_active: bool = false
var preview_result: RoundResult = null

# Tutorial runtime
var tutorial_id: String = ""
var tutorial_path: String = ""
var tutorial_meta: Dictionary = {}
var tutorial_win_condition: Dictionary = {}
var tutorial_progress: Dictionary = {}
var tutorial_fixed_parity: int = 0
var tutorial_max_rounds: int = 1
var tutorial_won: bool = false
var tutorial_failed: bool = false
var is_live_tour: bool = false
var _tutorial_bundle: Dictionary = {}

var stats_tracker: Dictionary = {
	"rivers_carved": 0,
	"bunds_broken": 0,
	"floods": 0,
	"rounds_played": 0,
}


func start_pass_and_play(map_def: MapDefinition, p_balance: BalanceConfig, p_map_path: String = "", p_seed: int = -1) -> void:
	balance = p_balance.clone()
	mode = MODE_PASS_AND_PLAY
	difficulty = "none"
	map_id = map_def.map_id
	map_path = p_map_path
	rng_seed = p_seed if p_seed >= 0 else (int(Time.get_unix_time_from_system()) & 0x7FFFFFFF)
	state = map_def.create_initial_state(balance, rng_seed)
	_reset_runtime()


func start_solo_ai(map_def: MapDefinition, p_balance: BalanceConfig, p_difficulty: String = "easy", p_map_path: String = "", p_seed: int = -1) -> void:
	balance = p_balance.clone()
	mode = MODE_SOLO_AI
	difficulty = "hard" if p_difficulty == "hard" else "easy"
	map_id = map_def.map_id
	map_path = p_map_path
	rng_seed = p_seed if p_seed >= 0 else (int(Time.get_unix_time_from_system()) & 0x7FFFFFFF)
	state = map_def.create_initial_state(balance, rng_seed)
	_reset_runtime()


func start_tutorial(bundle: Dictionary, p_balance: BalanceConfig, p_path: String = "") -> bool:
	var map_def: MapDefinition = bundle.get("map_def", null) as MapDefinition
	if map_def == null:
		return false
	balance = p_balance.clone()
	mode = MODE_TUTORIAL
	difficulty = "none"
	_tutorial_bundle = bundle
	tutorial_path = p_path
	tutorial_meta = (bundle.get("meta", {}) as Dictionary).duplicate(true)
	tutorial_id = str(tutorial_meta.get("id", map_def.map_id))
	tutorial_win_condition = (bundle.get("win_condition", {}) as Dictionary).duplicate(true)
	tutorial_fixed_parity = int(tutorial_meta.get("fixed_parity", 0))
	tutorial_max_rounds = maxi(1, int(tutorial_meta.get("max_rounds", 1)))
	is_live_tour = bool(tutorial_meta.get("is_live_tour", false))
	tutorial_won = false
	tutorial_failed = false
	tutorial_progress = TutorialLoader.create_progress()
	map_id = map_def.map_id
	map_path = p_path
	rng_seed = 4242
	state = TutorialLoader.create_initial_state(bundle, balance, rng_seed)
	_reset_runtime()
	return true


func _reset_runtime() -> void:
	current_player = SimTypes.PlayerId.P1
	draft_plan.clear()
	p1_locked_plan.clear()
	handover_active = false
	handover_target_player = SimTypes.PlayerId.P1
	preview_active = false
	preview_result = null
	stats_tracker = {"rivers_carved": 0, "bunds_broken": 0, "floods": 0, "rounds_played": 0}


func get_draft_snapshot() -> Dictionary:
	var pos: int = state.get_farmer_pos(current_player) if state != null else -1
	var heights: PackedByteArray = state.tile_height.duplicate() if state != null else PackedByteArray()
	var steps_used: int = 0
	var acts_used: int = 0
	var used_tiles: Dictionary = {}
	for cmd: TurnCommand in draft_plan:
		if cmd.kind == TurnCommand.Kind.MOVE:
			pos = cmd.target_idx
			steps_used += 1
		elif cmd.is_action():
			acts_used += 1
			used_tiles[cmd.target_idx] = cmd.kind
			if cmd.target_idx >= 0 and cmd.target_idx < heights.size():
				heights[cmd.target_idx] = clampi(int(heights[cmd.target_idx]) + cmd.action_delta(), balance.min_height, balance.max_height)
	var max_s: int = state.get_max_steps(balance) if state != null else balance.max_steps_per_round
	var max_a: int = state.get_actions_per_round(balance) if state != null else balance.actions_per_round
	return {
		"pos": pos,
		"heights": heights,
		"steps_used": steps_used,
		"steps_left": maxi(0, max_s - steps_used),
		"max_steps": max_s,
		"acts_used": acts_used,
		"acts_left": maxi(0, max_a - acts_used),
		"max_acts": max_a,
		"used_tiles": used_tiles,
	}


func get_reachable_overlay() -> Dictionary:
	if state == null:
		return {"reachable": PackedInt32Array(), "adjacent_soil": PackedInt32Array()}
	var snap: Dictionary = get_draft_snapshot()
	var pos: int = int(snap["pos"])
	var steps_left: int = int(snap["steps_left"])
	var heights: PackedByteArray = snap["heights"]
	var bfs: Dictionary = Pathfinder.compute_reachable(state, pos, steps_left, balance, heights)
	var reach: PackedInt32Array = bfs["reachable"]
	var adj: PackedInt32Array = Pathfinder.get_adjacent_soil_targets(state, pos) if int(snap["acts_left"]) > 0 else PackedInt32Array()
	return {"reachable": reach, "adjacent_soil": adj, "bfs": bfs, "pos": pos, "heights": heights, "snap": snap}


func try_tap_tile(tile_idx: int) -> Dictionary:
	## Returns:
	##   {"result": "open_action", "tile_idx": tile_idx, "can_dig": bool, "can_raise": bool, "has_action": bool}
	##   {"result": "moved", "steps_added": int}
	##   {"result": "self"}
	##   {"result": "blocked", "reason": String}
	if state == null or state.finished or tile_idx < 0 or tile_idx >= state.get_size():
		return {"result": "blocked", "reason": "out_of_bounds"}
	var ov: Dictionary = get_reachable_overlay()
	var snap: Dictionary = ov["snap"]
	var pos: int = int(snap["pos"])
	var heights: PackedByteArray = ov["heights"]
	var used_tiles: Dictionary = snap["used_tiles"]

	if tile_idx == pos:
		return {"result": "self"}

	# If orthogonally adjacent SOIL tile and player still has actions (or editing existing queued action), open clay bubble!
	if Pathfinder.are_orthogonal(state.width, pos, tile_idx) and Simulation.is_legal_soil_target(state, tile_idx):
		var has_existing: bool = used_tiles.has(tile_idx)
		if has_existing or int(snap["acts_left"]) > 0:
			var h_val: int = int(heights[tile_idx])
			var can_dig: bool = h_val > balance.min_height
			var can_raise: bool = h_val < balance.max_height
			# Allow tapping to switch even if clamped by checking raw height if replacing
			if has_existing:
				var raw_h: int = int(state.tile_height[tile_idx])
				can_dig = raw_h > balance.min_height
				can_raise = raw_h < balance.max_height
			return {
				"result": "open_action",
				"tile_idx": tile_idx,
				"can_dig": can_dig,
				"can_raise": can_raise,
				"can_step": Pathfinder.is_step_passable(state, pos, tile_idx, balance, heights) and int(snap["steps_left"]) > 0,
				"has_action": has_existing,
			}

	# Otherwise try walking there!
	var bfs: Dictionary = ov["bfs"]
	var path: PackedInt32Array = Pathfinder.reconstruct_path(bfs, pos, tile_idx)
	if not path.is_empty():
		for step_idx: int in path:
			draft_plan.append(TurnCommand.move(step_idx))
		return {"result": "moved", "steps_added": path.size()}

	var reason: String = Pathfinder.get_target_block_reason(state, pos, tile_idx, int(snap["steps_left"]), balance, heights)
	return {"result": "blocked", "reason": reason}


func step_onto(tile_idx: int) -> bool:
	if state == null or state.finished:
		return false
	var snap: Dictionary = get_draft_snapshot()
	var pos: int = int(snap["pos"])
	var heights: PackedByteArray = snap["heights"]
	if int(snap["steps_left"]) <= 0:
		return false
	if not Pathfinder.is_step_passable(state, pos, tile_idx, balance, heights):
		return false
	draft_plan.append(TurnCommand.move(tile_idx))
	return true


func set_action_at(tile_idx: int, kind: int) -> bool:
	if state == null or state.finished:
		return false
	# If replacing an existing action on tile_idx, update in place!
	for i: int in range(draft_plan.size()):
		if draft_plan[i].is_action() and draft_plan[i].target_idx == tile_idx:
			draft_plan[i].kind = kind
			return true
	var snap: Dictionary = get_draft_snapshot()
	if int(snap["acts_left"]) <= 0:
		return false
	if not Pathfinder.are_orthogonal(state.width, int(snap["pos"]), tile_idx):
		return false
	if not Simulation.is_legal_soil_target(state, tile_idx):
		return false
	draft_plan.append(TurnCommand.new(kind, tile_idx))
	return true


func remove_action_at(tile_idx: int) -> bool:
	for i: int in range(draft_plan.size() - 1, -1, -1):
		if draft_plan[i].is_action() and draft_plan[i].target_idx == tile_idx:
			draft_plan.remove_at(i)
			return true
	return false


func undo_last() -> bool:
	if draft_plan.is_empty():
		return false
	var last_cmd: TurnCommand = draft_plan.pop_back()
	# If undoing a MOVE, peel back the contiguous move leg so tapping Undo feels natural!
	if last_cmd.kind == TurnCommand.Kind.MOVE:
		while not draft_plan.is_empty() and draft_plan[draft_plan.size() - 1].kind == TurnCommand.Kind.MOVE:
			draft_plan.pop_back()
	return true


func clear_draft() -> void:
	draft_plan.clear()


func build_preview() -> RoundResult:
	if state == null:
		return null
	var fp: int = tutorial_fixed_parity if mode == MODE_TUTORIAL else -1
	preview_result = Simulation.preview_turn_plan(state, current_player, draft_plan, balance, fp)
	preview_active = true
	return preview_result


func close_preview() -> void:
	preview_active = false
	preview_result = null


func has_unused_reachable_actions() -> bool:
	var ov: Dictionary = get_reachable_overlay()
	var snap: Dictionary = ov["snap"]
	if int(snap["acts_left"]) <= 0:
		return false
	var bfs: Dictionary = ov["bfs"]
	var reach: PackedInt32Array = bfs["reachable"]
	var used: Dictionary = snap["used_tiles"]
	for s_idx: int in reach:
		var adj: PackedInt32Array = Pathfinder.get_adjacent_soil_targets(state, s_idx)
		for t: int in adj:
			if not used.has(t):
				return true
	return false


func clone_plan(src: Array[TurnCommand]) -> Array[TurnCommand]:
	var out: Array[TurnCommand] = []
	for c: TurnCommand in src:
		out.append(c.clone())
	return out


func confirm_turn() -> Dictionary:
	if state == null or state.finished:
		return {"action": "error"}
	preview_active = false
	preview_result = null

	if mode == MODE_PASS_AND_PLAY:
		if current_player == SimTypes.PlayerId.P1:
			p1_locked_plan = clone_plan(draft_plan)
			draft_plan.clear()
			current_player = SimTypes.PlayerId.P2
			handover_active = true
			handover_target_player = SimTypes.PlayerId.P2
			return {"action": "handover", "target_player": SimTypes.PlayerId.P2}
		else:
			return {"action": "resolve", "p1_plan": clone_plan(p1_locked_plan), "p2_plan": clone_plan(draft_plan)}
	elif mode == MODE_SOLO_AI:
		return {"action": "await_ai", "p1_plan": clone_plan(draft_plan)}
	else:
		return {"action": "resolve", "p1_plan": clone_plan(draft_plan), "p2_plan": [] as Array[TurnCommand]}


func apply_resolution(p1_plan: Array, p2_plan: Array) -> RoundResult:
	var fp: int = tutorial_fixed_parity if mode == MODE_TUTORIAL else -1
	var res: RoundResult = Simulation.resolve_round_plans(state, p1_plan, p2_plan, balance, true, fp)
	stats_tracker["rounds_played"] = int(stats_tracker.get("rounds_played", 0)) + 1
	for ev: SimEvent in res.events:
		match ev.kind:
			SimTypes.EventKind.EROSION:
				stats_tracker["rivers_carved"] = int(stats_tracker["rivers_carved"]) + 1
			SimTypes.EventKind.BUND_BREAK:
				stats_tracker["bunds_broken"] = int(stats_tracker["bunds_broken"]) + 1
			SimTypes.EventKind.FIELD_FLOOD:
				stats_tracker["floods"] = int(stats_tracker["floods"]) + 1
	if mode == MODE_TUTORIAL:
		tutorial_progress = TutorialLoader.update_progress(tutorial_progress, res.state, res.events)
		tutorial_won = TutorialLoader.evaluate_tutorial_win(res.state, res.events, tutorial_win_condition, balance, tutorial_progress)
		if not tutorial_won and res.state.round_index > tutorial_max_rounds:
			tutorial_failed = true
	state = res.state
	draft_plan.clear()
	p1_locked_plan.clear()
	current_player = SimTypes.PlayerId.P1
	return res


func after_playback(res: RoundResult) -> String:
	if mode == MODE_TUTORIAL:
		if tutorial_won:
			return "tutorial_win"
		if tutorial_failed:
			return "tutorial_retry"
		return "planning"
	if (res != null and res.finished) or (state != null and state.finished):
		return "result"
	if mode == MODE_PASS_AND_PLAY:
		current_player = SimTypes.PlayerId.P1
		handover_active = true
		handover_target_player = SimTypes.PlayerId.P1
		return "handover"
	return "planning"


func to_save_dict() -> Dictionary:
	var locked_arr: Array[Dictionary] = []
	for c: TurnCommand in p1_locked_plan:
		locked_arr.append(c.to_dict())
	var draft_arr: Array[Dictionary] = []
	for c: TurnCommand in draft_plan:
		draft_arr.append(c.to_dict())
	return {
		"mode": mode,
		"difficulty": difficulty,
		"map_id": map_id,
		"map_path": map_path,
		"rng_seed": rng_seed,
		"current_player": current_player,
		"p1_locked_plan": locked_arr,
		"draft_plan": draft_arr,
		"handover_active": handover_active,
		"stats_tracker": stats_tracker.duplicate(true),
		"state": state.to_dict() if state != null else {},
	}


func load_from_save_dict(d: Dictionary, p_balance: BalanceConfig) -> bool:
	var st_raw: Variant = d.get("state", null)
	if not (st_raw is Dictionary) or (st_raw as Dictionary).is_empty():
		return false
	mode = str(d.get("mode", MODE_PASS_AND_PLAY))
	if mode == MODE_TUTORIAL:
		return false
	balance = p_balance.clone()
	difficulty = str(d.get("difficulty", "easy"))
	map_id = str(d.get("map_id", ""))
	map_path = str(d.get("map_path", ""))
	rng_seed = int(d.get("rng_seed", 12345))
	state = GameState.from_dict(st_raw as Dictionary)
	current_player = int(d.get("current_player", SimTypes.PlayerId.P1))

	p1_locked_plan.clear()
	for item: Variant in d.get("p1_locked_plan", []):
		if item is Dictionary:
			p1_locked_plan.append(TurnCommand.from_dict(item as Dictionary))
	draft_plan.clear()
	for item: Variant in d.get("draft_plan", []):
		if item is Dictionary:
			draft_plan.append(TurnCommand.from_dict(item as Dictionary))

	var was_h: bool = bool(d.get("handover_active", false))
	handover_active = (mode == MODE_PASS_AND_PLAY and (was_h or not p1_locked_plan.is_empty()))
	handover_target_player = current_player
	preview_active = false
	preview_result = null
	var tr: Variant = d.get("stats_tracker", {})
	if tr is Dictionary:
		stats_tracker = (tr as Dictionary).duplicate(true)
	return true
