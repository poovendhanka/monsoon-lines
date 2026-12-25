class_name DioramaApp
extends Control
## Playful, zero-jargon portrait 3D app shell for Monsoon Lines 2.0.
## Full-screen sunlit 3D valley diorama behind tactile diegetic UI cards & overlays.

var save_manager: SaveManager = null
var balance: BalanceConfig = null
var controller: PlanController = null
var diorama: DioramaRoot = null
var director: PlaybackDirector3D = null
var tut_director: TutorialDirector = null
var tut_hand: TutorialHand = null
var audio_manager: AudioManager = null

var _maps_cache: Array[Dictionary] = []
var _tutorials_cache: Array[Dictionary] = []
var _ai_profiles: Dictionary = {}

# Layers
var _ui_layer: Control = null
var _title_panel: Control = null
var _setup_panel: Control = null
var _hud_panel: Control = null
var _handover_panel: Control = null
var _result_panel: Control = null
var _modal_layer: Control = null
var _action_bubble: WorldActionBubble = null

# Dynamic HUD refs
var _p1_basket_lbl: Label = null
var _p2_basket_lbl: Label = null
var _p1_basket_box: PanelContainer = null
var _p2_basket_box: PanelContainer = null
var _round_pill_lbl: Label = null
var _cloud_btns: Array[Button] = []
var _active_cloud_idx: int = -1
var _boot_pips: Array[ColorRect] = []
var _shovel_pips: Array[ColorRect] = []
var _bottom_plan_row: HBoxContainer = null
var _bottom_play_row: HBoxContainer = null
var _event_chip_lbl: Label = null
var _speed_btn: Button = null
var _tour_banner: PanelContainer = null
var _tour_badge_lbl: Label = null
var _tour_text_lbl: Label = null
var _tour_next_btn: Button = null
var _preview_banner: PanelContainer = null
var _handover_title_lbl: Label = null
var _handover_btn: Button = null
var _handover_ready_at: float = 0.0
var _result_title_lbl: Label = null
var _result_score_lbl: Label = null
var _selected_tile: int = -1
var _setup_mode: String = "solo"
var _setup_diff: String = "easy"
var _setup_list: VBoxContainer = null
var _toast_lbl: Label = null
var _toast_timer: float = 0.0
var _ai_task_id: int = -1
var _ai_mutex: Mutex = Mutex.new()
var _ai_ready: bool = false
var _ai_result_plan: Array = []
var _ai_pending_p1: Array[TurnCommand] = []
var _last_round_res: RoundResult = null
var _continue_btn: Button = null
var _nudge_active: bool = false
var _nudge_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	save_manager = SaveManager.new()
	save_manager.load_save()
	balance = DataLoader.load_balance()
	controller = PlanController.new()
	_ai_profiles = AIProfile.load_profiles()

	_load_maps()
	_refresh_tutorials()

	# 3D Diorama world inside full-viewport SubViewportContainer!
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)

	var sv := SubViewport.new()
	sv.handle_input_locally = false
	sv.own_world_3d = false
	sv.msaa_3d = Viewport.MSAA_DISABLED
	svc.add_child(sv)

	diorama = DioramaRoot.new()
	diorama.name = "DioramaRoot"
	sv.add_child(diorama)

	audio_manager = AudioManager.new()
	audio_manager.name = "AudioManager"
	add_child(audio_manager)

	director = PlaybackDirector3D.new()
	director.diorama = diorama
	director.audio_manager = audio_manager
	director.event_step_played.connect(_on_playback_label)
	director.harvest_popped.connect(_on_harvest_popped)
	director.playback_finished.connect(_on_playback_finished)
	add_child(director)

	tut_hand = TutorialHand.new()
	add_child(tut_hand)

	tut_director = TutorialDirector.new()
	tut_director.beat_updated.connect(_on_tour_beat_updated)
	tut_director.tour_finished.connect(_on_tour_finished)
	add_child(tut_director)

	_ui_layer = Control.new()
	_ui_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui_layer)

	_build_title()
	_build_setup()
	_build_hud()
	_build_handover()
	_build_result()
	_build_toast()

	diorama.diorama_camera.tile_tapped.connect(_on_tile_tapped)
	diorama.diorama_camera.camera_moved.connect(func() -> void:
		if _action_bubble != null:
			_action_bubble.hide_bubble()
	)

	# Load first valley immediately for the live sunlit Title background!
	if not _maps_cache.is_empty():
		var m0: MapDefinition = _maps_cache[0]["def"]
		diorama.load_state(m0.create_initial_state(balance, 777), true)
	diorama.diorama_camera.auto_turntable = true
	diorama.diorama_camera.input_enabled = false

	_apply_settings()
	_show_screen(_title_panel)


func _load_maps() -> void:
	_maps_cache.clear()
	for p: String in DataLoader.list_maps():
		var md: MapDefinition = DataLoader.load_map(p)
		if md != null:
			_maps_cache.append({"path": p, "def": md})


func _refresh_tutorials() -> void:
	_tutorials_cache.clear()
	for entry: Dictionary in TutorialLoader.list_tutorials():
		var tid: String = str(entry.get("id", ""))
		_tutorials_cache.append({
			"entry": entry,
			"completed": save_manager.is_live_tour_completed() if tid == "live_tour" else save_manager.is_tutorial_completed(tid),
		})


func _apply_settings() -> void:
	audio_manager.set_sfx_enabled(bool(save_manager.get_setting("sfx_enabled", true)))
	audio_manager.set_music_enabled(bool(save_manager.get_setting("music_enabled", true)))
	diorama.diorama_camera.set_camera_sensitivity(float(save_manager.get_setting("camera_sensitivity", 1.0)))
	var spd: int = int(save_manager.get_setting("anim_speed", 1))
	director.set_speed(float(spd))
	if _speed_btn != null:
		_speed_btn.text = "2×" if spd >= 2 else "1×"


func _make_card_style(bg: Color, border: Color = Color("#3A2E26"), rad: int = 26) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(rad)
	sb.shadow_color = Color(0.1, 0.08, 0.05, 0.24)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 5)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


func _make_btn(text: String, bg: Color, fg: Color, min_h: int = 96, font_sz: int = 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", fg)
	var sb: StyleBoxFlat = _make_card_style(bg, Color("#2D241E"), 24)
	b.add_theme_stylebox_override("normal", sb)
	var sp: StyleBoxFlat = sb.duplicate()
	sp.bg_color = bg.darkened(0.12)
	b.add_theme_stylebox_override("pressed", sp)
	var sd: StyleBoxFlat = sb.duplicate()
	sd.bg_color = Color("#D8CEB8")
	b.add_theme_stylebox_override("disabled", sd)
	b.add_theme_color_override("font_disabled_color", Color("#7C7062"))
	return b


func _build_title() -> void:
	_title_panel = Control.new()
	_title_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_title_panel)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	vbox.offset_left = 72
	vbox.offset_right = -72
	vbox.offset_top = -760
	vbox.offset_bottom = -96
	vbox.add_theme_constant_override("separation", 20)
	_title_panel.add_child(vbox)

	# Title banner floating warmly over the live rotating sunlit valley
	var header_card := PanelContainer.new()
	header_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.97, 0.94, 0.87, 0.92)))
	header_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header_card.offset_left = 64
	header_card.offset_right = -64
	header_card.offset_top = 120
	header_card.offset_bottom = 290
	_title_panel.add_child(header_card)

	var h_v := VBoxContainer.new()
	h_v.alignment = BoxContainer.ALIGNMENT_CENTER
	header_card.add_child(h_v)

	var title := Label.new()
	title.text = "MONSOON LINES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color("#2D241E"))
	h_v.add_child(title)

	var sub := Label.new()
	sub.text = "Walk the terraces · Steer the storm"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color("#5B4C3D"))
	h_v.add_child(sub)

	# Bouncing Live Tour CTA (recommended default #1 for new players!)
	var tour_btn: Button = _make_btn("★  Try Live Tour!", Color("#F2B830"), Color("#2D241E"), 102, 34)
	tour_btn.pressed.connect(func() -> void:
		_tap_sfx()
		_start_tutorial_by_path("res://data/tutorials/00_live_tour.json")
	)
	vbox.add_child(tour_btn)

	_continue_btn = _make_btn("Continue Match", Color("#5F8D3E"), Color("#FFFFFF"), 96, 32)
	_continue_btn.pressed.connect(_on_continue_match)
	_continue_btn.visible = false
	vbox.add_child(_continue_btn)

	var solo_btn: Button = _make_btn("Solo vs AI", Color("#C85A32"), Color("#FFFFFF"), 106, 34)
	solo_btn.pressed.connect(func() -> void:
		_tap_sfx()
		_open_setup("solo")
	)
	vbox.add_child(solo_btn)

	var pnp_btn: Button = _make_btn("Pass & Play", Color("#4A3F7A"), Color("#FFFFFF"), 106, 34)
	pnp_btn.pressed.connect(func() -> void:
		_tap_sfx()
		_open_setup("pnp")
	)
	vbox.add_child(pnp_btn)

	var tut_btn: Button = _make_btn("Tutorials & Watch", Color("#FBF5E8"), Color("#2D241E"), 96, 30)
	tut_btn.pressed.connect(func() -> void:
		_tap_sfx()
		_open_setup("tutorial")
	)
	vbox.add_child(tut_btn)


func _build_setup() -> void:
	_setup_panel = PanelContainer.new()
	_setup_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.96, 0.92, 0.84, 0.96)))
	_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_panel.offset_left = 42
	_setup_panel.offset_right = -42
	_setup_panel.offset_top = 110
	_setup_panel.offset_bottom = -90
	_ui_layer.add_child(_setup_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	_setup_panel.add_child(v)

	var back: Button = _make_btn("← Back", Color("#E6DCC6"), Color("#2D241E"), 76, 26)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.custom_minimum_size = Vector2(180, 76)
	back.pressed.connect(func() -> void:
		_tap_sfx()
		_show_screen(_title_panel)
	)
	v.add_child(back)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)

	_setup_list = VBoxContainer.new()
	_setup_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_list.add_theme_constant_override("separation", 16)
	sc.add_child(_setup_list)


func _open_setup(mode_key: String) -> void:
	_setup_mode = mode_key
	for ch: Node in _setup_list.get_children():
		ch.queue_free()

	if mode_key == "solo":
		var h := Label.new()
		h.text = "Pick a Rival"
		h.add_theme_font_size_override("font_size", 38)
		h.add_theme_color_override("font_color", Color("#2D241E"))
		_setup_list.add_child(h)

		var diff_row := HBoxContainer.new()
		diff_row.add_theme_constant_override("separation", 14)
		_setup_list.add_child(diff_row)
		var b_easy: Button = _make_btn("Relaxed", Color("#6FB345") if _setup_diff == "easy" else Color("#E6DCC6"), Color("#FFFFFF") if _setup_diff == "easy" else Color("#2D241E"), 88, 28)
		b_easy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_easy.pressed.connect(func() -> void: _setup_diff = "easy"; _open_setup("solo"))
		diff_row.add_child(b_easy)
		var b_hard: Button = _make_btn("Clever", Color("#C85A32") if _setup_diff == "hard" else Color("#E6DCC6"), Color("#FFFFFF") if _setup_diff == "hard" else Color("#2D241E"), 88, 28)
		b_hard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_hard.pressed.connect(func() -> void: _setup_diff = "hard"; _open_setup("solo"))
		diff_row.add_child(b_hard)

	if mode_key == "solo" or mode_key == "pnp":
		var mh := Label.new()
		mh.text = "Choose a Valley"
		mh.add_theme_font_size_override("font_size", 36)
		mh.add_theme_color_override("font_color", Color("#2D241E"))
		_setup_list.add_child(mh)

		for m_entry: Dictionary in _maps_cache:
			var md: MapDefinition = m_entry["def"]
			var m_path: String = str(m_entry["path"])
			var btn: Button = _make_btn("%s" % md.display_name, Color("#FBF5E8"), Color("#2D241E"), 102, 30)
			btn.pressed.connect(func() -> void:
				_tap_sfx()
				if mode_key == "solo":
					controller.start_solo_ai(md, balance, _setup_diff, m_path)
				else:
					controller.start_pass_and_play(md, balance, m_path)
				_enter_gameplay()
			)
			_setup_list.add_child(btn)
	else:
		_refresh_tutorials()
		var th := Label.new()
		th.text = "Watch & Learn"
		th.add_theme_font_size_override("font_size", 38)
		th.add_theme_color_override("font_color", Color("#2D241E"))
		_setup_list.add_child(th)

		for t_item: Dictionary in _tutorials_cache:
			var e: Dictionary = t_item["entry"]
			var done: bool = bool(t_item["completed"])
			var t_path: String = str(e["path"])
			var is_tour: bool = bool(e.get("is_live_tour", false))
			var star: String = "★ " if done else ""
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", _make_card_style(Color("#FFF1C6") if is_tour else Color("#FBF5E8")))
			_setup_list.add_child(card)
			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 8)
			card.add_child(cv)
			var lbl := Label.new()
			lbl.text = "%s%s" % [star, str(e["title"])]
			lbl.add_theme_font_size_override("font_size", 30)
			lbl.add_theme_color_override("font_color", Color("#2D241E"))
			cv.add_child(lbl)
			var sub := Label.new()
			sub.text = str(e["subtitle"])
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub.add_theme_font_size_override("font_size", 22)
			sub.add_theme_color_override("font_color", Color("#5B4C3D"))
			cv.add_child(sub)
			var go_btn: Button = _make_btn("Watch Live!" if is_tour else "Play", Color("#F2B830") if is_tour else Color("#C85A32"), Color("#2D241E") if is_tour else Color("#FFFFFF"), 76, 26)
			go_btn.pressed.connect(func() -> void:
				_tap_sfx()
				_start_tutorial_by_path(t_path)
			)
			cv.add_child(go_btn)

	_show_screen(_setup_panel)


func _build_hud() -> void:
	_hud_panel = Control.new()
	_hud_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_hud_panel)

	# Top compact woven harvest baskets + round pill
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 22
	top.offset_right = -22
	top.offset_top = 48
	top.offset_bottom = 136
	top.add_theme_constant_override("separation", 10)
	_hud_panel.add_child(top)

	_p2_basket_box = PanelContainer.new()
	_p2_basket_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p2_basket_box.add_theme_stylebox_override("panel", _make_card_style(Color("#ECE8F7"), Color("#4A3F7A"), 22))
	top.add_child(_p2_basket_box)
	_p2_basket_lbl = Label.new()
	_p2_basket_lbl.text = "○ 0/8"
	_p2_basket_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_p2_basket_lbl.add_theme_font_size_override("font_size", 30)
	_p2_basket_lbl.add_theme_color_override("font_color", Color("#322959"))
	_p2_basket_box.add_child(_p2_basket_lbl)

	var round_box := PanelContainer.new()
	round_box.add_theme_stylebox_override("panel", _make_card_style(Color("#FBF5E8"), Color("#3A2E26"), 22))
	top.add_child(round_box)
	_round_pill_lbl = Label.new()
	_round_pill_lbl.text = "R 1/15"
	_round_pill_lbl.add_theme_font_size_override("font_size", 26)
	_round_pill_lbl.add_theme_color_override("font_color", Color("#2D241E"))
	round_box.add_child(_round_pill_lbl)

	_p1_basket_box = PanelContainer.new()
	_p1_basket_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p1_basket_box.add_theme_stylebox_override("panel", _make_card_style(Color("#FBEAE2"), Color("#C85A32"), 22))
	top.add_child(_p1_basket_box)
	_p1_basket_lbl = Label.new()
	_p1_basket_lbl.text = "◇ 0/8"
	_p1_basket_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_p1_basket_lbl.add_theme_font_size_override("font_size", 30)
	_p1_basket_lbl.add_theme_color_override("font_color", Color("#8C361A"))
	_p1_basket_box.add_child(_p1_basket_lbl)

	var home_btn: Button = _make_btn("⌂", Color("#FBF5E8"), Color("#2D241E"), 82, 34)
	home_btn.custom_minimum_size = Vector2(82, 82)
	home_btn.pressed.connect(func() -> void:
		_tap_sfx()
		tut_director.stop_tour()
		_persist_active_match()
		_show_title()
	)
	top.add_child(home_btn)

	# 3 Floating Cloud Forecast Pills (tap to conjure live 3D rain clouds!)
	var clouds_row := HBoxContainer.new()
	clouds_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	clouds_row.offset_left = 28
	clouds_row.offset_right = -124
	clouds_row.offset_top = 152
	clouds_row.offset_bottom = 222
	clouds_row.add_theme_constant_override("separation", 10)
	_hud_panel.add_child(clouds_row)
	_cloud_btns.clear()
	for ci: int in range(3):
		var cb: Button = _make_btn(["Now", "Next", "Soon"][ci], Color(0.95, 0.96, 0.98, 0.92), Color("#2D3E52"), 64, 22)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c_idx: int = ci
		cb.pressed.connect(func() -> void: _toggle_cloud_forecast(c_idx))
		clouds_row.add_child(cb)
		_cloud_btns.append(cb)

	# Compass reset button right beside cloud pills
	var compass: Button = _make_btn("◎", Color(0.98, 0.95, 0.88, 0.92), Color("#2D241E"), 64, 28)
	compass.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	compass.offset_left = -108
	compass.offset_right = -24
	compass.offset_top = 152
	compass.offset_bottom = 216
	compass.pressed.connect(func() -> void:
		_tap_sfx()
		diorama.diorama_camera.reset_to_home(false)
	)
	_hud_panel.add_child(compass)

	# Preview sky ribbon
	_preview_banner = PanelContainer.new()
	_preview_banner.add_theme_stylebox_override("panel", _make_card_style(Color(0.24, 0.34, 0.45, 0.92), Color("#FFFFFF"), 18))
	_preview_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_preview_banner.offset_left = 48
	_preview_banner.offset_right = -48
	_preview_banner.offset_top = 232
	_preview_banner.offset_bottom = 294
	_preview_banner.visible = false
	var pb_lbl := Label.new()
	pb_lbl.text = "✨ PEEK — Just your moves!"
	pb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pb_lbl.add_theme_font_size_override("font_size", 24)
	pb_lbl.add_theme_color_override("font_color", Color("#FFF8E6"))
	_preview_banner.add_child(pb_lbl)
	_hud_panel.add_child(_preview_banner)

	# Live Tour speech bubble card
	_tour_banner = PanelContainer.new()
	_tour_banner.add_theme_stylebox_override("panel", _make_card_style(Color("#FFF5CF"), Color("#C88A1E"), 24))
	_tour_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tour_banner.offset_left = 28
	_tour_banner.offset_right = -28
	_tour_banner.offset_top = 234
	_tour_banner.offset_bottom = 356
	_tour_banner.visible = false
	_hud_panel.add_child(_tour_banner)
	var tb_h := HBoxContainer.new()
	tb_h.add_theme_constant_override("separation", 12)
	_tour_banner.add_child(tb_h)
	var tb_v := VBoxContainer.new()
	tb_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_h.add_child(tb_v)
	_tour_badge_lbl = Label.new()
	_tour_badge_lbl.add_theme_font_size_override("font_size", 20)
	_tour_badge_lbl.add_theme_color_override("font_color", Color("#A46512"))
	tb_v.add_child(_tour_badge_lbl)
	_tour_text_lbl = Label.new()
	_tour_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tour_text_lbl.add_theme_font_size_override("font_size", 26)
	_tour_text_lbl.add_theme_color_override("font_color", Color("#2D241E"))
	tb_v.add_child(_tour_text_lbl)
	_tour_next_btn = _make_btn("Next ▸", Color("#C85A32"), Color("#FFFFFF"), 72, 24)
	_tour_next_btn.custom_minimum_size = Vector2(148, 72)
	_tour_next_btn.pressed.connect(func() -> void:
		if tut_director.beat_mode == TutorialDirector.BeatMode.WATCH:
			tut_director.skip_watch_to_try()
		else:
			tut_director.advance_beat()
	)
	tb_h.add_child(_tour_next_btn)

	# Bottom Boot & Shovel Token Tray + Thumb Buttons
	var bottom_wrap := VBoxContainer.new()
	bottom_wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_wrap.offset_left = 22
	bottom_wrap.offset_right = -22
	bottom_wrap.offset_top = -236
	bottom_wrap.offset_bottom = -32
	bottom_wrap.add_theme_constant_override("separation", 12)
	_hud_panel.add_child(bottom_wrap)

	# Token tray card
	var tray := PanelContainer.new()
	tray.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.95, 0.89, 0.92), Color("#3A2E26"), 20))
	bottom_wrap.add_child(tray)
	var tray_h := HBoxContainer.new()
	tray_h.alignment = BoxContainer.ALIGNMENT_CENTER
	tray_h.add_theme_constant_override("separation", 18)
	tray.add_child(tray_h)

	var boots_lbl := Label.new()
	boots_lbl.text = "Steps"
	boots_lbl.add_theme_font_size_override("font_size", 22)
	boots_lbl.add_theme_color_override("font_color", Color("#5B4C3D"))
	tray_h.add_child(boots_lbl)
	_boot_pips.clear()
	for _bi: int in range(6):
		var pr := ColorRect.new()
		pr.custom_minimum_size = Vector2(28, 22)
		pr.color = Color("#5F8D3E")
		tray_h.add_child(pr)
		_boot_pips.append(pr)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(18, 1)
	tray_h.add_child(sp)

	var sh_lbl := Label.new()
	sh_lbl.text = "Edits"
	sh_lbl.add_theme_font_size_override("font_size", 22)
	sh_lbl.add_theme_color_override("font_color", Color("#5B4C3D"))
	tray_h.add_child(sh_lbl)
	_shovel_pips.clear()
	for _si: int in range(3):
		var sr := ColorRect.new()
		sr.custom_minimum_size = Vector2(30, 26)
		sr.color = Color("#C85A32")
		tray_h.add_child(sr)
		_shovel_pips.append(sr)

	# Planning button bar
	_bottom_plan_row = HBoxContainer.new()
	_bottom_plan_row.add_theme_constant_override("separation", 12)
	bottom_wrap.add_child(_bottom_plan_row)

	var undo_btn: Button = _make_btn("↺ Undo", Color("#FBF5E8"), Color("#2D241E"), 102, 28)
	undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo_btn.pressed.connect(_on_undo)
	_bottom_plan_row.add_child(undo_btn)

	var peek_btn: Button = _make_btn("Peek!", Color("#E5F1F8"), Color("#1E5573"), 102, 28)
	peek_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	peek_btn.pressed.connect(_on_toggle_preview)
	_bottom_plan_row.add_child(peek_btn)

	_nudge_btn = _make_btn("Go! ▸", Color("#C85A32"), Color("#FFFFFF"), 102, 32)
	_nudge_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nudge_btn.pressed.connect(_on_confirm)
	_bottom_plan_row.add_child(_nudge_btn)

	# Playback control bar (always visible during resolution!)
	_bottom_play_row = HBoxContainer.new()
	_bottom_play_row.add_theme_constant_override("separation", 12)
	_bottom_play_row.visible = false
	bottom_wrap.add_child(_bottom_play_row)

	_event_chip_lbl = Label.new()
	_event_chip_lbl.text = "Monsoon rolling in..."
	_event_chip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_chip_lbl.add_theme_font_size_override("font_size", 28)
	_event_chip_lbl.add_theme_color_override("font_color", Color("#2D241E"))
	var chip_box := PanelContainer.new()
	chip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip_box.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.95, 0.89, 0.94), Color("#3A2E26"), 20))
	chip_box.add_child(_event_chip_lbl)
	_bottom_play_row.add_child(chip_box)

	_speed_btn = _make_btn("1×", Color("#E6DCC6"), Color("#2D241E"), 96, 30)
	_speed_btn.custom_minimum_size = Vector2(128, 96)
	_speed_btn.pressed.connect(_on_toggle_speed)
	_bottom_play_row.add_child(_speed_btn)

	var skip_btn: Button = _make_btn("Skip ▸▸", Color("#4A3F7A"), Color("#FFFFFF"), 96, 28)
	skip_btn.custom_minimum_size = Vector2(180, 96)
	skip_btn.pressed.connect(func() -> void: director.skip_to_end())
	_bottom_play_row.add_child(skip_btn)

	# Floating clay Dig/Raise bubble anchored over tapped 3D block!
	_action_bubble = WorldActionBubble.new()
	_action_bubble.step_pressed.connect(_on_bubble_step)
	_action_bubble.dig_pressed.connect(_on_bubble_dig)
	_action_bubble.raise_pressed.connect(_on_bubble_raise)
	_action_bubble.clear_pressed.connect(_on_bubble_clear)
	_action_bubble.close_pressed.connect(func() -> void: _selected_tile = -1; _action_bubble.hide_bubble(); _refresh_overlays())
	_hud_panel.add_child(_action_bubble)


func _build_handover() -> void:
	_handover_panel = ColorRect.new()
	_handover_panel.color = Color("#EFE6D2")
	_handover_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_handover_panel)

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.offset_left = -360
	v.offset_right = 360
	v.offset_top = -220
	v.offset_bottom = 220
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 28)
	_handover_panel.add_child(v)

	_handover_title_lbl = Label.new()
	_handover_title_lbl.text = "Swap!"
	_handover_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handover_title_lbl.add_theme_font_size_override("font_size", 52)
	_handover_title_lbl.add_theme_color_override("font_color", Color("#2D241E"))
	v.add_child(_handover_title_lbl)

	var sub := Label.new()
	sub.text = "Moves stay secret behind the clouds"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color("#5B4C3D"))
	v.add_child(sub)

	_handover_btn = _make_btn("I'm Ready! ▸", Color("#4A3F7A"), Color("#FFFFFF"), 116, 36)
	_handover_btn.pressed.connect(func() -> void:
		if Time.get_ticks_msec() * 0.001 < _handover_ready_at:
			return
		_tap_sfx()
		controller.handover_active = false
		_show_screen(_hud_panel)
		diorama.diorama_camera.input_enabled = true
		_refresh_hud()
		_refresh_overlays()
	)
	v.add_child(_handover_btn)


func _build_result() -> void:
	_result_panel = PanelContainer.new()
	_result_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.95, 0.88, 0.94)))
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -380
	_result_panel.offset_right = 380
	_result_panel.offset_top = -280
	_result_panel.offset_bottom = 280
	_ui_layer.add_child(_result_panel)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 24)
	_result_panel.add_child(v)

	_result_title_lbl = Label.new()
	_result_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title_lbl.add_theme_font_size_override("font_size", 48)
	_result_title_lbl.add_theme_color_override("font_color", Color("#2D241E"))
	v.add_child(_result_title_lbl)

	_result_score_lbl = Label.new()
	_result_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_score_lbl.add_theme_font_size_override("font_size", 36)
	_result_score_lbl.add_theme_color_override("font_color", Color("#5B4C3D"))
	v.add_child(_result_score_lbl)

	var again: Button = _make_btn("Play Again", Color("#C85A32"), Color("#FFFFFF"), 98, 32)
	again.pressed.connect(func() -> void: _tap_sfx(); _open_setup("solo" if controller.mode == PlanController.MODE_SOLO_AI else "pnp"))
	v.add_child(again)

	var home: Button = _make_btn("Main Menu", Color("#FBF5E8"), Color("#2D241E"), 92, 30)
	home.pressed.connect(func() -> void: _tap_sfx(); _show_title())
	v.add_child(home)


func _build_toast() -> void:
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_toast_lbl.offset_left = -260
	_toast_lbl.offset_right = 260
	_toast_lbl.offset_top = -180
	_toast_lbl.offset_bottom = -120
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 30)
	_toast_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	_toast_lbl.visible = false
	_ui_layer.add_child(_toast_lbl)


func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_timer = 1.15


func _show_screen(target: Control) -> void:
	for p: Control in [_title_panel, _setup_panel, _hud_panel, _handover_panel, _result_panel]:
		if p != null:
			p.visible = (p == target)


func _show_title() -> void:
	tut_director.stop_tour()
	diorama.path_overlay.clear_all()
	diorama.water_layer.clear_rain_forecast()
	diorama.diorama_camera.auto_turntable = true
	diorama.diorama_camera.input_enabled = false
	diorama.set_storm_intensity(0.0)
	_continue_btn.visible = save_manager.has_active_match()
	_show_screen(_title_panel)


func _start_tutorial_by_path(path: String) -> void:
	var bundle: Dictionary = TutorialLoader.load_tutorial(path)
	if not bool(bundle.get("ok", false)):
		return
	if controller.start_tutorial(bundle, balance, path):
		_enter_gameplay()
		var beats: Array = controller.tutorial_meta.get("demo_beats", [])
		if controller.is_live_tour and not beats.is_empty():
			_tour_banner.visible = true
			tut_director.start_tour(beats, controller.state, diorama, tut_hand)
		else:
			_tour_banner.visible = true
			_tour_badge_lbl.text = str(controller.tutorial_meta.get("rule_tag", "LESSON"))
			_tour_text_lbl.text = str(controller.tutorial_meta.get("hint_text", ""))
			_tour_next_btn.visible = false
		_refresh_overlays()


func _enter_gameplay() -> void:
	_selected_tile = -1
	_active_cloud_idx = -1
	_nudge_active = false
	_nudge_btn.text = "Go! ▸"
	_tour_banner.visible = false
	_preview_banner.visible = false
	_bottom_plan_row.visible = true
	_bottom_play_row.visible = false
	diorama.diorama_camera.auto_turntable = false
	diorama.diorama_camera.input_enabled = true
	diorama.diorama_camera.reset_to_home(true)
	diorama.load_state(controller.state, true)
	diorama.set_storm_intensity(0.0, true)
	_show_screen(_hud_panel)
	_refresh_hud()
	_refresh_overlays()


func _on_continue_match() -> void:
	_tap_sfx()
	var saved: Dictionary = save_manager.get_active_match()
	if controller.load_from_save_dict(saved, balance):
		_enter_gameplay()
		if controller.handover_active:
			_raise_handover()


func _refresh_hud() -> void:
	if controller.state == null:
		return
	var s: GameState = controller.state
	_p1_basket_lbl.text = "◇ %d/%d" % [s.harvests[0], balance.harvests_to_win]
	_p2_basket_lbl.text = "○ %d/%d" % [s.harvests[1], balance.harvests_to_win]
	var max_r: int = controller.tutorial_max_rounds if controller.mode == PlanController.MODE_TUTORIAL else balance.max_rounds
	_round_pill_lbl.text = "R %d/%d" % [s.round_index, max_r]

	var snap: Dictionary = controller.get_draft_snapshot()
	var s_left: int = int(snap["steps_left"])
	var a_left: int = int(snap["acts_left"])
	for i: int in range(_boot_pips.size()):
		_boot_pips[i].visible = (i < int(snap["max_steps"]))
		_boot_pips[i].color = Color("#5F8D3E") if i < s_left else Color("#CFC4AE")
	for i: int in range(_shovel_pips.size()):
		_shovel_pips[i].visible = (i < int(snap["max_acts"]))
		_shovel_pips[i].color = (Color("#C85A32") if controller.current_player == SimTypes.PlayerId.P1 else Color("#4A3F7A")) if i < a_left else Color("#CFC4AE")

	for ci: int in range(_cloud_btns.size()):
		if ci < s.rain_queue.size():
			var tot: int = 0
			for dr: Dictionary in s.rain_queue[ci].drops:
				tot += int(dr.get("amount", 0))
			_cloud_btns[ci].text = "%s · %d" % [["Now", "Next", "Soon"][ci], tot]
			_cloud_btns[ci].visible = true
		else:
			_cloud_btns[ci].visible = false


func _refresh_overlays() -> void:
	if controller.state == null or director.is_playing():
		return
	var ov: Dictionary = controller.get_reachable_overlay()
	var tut_hl: Array[int] = []
	if controller.mode == PlanController.MODE_TUTORIAL:
		if tut_director.active:
			tut_hl = tut_director.get_highlight_indices()
		else:
			for h: Variant in controller.tutorial_meta.get("highlight_tiles", []):
				if h is Dictionary:
					var hd: Dictionary = h
					var hr: int = int(hd.get("r", -1))
					var hc: int = int(hd.get("c", -1))
					if controller.state.is_in_bounds(hr, hc):
						tut_hl.append(controller.state.get_idx(hr, hc))

	diorama.path_overlay.show_planning_overlays(
		controller.state,
		ov["reachable"],
		ov["adjacent_soil"],
		controller.draft_plan,
		_selected_tile,
		tut_hl
	)
	var snap: Dictionary = ov["snap"]
	var p1_pos: int = int(snap["pos"]) if controller.current_player == SimTypes.PlayerId.P1 else controller.state.get_farmer_pos(SimTypes.PlayerId.P1)
	var p2_pos: int = int(snap["pos"]) if controller.current_player == SimTypes.PlayerId.P2 else controller.state.get_farmer_pos(SimTypes.PlayerId.P2)
	diorama.sync_farmers_to_positions(controller.state, p1_pos, p2_pos, 0.22)


func _on_tile_tapped(tile_idx: int) -> void:
	if director.is_playing() or controller.handover_active or controller.preview_active:
		return
	_nudge_active = false
	_nudge_btn.text = "Go! ▸"

	var resp: Dictionary = controller.try_tap_tile(tile_idx)
	match str(resp["result"]):
		"moved":
			_selected_tile = -1
			_action_bubble.hide_bubble()
			_tap_sfx()
			_refresh_hud()
			_refresh_overlays()
			tut_director.notify_user_action("MOVE", tile_idx)
		"open_action":
			_selected_tile = tile_idx
			_tap_sfx()
			var spos: Vector2 = diorama.get_tile_screen_pos(tile_idx)
			_action_bubble.show_for_tile(
				tile_idx, spos,
				bool(resp["can_dig"]), bool(resp["can_raise"]), bool(resp.get("can_step", false)), bool(resp["has_action"]),
				get_viewport_rect().size
			)
			_refresh_overlays()
		"blocked":
			_action_bubble.hide_bubble()
			diorama.terrain.trigger_wobble(tile_idx)
			diorama.get_farmer(controller.current_player).set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED, 0.42)
			var r_key: String = str(resp.get("reason", ""))
			if r_key == "rock":
				_show_toast("⛰ Solid rock!")
			elif r_key == "deep_water":
				_show_toast("≈ Too deep!")
			elif r_key == "too_steep":
				_show_toast("▲ Too steep!")
			elif r_key == "out_of_steps":
				_show_toast("Out of steps!")
		"self":
			_selected_tile = -1
			_action_bubble.hide_bubble()
			_refresh_overlays()


func _on_bubble_step(tile_idx: int) -> void:
	if controller.step_onto(tile_idx):
		_tap_sfx()
		_action_bubble.hide_bubble()
		_selected_tile = -1
		_refresh_hud()
		_refresh_overlays()
		tut_director.notify_user_action("MOVE", tile_idx)


func _on_bubble_dig(tile_idx: int) -> void:
	if controller.set_action_at(tile_idx, TurnCommand.Kind.DIG):
		_tap_sfx()
		_action_bubble.hide_bubble()
		_selected_tile = -1
		_refresh_hud()
		_refresh_overlays()
		tut_director.notify_user_action("DIG", tile_idx)


func _on_bubble_raise(tile_idx: int) -> void:
	if controller.set_action_at(tile_idx, TurnCommand.Kind.RAISE):
		_tap_sfx()
		_action_bubble.hide_bubble()
		_selected_tile = -1
		_refresh_hud()
		_refresh_overlays()
		tut_director.notify_user_action("RAISE", tile_idx)


func _on_bubble_clear(tile_idx: int) -> void:
	controller.remove_action_at(tile_idx)
	_tap_sfx()
	_action_bubble.hide_bubble()
	_selected_tile = -1
	_refresh_hud()
	_refresh_overlays()


func _on_undo() -> void:
	if controller.preview_active:
		_on_toggle_preview()
		return
	if controller.undo_last():
		_tap_sfx()
		_action_bubble.hide_bubble()
		_selected_tile = -1
		_refresh_hud()
		_refresh_overlays()


func _on_toggle_preview() -> void:
	_tap_sfx()
	if controller.preview_active:
		controller.close_preview()
		_preview_banner.visible = false
		diorama.sync_state(controller.state, true)
		_refresh_overlays()
	else:
		var pr: RoundResult = controller.build_preview()
		if pr != null:
			_action_bubble.hide_bubble()
			_preview_banner.visible = true
			diorama.path_overlay.clear_all()
			diorama.sync_state(pr.state, false)


func _toggle_cloud_forecast(idx: int) -> void:
	_tap_sfx()
	if _active_cloud_idx == idx:
		_active_cloud_idx = -1
		diorama.water_layer.clear_rain_forecast()
	elif controller.state != null and idx < controller.state.rain_queue.size():
		_active_cloud_idx = idx
		diorama.water_layer.show_rain_forecast(controller.state, controller.state.rain_queue[idx])


func _on_confirm() -> void:
	if director.is_playing():
		return
	# Friendly non-blocking nudge if shovels left and reachable soil remains (zero soft-lock!).
	if not _nudge_active and controller.mode != PlanController.MODE_TUTORIAL and controller.has_unused_reachable_actions():
		_nudge_active = true
		_nudge_btn.text = "Go Anyway?"
		_show_toast("Edits left — tap again to go!")
		return
	_nudge_active = false
	_nudge_btn.text = "Go! ▸"
	_action_bubble.hide_bubble()
	_selected_tile = -1
	tut_director.notify_user_action("CONFIRM")

	var out: Dictionary = controller.confirm_turn()
	match str(out.get("action", "")):
		"handover":
			audio_manager.play_sfx("handover_seal")
			_raise_handover()
		"await_ai":
			_ai_pending_p1 = out["p1_plan"]
			_bottom_plan_row.visible = false
			_bottom_play_row.visible = true
			_event_chip_lbl.text = "Rival thinking..."
			_start_ai_task()
		"resolve":
			_run_resolution(out["p1_plan"], out["p2_plan"])


func _raise_handover() -> void:
	diorama.diorama_camera.input_enabled = false
	# Recommended default #2: reset camera yaw neutrally behind opaque handover curtain!
	diorama.diorama_camera.reset_to_home(true)
	var is_p2: bool = (controller.handover_target_player == SimTypes.PlayerId.P2)
	_handover_title_lbl.text = "Pass to Indigo ○" if is_p2 else "Pass to Terracotta ◇"
	_handover_btn.text = "I am Player 2 ▸" if is_p2 else "I am Player 1 ▸"
	_handover_ready_at = Time.get_ticks_msec() * 0.001 + 0.35
	_show_screen(_handover_panel)


func _start_ai_task() -> void:
	var s_clone: GameState = controller.state.clone()
	var bal_clone: BalanceConfig = balance.clone()
	var diff: String = controller.difficulty
	var profs: Dictionary = _ai_profiles
	_ai_mutex.lock()
	_ai_ready = false
	_ai_result_plan = []
	_ai_mutex.unlock()
	_ai_task_id = WorkerThreadPool.add_task(func() -> void:
		var plan: Array[TurnCommand] = AIPlayer.choose_plan(diff, s_clone, SimTypes.PlayerId.P2, bal_clone, profs)
		_ai_mutex.lock()
		_ai_result_plan = plan
		_ai_ready = true
		_ai_mutex.unlock()
	)


func _run_resolution(p1_plan: Array, p2_plan: Array) -> void:
	var before: GameState = controller.state.clone()
	var res: RoundResult = controller.apply_resolution(p1_plan, p2_plan)
	_last_round_res = res
	_bottom_plan_row.visible = false
	_bottom_play_row.visible = true
	_preview_banner.visible = false
	director.start_playback(before, res)


func _on_playback_label(lbl: String) -> void:
	_event_chip_lbl.text = lbl


func _on_harvest_popped(player: int, _count: int) -> void:
	var box: PanelContainer = _p1_basket_box if player == SimTypes.PlayerId.P1 else _p2_basket_box
	box.pivot_offset = box.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(box, "scale", Vector2(1.28, 1.28), 0.14).set_trans(Tween.TRANS_BACK)
	tw.tween_property(box, "scale", Vector2.ONE, 0.22)


func _on_playback_finished(res: RoundResult) -> void:
	_bottom_play_row.visible = false
	_bottom_plan_row.visible = true
	var nxt: String = controller.after_playback(res)
	_persist_active_match()
	match nxt:
		"handover":
			_raise_handover()
		"result":
			_show_result()
		"tutorial_win":
			if controller.is_live_tour:
				save_manager.mark_live_tour_completed()
			else:
				save_manager.mark_tutorial_completed(controller.tutorial_id)
			tut_director.stop_tour()
			_result_title_lbl.text = "★ Great Job!"
			_result_score_lbl.text = "Valley mastered!"
			_show_screen(_result_panel)
		"tutorial_retry":
			_show_toast("Almost! Try again.")
			_start_tutorial_by_path(controller.tutorial_path)
		_:
			_refresh_hud()
			_refresh_overlays()


func _show_result() -> void:
	save_manager.clear_active_match()
	var s: GameState = controller.state
	if s.winner == SimTypes.PlayerId.P1:
		_result_title_lbl.text = "◇ Terracotta Wins!"
		diorama.farmer_p1.set_anim(FarmerAvatar3D.AnimState.CELEBRATE)
		diorama.farmer_p2.set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED)
	elif s.winner == SimTypes.PlayerId.P2:
		_result_title_lbl.text = "○ Indigo Wins!"
		diorama.farmer_p2.set_anim(FarmerAvatar3D.AnimState.CELEBRATE)
		diorama.farmer_p1.set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED)
	else:
		_result_title_lbl.text = "Shared Harvest!"
	_result_score_lbl.text = "◇ %d  —  %d ○" % [s.harvests[0], s.harvests[1]]
	_show_screen(_result_panel)


func _on_toggle_speed() -> void:
	_tap_sfx()
	var cur: int = 2 if director.speed_mult >= 1.5 else 1
	var nxt: int = 1 if cur == 2 else 2
	director.set_speed(float(nxt))
	_speed_btn.text = "%d×" % nxt
	save_manager.set_setting("anim_speed", nxt)


func _on_tour_beat_updated(badge: String, caption: String, mode_lbl: String, can_next: bool) -> void:
	_tour_banner.visible = true
	_tour_badge_lbl.text = "%s · %s" % [badge, mode_lbl]
	_tour_text_lbl.text = caption
	_tour_next_btn.visible = true
	_tour_next_btn.text = "Try It!" if mode_lbl == "WATCH" else ("Next ▸" if can_next else "Replay")
	_refresh_overlays()


func _on_tour_finished() -> void:
	save_manager.mark_live_tour_completed()
	_tour_banner.visible = false
	_show_title()


func _persist_active_match() -> void:
	if controller.mode == PlanController.MODE_TUTORIAL or controller.state == null or controller.state.finished:
		return
	save_manager.save_active_match(controller.to_save_dict())


func _tap_sfx() -> void:
	if audio_manager != null:
		audio_manager.play_sfx("ui_tap")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if controller != null and controller.mode == PlanController.MODE_PASS_AND_PLAY and controller.state != null and not controller.state.finished:
			if bool(save_manager.get_setting("auto_mask_on_pause", true)):
				controller.handover_active = true
				controller.handover_target_player = controller.current_player
				_raise_handover()
		_persist_active_match()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_lbl.visible = false

	if _ai_task_id >= 0:
		_ai_mutex.lock()
		var ready: bool = _ai_ready
		var plan_out: Array = _ai_result_plan
		_ai_mutex.unlock()
		if ready:
			WorkerThreadPool.wait_for_task_completion(_ai_task_id)
			_ai_task_id = -1
			_run_resolution(_ai_pending_p1, plan_out)
