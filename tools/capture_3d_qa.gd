extends SceneTree
## Headless Xvfb GLES3 screenshot capture script for Milestone 4 Vertical Slice visual QA.
## Run: xvfb-run -a godot --path /home/antigravity/monsoon_lines --resolution 1080x1920 -s tools/capture_3d_qa.gd

const OUT_DIR: String = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/461e0ed0-c9c3-4358-9aa9-91ce2dcd0ca4/screenshots_3d"

var _app: DioramaApp = null
var _frame: int = 0
var _phase: int = 0


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var scene: PackedScene = load("res://src/ui/diorama_app.tscn")
	_app = scene.instantiate() as DioramaApp
	root.add_child(_app)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 6:
		return false

	match _phase:
		0:
			# 01: Live sunlit rotating 3D valley Title screen
			_save_shot("01_title_sunlit_3d.png")
			_setup_showcase_gameplay()
			_phase = 1
			_frame = 0
		1:
			# 02: Sunlit Gameplay planning (stepped terracotta, reachable glow, Dig/Raise bubble, farmers, clouds)
			_save_shot("02_gameplay_sunlit_plan.png")
			_setup_monsoon_storm()
			_phase = 2
			_frame = 0
		2:
			# 03: Dark monsoon storm lighting + deep blue swirling water + cracked bund + rain
			_save_shot("03_monsoon_storm_flow.png")
			_setup_closeup_vertical_slice()
			_phase = 3
			_frame = 0
		3:
			# 04: Vertical slice close-up (earth shader + farmer avatar + water ripple/foam + paddy tufts)
			_save_shot("04_closeup_farmer_tile_water.png")
			_setup_live_tour_watch()
			_phase = 4
			_frame = 0
		4:
			# 05: Realtime Live Tour animated tap-hand & speech bubble
			_save_shot("05_live_tour_watch.png")
			print("CAPTURE_DONE:", OUT_DIR)
			quit(0)
			return true
	return false


func _setup_showcase_gameplay() -> void:
	var md: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	_app.controller.start_pass_and_play(md, _app.balance, "res://data/maps/twin_terraces.json", 42)
	var s: GameState = _app.controller.state
	# Dress rich showcase state: water pools, crops at stage 1 & 2, stressed bund!
	s.water[s.get_idx(5, 3)] = 2
	s.water[s.get_idx(5, 4)] = 1
	s.water[s.get_idx(4, 3)] = 3
	s.water[s.get_idx(6, 4)] = 1
	s.tile_height[s.get_idx(5, 2)] = 3 # raised structural bund
	s.bund_pressure[s.get_idx(5, 2)] = 1
	s.crop_stage[s.get_idx(7, 1)] = 1
	s.crop_stage[s.get_idx(8, 2)] = 2
	s.crop_stage[s.get_idx(8, 5)] = 2
	s.crop_stage[s.get_idx(1, 2)] = 1
	s.crop_stage[s.get_idx(1, 5)] = 2
	s.harvests = PackedInt32Array([3, 2])
	s.set_farmer_pos(SimTypes.PlayerId.P1, s.get_idx(7, 3))
	s.set_farmer_pos(SimTypes.PlayerId.P2, s.get_idx(2, 4))
	_app._enter_gameplay()
	_app.diorama.diorama_camera.set_pose(14.0, 48.0, 21.5, Vector3(0.0, 0.35, 0.0), true)
	_app._toggle_cloud_forecast(0)
	_app._on_tile_tapped(s.get_idx(7, 4))


func _setup_monsoon_storm() -> void:
	_app._action_bubble.hide_bubble()
	_app.diorama.water_layer.clear_rain_forecast()
	_app.diorama.path_overlay.clear_all()
	_app.diorama.set_storm_intensity(0.95, true)
	_app._bottom_plan_row.visible = false
	_app._bottom_play_row.visible = true
	_app._event_chip_lbl.text = "Monsoon pouring · Wall cracking!"
	_app.diorama.water_layer.spawn_flow_arc(
		DioramaMetrics.tile_center_pos(_app.controller.state.get_idx(4, 3), _app.controller.state),
		DioramaMetrics.tile_center_pos(_app.controller.state.get_idx(5, 3), _app.controller.state)
	)
	_app.diorama.water_layer.spawn_splash_ring(
		DioramaMetrics.tile_center_pos(_app.controller.state.get_idx(5, 3), _app.controller.state)
	)
	_app.diorama.farmer_p1.set_anim(FarmerAvatar3D.AnimState.DIG, 2.0)
	_app.diorama.diorama_camera.set_pose(-18.0, 46.0, 17.5, Vector3(0.0, 0.45, 0.1), true)


func _setup_closeup_vertical_slice() -> void:
	_app._hud_panel.visible = false
	_app.diorama.set_storm_intensity(0.0, true)
	var s: GameState = _app.controller.state
	# Put P1 farmer on dry terracotta block (6,5) facing rippled deep water (5,4) and cracked bund (5,2)!
	s.water[s.get_idx(6, 5)] = 0
	s.set_farmer_pos(SimTypes.PlayerId.P1, s.get_idx(6, 5))
	s.water[s.get_idx(5, 4)] = 2
	s.water[s.get_idx(5, 3)] = 1
	s.crop_stage[s.get_idx(6, 4)] = 2
	_app.diorama.sync_state(s, true)
	_app.diorama.farmer_p1.set_anim(FarmerAvatar3D.AnimState.DIG, 2.0)
	_app.diorama.farmer_p1.face_toward(DioramaMetrics.tile_center_pos(s.get_idx(5, 4), s))
	var focus: Vector3 = DioramaMetrics.tile_center_pos(s.get_idx(6, 4), s) + Vector3(0.15, 0.30, -0.25)
	_app.diorama.diorama_camera.set_pose(36.0, 34.0, 6.8, focus, true)


func _setup_live_tour_watch() -> void:
	_app._hud_panel.visible = true
	_app._bottom_plan_row.visible = true
	_app._bottom_play_row.visible = false
	_app._start_tutorial_by_path("res://data/tutorials/00_live_tour.json")
	_app.diorama.diorama_camera.set_pose(14.0, 48.0, 17.5, Vector3(-0.3, 0.6, 0.4), true)
	var focus_idx: int = _app.controller.state.get_idx(5, 2)
	_app.tut_hand.point_at_tile(_app.diorama, focus_idx)
	_app.tut_hand._t = 0.35
	_app.tut_hand.queue_redraw()


func _save_shot(filename: String) -> void:
	var img: Image = root.get_texture().get_image()
	var full: String = OUT_DIR.path_join(filename)
	var err: Error = img.save_png(full)
	print("SHOT:", filename, " err=", err, " size=", img.get_width(), "x", img.get_height())
