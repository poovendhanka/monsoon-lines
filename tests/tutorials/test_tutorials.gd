extends RefCounted
## Verification tests for all authored tutorial puzzles and TutorialLoader.


func _load_bal() -> BalanceConfig:
	return DataLoader.load_balance()


func _replay_tutorial(
	tut: Dictionary,
	balance: BalanceConfig,
	solution_rounds: Array
) -> Dictionary:
	var state: GameState = TutorialLoader.create_initial_state(tut, balance, 12345)
	var meta: Dictionary = tut["meta"]
	var max_rounds: int = int(meta["max_rounds"])
	var fixed_parity: int = int(meta["fixed_parity"])
	var progress: Dictionary = TutorialLoader.create_progress()
	var won: bool = false
	var all_events: Array[SimEvent] = []
	var errors: Array[String] = []

	for r_idx: int in range(max_rounds):
		var step: Array = []
		if r_idx < solution_rounds.size():
			step = solution_rounds[r_idx]
		var actions: Array[PlayerAction] = TutorialLoader.actions_from_step(step, state.width)
		if not actions.is_empty():
			var val: Dictionary = Simulation.validate_actions(state, SimTypes.PlayerId.P1, actions, balance)
			if not bool(val["ok"]):
				errors.append("round %d illegal action: %s" % [r_idx + 1, str(val["error"])])
		var res: RoundResult = Simulation.resolve_round(state, actions, [], balance, true, fixed_parity)
		state = res.state
		for ev: SimEvent in res.events:
			all_events.append(ev)
		progress = TutorialLoader.update_progress(progress, state, res.events)
		won = TutorialLoader.evaluate_tutorial_win(state, res.events, tut["win_condition"], balance, progress)

	return {
		"won": won,
		"state": state,
		"events": all_events,
		"progress": progress,
		"errors": errors,
	}


func test_list_tutorials_returns_four_sorted(t: RefCounted) -> void:
	var list: Array[Dictionary] = TutorialLoader.list_tutorials()
	t.assert_eq(list.size(), 4, "expected 4 tutorials in res://data/tutorials")
	var expected_ids: Array[String] = [
		"01_dig_and_flow",
		"02_rain_and_harvest",
		"03_erosion_channels",
		"04_bund_break",
	]
	for i: int in range(mini(list.size(), expected_ids.size())):
		t.assert_eq(int(list[i]["order"]), i + 1, "tutorial order matches index")
		t.assert_eq(str(list[i]["id"]), expected_ids[i], "tutorial id matches expected")
		t.assert_true(str(list[i]["title"]) != "", "tutorial title non-empty")
		t.assert_true(str(list[i]["rule_tag"]) != "", "tutorial rule_tag non-empty")


func test_all_tutorials_schema_and_replay(t: RefCounted) -> void:
	var balance: BalanceConfig = _load_bal()
	var list: Array[Dictionary] = TutorialLoader.list_tutorials()
	t.assert_eq(list.size(), 4, "4 tutorials present")

	for entry: Dictionary in list:
		var path: String = str(entry["path"])
		var tut: Dictionary = TutorialLoader.load_tutorial(path)
		var id: String = str(entry["id"])
		t.assert_true(bool(tut["ok"]), "%s loads ok: %s" % [id, str(tut.get("error", ""))])
		if not bool(tut["ok"]):
			continue

		var meta: Dictionary = tut["meta"]
		t.assert_true(str(meta["subtitle"]) != "", "%s has subtitle" % id)
		t.assert_true(str(meta["hint_text"]) != "", "%s has hint_text" % id)
		t.assert_gt((meta["highlight_tiles"] as Array).size(), 0, "%s has highlight_tiles" % id)
		var map_def: MapDefinition = tut["map_def"]
		t.assert_eq(map_def.width, balance.grid_width, "%s width=8" % id)
		t.assert_eq(map_def.grid_height, balance.grid_height, "%s height=10" % id)
		t.assert_eq(map_def.rain_mode, "authored", "%s uses authored rain" % id)

		# 1. Golden solution MUST pass with legal actions.
		var golden_out: Dictionary = _replay_tutorial(tut, balance, tut["golden_solution"])
		t.assert_eq((golden_out["errors"] as Array).size(), 0, "%s golden actions legal: %s" % [id, str(golden_out["errors"])])
		if not bool(golden_out["won"]):
			var ev_dump: Array[String] = []
			for ev: SimEvent in golden_out["events"]:
				ev_dump.append("%s(%d->%d)" % [SimTypes.event_kind_name(ev.kind), ev.from_idx, ev.to_idx])
			print("DEBUG %s golden failed! progress=%s events=%s" % [id, str(golden_out["progress"]), str(ev_dump)])
		t.assert_true(bool(golden_out["won"]), "%s golden_solution MUST win" % id)

		# 2. Empty/no-op solution MUST fail without errors.
		var noop_rounds: Array = []
		for _i: int in range(int(meta["max_rounds"])):
			noop_rounds.append([])
		var noop_out: Dictionary = _replay_tutorial(tut, balance, noop_rounds)
		if bool(noop_out["won"]):
			print("DEBUG %s noop unexpectedly won! progress=%s" % [id, str(noop_out["progress"])])
		t.assert_false(bool(noop_out["won"]), "%s no-op MUST NOT win" % id)

		# 3. Wrong solution MUST fail cleanly (legal actions, no crash, no win).
		var wrong_out: Dictionary = _replay_tutorial(tut, balance, tut["wrong_solution"])
		t.assert_eq((wrong_out["errors"] as Array).size(), 0, "%s wrong actions legal: %s" % [id, str(wrong_out["errors"])])
		if bool(wrong_out["won"]):
			print("DEBUG %s wrong unexpectedly won! progress=%s" % [id, str(wrong_out["progress"])])
		t.assert_false(bool(wrong_out["won"]), "%s wrong_solution MUST NOT win" % id)


func test_tutorial_3_erosion_lowers_tile_height(t: RefCounted) -> void:
	var balance: BalanceConfig = _load_bal()
	var tut: Dictionary = TutorialLoader.load_tutorial("res://data/tutorials/03_erosion_channels.json")
	var init_state: GameState = TutorialLoader.create_initial_state(tut, balance)
	var gate_idx: int = init_state.get_idx(3, 3)
	t.assert_eq(int(init_state.tile_height[gate_idx]), 3, "gate starts at height 3")

	# Round 1: DIG (3,3) -> 2, erosion carves 2 -> 1.
	var r1_actions: Array[PlayerAction] = TutorialLoader.actions_from_step(tut["golden_solution"][0], init_state.width)
	var r1: RoundResult = Simulation.resolve_round(init_state, r1_actions, [], balance, true, 0)
	t.assert_eq(int(r1.outflow_counts[gate_idx]), 3, "3 water units pass through gate (3,3) in round 1")
	t.assert_eq(int(r1.state.tile_height[gate_idx]), 1, "gate (3,3) carved permanently from 2 -> 1 by erosion")

	# Round 2: RAISE (4,4) closes side drain -> paddy harvests.
	var r2_actions: Array[PlayerAction] = TutorialLoader.actions_from_step(tut["golden_solution"][1], init_state.width)
	var r2: RoundResult = Simulation.resolve_round(r1.state, r2_actions, [], balance, true, 0)
	t.assert_eq(r2.state.harvests[0], 1, "P1 harvests 1 crop in round 2")


func test_tutorial_4_cracked_bund_breaks_on_noop_and_raise(t: RefCounted) -> void:
	var balance: BalanceConfig = _load_bal()
	var tut: Dictionary = TutorialLoader.load_tutorial("res://data/tutorials/04_bund_break.json")
	var init_state: GameState = TutorialLoader.create_initial_state(tut, balance)
	var bund_idx: int = init_state.get_idx(4, 3)
	t.assert_true(init_state.is_bund(bund_idx), "(4,3) starts as a structural bund")
	t.assert_eq(int(init_state.bund_pressure[bund_idx]), 1, "(4,3) starts cracked at pressure 1/2")

	var noop_res: RoundResult = Simulation.resolve_round(init_state, [], [], balance, true, 0)
	t.assert_eq(int(noop_res.state.tile_height[bund_idx]), 0, "no-op causes cracked bund to collapse 2->0")

	var wrong_actions: Array[PlayerAction] = TutorialLoader.actions_from_step(tut["wrong_solution"][0], init_state.width)
	var wrong_res: RoundResult = Simulation.resolve_round(init_state, wrong_actions, [], balance, true, 0)
	t.assert_eq(int(wrong_res.state.tile_height[bund_idx]), 1, "raising cracked bund still collapses 3->1")

	var golden_actions: Array[PlayerAction] = TutorialLoader.actions_from_step(tut["golden_solution"][0], init_state.width)
	var golden_res: RoundResult = Simulation.resolve_round(init_state, golden_actions, [], balance, true, 0)
	t.assert_eq(int(golden_res.state.tile_height[bund_idx]), 2, "digging spillway keeps bund standing at h=2")
	t.assert_eq(int(golden_res.state.bund_pressure[bund_idx]), 0, "relieving pool resets bund pressure to 0")
	t.assert_eq(golden_res.state.harvests[0], 1, "protected paddy also completes harvest")


func test_audio_manager_loads_all_streams_and_events(t: RefCounted) -> void:
	var am := AudioManager.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(am)
	else:
		am._ready()

	var expected_sfx: Array[String] = [
		"rain_ambient",
		"dig_thud",
		"raise_pat",
		"water_trickle",
		"water_drain",
		"erosion_carve",
		"bund_stress",
		"bund_break",
		"crop_grow",
		"harvest_chime",
		"crop_flood",
		"ui_tap",
		"handover_seal",
	]
	for sfx_name: String in expected_sfx:
		t.assert_true(am.has_sfx(sfx_name), "AudioManager loaded %s" % sfx_name)
	var rain_wav: AudioStream = am._streams.get("rain_ambient", null)
	if rain_wav is AudioStreamWAV:
		var rw: AudioStreamWAV = rain_wav
		t.assert_eq(rw.loop_mode, AudioStreamWAV.LOOP_FORWARD, "rain_ambient uses LOOP_FORWARD")
		t.assert_gt(float(rw.loop_end), 40000.0, "rain_ambient loop_end matches ~4s sample count")

	am.set_sfx_enabled(true)
	am.set_music_enabled(true)
	am.set_rain_intensity(0.6)
	am._process(0.1)
	am.play_sfx("ui_tap", 1.0, -3.0)
	for kind_val: int in [
		SimTypes.EventKind.ACTION_DIG,
		SimTypes.EventKind.ACTION_RAISE,
		SimTypes.EventKind.ACTION_CANCEL,
		SimTypes.EventKind.RAIN_DROP,
		SimTypes.EventKind.WATER_MOVE,
		SimTypes.EventKind.WATER_DRAIN,
		SimTypes.EventKind.EROSION,
		SimTypes.EventKind.BUND_STRESS,
		SimTypes.EventKind.BUND_BREAK,
		SimTypes.EventKind.FIELD_GROW,
		SimTypes.EventKind.FIELD_HARVEST,
		SimTypes.EventKind.FIELD_FLOOD,
		SimTypes.EventKind.GAME_OVER,
	]:
		var ev := SimEvent.new(kind_val, 0, 10, 11, 1, SimTypes.PlayerId.P1, 1, 2)
		am.play_for_event(ev)
	am.set_rain_intensity(0.0)
	am.set_sfx_enabled(false)
	am.set_music_enabled(false)
	t.assert_true(true, "AudioManager event & intensity calls completed cleanly")

	if tree != null and tree.root != null and am.get_parent() == tree.root:
		tree.root.remove_child(am)
	am.free()

