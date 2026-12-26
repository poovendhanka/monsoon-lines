extends SceneTree
## Live SceneTree real-input regression test for Monsoon Lines v0.2.1.
## Exercises the actual Godot viewport -> GUI -> _unhandled_input -> DioramaCamera
## -> WorldActionBubble -> PlanController pipeline with InputEventScreenTouch,
## InputEventScreenDrag, synthetic emulated mouse events, Preview, Undo, Pinch, and Home cancel.
##
## Run:
##   /home/antigravity/.local/bin/godot --headless --path /home/antigravity/monsoon_lines -s tests/ui/run_diorama_input_test.gd

var _app: DioramaApp = null
var _passed: int = 0
var _failed: int = 0
var _assertions: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	_assertions += 1
	if not cond:
		_failed += 1
		printerr("FAIL  " + msg)


func _record(name: String, fails_before: int) -> void:
	if _failed == fails_before:
		_passed += 1
		print("PASS  " + name)


func _wait_frames(n: int = 3) -> void:
	for _i: int in range(n):
		await process_frame


func _send_touch(index: int, pos: Vector2, pressed: bool, canceled: bool = false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	ev.canceled = canceled
	root.push_input(ev, true)


func _send_drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = rel
	root.push_input(ev, true)


func _send_emulated_mouse(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.device = InputEvent.DEVICE_ID_EMULATION
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.pressed = pressed
	root.push_input(ev, true)


func _find_subviewport_container(node: Node) -> bool:
	if node is SubViewportContainer:
		return true
	for c: Node in node.get_children():
		if _find_subviewport_container(c):
			return true
	return false


func _find_adjacent_soil(s: GameState, player: int, require_dig: bool = false) -> int:
	var pos: int = s.get_farmer_pos(player)
	for nb: int in FlowSolver.get_orthogonal_neighbors(s.width, s.grid_height, pos):
		if s.tile_type[nb] == SimTypes.TileType.SOIL:
			if not require_dig or s.tile_height[nb] > 0:
				return nb
	return -1


func _find_reachable_distant(s: GameState, player: int) -> int:
	var pos: int = s.get_farmer_pos(player)
	var bfs: Dictionary = Pathfinder.compute_reachable(s, pos, 6, _app.balance)
	var dists: PackedInt32Array = bfs["dist"]
	var best: int = -1
	var best_d: int = 0
	for i: int in range(dists.size()):
		if i != pos and dists[i] >= 2 and dists[i] > best_d:
			best = i
			best_d = dists[i]
	return best


func _run_all() -> void:
	# Match Android portrait viewport size.
	root.size = Vector2i(1080, 1920)
	var scene: PackedScene = load("res://src/ui/diorama_app.tscn")
	_app = scene.instantiate() as DioramaApp
	root.add_child(_app)
	await _wait_frames(5)

	# 1. Architecture: zero SubViewportContainer, direct root-viewport camera input.
	var fb: int = _failed
	_check(not _find_subviewport_container(_app), "no SubViewportContainer anywhere under DioramaApp")
	_check(_app.diorama.diorama_camera.use_external_input, "diorama_camera.use_external_input == true")
	_check(_app._ui_canvas != null and _app._ui_canvas.layer == 1, "UI lives in CanvasLayer layer=1")
	_record("test_root_viewport_architecture", fb)

	# 2. Start Solo match on Twin Terraces.
	fb = _failed
	var md: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	_app.controller.start_solo_ai(md, _app.balance, "easy", "res://data/maps/twin_terraces.json", 42)
	_check(_app.controller.state != null, "start_solo_ai created state")
	_app._enter_gameplay()
	await _wait_frames(4)
	_check(_app._hud_panel.visible, "HUD visible in gameplay")
	_check(_app.diorama.diorama_camera.input_enabled, "camera input enabled in gameplay")
	_check(not _app._is_ui_blocking_camera(), "UI does not block camera during normal gameplay")
	_check(_app._undo_btn.global_position.y > 1650.0, "bottom dock anchored near bottom (undo.y=%.1f)" % _app._undo_btn.global_position.y)
	_record("test_start_solo_match", fb)

	# 3. Touch + 20px thumb jitter (< 32px threshold) on adjacent soil opens WorldActionBubble.
	fb = _failed
	var s: GameState = _app.controller.state
	var adj_soil: int = _find_adjacent_soil(s, SimTypes.PlayerId.P1, true)
	_check(adj_soil >= 0, "found adjacent diggable soil tile")
	var adj_screen: Vector2 = _app.diorama.get_tile_screen_pos(adj_soil)
	_check(adj_screen.x > 40.0 and adj_screen.x < 1040.0 and adj_screen.y > 240.0 and adj_screen.y < 1680.0, "adjacent tile projects on-screen: %s" % str(adj_screen))
	_send_touch(0, adj_screen, true)
	_send_drag(0, adj_screen + Vector2(14.0, 14.0), Vector2(14.0, 14.0)) # ~19.8 px jitter
	_send_touch(0, adj_screen + Vector2(14.0, 14.0), false)
	await _wait_frames(3)
	_check(_app._action_bubble.visible, "WorldActionBubble opened after touch with 20px jitter")
	_check(_app._action_bubble.tile_idx == adj_soil, "WorldActionBubble anchored on tapped tile %d (got %d)" % [adj_soil, _app._action_bubble.tile_idx])
	_record("test_touch_with_jitter_opens_bubble", fb)

	# 4. Synthetic Android emulated mouse events are ignored (no double-fire or bubble switch).
	fb = _failed
	var distant_tile: int = _find_reachable_distant(s, SimTypes.PlayerId.P1)
	_check(distant_tile >= 0, "found reachable distant tile")
	var dist_screen: Vector2 = _app.diorama.get_tile_screen_pos(distant_tile)
	_send_emulated_mouse(dist_screen, true)
	_send_emulated_mouse(dist_screen, false)
	await _wait_frames(2)
	_check(_app._action_bubble.visible and _app._action_bubble.tile_idx == adj_soil, "emulated mouse event ignored without closing/switching bubble")
	_check(int(_app.controller.get_draft_snapshot()["steps_left"]) == 6, "emulated mouse event did not move farmer")
	_record("test_emulated_mouse_ignored", fb)

	# 5. Real touch on Dig button inside WorldActionBubble mutates draft_plan & acts_left & Undo opacity.
	fb = _failed
	await _wait_frames(15) # let bubble scale tween settle
	var dig_btn_pos: Vector2 = _app._action_bubble.get_button_center_screen("DIG")
	_check(dig_btn_pos.x > 0.0 and dig_btn_pos.y > 0.0, "Dig button center on-screen: %s" % str(dig_btn_pos))
	_send_touch(0, dig_btn_pos, true)
	_send_touch(0, dig_btn_pos, false)
	await _wait_frames(3)
	_check(not _app._action_bubble.visible, "bubble closes after real touch on Dig")
	_check(int(_app.controller.get_draft_snapshot()["acts_left"]) == 2, "acts_left decremented to 2 after Dig")
	_check(_app.controller.draft_plan.size() == 1, "draft_plan has 1 command")
	_check(_app._undo_btn.modulate.a > 0.9, "Undo button opaque when draft_plan non-empty")
	_record("test_bubble_dig_action", fb)

	# 6. Undo clears action; empty Undo dims button and shows toast.
	fb = _failed
	_app._on_undo()
	await _wait_frames(2)
	_check(_app.controller.draft_plan.is_empty(), "Undo cleared draft_plan")
	_check(int(_app.controller.get_draft_snapshot()["acts_left"]) == 3, "acts_left restored to 3")
	_check(_app._undo_btn.modulate.a < 0.6, "Undo button dimmed when empty")
	_app._on_undo()
	await _wait_frames(1)
	_check(_app._toast_panel.visible and _app._toast_lbl.text == "Nothing to undo", "empty Undo shows 'Nothing to undo' toast")
	_record("test_undo_and_empty_toast", fb)

	# 7. Real touch on reachable distant tile moves farmer directly.
	fb = _failed
	_send_touch(0, dist_screen, true)
	_send_touch(0, dist_screen, false)
	await _wait_frames(3)
	_check(int(_app.controller.get_draft_snapshot()["steps_left"]) < 6, "touch on distant reachable tile moved farmer (steps_left=%d)" % int(_app.controller.get_draft_snapshot()["steps_left"]))
	_app._on_undo()
	await _wait_frames(2)
	_record("test_touch_distant_tile_moves_farmer", fb)

	# 8. Two-finger pinch changes camera zoom, ignores trailing tap, canceled touch clears _touches.
	fb = _failed
	var cam: DioramaCamera = _app.diorama.diorama_camera
	var dist_before: float = cam._target_dist
	var p1_pos := Vector2(360.0, 900.0)
	var p2_pos := Vector2(720.0, 900.0)
	_send_touch(0, p1_pos, true)
	_send_touch(1, p2_pos, true)
	_send_drag(0, p1_pos - Vector2(120.0, 0.0), Vector2(-120.0, 0.0))
	_send_drag(1, p2_pos + Vector2(120.0, 0.0), Vector2(120.0, 0.0))
	_check(cam._target_dist < dist_before - 1.0, "pinch-out zoomed camera in (%.2f -> %.2f)" % [dist_before, cam._target_dist])
	_send_touch(1, p2_pos + Vector2(120.0, 0.0), false)
	var steps_before: int = int(_app.controller.get_draft_snapshot()["steps_left"])
	_send_touch(0, dist_screen, false) # trailing lift during cooldown
	await _wait_frames(2)
	_check(int(_app.controller.get_draft_snapshot()["steps_left"]) == steps_before, "trailing release after pinch did not emit tap")
	# Canceled touch test
	cam.reset_gestures()
	_send_touch(3, Vector2(500.0, 900.0), true)
	_send_touch(3, Vector2(500.0, 900.0), false, true)
	_check(cam._touches.is_empty(), "canceled touch cleared _touches")
	_check(cam._gesture == DioramaCamera.GestureState.IDLE, "canceled touch returned camera to IDLE")
	cam.reset_to_home(true)
	await _wait_frames(2)
	_record("test_pinch_cooldown_and_cancel", fb)

	# 9. Preview toggle updates label & tapping a tile exits Preview cleanly.
	fb = _failed
	_app._on_toggle_preview()
	await _wait_frames(2)
	_check(_app.controller.preview_active, "Preview active")
	_check((_app._preview_btn_dict["label"] as Label).text == "Edit", "Preview button reads 'Edit' while previewing")
	_check(_app._preview_banner.visible, "Preview banner visible")
	_send_touch(0, adj_screen, true)
	_send_touch(0, adj_screen, false)
	await _wait_frames(2)
	_check(not _app.controller.preview_active, "tapping 3D tile exited Preview cleanly")
	_check((_app._preview_btn_dict["label"] as Label).text == "Preview", "Preview button restored to 'Preview'")
	_record("test_preview_toggle_and_tap_exit", fb)

	# 10. Confirm while previewing closes preview and initiates AI planning cleanly.
	fb = _failed
	_app._on_bubble_dig(adj_soil) # add a valid action or use nudge double-confirm
	_app._on_toggle_preview()
	await _wait_frames(2)
	_check(_app.controller.preview_active, "Preview active before confirm")
	_app._nudge_active = true # bypass unused-actions nudge for direct confirm test
	_app._on_confirm()
	await _wait_frames(1)
	_check(not _app.controller.preview_active, "Confirm closed preview")
	_check(not _app._preview_banner.visible, "Preview banner hidden after Confirm")
	_check(_app._is_ai_thinking() or _app.director.is_playing(), "Confirm started AI planning or playback")
	_record("test_confirm_exits_preview", fb)

	# 11. Returning Home during AI think cancels cleanly with no stale takeover.
	fb = _failed
	_app._show_title()
	await _wait_frames(20)
	_check(_app._title_panel.visible and not _app._hud_panel.visible, "Title screen remained active after Home cancel during AI think")
	_check(_app._ai_pending_gen == -1, "AI pending generation cleared on Home")
	# Ensure worker thread cleanly reaped before next test / exit.
	if _app._ai_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_app._ai_task_id)
		_app._ai_task_id = -1
	_record("test_home_cancel_during_ai_think", fb)

	# 12. Live Tour Beat 1: tapping target tile aims tut_hand at Step button in WorldActionBubble.
	fb = _failed
	_app._start_tutorial_by_path("res://data/tutorials/00_live_tour.json")
	await _wait_frames(3)
	_app.tut_director.advance_beat() # skip WATCH into TRY
	await _wait_frames(2)
	var req: Dictionary = _app.tut_director.get_required_cmd()
	var target_tile: int = -1
	if req.has("r") and req.has("c") and _app.controller.state != null:
		target_tile = _app.controller.state.get_idx(int(req["r"]), int(req["c"]))
	if target_tile >= 0:
		await _wait_frames(15) # let camera glide settle
		var t_pos: Vector2 = _app.diorama.get_tile_screen_pos(target_tile)
		_send_touch(0, t_pos, true)
		_send_touch(0, t_pos, false)
		await _wait_frames(4)
		if _app._action_bubble.visible:
			var step_center: Vector2 = _app._action_bubble.get_button_center_screen("STEP")
			_check(step_center.x > 0.0 and step_center.y > 0.0, "WorldActionBubble Step button center valid: %s" % str(step_center))
			_check(_app.tut_hand.visible, "tut_hand remains visible pointing at Step button")
		else:
			_check(int(_app.controller.get_draft_snapshot()["steps_left"]) < 6, "Live Tour tap either opened bubble or moved farmer")
	else:
		_check(false, "Live Tour Beat 1 required_cmd had valid (r, c): %s" % str(req))
	_record("test_live_tour_hand_guidance", fb)

	print("------------------------------------------------------------")
	print("INPUT TESTS: %d total | %d passed | %d failed | %d assertions" % [_passed + _failed, _passed, _failed, _assertions])
	quit(1 if _failed > 0 else 0)
