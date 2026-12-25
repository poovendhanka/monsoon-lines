class_name MatchController
extends RefCounted
## Pure state-machine controller managing Pass & Play, Solo vs AI, and Tutorial match flows,
## action drafting, non-mutating previews, privacy handover curtains, stats, and save serialization.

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

var current_planning_player: int = SimTypes.PlayerId.P1
var draft_actions: Array[PlayerAction] = []
var p1_locked_actions: Array[PlayerAction] = []

var handover_active: bool = false
var handover_target_player: int = SimTypes.PlayerId.P1
var handover_subtitle: String = ""

var preview_active: bool = false
var preview_result: RoundResult = null
var preview_annotations: Dictionary = {}

var stats_tracker: Dictionary = {
	"rivers_carved": 0,
	"bunds_broken": 0,
	"floods": 0,
	"rounds_played": 0,
}

# Tutorial tracking
var tutorial_id: String = ""
var tutorial_order: int = 0
var tutorial_path: String = ""
var tutorial_meta: Dictionary = {}
var tutorial_win_condition: Dictionary = {}
var tutorial_progress: Dictionary = {}
var tutorial_won: bool = false
var tutorial_failed: bool = false
var tutorial_fixed_parity: int = -1
var tutorial_max_rounds: int = 1
var _tutorial_bundle_ref: Dictionary = {}


func start_pass_and_play(
	map_def: MapDefinition,
	p_balance: BalanceConfig,
	p_map_path: String = "",
	p_seed: int = -1
) -> void:
	balance = p_balance.clone()
	mode = MODE_PASS_AND_PLAY
	difficulty = "none"
	map_id = map_def.map_id
	map_path = p_map_path
	rng_seed = p_seed if p_seed >= 0 else int(Time.get_unix_time_from_system()) & 0x7FFFFFFF
	state = map_def.create_initial_state(balance, rng_seed)
	_reset_match_runtime()


func start_solo_ai(
	map_def: MapDefinition,
	p_balance: BalanceConfig,
	p_difficulty: String = "easy",
	p_map_path: String = "",
	p_seed: int = -1
) -> void:
	balance = p_balance.clone()
	mode = MODE_SOLO_AI
	difficulty = "hard" if p_difficulty == "hard" else "easy"
	map_id = map_def.map_id
	map_path = p_map_path
	rng_seed = p_seed if p_seed >= 0 else int(Time.get_unix_time_from_system()) & 0x7FFFFFFF
	state = map_def.create_initial_state(balance, rng_seed)
	_reset_match_runtime()


func start_tutorial(tut_bundle: Dictionary, p_balance: BalanceConfig, p_path: String = "") -> bool:
	var map_def: MapDefinition = tut_bundle.get("map_def", null) as MapDefinition
	if map_def == null:
		return false
	balance = p_balance.clone()
	mode = MODE_TUTORIAL
	difficulty = "none"
	_tutorial_bundle_ref = tut_bundle
	tutorial_path = p_path
	var meta: Dictionary = tut_bundle.get("meta", {})
	tutorial_meta = meta.duplicate(true)
	tutorial_id = str(meta.get("id", map_def.map_id))
	tutorial_order = int(meta.get("order", 1))
	tutorial_win_condition = (tut_bundle.get("win_condition", {}) as Dictionary).duplicate(true)
	tutorial_fixed_parity = int(meta.get("fixed_parity", 0))
	tutorial_max_rounds = maxi(1, int(meta.get("max_rounds", 1)))
	tutorial_won = false
	tutorial_failed = false
	map_id = map_def.map_id
	map_path = p_path
	rng_seed = 4242
	if ResourceLoader.exists("res://src/data/tutorial_loader.gd"):
		var tl: GDScript = load("res://src/data/tutorial_loader.gd")
		tutorial_progress = tl.call("create_progress")
		state = tl.call("create_initial_state", tut_bundle, balance, rng_seed)
	else:
		tutorial_progress = {}
		state = map_def.create_initial_state(balance, rng_seed)
	_reset_match_runtime()
	return true


func _reset_match_runtime() -> void:
	current_planning_player = SimTypes.PlayerId.P1
	draft_actions.clear()
	p1_locked_actions.clear()
	handover_active = false
	handover_target_player = SimTypes.PlayerId.P1
	handover_subtitle = ""
	preview_active = false
	preview_result = null
	preview_annotations = {}
	stats_tracker = {
		"rivers_carved": 0,
		"bunds_broken": 0,
		"floods": 0,
		"rounds_played": 0,
	}


func required_actions() -> int:
	if state == null:
		return balance.actions_per_round
	return state.get_actions_per_round(balance)


func get_draft_action_at(tile_idx: int) -> int:
	for a: PlayerAction in draft_actions:
		if a.tile_idx == tile_idx:
			return a.kind
	return 0


func set_draft_action(tile_idx: int, kind: int) -> Dictionary:
	if state == null or state.finished:
		return {"ok": false, "error": "match_finished"}
	if not Simulation.is_legal_soil_target(state, tile_idx):
		return {"ok": false, "error": "not_soil"}
	if kind != SimTypes.ActionKind.DIG and kind != SimTypes.ActionKind.RAISE:
		return {"ok": false, "error": "invalid_kind"}

	# Allow replacing an existing action on the same tile cleanly.
	for i: int in range(draft_actions.size()):
		if draft_actions[i].tile_idx == tile_idx:
			draft_actions[i].kind = kind
			return {"ok": true, "error": ""}

	if draft_actions.size() >= required_actions():
		return {"ok": false, "error": "action_limit_reached"}

	draft_actions.append(PlayerAction.new(tile_idx, kind))
	return {"ok": true, "error": ""}


func remove_draft_action(tile_idx: int) -> bool:
	for i: int in range(draft_actions.size()):
		if draft_actions[i].tile_idx == tile_idx:
			draft_actions.remove_at(i)
			return true
	return false


func undo_last_action() -> bool:
	if draft_actions.is_empty():
		return false
	draft_actions.pop_back()
	return true


func clear_draft_actions() -> void:
	draft_actions.clear()


func can_confirm() -> bool:
	if state == null or state.finished or handover_active or preview_active:
		return false
	return draft_actions.size() == required_actions()


func get_draft_clone() -> Array[PlayerAction]:
	var copy: Array[PlayerAction] = []
	for a: PlayerAction in draft_actions:
		copy.append(a.clone())
	return copy


func build_preview() -> Dictionary:
	if state == null:
		return {"ok": false, "error": "no_state"}
	var fixed_p: int = tutorial_fixed_parity if mode == MODE_TUTORIAL else -1
	var res: RoundResult = Simulation.preview_round(state, current_planning_player, draft_actions, balance, fixed_p)
	preview_active = true
	preview_result = res
	preview_annotations = compute_preview_annotations(state, res)
	return {
		"ok": true,
		"result": res,
		"annotations": preview_annotations,
	}


func close_preview() -> void:
	preview_active = false
	preview_result = null
	preview_annotations = {}


func confirm_current_player() -> Dictionary:
	if state == null or state.finished:
		return {"action": "error", "error": "match_finished"}
	var check: Dictionary = Simulation.validate_actions(state, current_planning_player, draft_actions, balance)
	if not bool(check.get("ok", false)):
		return {"action": "error", "error": str(check.get("error", "invalid_actions"))}

	preview_active = false
	preview_result = null
	preview_annotations = {}

	if mode == MODE_PASS_AND_PLAY:
		if current_planning_player == SimTypes.PlayerId.P1:
			p1_locked_actions = get_draft_clone()
			draft_actions.clear()
			current_planning_player = SimTypes.PlayerId.P2
			handover_active = true
			handover_target_player = SimTypes.PlayerId.P2
			handover_subtitle = "Round %d · P1 Actions Locked" % state.round_index
			return {"action": "handover", "target_player": SimTypes.PlayerId.P2}
		else:
			var p1_copy: Array[PlayerAction] = []
			for a: PlayerAction in p1_locked_actions:
				p1_copy.append(a.clone())
			var p2_copy: Array[PlayerAction] = get_draft_clone()
			return {"action": "resolve", "p1_actions": p1_copy, "p2_actions": p2_copy}

	elif mode == MODE_SOLO_AI:
		var p1_ai_copy: Array[PlayerAction] = get_draft_clone()
		return {"action": "await_ai", "p1_actions": p1_ai_copy}

	else: # MODE_TUTORIAL
		var p1_tut_copy: Array[PlayerAction] = get_draft_clone()
		return {"action": "resolve", "p1_actions": p1_tut_copy, "p2_actions": []}


func apply_resolution(p1_actions: Array, p2_actions: Array) -> RoundResult:
	var fixed_p: int = tutorial_fixed_parity if mode == MODE_TUTORIAL else -1
	var res: RoundResult = Simulation.resolve_round(state, p1_actions, p2_actions, balance, true, fixed_p)
	_accumulate_stats(res.events)

	if mode == MODE_TUTORIAL:
		_update_tutorial_outcome(res.state, res.events)

	state = res.state
	draft_actions.clear()
	p1_locked_actions.clear()
	current_planning_player = SimTypes.PlayerId.P1
	return res


func _accumulate_stats(events: Array[SimEvent]) -> void:
	stats_tracker["rounds_played"] = int(stats_tracker.get("rounds_played", 0)) + 1
	for ev: SimEvent in events:
		match ev.kind:
			SimTypes.EventKind.EROSION:
				stats_tracker["rivers_carved"] = int(stats_tracker.get("rivers_carved", 0)) + 1
			SimTypes.EventKind.BUND_BREAK:
				stats_tracker["bunds_broken"] = int(stats_tracker.get("bunds_broken", 0)) + 1
			SimTypes.EventKind.FIELD_FLOOD:
				stats_tracker["floods"] = int(stats_tracker.get("floods", 0)) + 1


func _update_tutorial_outcome(next_state: GameState, events: Array[SimEvent]) -> void:
	# Dynamically use TutorialLoader when available from content-audio module.
	if ResourceLoader.exists("res://src/data/tutorial_loader.gd"):
		var script_res: Variant = load("res://src/data/tutorial_loader.gd")
		if script_res is GDScript:
			var tl: GDScript = script_res
			if tl.has_method("update_progress"):
				tutorial_progress = tl.call("update_progress", tutorial_progress, next_state, events)
			if tl.has_method("evaluate_tutorial_win"):
				tutorial_won = bool(tl.call("evaluate_tutorial_win", next_state, events, tutorial_win_condition, balance, tutorial_progress))
	else:
		# Fallback minimal check if TutorialLoader not yet present.
		tutorial_won = next_state.get_watered_field_count(SimTypes.PlayerId.P1, balance) > 0 or next_state.harvests[0] > 0

	if not tutorial_won and next_state.round_index > tutorial_max_rounds:
		tutorial_failed = true


func finish_round_playback(res: RoundResult) -> String:
	if mode == MODE_TUTORIAL:
		if tutorial_won:
			return "tutorial_win"
		if tutorial_failed:
			return "tutorial_retry"
		return "planning"

	if res != null and res.finished:
		return "result"
	if state != null and state.finished:
		return "result"

	if mode == MODE_PASS_AND_PLAY:
		current_planning_player = SimTypes.PlayerId.P1
		handover_active = true
		handover_target_player = SimTypes.PlayerId.P1
		handover_subtitle = "Round %d · New Monsoon Forecast" % state.round_index
		return "handover"

	current_planning_player = SimTypes.PlayerId.P1
	return "planning"


func raise_privacy_mask() -> bool:
	if mode != MODE_PASS_AND_PLAY or state == null or state.finished:
		return false
	handover_active = true
	handover_target_player = current_planning_player
	handover_subtitle = "Survey Folio Sealed · Resume Draft"
	return true


func dismiss_handover() -> void:
	handover_active = false


func get_tutorial_highlight_indices() -> Array[int]:
	var out: Array[int] = []
	if mode != MODE_TUTORIAL or state == null:
		return out
	var raw_hl: Variant = tutorial_meta.get("highlight_tiles", [])
	if raw_hl is Array:
		for item: Variant in raw_hl:
			if item is Dictionary:
				var d: Dictionary = item
				var r: int = int(d.get("r", d.get("row", -1)))
				var c: int = int(d.get("c", d.get("col", -1)))
				if state.is_in_bounds(r, c):
					out.append(state.get_idx(r, c))
	return out


func to_save_dict() -> Dictionary:
	var p1_locked: Array[Dictionary] = []
	for a: PlayerAction in p1_locked_actions:
		p1_locked.append(a.to_dict())
	var drafts: Array[Dictionary] = []
	for a: PlayerAction in draft_actions:
		drafts.append(a.to_dict())
	return {
		"mode": mode,
		"difficulty": difficulty,
		"map_id": map_id,
		"map_path": map_path,
		"rng_seed": rng_seed,
		"current_planning_player": current_planning_player,
		"p1_locked_actions": p1_locked,
		"draft_actions": drafts,
		"handover_active": handover_active,
		"stats_tracker": stats_tracker.duplicate(true),
		"state": state.to_dict() if state != null else {},
	}


func load_from_save_dict(d: Dictionary, p_balance: BalanceConfig) -> bool:
	var st_raw: Variant = d.get("state", null)
	if not (st_raw is Dictionary) or (st_raw as Dictionary).is_empty():
		return false
	balance = p_balance.clone()
	mode = str(d.get("mode", MODE_PASS_AND_PLAY))
	if mode == MODE_TUTORIAL:
		return false
	difficulty = str(d.get("difficulty", "easy"))
	map_id = str(d.get("map_id", ""))
	map_path = str(d.get("map_path", ""))
	rng_seed = int(d.get("rng_seed", 12345))
	state = GameState.from_dict(st_raw as Dictionary)
	current_planning_player = int(d.get("current_planning_player", SimTypes.PlayerId.P1))

	p1_locked_actions.clear()
	var locked_raw: Variant = d.get("p1_locked_actions", [])
	if locked_raw is Array:
		for item: Variant in locked_raw:
			if item is Dictionary:
				p1_locked_actions.append(PlayerAction.from_dict(item as Dictionary))

	draft_actions.clear()
	var draft_raw: Variant = d.get("draft_actions", [])
	if draft_raw is Array:
		for item: Variant in draft_raw:
			if item is Dictionary:
				draft_actions.append(PlayerAction.from_dict(item as Dictionary))

	# On resume of Pass & Play, always mask if P1 already locked actions or handover was open.
	var was_handover: bool = bool(d.get("handover_active", false))
	handover_active = (mode == MODE_PASS_AND_PLAY and (was_handover or not p1_locked_actions.is_empty()))
	handover_target_player = current_planning_player
	handover_subtitle = "Round %d · Resumed Folio" % state.round_index
	preview_active = false
	preview_result = null
	preview_annotations = {}

	var tracker_raw: Variant = d.get("stats_tracker", {})
	if tracker_raw is Dictionary:
		stats_tracker = (tracker_raw as Dictionary).duplicate(true)
	return true


static func compute_preview_annotations(before: GameState, result: RoundResult) -> Dictionary:
	var eroded: Array[int] = []
	var stressed: Array[int] = []
	var broken: Array[int] = []
	var outcomes: Dictionary = {}

	for ev: SimEvent in result.events:
		match ev.kind:
			SimTypes.EventKind.EROSION:
				if not eroded.has(ev.to_idx):
					eroded.append(ev.to_idx)
			SimTypes.EventKind.BUND_STRESS:
				if not stressed.has(ev.to_idx):
					stressed.append(ev.to_idx)
			SimTypes.EventKind.BUND_BREAK:
				if not broken.has(ev.to_idx):
					broken.append(ev.to_idx)
			SimTypes.EventKind.FIELD_GROW:
				outcomes[ev.to_idx] = "+1↑"
			SimTypes.EventKind.FIELD_HARVEST:
				outcomes[ev.to_idx] = "HARVEST★"
			SimTypes.EventKind.FIELD_DRY:
				outcomes[ev.to_idx] = "-1↓"
			SimTypes.EventKind.FIELD_FLOOD:
				outcomes[ev.to_idx] = "FLOOD×"

	# Also keep base water reference for ghost diffing
	var base_w: PackedInt32Array = before.water.duplicate() if before != null else PackedInt32Array()
	return {
		"erosion": eroded,
		"bund_stress": stressed,
		"bund_break": broken,
		"field_outcomes": outcomes,
		"base_water": base_w,
	}
