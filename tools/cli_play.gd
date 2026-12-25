extends SceneTree
## Interactive headless CLI playtest harness for Monsoon Lines.
##
## Usage:
##   godot --headless --path /home/antigravity/monsoon_lines -s tools/cli_play.gd
##   godot --headless --path /home/antigravity/monsoon_lines -s tools/cli_play.gd -- --map=split_gorge --seed=42 --auto-rounds=3
##
## Commands (per player turn):
##   dig <r> <c>     Queue DIG (-1) on row r, col c
##   raise <r> <c>   Queue RAISE (+1) on row r, col c
##   undo            Remove last queued action
##   preview         Preview your queued actions assuming opponent passes
##   submit          Lock in queued actions (when count == actions_per_round)
##   pass            Fill remaining slots with no-op (smoke/testing) or skip
##   auto            Auto-pick valid actions for both players and resolve round
##   show            Re-print ASCII board
##   quit            Exit harness

var balance: BalanceConfig = null
var map_def: MapDefinition = null
var state: GameState = null


func _init() -> void:
	balance = DataLoader.load_balance()
	var map_name: String = "twin_terraces"
	var rng_seed: int = 12345
	var auto_rounds: int = 0

	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for arg: String in args:
		if arg.begins_with("--map="):
			map_name = arg.substr(6)
		elif arg.begins_with("--seed="):
			rng_seed = int(arg.substr(7))
		elif arg.begins_with("--auto-rounds="):
			auto_rounds = int(arg.substr(14))

	var map_path: String = map_name if map_name.ends_with(".json") else "res://data/maps/%s.json" % map_name
	map_def = DataLoader.load_map(map_path)
	if map_def == null:
		printerr("Failed to load map: %s" % map_path)
		quit(1)
		return

	state = map_def.create_initial_state(balance, rng_seed)
	print("Monsoon Lines CLI Playtest (map=%s, seed=%d)" % [map_def.map_id, rng_seed])
	print(AsciiRenderer.render(state, balance))

	if auto_rounds > 0:
		for _i: int in range(auto_rounds):
			if state.finished:
				break
			var p1_acts: Array[PlayerAction] = _pick_simple_actions(state, SimTypes.PlayerId.P1)
			var p2_acts: Array[PlayerAction] = _pick_simple_actions(state, SimTypes.PlayerId.P2)
			var res: RoundResult = Simulation.resolve_round(state, p1_acts, p2_acts, balance, true)
			_print_round_summary(res)
			state = res.state
			print(AsciiRenderer.render(state, balance))
		quit(0)
		return

	_interactive_loop()
	quit(0)


func _interactive_loop() -> void:
	var active_player: int = SimTypes.PlayerId.P1
	var p1_acts: Array[PlayerAction] = []
	var p2_acts: Array[PlayerAction] = []
	var required: int = state.get_actions_per_round(balance)

	print("\nEnter commands (dig r c | raise r c | undo | preview | submit | auto | show | quit):")
	while not state.finished:
		var queued: Array[PlayerAction] = p1_acts if active_player == SimTypes.PlayerId.P1 else p2_acts
		print("P%d [%d/%d actions]> " % [active_player, queued.size(), required])
		var line: String = OS.read_string_from_stdin(1024).strip_edges()
		if line == "":
			print("EOF reached; exiting.")
			return
		var parts: PackedStringArray = line.split(" ", false)
		var cmd: String = parts[0].to_lower()

		if cmd == "quit" or cmd == "q":
			return
		elif cmd == "show":
			print(AsciiRenderer.render(state, balance))
		elif cmd == "undo":
			if not queued.is_empty():
				queued.pop_back()
		elif cmd == "dig" or cmd == "raise":
			if parts.size() < 3:
				print("Usage: %s <row> <col>" % cmd)
				continue
			var r: int = int(parts[1])
			var c: int = int(parts[2])
			if not state.is_in_bounds(r, c):
				print("Out of bounds: (%d, %d)" % [r, c])
				continue
			var idx: int = state.get_idx(r, c)
			var kind: int = SimTypes.ActionKind.DIG if cmd == "dig" else SimTypes.ActionKind.RAISE
			if not Simulation.is_legal_soil_target(state, idx):
				print("Tile (%d, %d) is not mutable SOIL." % [r, c])
				continue
			queued.append(PlayerAction.new(idx, kind))
		elif cmd == "preview":
			var prev: RoundResult = Simulation.preview_round(state, active_player, queued, balance)
			print("--- PREVIEW ---")
			print(AsciiRenderer.render(prev.state, balance))
		elif cmd == "auto":
			var a1: Array[PlayerAction] = _pick_simple_actions(state, SimTypes.PlayerId.P1)
			var a2: Array[PlayerAction] = _pick_simple_actions(state, SimTypes.PlayerId.P2)
			var res: RoundResult = Simulation.resolve_round(state, a1, a2, balance, true)
			_print_round_summary(res)
			state = res.state
			p1_acts.clear()
			p2_acts.clear()
			active_player = SimTypes.PlayerId.P1
			print(AsciiRenderer.render(state, balance))
		elif cmd == "submit":
			var check: Dictionary = Simulation.validate_actions(state, active_player, queued, balance)
			if not bool(check["ok"]):
				print("Invalid actions: %s" % str(check["error"]))
				continue
			if active_player == SimTypes.PlayerId.P1:
				active_player = SimTypes.PlayerId.P2
			else:
				var res: RoundResult = Simulation.resolve_round(state, p1_acts, p2_acts, balance, true)
				_print_round_summary(res)
				state = res.state
				p1_acts.clear()
				p2_acts.clear()
				active_player = SimTypes.PlayerId.P1
				print(AsciiRenderer.render(state, balance))
		elif cmd == "pass":
			if active_player == SimTypes.PlayerId.P1:
				active_player = SimTypes.PlayerId.P2
			else:
				var res: RoundResult = Simulation.resolve_round(state, p1_acts, p2_acts, balance, true)
				_print_round_summary(res)
				state = res.state
				p1_acts.clear()
				p2_acts.clear()
				active_player = SimTypes.PlayerId.P1
				print(AsciiRenderer.render(state, balance))
		else:
			print("Unknown command: %s" % cmd)


func _pick_simple_actions(s: GameState, player: int) -> Array[PlayerAction]:
	var rng := RandomNumberGenerator.new()
	rng.seed = s.rng_seed + s.round_index * 101 + player * 17
	var required: int = s.get_actions_per_round(balance)
	var pool: PackedInt32Array = PackedInt32Array()
	var r_start: int = s.grid_height / 2 if player == SimTypes.PlayerId.P1 else 0
	var r_end: int = s.grid_height if player == SimTypes.PlayerId.P1 else s.grid_height / 2
	for r: int in range(r_start, r_end):
		for c: int in range(s.width):
			var idx: int = s.get_idx(r, c)
			if Simulation.is_legal_soil_target(s, idx):
				pool.append(idx)
	var out: Array[PlayerAction] = []
	var used: Dictionary = {}
	while out.size() < required and used.size() < pool.size():
		var pick: int = pool[rng.randi_range(0, pool.size() - 1)]
		if used.has(pick):
			continue
		used[pick] = true
		var kind: int = SimTypes.ActionKind.DIG if rng.randi_range(0, 1) == 0 else SimTypes.ActionKind.RAISE
		out.append(PlayerAction.new(pick, kind))
	return out


func _print_round_summary(res: RoundResult) -> void:
	print("--- Round resolved: rain+%d | flow_steps=%d | drained=%d | consumed=%d | events=%d ---" % [
		res.rain_added,
		res.flow_steps,
		res.drained_this_round,
		res.crops_consumed_this_round,
		res.events.size(),
	])
