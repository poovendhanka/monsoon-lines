class_name DioramaApp
extends Control
## Monsoon Lines v0.3.0 portrait frosted-glass 3D app shell.
## Thumb-friendly Android tap targets (44-48dp+), crisp large vector icons,
## Tile Inspector chip, active-turn badge, in-game Help & Mute, rich Setup cards,
## interactive Show-Me tutorials, contextual fail feedback, and Android Back handling.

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

# Screens & Overlays
var _ui_canvas: CanvasLayer = null
var _ui_layer: Control = null
var _title_panel: Control = null
var _setup_panel: Control = null
var _hud_panel: Control = null
var _handover_panel: Control = null
var _result_panel: Control = null
var _settings_modal: Control = null
var _guide_modal: Control = null
var _fail_modal: Control = null
var _action_bubble: WorldActionBubble = null
var _inspector_chip: TileInspectorChip = null
var _tap_ripple: _TapRippleFX = null

# Adaptive glass registry
var _adaptive_panels: Array[Dictionary] = []

# Dynamic HUD refs
var _p1_basket_lbl: Label = null
var _p2_basket_lbl: Label = null
var _p1_basket_box: PanelContainer = null
var _p2_basket_box: PanelContainer = null
var _p1_basket_mat: ShaderMaterial = null
var _p2_basket_mat: ShaderMaterial = null
var _p1_turn_lbl: Label = null
var _p2_turn_lbl: Label = null
var _round_pill_lbl: Label = null
var _mute_icon: MinimalIcon = null
var _cloud_btns: Array[Dictionary] = []
var _active_cloud_idx: int = -1
var _boot_pips: Array[Panel] = []
var _shovel_pips: Array[Panel] = []
var _bottom_plan_row: HBoxContainer = null
var _bottom_play_row: HBoxContainer = null
var _event_chip_lbl: Label = null
var _speed_lbl: Label = null
var _tour_banner: PanelContainer = null
var _tour_badge_lbl: Label = null
var _tour_text_lbl: Label = null
var _tour_math_lbl: Label = null
var _tour_next_btn: Dictionary = {}
var _tour_replay_btn: Dictionary = {}
var _tour_showme_btn: Dictionary = {}
var _tour_hint_btn: Dictionary = {}
var _tour_reset_btn: Dictionary = {}
var _tour_hint_open: bool = false
var _preview_banner: PanelContainer = null
var _preview_banner_lbl: Label = null
var _preview_banner_mat: ShaderMaterial = null
var _tray_center: CenterContainer = null
var _layers_btn_dict: Dictionary = {}
var _undo_lbl: Label = null
var _undo_hold_active: bool = false
var _undo_hold_timer: float = 0.0
var _undo_cleared_on_hold: bool = false
var _confirm_mat: ShaderMaterial = null
var _orbit_hint_panel: PanelContainer = null
var _orbit_hint_timer: float = 0.0
var _handover_title_lbl: Label = null
var _handover_btn_dict: Dictionary = {}
var _handover_veil: ColorRect = null
var _handover_ready_at: float = 0.0
var _result_title_lbl: Label = null
var _result_score_lbl: Label = null
var _result_stats_lbl: Label = null
var _result_primary_btn: Dictionary = {}
var _result_secondary_btn: Dictionary = {}
var _fail_reason_lbl: Label = null
var _selected_tile: int = -1
var _setup_mode: String = "solo"
var _setup_diff: String = "easy"
var _setup_list: VBoxContainer = null
var _toast_panel: PanelContainer = null
var _toast_lbl: Label = null
var _toast_timer: float = 0.0
var _digest_panel: PanelContainer = null
var _digest_lbl: Label = null
var _digest_timer: float = 0.0
var _ai_task_id: int = -1
var _ai_mutex: Mutex = Mutex.new()
var _ai_ready: bool = false
var _ai_result_plan: Array = []
var _ai_pending_p1: Array[TurnCommand] = []
var _last_round_res: RoundResult = null
var _continue_btn: Button = null
var _nudge_active: bool = false
var _nudge_lbl: Label = null
var _undo_btn: Button = null
var _confirm_btn: Button = null
var _preview_btn_dict: Dictionary = {}
var _ai_gen: int = 0
var _ai_pending_gen: int = -1
var _safe_top: float = 0.0
var _safe_bottom: float = 0.0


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
	_compute_safe_area()

	# Mount 3D diorama directly in root viewport (zero SubViewport touch loss or extra blit!).
	diorama = DioramaRoot.new()
	diorama.name = "DioramaRoot"
	diorama.storm_changed_cb = Callable(self, "_on_storm_changed")
	add_child(diorama)
	diorama.diorama_camera.use_external_input = true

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

	tut_director = TutorialDirector.new()
	tut_director.confirm_btn_pos_cb = Callable(self, "_get_confirm_btn_center")
	tut_director.beat_updated.connect(_on_tour_beat_updated)
	tut_director.beat_demo_rain.connect(_on_tour_demo_rain)
	tut_director.tour_finished.connect(_on_tour_finished)
	add_child(tut_director)

	_ui_canvas = CanvasLayer.new()
	_ui_canvas.layer = 1
	add_child(_ui_canvas)

	_ui_layer = Control.new()
	_ui_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_canvas.add_child(_ui_layer)
	_ui_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_tap_ripple = _TapRippleFX.new()
	_ui_canvas.add_child(_tap_ripple)

	tut_hand = TutorialHand.new()
	_ui_canvas.add_child(tut_hand)

	_build_title()
	_build_setup()
	_build_hud()
	_build_handover()
	_build_result()
	_build_settings_modal()
	_build_guide_modal()
	_build_fail_modal()
	_build_digest_strip()
	_build_toast()

	diorama.diorama_camera.tile_tapped.connect(_on_tile_tapped)
	diorama.diorama_camera.camera_moved.connect(func() -> void:
		if _action_bubble != null:
			_action_bubble.hide_bubble()
		if _inspector_chip != null:
			_inspector_chip.hide_chip()
		if _orbit_hint_panel != null and _orbit_hint_panel.visible:
			_orbit_hint_panel.visible = false
			_orbit_hint_timer = 0.0
			save_manager.set_setting("seen_orbit_hint", true)
	)

	if not _maps_cache.is_empty():
		var m0: MapDefinition = _maps_cache[0]["def"]
		diorama.load_state(m0.create_initial_state(balance, 777), true)
	diorama.diorama_camera.auto_turntable = true
	diorama.diorama_camera.input_enabled = false

	_apply_settings()
	_show_title()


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
	var sfx_on: bool = bool(save_manager.get_setting("sfx_enabled", true))
	var mus_on: bool = bool(save_manager.get_setting("music_enabled", true))
	audio_manager.set_sfx_enabled(sfx_on)
	audio_manager.set_music_enabled(mus_on)
	if _mute_icon != null:
		_mute_icon.setup(MinimalIcon.Kind.SOUND_ON if sfx_on else MinimalIcon.Kind.SOUND_OFF, GlassTheme.SUN_INK_PRIMARY, 34.0, 3.0)
	diorama.diorama_camera.set_camera_sensitivity(float(save_manager.get_setting("camera_sensitivity", 1.0)))
	var spd: int = int(save_manager.get_setting("anim_speed", 1))
	director.set_speed(float(spd))
	if _speed_lbl != null:
		_speed_lbl.text = "2×" if spd >= 2 else "1×"


func _register_adaptive(mat: ShaderMaterial, lbl: Label = null, icon: MinimalIcon = null, is_card: bool = false) -> void:
	_adaptive_panels.append({"mat": mat, "label": lbl, "icon": icon, "is_card": is_card})


func _on_storm_changed(t: float) -> void:
	var bg_light: Color = GlassTheme.SUN_GLASS_LIGHT.lerp(GlassTheme.STORM_GLASS_LIGHT, t)
	var bg_card: Color = GlassTheme.SUN_GLASS_CARD.lerp(GlassTheme.STORM_GLASS_CARD, t)
	var rim_top: Color = GlassTheme.SUN_RIM_TOP.lerp(GlassTheme.STORM_RIM_TOP, t)
	var rim_bot: Color = GlassTheme.SUN_RIM_BOT.lerp(GlassTheme.STORM_RIM_BOT, t)
	var ink: Color = GlassTheme.SUN_INK_PRIMARY.lerp(GlassTheme.STORM_INK_PRIMARY, t)
	for entry: Dictionary in _adaptive_panels:
		var mat: ShaderMaterial = entry["mat"]
		if is_instance_valid(mat):
			mat.set_shader_parameter("glass_color", bg_card if bool(entry["is_card"]) else bg_light)
			mat.set_shader_parameter("rim_color_top", rim_top)
			mat.set_shader_parameter("rim_color_bottom", rim_bot)
		var lbl: Label = entry["label"]
		if lbl != null and is_instance_valid(lbl):
			lbl.add_theme_color_override("font_color", ink)
		var ic: MinimalIcon = entry["icon"]
		if ic != null and is_instance_valid(ic):
			ic.set_color(ink)


func _make_pip_style(col: Color, rad: int = 999) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(rad)
	return sb


func _build_title() -> void:
	_title_panel = Control.new()
	_title_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_title_panel)

	# Large thumb-friendly top-right utility circles (104x104 px)
	var util_row := HBoxContainer.new()
	util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	util_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	util_row.offset_left = -256
	util_row.offset_right = -32
	util_row.offset_top = 44 + _safe_top
	util_row.offset_bottom = 148 + _safe_top
	util_row.add_theme_constant_override("separation", 16)
	_title_panel.add_child(util_row)

	var guide_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.BOOK, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 104, 34, GlassTheme.RADIUS_PILL, 500, 16)
	(guide_d["button"] as Button).custom_minimum_size = Vector2(104, 104)
	(guide_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _guide_modal.visible = true)
	util_row.add_child(guide_d["button"])

	var set_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.SETTINGS, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 104, 34, GlassTheme.RADIUS_PILL, 500, 16)
	(set_d["button"] as Button).custom_minimum_size = Vector2(104, 104)
	(set_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_settings())
	util_row.add_child(set_d["button"])

	# Open-sky floating editorial wordmark
	var header_v := VBoxContainer.new()
	header_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_v.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header_v.offset_left = 48
	header_v.offset_right = -48
	header_v.offset_top = 158 + _safe_top
	header_v.offset_bottom = 350 + _safe_top
	header_v.alignment = BoxContainer.ALIGNMENT_CENTER
	header_v.add_theme_constant_override("separation", 10)
	_title_panel.add_child(header_v)

	var title := Label.new()
	title.text = "MONSOON\nLINES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", GlassTheme.display_font(600, 72.0, 5))
	title.add_theme_font_size_override("font_size", 76)
	title.add_theme_color_override("font_color", Color("#1F1A16"))
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.98, 0.94, 0.65))
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.add_theme_constant_override("shadow_outline_size", 10)
	title.add_theme_constant_override("line_spacing", -10)
	header_v.add_child(title)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(72, 2)
	rule.color = Color(0.24, 0.19, 0.16, 0.45)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header_v.add_child(rule)

	var sub := Label.new()
	sub.text = "SHAPE THE VALLEY"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", GlassTheme.ui_font(600, 4))
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(0.22, 0.18, 0.15, 0.80))
	header_v.add_child(sub)

	# Sleek floating frosted-glass action dock with big 118px/104px Android buttons
	var dock_v := VBoxContainer.new()
	dock_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock_v.offset_left = 60
	dock_v.offset_right = -60
	dock_v.offset_top = -576 - _safe_bottom
	dock_v.offset_bottom = -64 - _safe_bottom
	dock_v.alignment = BoxContainer.ALIGNMENT_END
	dock_v.add_theme_constant_override("separation", 16)
	_title_panel.add_child(dock_v)

	var cont_d: Dictionary = GlassTheme.make_glass_button("Continue", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_STEP, Color("#FFFFFF"), 108, 28, GlassTheme.RADIUS_PILL, 600)
	_continue_btn = cont_d["button"]
	_continue_btn.pressed.connect(_on_continue_match)
	_continue_btn.visible = false
	dock_v.add_child(_continue_btn)

	var solo_d: Dictionary = GlassTheme.make_glass_button("Solo", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 118, 30, GlassTheme.RADIUS_PILL, 600)
	(solo_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("solo"))
	dock_v.add_child(solo_d["button"])

	var pnp_d: Dictionary = GlassTheme.make_glass_button("Pass & Play", MinimalIcon.Kind.CIRCLE, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 118, 30, GlassTheme.RADIUS_PILL, 600)
	(pnp_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("pnp"))
	dock_v.add_child(pnp_d["button"])

	var sub_row := HBoxContainer.new()
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_theme_constant_override("separation", 14)
	dock_v.add_child(sub_row)

	var learn_d: Dictionary = GlassTheme.make_glass_button("Learn", MinimalIcon.Kind.BOOK, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 104, 27, GlassTheme.RADIUS_PILL, 600)
	(learn_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(learn_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("tutorial"))
	sub_row.add_child(learn_d["button"])

	var tour_d: Dictionary = GlassTheme.make_glass_button("Live Tour", MinimalIcon.Kind.TOUR, Color(0.95, 0.78, 0.34, 0.84), Color("#231D15"), 104, 27, GlassTheme.RADIUS_PILL, 600)
	(tour_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(tour_d["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		_start_tutorial_by_path("res://data/tutorials/00_live_tour.json")
	)
	sub_row.add_child(tour_d["button"])

	var ver := Label.new()
	ver.text = "Offline · v0.4.0"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_override("font", GlassTheme.ui_font(500, 1))
	ver.add_theme_font_size_override("font_size", 18)
	ver.add_theme_color_override("font_color", Color(0.24, 0.20, 0.17, 0.56))
	dock_v.add_child(ver)


func _build_setup() -> void:
	var wrap := GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 28, 28)
	_setup_panel = wrap["panel"]
	_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_panel.offset_left = 36
	_setup_panel.offset_right = -36
	_setup_panel.offset_top = 86 + _safe_top
	_setup_panel.offset_bottom = -64 - _safe_bottom
	_ui_layer.add_child(_setup_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	(wrap["content"] as MarginContainer).add_child(v)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 14)
	v.add_child(top_r)

	var back_d: Dictionary = GlassTheme.make_glass_button("Back", MinimalIcon.Kind.BACK, Color(1.0, 1.0, 1.0, 0.56), GlassTheme.SUN_INK_PRIMARY, 92, 26, GlassTheme.RADIUS_PILL, 600, 24)
	var back_btn: Button = back_d["button"]
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_btn.custom_minimum_size = Vector2(188, 92)
	back_btn.pressed.connect(func() -> void: _tap_sfx(); _show_title())
	top_r.add_child(back_btn)

	var goal_lbl := Label.new()
	goal_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	goal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	goal_lbl.text = "First to 8 harvests · 15 rounds"
	goal_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	goal_lbl.add_theme_font_size_override("font_size", 20)
	goal_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	top_r.add_child(goal_lbl)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)

	_setup_list = VBoxContainer.new()
	_setup_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_list.add_theme_constant_override("separation", 16)
	sc.add_child(_setup_list)


func _open_setup(mode_key: String) -> void:
	tut_director.stop_tour()
	tut_hand.hide_hand()
	_setup_mode = mode_key
	for ch: Node in _setup_list.get_children():
		ch.queue_free()

	if mode_key == "solo":
		_add_section_heading(_setup_list, "Opponent")
		var diff_row := HBoxContainer.new()
		diff_row.add_theme_constant_override("separation", 14)
		_setup_list.add_child(diff_row)

		for d_spec: Array in [
			["easy", "Easy", "Greedy planner", GlassTheme.ACCENT_STEP],
			["hard", "Hard", "2-round lookahead", GlassTheme.ACCENT_P1],
		]:
			var dk: String = str(d_spec[0])
			var active_d: bool = (_setup_diff == dk)
			var card_d: Dictionary = GlassTheme.make_glass_panel(
				(d_spec[3] as Color) if active_d else Color(1.0, 1.0, 1.0, 0.50),
				GlassTheme.RADIUS_CARD, 22, 18
			)
			var c_panel: PanelContainer = card_d["panel"]
			c_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c_panel.custom_minimum_size = Vector2(0, 114)
			var cv := VBoxContainer.new()
			cv.alignment = BoxContainer.ALIGNMENT_CENTER
			cv.add_theme_constant_override("separation", 2)
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			(card_d["content"] as MarginContainer).add_child(cv)

			var dt := Label.new()
			dt.text = str(d_spec[1])
			dt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dt.add_theme_font_override("font", GlassTheme.display_font(600, 38.0))
			dt.add_theme_font_size_override("font_size", 30)
			dt.add_theme_color_override("font_color", Color("#FFFFFF") if active_d else GlassTheme.SUN_INK_PRIMARY)
			cv.add_child(dt)

			var ds := Label.new()
			ds.text = str(d_spec[2])
			ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ds.add_theme_font_override("font", GlassTheme.ui_font(500))
			ds.add_theme_font_size_override("font_size", 19)
			ds.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.88) if active_d else GlassTheme.SUN_INK_SECONDARY)
			cv.add_child(ds)

			var overlay := Button.new()
			overlay.flat = true
			overlay.focus_mode = Control.FOCUS_NONE
			overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			overlay.pressed.connect(func() -> void: _tap_sfx(); _setup_diff = dk; _open_setup("solo"))
			c_panel.add_child(overlay)
			diff_row.add_child(c_panel)

	if mode_key == "solo" or mode_key == "pnp":
		_add_section_heading(_setup_list, "Choose a Valley")
		for m_entry: Dictionary in _maps_cache:
			var md: MapDefinition = m_entry["def"]
			var m_path: String = str(m_entry["path"])
			var vc_d: Dictionary = GlassTheme.make_glass_panel(Color(1.0, 1.0, 1.0, 0.58), GlassTheme.RADIUS_CARD, 22, 18)
			var vc_panel: PanelContainer = vc_d["panel"]
			vc_panel.custom_minimum_size = Vector2(0, 174)
			var row := HBoxContainer.new()
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_theme_constant_override("separation", 20)
			(vc_d["content"] as MarginContainer).add_child(row)

			var thumb := MapThumbnail.new(md)
			thumb.custom_minimum_size = Vector2(114, 138)
			thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(thumb)

			var tv := VBoxContainer.new()
			tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tv.alignment = BoxContainer.ALIGNMENT_CENTER
			tv.add_theme_constant_override("separation", 6)
			row.add_child(tv)

			var mn := Label.new()
			mn.text = md.display_name
			mn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mn.add_theme_font_override("font", GlassTheme.display_font(600, 42.0))
			mn.add_theme_font_size_override("font_size", 32)
			mn.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
			tv.add_child(mn)

			var desc := Label.new()
			desc.text = md.description if md.description != "" else "Mirrored monsoon valley with 4 fields each."
			desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_font_override("font", GlassTheme.ui_font(400))
			desc.add_theme_font_size_override("font_size", 20)
			desc.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
			tv.add_child(desc)

			var play_ic := MinimalIcon.new()
			play_ic.setup(MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P1, 36.0, 3.0)
			play_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(play_ic)

			var hit_btn := Button.new()
			hit_btn.flat = true
			hit_btn.focus_mode = Control.FOCUS_NONE
			hit_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			hit_btn.pressed.connect(func() -> void:
				_tap_sfx()
				if mode_key == "solo":
					controller.start_solo_ai(md, balance, _setup_diff, m_path)
				else:
					controller.start_pass_and_play(md, balance, m_path)
				_enter_gameplay()
			)
			vc_panel.add_child(hit_btn)
			_setup_list.add_child(vc_panel)

		# Helpful legend footer so cards fill nicely and teach colors immediately.
		var leg_d: Dictionary = GlassTheme.make_glass_panel(Color(0.95, 0.93, 0.89, 0.56), GlassTheme.RADIUS_CARD, 22, 16)
		var leg_h := HBoxContainer.new()
		leg_h.alignment = BoxContainer.ALIGNMENT_CENTER
		leg_h.add_theme_constant_override("separation", 28)
		(leg_d["content"] as MarginContainer).add_child(leg_h)
		for l_item: Array in [
			[MinimalIcon.Kind.DIAMOND, GlassTheme.ACCENT_P1, "P1 · Terracotta"],
			[MinimalIcon.Kind.CIRCLE, GlassTheme.ACCENT_P2, "P2 · Indigo"],
		]:
			var lh := HBoxContainer.new()
			lh.add_theme_constant_override("separation", 10)
			var lic := MinimalIcon.new()
			lic.setup(int(l_item[0]), l_item[1] as Color, 28.0, 3.0)
			lh.add_child(lic)
			var ll := Label.new()
			ll.text = str(l_item[2])
			ll.add_theme_font_override("font", GlassTheme.ui_font(600))
			ll.add_theme_font_size_override("font_size", 21)
			ll.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
			lh.add_child(ll)
			leg_h.add_child(lh)
		_setup_list.add_child(leg_d["panel"])
	else:
		_refresh_tutorials()
		var done_count: int = 0
		for ti: Dictionary in _tutorials_cache:
			if bool(ti["completed"]):
				done_count += 1
		var lh_row := HBoxContainer.new()
		_setup_list.add_child(lh_row)
		var h_lbl := Label.new()
		h_lbl.text = "Lessons"
		h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 44.0))
		h_lbl.add_theme_font_size_override("font_size", 38)
		h_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
		lh_row.add_child(h_lbl)
		var prog := Label.new()
		prog.text = "%d / %d done" % [done_count, _tutorials_cache.size()]
		prog.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		prog.add_theme_font_override("font", GlassTheme.ui_font(600))
		prog.add_theme_font_size_override("font_size", 22)
		prog.add_theme_color_override("font_color", Color("#4D8232") if done_count == _tutorials_cache.size() else GlassTheme.SUN_INK_SECONDARY)
		lh_row.add_child(prog)

		for t_item: Dictionary in _tutorials_cache:
			var e: Dictionary = t_item["entry"]
			var done: bool = bool(t_item["completed"])
			var t_path: String = str(e["path"])
			var is_tour: bool = bool(e.get("is_live_tour", false))

			var card_d: Dictionary = GlassTheme.make_glass_panel(
				Color(0.98, 0.90, 0.68, 0.72) if is_tour else Color(1.0, 1.0, 1.0, 0.54),
				GlassTheme.RADIUS_CARD, 22, 20
			)
			var c_panel: PanelContainer = card_d["panel"]
			c_panel.custom_minimum_size = Vector2(0, 146)
			_setup_list.add_child(c_panel)

			var ch_h := HBoxContainer.new()
			ch_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ch_h.add_theme_constant_override("separation", 16)
			(card_d["content"] as MarginContainer).add_child(ch_h)

			var cv := VBoxContainer.new()
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cv.alignment = BoxContainer.ALIGNMENT_CENTER
			cv.add_theme_constant_override("separation", 4)
			ch_h.add_child(cv)

			var tag_lbl := Label.new()
			tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag_lbl.text = str(e.get("rule_tag", "Lesson")).to_upper()
			tag_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 3))
			tag_lbl.add_theme_font_size_override("font_size", 17)
			tag_lbl.add_theme_color_override("font_color", Color("#9E5E1B") if is_tour else GlassTheme.SUN_INK_SECONDARY)
			cv.add_child(tag_lbl)

			var title_row := HBoxContainer.new()
			title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title_row.add_theme_constant_override("separation", 10)
			cv.add_child(title_row)
			if done:
				var chk := MinimalIcon.new()
				chk.setup(MinimalIcon.Kind.CHECK, Color("#4D8232"), 28.0, 3.2)
				title_row.add_child(chk)
			var lbl := Label.new()
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl.text = str(e["title"])
			lbl.add_theme_font_override("font", GlassTheme.display_font(600, 36.0))
			lbl.add_theme_font_size_override("font_size", 29)
			lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
			title_row.add_child(lbl)

			var sub := Label.new()
			sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub.text = str(e["subtitle"])
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub.add_theme_font_override("font", GlassTheme.ui_font(400))
			sub.add_theme_font_size_override("font_size", 20)
			sub.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
			cv.add_child(sub)

			var go_d: Dictionary = GlassTheme.make_glass_button(
				"Watch" if is_tour else "Start",
				MinimalIcon.Kind.TOUR if is_tour else MinimalIcon.Kind.PLAY,
				Color(0.92, 0.72, 0.24, 0.90) if is_tour else GlassTheme.ACCENT_P1,
				Color("#231D15") if is_tour else Color("#FFFFFF"),
				92, 23, GlassTheme.RADIUS_PILL, 600, 22
			)
			var go_btn: Button = go_d["button"]
			go_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			go_btn.custom_minimum_size = Vector2(168, 92)
			go_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ch_h.add_child(go_btn)

			# Entire lesson card is a giant thumb-friendly tap target!
			var card_hit := Button.new()
			card_hit.flat = true
			card_hit.focus_mode = Control.FOCUS_NONE
			card_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			card_hit.pressed.connect(func() -> void: _tap_sfx(); _start_tutorial_by_path(t_path))
			c_panel.add_child(card_hit)

	_show_screen(_setup_panel)


func _add_section_heading(parent: Control, text: String) -> void:
	var h := Label.new()
	h.text = text
	h.add_theme_font_override("font", GlassTheme.display_font(600, 44.0))
	h.add_theme_font_size_override("font_size", 38)
	h.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	parent.add_child(h)


func _build_hud() -> void:
	_hud_panel = Control.new()
	_hud_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_hud_panel)

	# Row 1: Score capsules + Round + big Home / Help / Mute icons
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 20
	top.offset_right = -20
	top.offset_top = 42 + _safe_top
	top.offset_bottom = 140 + _safe_top
	top.add_theme_constant_override("separation", 10)
	_hud_panel.add_child(top)

	# P2 Indigo Harvest Capsule
	var p2_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.ACCENT_P2_SOFT, GlassTheme.RADIUS_PILL, 16, 10)
	_p2_basket_box = p2_d["panel"]
	_p2_basket_mat = p2_d["mat"]
	_p2_basket_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_p2_basket_box)
	var p2_v := VBoxContainer.new()
	p2_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p2_v.alignment = BoxContainer.ALIGNMENT_CENTER
	p2_v.add_theme_constant_override("separation", 0)
	(p2_d["content"] as MarginContainer).add_child(p2_v)
	var p2_h := HBoxContainer.new()
	p2_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p2_h.alignment = BoxContainer.ALIGNMENT_CENTER
	p2_h.add_theme_constant_override("separation", 8)
	p2_v.add_child(p2_h)
	var p2_ic := MinimalIcon.new()
	p2_ic.setup(MinimalIcon.Kind.CIRCLE, Color("#4A3F7A"), 26.0, 3.2)
	p2_h.add_child(p2_ic)
	_p2_basket_lbl = Label.new()
	_p2_basket_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p2_basket_lbl.text = "0 / 8"
	_p2_basket_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 32.0, 0, true))
	_p2_basket_lbl.add_theme_font_size_override("font_size", 28)
	_p2_basket_lbl.add_theme_color_override("font_color", Color("#2D254F"))
	p2_h.add_child(_p2_basket_lbl)
	_p2_turn_lbl = Label.new()
	_p2_turn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p2_turn_lbl.text = "INDIGO"
	_p2_turn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_p2_turn_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 2))
	_p2_turn_lbl.add_theme_font_size_override("font_size", 14)
	_p2_turn_lbl.add_theme_color_override("font_color", Color("#4A3F7A"))
	p2_v.add_child(_p2_turn_lbl)

	# Round glass pill
	var r_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_LIGHT, GlassTheme.RADIUS_PILL, 18, 10)
	var round_box: PanelContainer = r_d["panel"]
	top.add_child(round_box)
	_round_pill_lbl = Label.new()
	_round_pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_round_pill_lbl.text = "R1"
	_round_pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_pill_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_round_pill_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 1, true))
	_round_pill_lbl.add_theme_font_size_override("font_size", 24)
	_round_pill_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	(r_d["content"] as MarginContainer).add_child(_round_pill_lbl)
	_register_adaptive(r_d["mat"], _round_pill_lbl, null, false)

	# P1 Terracotta Harvest Capsule
	var p1_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.ACCENT_P1_SOFT, GlassTheme.RADIUS_PILL, 16, 10)
	_p1_basket_box = p1_d["panel"]
	_p1_basket_mat = p1_d["mat"]
	_p1_basket_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_p1_basket_box)
	var p1_v := VBoxContainer.new()
	p1_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p1_v.alignment = BoxContainer.ALIGNMENT_CENTER
	p1_v.add_theme_constant_override("separation", 0)
	(p1_d["content"] as MarginContainer).add_child(p1_v)
	var p1_h := HBoxContainer.new()
	p1_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p1_h.alignment = BoxContainer.ALIGNMENT_CENTER
	p1_h.add_theme_constant_override("separation", 8)
	p1_v.add_child(p1_h)
	var p1_ic := MinimalIcon.new()
	p1_ic.setup(MinimalIcon.Kind.DIAMOND, Color("#C85A32"), 26.0, 3.0)
	p1_h.add_child(p1_ic)
	_p1_basket_lbl = Label.new()
	_p1_basket_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p1_basket_lbl.text = "0 / 8"
	_p1_basket_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 32.0, 0, true))
	_p1_basket_lbl.add_theme_font_size_override("font_size", 28)
	_p1_basket_lbl.add_theme_color_override("font_color", Color("#7C3116"))
	p1_h.add_child(_p1_basket_lbl)
	_p1_turn_lbl = Label.new()
	_p1_turn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p1_turn_lbl.text = "YOUR TURN"
	_p1_turn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_p1_turn_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 2))
	_p1_turn_lbl.add_theme_font_size_override("font_size", 14)
	_p1_turn_lbl.add_theme_color_override("font_color", Color("#C85A32"))
	p1_v.add_child(_p1_turn_lbl)

	# Large in-game Mute, Help, and Home circles (96x98 px each)
	var mute_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.SOUND_ON, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 96, 30, GlassTheme.RADIUS_PILL, 500, 12)
	var mute_btn: Button = mute_d["button"]
	mute_btn.custom_minimum_size = Vector2(94, 96)
	_mute_icon = mute_d["icon"]
	mute_btn.pressed.connect(func() -> void:
		var nxt: bool = not bool(save_manager.get_setting("sfx_enabled", true))
		save_manager.set_setting("sfx_enabled", nxt)
		save_manager.set_setting("music_enabled", nxt)
		_apply_settings()
		_tap_sfx()
		_show_toast("Sound on" if nxt else "Sound muted")
	)
	top.add_child(mute_btn)
	_register_adaptive(mute_d["mat"], null, mute_d["icon"], false)

	var help_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.HELP, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 96, 30, GlassTheme.RADIUS_PILL, 500, 12)
	var help_btn: Button = help_d["button"]
	help_btn.custom_minimum_size = Vector2(94, 96)
	help_btn.pressed.connect(func() -> void: _tap_sfx(); _guide_modal.visible = true)
	top.add_child(help_btn)
	_register_adaptive(help_d["mat"], null, help_d["icon"], false)

	var home_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.HOME, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 96, 30, GlassTheme.RADIUS_PILL, 500, 12)
	var home_btn: Button = home_d["button"]
	home_btn.custom_minimum_size = Vector2(96, 96)
	home_btn.pressed.connect(func() -> void:
		_tap_sfx()
		tut_director.stop_tour()
		tut_hand.hide_hand()
		_persist_active_match()
		_show_title()
	)
	top.add_child(home_btn)
	_register_adaptive(home_d["mat"], null, home_d["icon"], false)

	# Row 2: Enlarged Rain forecast glass chips (88px tall) + Compass (96x88px)
	var clouds_row := HBoxContainer.new()
	clouds_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clouds_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	clouds_row.offset_left = 20
	clouds_row.offset_right = -126
	clouds_row.offset_top = 152 + _safe_top
	clouds_row.offset_bottom = 240 + _safe_top
	clouds_row.add_theme_constant_override("separation", 10)
	_hud_panel.add_child(clouds_row)
	_cloud_btns.clear()
	for ci: int in range(3):
		var cd: Dictionary = GlassTheme.make_glass_button("R%d" % (ci + 1), MinimalIcon.Kind.CLOUD, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 88, 23, GlassTheme.RADIUS_PILL, 600, 16)
		var cb: Button = cd["button"]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c_idx: int = ci
		cb.pressed.connect(func() -> void: _toggle_cloud_forecast(c_idx))
		clouds_row.add_child(cb)
		_cloud_btns.append(cd)
		_register_adaptive(cd["mat"], cd["label"], cd["icon"], false)

	var comp_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.COMPASS, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 88, 30, GlassTheme.RADIUS_PILL, 500, 12)
	var comp_btn: Button = comp_d["button"]
	comp_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	comp_btn.offset_left = -116
	comp_btn.offset_right = -20
	comp_btn.offset_top = 152 + _safe_top
	comp_btn.offset_bottom = 240 + _safe_top
	comp_btn.pressed.connect(func() -> void:
		_tap_sfx()
		diorama.diorama_camera.reset_to_home(false)
		_show_toast("Camera reset")
	)
	_hud_panel.add_child(comp_btn)
	_register_adaptive(comp_d["mat"], null, comp_d["icon"], false)

	# Toggleable H/W data overlay button neatly tucked below Compass (off by default!)
	_layers_btn_dict = GlassTheme.make_glass_button("", MinimalIcon.Kind.LAYERS, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 84, 28, GlassTheme.RADIUS_PILL, 500, 12)
	var layers_btn: Button = _layers_btn_dict["button"]
	layers_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	layers_btn.offset_left = -116
	layers_btn.offset_right = -20
	layers_btn.offset_top = 252 + _safe_top
	layers_btn.offset_bottom = 336 + _safe_top
	layers_btn.pressed.connect(_on_toggle_data_overlay)
	_hud_panel.add_child(layers_btn)
	_register_adaptive(_layers_btn_dict["mat"], null, _layers_btn_dict["icon"], false)

	# Preview outcome summary ribbon
	var pb_d: Dictionary = GlassTheme.make_glass_panel(Color(0.14, 0.36, 0.50, 0.86), GlassTheme.RADIUS_PILL, 26, 12)
	_preview_banner = pb_d["panel"]
	_preview_banner_mat = pb_d["mat"]
	_preview_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(pb_d["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_preview_banner.offset_left = 44
	_preview_banner.offset_right = -128
	_preview_banner.offset_top = 254 + _safe_top
	_preview_banner.offset_bottom = 318 + _safe_top
	_preview_banner.visible = false
	_preview_banner_lbl = Label.new()
	_preview_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_banner_lbl.text = "Preview · Tap any tile to edit"
	_preview_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_preview_banner_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 1))
	_preview_banner_lbl.add_theme_font_size_override("font_size", 21)
	_preview_banner_lbl.add_theme_color_override("font_color", Color("#F4FAFD"))
	(pb_d["content"] as MarginContainer).add_child(_preview_banner_lbl)
	_hud_panel.add_child(_preview_banner)

	# One-time quiet camera orbit/pinch hint pill
	var oh_d: Dictionary = GlassTheme.make_glass_panel(Color(0.14, 0.16, 0.22, 0.72), GlassTheme.RADIUS_PILL, 24, 10)
	_orbit_hint_panel = oh_d["panel"]
	_orbit_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(oh_d["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_orbit_hint_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_orbit_hint_panel.offset_left = -215
	_orbit_hint_panel.offset_right = 215
	_orbit_hint_panel.offset_top = -316 - _safe_bottom
	_orbit_hint_panel.offset_bottom = -258 - _safe_bottom
	_orbit_hint_panel.visible = false
	var oh_lbl := Label.new()
	oh_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oh_lbl.text = "Drag to orbit · Pinch to zoom"
	oh_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	oh_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	oh_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	oh_lbl.add_theme_font_size_override("font_size", 20)
	oh_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	(oh_d["content"] as MarginContainer).add_child(oh_lbl)
	_hud_panel.add_child(_orbit_hint_panel)

	# Rich Interactive Tutorial / Live Tour banner
	var tb_d: Dictionary = GlassTheme.make_glass_panel(Color(1.0, 0.99, 0.95, 0.90), GlassTheme.RADIUS_CARD, 20, 16)
	_tour_banner = tb_d["panel"]
	_tour_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tour_banner.offset_left = 20
	_tour_banner.offset_right = -128
	_tour_banner.offset_top = 254 + _safe_top
	_tour_banner.offset_bottom = 456 + _safe_top
	_tour_banner.visible = false
	_hud_panel.add_child(_tour_banner)

	var tb_root_v := VBoxContainer.new()
	tb_root_v.add_theme_constant_override("separation", 10)
	(tb_d["content"] as MarginContainer).add_child(tb_root_v)

	var tb_h := HBoxContainer.new()
	tb_h.add_theme_constant_override("separation", 14)
	tb_root_v.add_child(tb_h)

	var accent_bar := Panel.new()
	accent_bar.custom_minimum_size = Vector2(6, 0)
	accent_bar.add_theme_stylebox_override("panel", _make_pip_style(Color("#E5AC2A"), 3))
	tb_h.add_child(accent_bar)

	var tb_v := VBoxContainer.new()
	tb_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_v.alignment = BoxContainer.ALIGNMENT_CENTER
	tb_v.add_theme_constant_override("separation", 4)
	tb_h.add_child(tb_v)

	_tour_badge_lbl = Label.new()
	_tour_badge_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 3))
	_tour_badge_lbl.add_theme_font_size_override("font_size", 17)
	_tour_badge_lbl.add_theme_color_override("font_color", Color("#A46816"))
	tb_v.add_child(_tour_badge_lbl)

	_tour_text_lbl = Label.new()
	_tour_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tour_text_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	_tour_text_lbl.add_theme_font_size_override("font_size", 22)
	_tour_text_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	tb_v.add_child(_tour_text_lbl)

	_tour_math_lbl = Label.new()
	_tour_math_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tour_math_lbl.visible = false
	_tour_math_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_tour_math_lbl.add_theme_font_size_override("font_size", 19)
	_tour_math_lbl.add_theme_color_override("font_color", GlassTheme.ACCENT_WATER)
	tb_v.add_child(_tour_math_lbl)

	# Clear, separate, thumb-friendly tutorial action row (Show Me · Hint · Replay · Reset · Next)
	var tb_btns := HBoxContainer.new()
	tb_btns.add_theme_constant_override("separation", 8)
	tb_root_v.add_child(tb_btns)

	_tour_replay_btn = GlassTheme.make_glass_button("Replay", MinimalIcon.Kind.RESET, Color(1.0, 1.0, 1.0, 0.65), GlassTheme.SUN_INK_PRIMARY, 84, 21, GlassTheme.RADIUS_PILL, 600, 16)
	(_tour_replay_btn["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_tour_replay_btn["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		tut_director.replay_current_beat()
	)
	tb_btns.add_child(_tour_replay_btn["button"])

	_tour_showme_btn = GlassTheme.make_glass_button("Show Me", MinimalIcon.Kind.TOUR, Color(0.95, 0.78, 0.34, 0.88), Color("#231D15"), 84, 21, GlassTheme.RADIUS_PILL, 600, 16)
	(_tour_showme_btn["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_tour_showme_btn["button"] as Button).pressed.connect(_on_lesson_show_me)
	tb_btns.add_child(_tour_showme_btn["button"])

	_tour_hint_btn = GlassTheme.make_glass_button("Rule", MinimalIcon.Kind.HINT, Color(1.0, 1.0, 1.0, 0.65), GlassTheme.SUN_INK_PRIMARY, 84, 21, GlassTheme.RADIUS_PILL, 600, 16)
	(_tour_hint_btn["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_tour_hint_btn["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		_tour_hint_open = not _tour_hint_open
		_update_tour_math_visibility()
	)
	tb_btns.add_child(_tour_hint_btn["button"])

	_tour_reset_btn = GlassTheme.make_glass_button("Reset", MinimalIcon.Kind.RESET, Color(1.0, 1.0, 1.0, 0.65), GlassTheme.SUN_INK_PRIMARY, 84, 21, GlassTheme.RADIUS_PILL, 600, 16)
	(_tour_reset_btn["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_tour_reset_btn["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		if controller.tutorial_path != "":
			_start_tutorial_by_path(controller.tutorial_path)
	)
	tb_btns.add_child(_tour_reset_btn["button"])

	_tour_next_btn = GlassTheme.make_glass_button("Try it", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 84, 21, GlassTheme.RADIUS_PILL, 600, 18)
	(_tour_next_btn["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_tour_next_btn["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		if tut_director.beat_mode == TutorialDirector.BeatMode.WATCH:
			tut_director.skip_watch_to_try()
		else:
			tut_director.advance_beat()
	)
	tb_btns.add_child(_tour_next_btn["button"])

	# Bottom slender glass dock (big 116px thumb targets!)
	var bottom_wrap := VBoxContainer.new()
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_wrap.offset_left = 22
	bottom_wrap.offset_right = -22
	bottom_wrap.offset_top = -224 - _safe_bottom
	bottom_wrap.offset_bottom = -32 - _safe_bottom
	bottom_wrap.add_theme_constant_override("separation", 12)
	_hud_panel.add_child(bottom_wrap)

	_tray_center = CenterContainer.new()
	_tray_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.add_child(_tray_center)
	var tray_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_LIGHT, GlassTheme.RADIUS_PILL, 26, 12)
	_tray_center.add_child(tray_d["panel"])
	var tray_h := HBoxContainer.new()
	tray_h.alignment = BoxContainer.ALIGNMENT_CENTER
	tray_h.add_theme_constant_override("separation", 12)
	(tray_d["content"] as MarginContainer).add_child(tray_h)

	var st_ic := MinimalIcon.new()
	st_ic.setup(MinimalIcon.Kind.STEP, GlassTheme.SUN_INK_SECONDARY, 26.0, 3.0)
	tray_h.add_child(st_ic)
	_register_adaptive(tray_d["mat"], null, st_ic, false)

	_boot_pips.clear()
	for _bi: int in range(6):
		var pr := Panel.new()
		pr.custom_minimum_size = Vector2(20, 20)
		pr.add_theme_stylebox_override("panel", _make_pip_style(Color("#5A8E3E"), 999))
		tray_h.add_child(pr)
		_boot_pips.append(pr)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(2, 24)
	divider.color = Color(0.3, 0.25, 0.2, 0.25)
	tray_h.add_child(divider)

	var ed_ic := MinimalIcon.new()
	ed_ic.setup(MinimalIcon.Kind.DIG, GlassTheme.SUN_INK_SECONDARY, 26.0, 3.0)
	tray_h.add_child(ed_ic)
	_register_adaptive(tray_d["mat"], null, ed_ic, false)

	_shovel_pips.clear()
	for _si: int in range(3):
		var sr := Panel.new()
		sr.custom_minimum_size = Vector2(22, 22)
		sr.add_theme_stylebox_override("panel", _make_pip_style(Color("#C85A32"), 6))
		tray_h.add_child(sr)
		_shovel_pips.append(sr)

	_bottom_plan_row = HBoxContainer.new()
	_bottom_plan_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_plan_row.add_theme_constant_override("separation", 12)
	bottom_wrap.add_child(_bottom_plan_row)

	var undo_d: Dictionary = GlassTheme.make_glass_button("Undo", MinimalIcon.Kind.UNDO, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 116, 26, GlassTheme.RADIUS_PILL, 600)
	_undo_btn = undo_d["button"]
	_undo_lbl = undo_d["label"]
	_undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_btn.button_down.connect(func() -> void:
		_undo_hold_active = true
		_undo_hold_timer = 0.0
		_undo_cleared_on_hold = false
	)
	_undo_btn.button_up.connect(func() -> void:
		_undo_hold_active = false
	)
	_undo_btn.pressed.connect(func() -> void:
		if _undo_cleared_on_hold:
			_undo_cleared_on_hold = false
			return
		_on_undo()
	)
	_bottom_plan_row.add_child(_undo_btn)
	_register_adaptive(undo_d["mat"], undo_d["label"], undo_d["icon"], false)

	_preview_btn_dict = GlassTheme.make_glass_button("Preview", MinimalIcon.Kind.PREVIEW, Color(0.84, 0.92, 0.96, 0.76), Color("#1A4F6B"), 116, 26, GlassTheme.RADIUS_PILL, 600)
	(_preview_btn_dict["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_preview_btn_dict["button"] as Button).pressed.connect(_on_toggle_preview)
	_bottom_plan_row.add_child(_preview_btn_dict["button"])

	var go_d: Dictionary = GlassTheme.make_glass_button("Confirm", MinimalIcon.Kind.CHECK, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 116, 27, GlassTheme.RADIUS_PILL, 600)
	_confirm_btn = go_d["button"]
	_confirm_mat = go_d["mat"]
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.pressed.connect(_on_confirm)
	_nudge_lbl = go_d["label"]
	_bottom_plan_row.add_child(_confirm_btn)

	_bottom_play_row = HBoxContainer.new()
	_bottom_play_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_play_row.add_theme_constant_override("separation", 12)
	_bottom_play_row.visible = false
	bottom_wrap.add_child(_bottom_play_row)

	var chip_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_PILL, 26, 16)
	var chip_box: PanelContainer = chip_d["panel"]
	chip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_chip_lbl = Label.new()
	_event_chip_lbl.text = "Resolving"
	_event_chip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_event_chip_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_event_chip_lbl.add_theme_font_size_override("font_size", 25)
	_event_chip_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	(chip_d["content"] as MarginContainer).add_child(_event_chip_lbl)
	_bottom_play_row.add_child(chip_box)
	_register_adaptive(chip_d["mat"], _event_chip_lbl, null, true)

	var spd_d: Dictionary = GlassTheme.make_glass_button("1×", -1, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 108, 26, GlassTheme.RADIUS_PILL, 600, 18)
	(spd_d["button"] as Button).custom_minimum_size = Vector2(126, 108)
	(spd_d["button"] as Button).pressed.connect(_on_toggle_speed)
	_speed_lbl = spd_d["label"]
	_bottom_play_row.add_child(spd_d["button"])
	_register_adaptive(spd_d["mat"], spd_d["label"], null, false)

	var skip_d: Dictionary = GlassTheme.make_glass_button("Skip", MinimalIcon.Kind.SKIP, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 108, 26, GlassTheme.RADIUS_PILL, 600, 22)
	(skip_d["button"] as Button).custom_minimum_size = Vector2(180, 108)
	(skip_d["button"] as Button).pressed.connect(func() -> void: director.skip_to_end())
	_bottom_play_row.add_child(skip_d["button"])

	# Read-only Tile Inspector chip
	_inspector_chip = TileInspectorChip.new()
	_inspector_chip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_panel.add_child(_inspector_chip)
	_inspector_chip.set_safe_bottom(_safe_bottom)

	# Floating glassy action bubble over tapped adjacent soil block
	_action_bubble = WorldActionBubble.new()
	_action_bubble.step_pressed.connect(_on_bubble_step)
	_action_bubble.dig_pressed.connect(_on_bubble_dig)
	_action_bubble.raise_pressed.connect(_on_bubble_raise)
	_action_bubble.clear_pressed.connect(_on_bubble_clear)
	_action_bubble.disabled_reason.connect(func(msg: String) -> void: _show_toast(msg))
	_action_bubble.close_pressed.connect(func() -> void: _selected_tile = -1; _action_bubble.hide_bubble(); _refresh_overlays())
	_hud_panel.add_child(_action_bubble)


func _build_handover() -> void:
	_handover_panel = Control.new()
	_handover_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_handover_panel)

	_handover_veil = ColorRect.new()
	_handover_veil.color = Color("#EAE3D7")
	_handover_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_handover_panel.add_child(_handover_veil)

	var hc := CenterContainer.new()
	hc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_handover_panel.add_child(hc)
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 46, 42)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(720, 0)
	hc.add_child(card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 24)
	(card_d["content"] as MarginContainer).add_child(v)

	_handover_title_lbl = Label.new()
	_handover_title_lbl.text = "Player 2"
	_handover_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handover_title_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 60.0))
	_handover_title_lbl.add_theme_font_size_override("font_size", 54)
	_handover_title_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	v.add_child(_handover_title_lbl)

	var sub := Label.new()
	sub.text = "Pass phone · Choices stay hidden"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", GlassTheme.ui_font(400))
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	v.add_child(sub)

	_handover_btn_dict = GlassTheme.make_glass_button("Ready", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 116, 30, GlassTheme.RADIUS_PILL, 600)
	(_handover_btn_dict["button"] as Button).pressed.connect(func() -> void:
		if Time.get_ticks_msec() * 0.001 < _handover_ready_at:
			return
		_tap_sfx()
		controller.handover_active = false
		_show_screen(_hud_panel)
		diorama.diorama_camera.input_enabled = true
		_refresh_hud()
		_refresh_overlays()
	)
	v.add_child(_handover_btn_dict["button"])


func _build_result() -> void:
	_result_panel = CenterContainer.new()
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.add_child(_result_panel)
	var res_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 44, 40)
	var r_card: PanelContainer = res_d["panel"]
	r_card.custom_minimum_size = Vector2(720, 0)
	_result_panel.add_child(r_card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 20)
	(res_d["content"] as MarginContainer).add_child(v)

	_result_title_lbl = Label.new()
	_result_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 60.0))
	_result_title_lbl.add_theme_font_size_override("font_size", 48)
	_result_title_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	v.add_child(_result_title_lbl)

	_result_score_lbl = Label.new()
	_result_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_score_lbl.add_theme_font_override("font", GlassTheme.display_font(500, 36.0, 0, true))
	_result_score_lbl.add_theme_font_size_override("font_size", 36)
	_result_score_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	v.add_child(_result_score_lbl)

	_result_stats_lbl = Label.new()
	_result_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_stats_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	_result_stats_lbl.add_theme_font_size_override("font_size", 21)
	_result_stats_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	v.add_child(_result_stats_lbl)

	_result_primary_btn = GlassTheme.make_glass_button("Play Again", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 108, 28, GlassTheme.RADIUS_PILL, 600)
	(_result_primary_btn["button"] as Button).pressed.connect(_on_result_primary_pressed)
	v.add_child(_result_primary_btn["button"])

	_result_secondary_btn = GlassTheme.make_glass_button("Title", MinimalIcon.Kind.HOME, Color(1.0, 1.0, 1.0, 0.56), GlassTheme.SUN_INK_PRIMARY, 100, 26, GlassTheme.RADIUS_PILL, 600)
	(_result_secondary_btn["button"] as Button).pressed.connect(_on_result_secondary_pressed)
	v.add_child(_result_secondary_btn["button"])


func _find_next_tutorial_path() -> String:
	var found: bool = false
	for item: Dictionary in _tutorials_cache:
		var p: String = str((item["entry"] as Dictionary).get("path", ""))
		if found:
			return p
		if p == controller.tutorial_path:
			found = true
	return ""


func _on_result_primary_pressed() -> void:
	_tap_sfx()
	if controller.mode == PlanController.MODE_TUTORIAL:
		var nxt: String = _find_next_tutorial_path()
		if nxt != "":
			_start_tutorial_by_path(nxt)
		else:
			_open_setup("tutorial")
	else:
		_open_setup("solo" if controller.mode == PlanController.MODE_SOLO_AI else "pnp")


func _on_result_secondary_pressed() -> void:
	_tap_sfx()
	if controller.mode == PlanController.MODE_TUTORIAL:
		_open_setup("tutorial")
	else:
		_show_title()


func _build_settings_modal() -> void:
	_settings_modal = Control.new()
	_settings_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_modal.visible = false
	_ui_layer.add_child(_settings_modal)

	var scrim := Button.new()
	scrim.flat = true
	scrim.focus_mode = Control.FOCUS_NONE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.pressed.connect(func() -> void: _tap_sfx(); _settings_modal.visible = false)
	var dim := ColorRect.new()
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0.08, 0.09, 0.12, 0.34)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_modal.add_child(dim)
	_settings_modal.add_child(scrim)

	var sc := CenterContainer.new()
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_modal.add_child(sc)
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 38, 34)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(820, 0)
	sc.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	(card_d["content"] as MarginContainer).add_child(v)
	_add_section_heading(v, "Settings")

	v.add_child(_make_setting_toggle("Sound effects", "sfx_enabled"))
	v.add_child(_make_setting_toggle("Rain ambience", "music_enabled"))
	v.add_child(_make_setting_toggle("Hide screen on pause", "auto_mask_on_pause"))

	# Full-row clickable Playback speed control
	var spd_row := Button.new()
	spd_row.flat = true
	spd_row.focus_mode = Control.FOCUS_NONE
	spd_row.custom_minimum_size = Vector2(0, 88)
	var spd_h := HBoxContainer.new()
	spd_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spd_row.add_child(spd_h)
	var sl := Label.new()
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.text = "Playback speed"
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sl.add_theme_font_override("font", GlassTheme.ui_font(500))
	sl.add_theme_font_size_override("font_size", 26)
	sl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	spd_h.add_child(sl)
	var spd_b: Dictionary = GlassTheme.make_glass_button("2×" if int(save_manager.get_setting("anim_speed", 1)) >= 2 else "1×", -1, Color(1.0, 1.0, 1.0, 0.65), GlassTheme.SUN_INK_PRIMARY, 84, 24, GlassTheme.RADIUS_PILL, 600, 22)
	(spd_b["button"] as Button).mouse_filter = Control.MOUSE_FILTER_IGNORE
	(spd_b["button"] as Button).custom_minimum_size = Vector2(158, 84)
	spd_h.add_child(spd_b["button"])
	spd_row.pressed.connect(func() -> void:
		_on_toggle_speed()
		(spd_b["label"] as Label).text = _speed_lbl.text
	)
	v.add_child(spd_row)

	# Camera sensitivity slider
	var sens_v := VBoxContainer.new()
	sens_v.add_theme_constant_override("separation", 6)
	v.add_child(sens_v)
	var sens_h := HBoxContainer.new()
	sens_v.add_child(sens_h)
	var sens_l := Label.new()
	sens_l.text = "Camera sensitivity"
	sens_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_l.add_theme_font_override("font", GlassTheme.ui_font(500))
	sens_l.add_theme_font_size_override("font_size", 24)
	sens_l.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	sens_h.add_child(sens_l)
	var sens_val_lbl := Label.new()
	var cur_sens: float = float(save_manager.get_setting("camera_sensitivity", 1.0))
	sens_val_lbl.text = "%.1f×" % cur_sens
	sens_val_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	sens_val_lbl.add_theme_font_size_override("font_size", 24)
	sens_val_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	sens_h.add_child(sens_val_lbl)
	var slider := HSlider.new()
	slider.min_value = 0.5
	slider.max_value = 1.8
	slider.step = 0.1
	slider.value = cur_sens
	slider.custom_minimum_size = Vector2(0, 62)
	slider.value_changed.connect(func(val: float) -> void:
		save_manager.set_setting("camera_sensitivity", val)
		sens_val_lbl.text = "%.1f×" % val
		diorama.diorama_camera.set_camera_sensitivity(val)
	)
	sens_v.add_child(slider)

	var close_d: Dictionary = GlassTheme.make_glass_button("Done", MinimalIcon.Kind.CHECK, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 104, 27, GlassTheme.RADIUS_PILL, 600)
	(close_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _settings_modal.visible = false)
	v.add_child(close_d["button"])


func _make_setting_toggle(label_txt: String, key: String) -> Control:
	var row_btn := Button.new()
	row_btn.flat = true
	row_btn.focus_mode = Control.FOCUS_NONE
	row_btn.custom_minimum_size = Vector2(0, 88)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 14)
	row_btn.add_child(row)
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = label_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", GlassTheme.ui_font(500))
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	row.add_child(l)
	var on_val: bool = bool(save_manager.get_setting(key, true))
	var bd: Dictionary = GlassTheme.make_glass_button("On" if on_val else "Off", -1, GlassTheme.ACCENT_STEP if on_val else Color(1.0, 1.0, 1.0, 0.50), Color("#FFFFFF") if on_val else GlassTheme.SUN_INK_PRIMARY, 84, 24, GlassTheme.RADIUS_PILL, 600, 20)
	var pill: Button = bd["button"]
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.custom_minimum_size = Vector2(158, 84)
	row.add_child(pill)
	row_btn.pressed.connect(func() -> void:
		var nxt: bool = not bool(save_manager.get_setting(key, true))
		save_manager.set_setting(key, nxt)
		_apply_settings()
		(bd["label"] as Label).text = "On" if nxt else "Off"
		(bd["label"] as Label).add_theme_color_override("font_color", Color("#FFFFFF") if nxt else GlassTheme.SUN_INK_PRIMARY)
		(bd["mat"] as ShaderMaterial).set_shader_parameter("glass_color", GlassTheme.ACCENT_STEP if nxt else Color(1.0, 1.0, 1.0, 0.50))
		_tap_sfx()
	)
	return row_btn


func _open_settings() -> void:
	_settings_modal.visible = true


func _build_guide_modal() -> void:
	_guide_modal = Control.new()
	_guide_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_modal.visible = false
	_ui_layer.add_child(_guide_modal)

	var dim := ColorRect.new()
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0.08, 0.09, 0.12, 0.34)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_modal.add_child(dim)
	var scrim := Button.new()
	scrim.flat = true
	scrim.focus_mode = Control.FOCUS_NONE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.pressed.connect(func() -> void: _tap_sfx(); _guide_modal.visible = false)
	_guide_modal.add_child(scrim)

	var gc := CenterContainer.new()
	gc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_modal.add_child(gc)
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 38, 34)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(840, 0)
	gc.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	(card_d["content"] as MarginContainer).add_child(v)
	_add_section_heading(v, "Field Guide")

	var rules: Array[Array] = [
		[MinimalIcon.Kind.STEP, "Movement", "Up to 6 steps per round. Climb diff 1. Water 2+ deep & rock block walking."],
		[MinimalIcon.Kind.DIG, "Shape Earth", "3 Dig or Raise edits next to your farmer. Choices lock simultaneously."],
		[MinimalIcon.Kind.CLOUD, "Water Flow", "Rain falls, then water flows downhill whenever surface diff is 2+."],
		[MinimalIcon.Kind.DIAMOND, "Rice Crops", "1–2 water grows rice. 0 dries it. 3+ floods it. Stage 3 = 1 harvest."],
		[MinimalIcon.Kind.RAISE, "Bunds & Rivers", "3+ flow erodes soil (−1). Bunds touching 3+ water twice collapse (−2)."],
	]
	for r: Array in rules:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var ic := MinimalIcon.new()
		ic.setup(int(r[0]), GlassTheme.ACCENT_P1, 36.0, 3.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rt := Label.new()
		rt.text = str(r[1])
		rt.add_theme_font_override("font", GlassTheme.ui_font(600))
		rt.add_theme_font_size_override("font_size", 24)
		rt.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
		tv.add_child(rt)
		var rd := Label.new()
		rd.text = str(r[2])
		rd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rd.add_theme_font_override("font", GlassTheme.ui_font(400))
		rd.add_theme_font_size_override("font_size", 20)
		rd.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
		tv.add_child(rd)
		row.add_child(tv)
		v.add_child(row)

	var close_d: Dictionary = GlassTheme.make_glass_button("Close", -1, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 104, 27, GlassTheme.RADIUS_PILL, 600)
	(close_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _guide_modal.visible = false)
	v.add_child(close_d["button"])


func _build_fail_modal() -> void:
	_fail_modal = Control.new()
	_fail_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fail_modal.visible = false
	_ui_layer.add_child(_fail_modal)

	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.09, 0.12, 0.36)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fail_modal.add_child(dim)

	var fc := CenterContainer.new()
	fc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fail_modal.add_child(fc)
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 40, 36)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(760, 0)
	fc.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	(card_d["content"] as MarginContainer).add_child(v)
	_add_section_heading(v, "Not quite")

	_fail_reason_lbl = Label.new()
	_fail_reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fail_reason_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	_fail_reason_lbl.add_theme_font_size_override("font_size", 24)
	_fail_reason_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	v.add_child(_fail_reason_lbl)

	var btn_r := HBoxContainer.new()
	btn_r.add_theme_constant_override("separation", 14)
	v.add_child(btn_r)

	var sm_d: Dictionary = GlassTheme.make_glass_button("Show Me", MinimalIcon.Kind.TOUR, Color(0.95, 0.78, 0.34, 0.90), Color("#231D15"), 102, 25, GlassTheme.RADIUS_PILL, 600)
	(sm_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(sm_d["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		_fail_modal.visible = false
		_start_tutorial_by_path(controller.tutorial_path)
		call_deferred("_on_lesson_show_me")
	)
	btn_r.add_child(sm_d["button"])

	var rt_d: Dictionary = GlassTheme.make_glass_button("Retry", MinimalIcon.Kind.RESET, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 102, 25, GlassTheme.RADIUS_PILL, 600)
	(rt_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(rt_d["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		_fail_modal.visible = false
		_start_tutorial_by_path(controller.tutorial_path)
	)
	btn_r.add_child(rt_d["button"])


func _build_digest_strip() -> void:
	var dd: Dictionary = GlassTheme.make_glass_panel(Color(0.14, 0.16, 0.22, 0.84), GlassTheme.RADIUS_PILL, 28, 12)
	_digest_panel = dd["panel"]
	_digest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(dd["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_digest_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_digest_panel.offset_left = 68
	_digest_panel.offset_right = -68
	_digest_panel.offset_top = 258 + _safe_top
	_digest_panel.offset_bottom = 322 + _safe_top
	_digest_panel.visible = false
	_digest_lbl = Label.new()
	_digest_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_digest_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_digest_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_digest_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_digest_lbl.add_theme_font_size_override("font_size", 22)
	_digest_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	(dd["content"] as MarginContainer).add_child(_digest_lbl)
	_ui_layer.add_child(_digest_panel)


func _build_toast() -> void:
	var td: Dictionary = GlassTheme.make_glass_panel(Color(0.12, 0.14, 0.18, 0.86), GlassTheme.RADIUS_PILL, 28, 12)
	_toast_panel = td["panel"]
	_toast_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.offset_left = -220
	_toast_panel.offset_right = 220
	_toast_panel.offset_top = -396 - _safe_bottom
	_toast_panel.offset_bottom = -332 - _safe_bottom
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(td["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl = Label.new()
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_toast_lbl.add_theme_font_size_override("font_size", 24)
	_toast_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	(td["content"] as MarginContainer).add_child(_toast_lbl)
	_ui_layer.add_child(_toast_panel)


func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_panel.visible = true
	_toast_timer = 1.6


func _show_digest(msg: String) -> void:
	if msg == "":
		return
	_digest_lbl.text = msg
	_digest_panel.visible = true
	_digest_timer = 2.8


func _show_screen(target: Control) -> void:
	for p: Control in [_title_panel, _setup_panel, _hud_panel, _handover_panel, _result_panel]:
		if p != null:
			p.visible = (p == target)


func _compute_safe_area() -> void:
	_safe_top = 0.0
	_safe_bottom = 0.0
	if not (OS.has_feature("mobile") or OS.get_name() == "Android" or OS.get_name() == "iOS"):
		return
	var win_pos: Vector2i = DisplayServer.window_get_position()
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var vp_sz: Vector2 = get_viewport_rect().size
	if win_sz.y <= 0 or safe.size.y <= 0 or vp_sz.y <= 0.0:
		return
	var win_rect := Rect2i(win_pos, win_sz)
	var clipped: Rect2i = safe.intersection(win_rect)
	if clipped.size.y <= 0:
		return
	var scale_y: float = vp_sz.y / float(win_sz.y)
	var top_px: int = maxi(0, clipped.position.y - win_pos.y)
	var bot_px: int = maxi(0, (win_pos.y + win_sz.y) - (clipped.position.y + clipped.size.y))
	_safe_top = clampf(float(top_px) * scale_y, 0.0, 160.0)
	_safe_bottom = clampf(float(bot_px) * scale_y, 0.0, 140.0)


func _is_ai_thinking() -> bool:
	return _ai_task_id >= 0 and _ai_pending_gen == _ai_gen


func _is_ui_blocking_camera() -> bool:
	if _hud_panel == null or not _hud_panel.visible:
		return true
	if _settings_modal != null and _settings_modal.visible:
		return true
	if _guide_modal != null and _guide_modal.visible:
		return true
	if _fail_modal != null and _fail_modal.visible:
		return true
	if controller != null and controller.handover_active:
		return true
	if director != null and director.is_playing():
		return true
	if _is_ai_thinking():
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if diorama == null or diorama.diorama_camera == null:
		return
	if _is_ui_blocking_camera():
		return
	diorama.diorama_camera.handle_input_event(event)


func _get_confirm_btn_center() -> Vector2:
	if _confirm_btn == null or not is_instance_valid(_confirm_btn):
		return Vector2(-1000.0, -1000.0)
	return _confirm_btn.global_position + _confirm_btn.size * 0.5


func _cancel_ai_task() -> void:
	_ai_gen += 1
	_ai_pending_gen = -1
	if _ai_task_id >= 0:
		_ai_mutex.lock()
		var ready: bool = _ai_ready
		_ai_mutex.unlock()
		if ready:
			WorkerThreadPool.wait_for_task_completion(_ai_task_id)
			_ai_task_id = -1


func _show_title() -> void:
	_cancel_ai_task()
	director.cancel_playback()
	tut_director.stop_tour()
	tut_hand.hide_hand()
	if _action_bubble != null:
		_action_bubble.hide_bubble()
	if _inspector_chip != null:
		_inspector_chip.hide_chip()
	if _fail_modal != null:
		_fail_modal.visible = false
	if _digest_panel != null:
		_digest_panel.visible = false
	_active_cloud_idx = -1
	_nudge_active = false
	if controller != null:
		controller.close_preview()
	_update_preview_button_visual(false)
	_preview_banner.visible = false
	_tour_banner.visible = false
	_bottom_play_row.visible = false
	_bottom_plan_row.visible = true
	diorama.path_overlay.clear_all()
	diorama.water_layer.clear_rain_forecast()
	diorama.hide_preview_ghost()
	diorama.hide_active_farmer_beacon()
	diorama.set_data_overlay_visible(false)
	_update_layers_btn_visual(false)
	if _orbit_hint_panel != null:
		_orbit_hint_panel.visible = false
		_orbit_hint_timer = 0.0
	diorama.diorama_camera.reset_gestures()
	diorama.diorama_camera.auto_turntable = true
	diorama.diorama_camera.input_enabled = false
	diorama.set_storm_intensity(0.0)
	_continue_btn.visible = save_manager.has_active_match()
	_show_screen(_title_panel)


func _start_tutorial_by_path(path: String) -> void:
	tut_director.stop_tour()
	tut_hand.hide_hand()
	if _fail_modal != null:
		_fail_modal.visible = false
	var bundle: Dictionary = TutorialLoader.load_tutorial(path)
	if not bool(bundle.get("ok", false)):
		return
	if controller.start_tutorial(bundle, balance, path):
		_enter_gameplay()
		_tour_hint_open = false
		var beats: Array = controller.tutorial_meta.get("demo_beats", [])
		if controller.is_live_tour and not beats.is_empty():
			_tour_banner.visible = true
			tut_director.start_tour(beats, controller.state, diorama, tut_hand)
		else:
			_tour_banner.visible = true
			_apply_lesson_banner_for_round()
			_show_tutorial_rain_if_any()
			_apply_lesson_flow_arrows()
			# Immediately point the gentle ring at the first highlight tile so lessons feel alive!
			var hls: Array = controller.tutorial_meta.get("highlight_tiles", [])
			if not hls.is_empty() and hls[0] is Dictionary:
				var hd: Dictionary = hls[0]
				var idx: int = controller.state.get_idx(int(hd.get("r", -1)), int(hd.get("c", -1)))
				if controller.state.is_in_bounds(int(hd.get("r", -1)), int(hd.get("c", -1))):
					tut_hand.point_at_tile(diorama, idx)
		_refresh_overlays()


func _show_tutorial_rain_if_any() -> void:
	if controller.state != null and not controller.state.rain_queue.is_empty():
		var rr: RainRound = controller.state.rain_queue[0]
		if not rr.drops.is_empty():
			_active_cloud_idx = 0
			diorama.water_layer.show_rain_forecast(controller.state, rr)


func _apply_lesson_flow_arrows() -> void:
	if controller.state == null:
		return
	var arrows: Array[Dictionary] = []
	for raw_v: Variant in controller.tutorial_meta.get("flow_arrows", []):
		if raw_v is Dictionary:
			var d: Dictionary = raw_v
			var fr: int = int(d.get("fr", -1))
			var fc: int = int(d.get("fc", -1))
			var tr: int = int(d.get("tr", -1))
			var tc: int = int(d.get("tc", -1))
			if controller.state.is_in_bounds(fr, fc) and controller.state.is_in_bounds(tr, tc):
				arrows.append({"from": controller.state.get_idx(fr, fc), "to": controller.state.get_idx(tr, tc)})
	tut_hand.set_flow_arrows(diorama, arrows)


func _apply_lesson_banner_for_round() -> void:
	var r_idx: int = maxi(0, controller.state.round_index - 1) if controller.state != null else 0
	var r_hints: Array = controller.tutorial_meta.get("round_hints", [])
	var txt: String = str(controller.tutorial_meta.get("hint_text", ""))
	if r_idx < r_hints.size() and str(r_hints[r_idx]) != "":
		txt = str(r_hints[r_idx])
	_tour_badge_lbl.text = "%s · LESSON" % str(controller.tutorial_meta.get("rule_tag", "LESSON")).to_upper()
	_tour_text_lbl.text = txt
	_update_tour_math_visibility()
	(_tour_replay_btn["button"] as Button).visible = false
	(_tour_next_btn["button"] as Button).visible = false
	(_tour_showme_btn["button"] as Button).visible = true
	(_tour_hint_btn["button"] as Button).visible = (str(controller.tutorial_meta.get("math_callout", "")) != "")
	(_tour_reset_btn["button"] as Button).visible = true


func _update_tour_math_visibility() -> void:
	var mc: String = str(controller.tutorial_meta.get("math_callout", ""))
	_tour_math_lbl.text = mc
	_tour_math_lbl.visible = _tour_hint_open and mc != ""


func _on_lesson_show_me() -> void:
	_tap_sfx()
	if controller.state == null or controller.mode != PlanController.MODE_TUTORIAL:
		return
	var g_plan: Array = controller._tutorial_bundle.get("golden_plan", [])
	var r_idx: int = controller.state.round_index - 1
	if r_idx >= 0 and r_idx < g_plan.size():
		var step_list: Array = g_plan[r_idx]
		# Find the first command in golden_plan not yet present in draft_plan
		for cmd_v: Variant in step_list:
			if not (cmd_v is Dictionary):
				continue
			var cd: Dictionary = cmd_v
			var tr: int = int(cd.get("r", -1))
			var tc: int = int(cd.get("c", -1))
			var tk: String = str(cd.get("kind", "")).to_upper()
			if not controller.state.is_in_bounds(tr, tc):
				continue
			var tidx: int = controller.state.get_idx(tr, tc)
			var done_already: bool = false
			for dc: TurnCommand in controller.draft_plan:
				if dc.target_idx == tidx:
					if (tk == "MOVE" and dc.kind == TurnCommand.Kind.MOVE) or (tk == "DIG" and dc.kind == TurnCommand.Kind.DIG) or (tk == "RAISE" and dc.kind == TurnCommand.Kind.RAISE):
						done_already = true
						break
			if not done_already:
				tut_hand.point_at_tile(diorama, tidx)
				diorama.terrain.trigger_wobble(tidx)
				_show_toast("Tap the glowing tile, then %s" % tk.capitalize())
				return
		tut_hand.point_at_screen(_get_confirm_btn_center())
		_show_toast("Ready! Tap Confirm")


func _enter_gameplay() -> void:
	_cancel_ai_task()
	director.cancel_playback()
	tut_director.stop_tour()
	tut_hand.hide_hand()
	_selected_tile = -1
	_active_cloud_idx = -1
	_nudge_active = false
	_tour_hint_open = false
	if _nudge_lbl != null:
		_nudge_lbl.text = "Confirm"
	_update_preview_button_visual(false)
	_tour_banner.visible = false
	_preview_banner.visible = false
	if _digest_panel != null:
		_digest_panel.visible = false
	_bottom_plan_row.visible = true
	_bottom_play_row.visible = false
	if _tray_center != null:
		_tray_center.visible = true
	_action_bubble.hide_bubble()
	if _inspector_chip != null:
		_inspector_chip.hide_chip()
	diorama.hide_preview_ghost()
	diorama.water_layer.clear_rain_forecast()
	diorama.set_data_overlay_visible(false)
	_update_layers_btn_visual(false)
	diorama.diorama_camera.reset_gestures()
	diorama.diorama_camera.auto_turntable = false
	diorama.diorama_camera.input_enabled = true
	diorama.diorama_camera.reset_to_home(true)
	diorama.load_state(controller.state, true)
	diorama.set_storm_intensity(0.0, true)
	_show_screen(_hud_panel)
	if _orbit_hint_panel != null:
		var show_hint: bool = (controller.mode != PlanController.MODE_TUTORIAL) and (not bool(save_manager.get_setting("seen_orbit_hint", false)))
		_orbit_hint_panel.visible = show_hint
		_orbit_hint_timer = 4.5 if show_hint else 0.0
	_refresh_hud()
	_refresh_overlays()


func _on_toggle_data_overlay() -> void:
	if director.is_playing() or controller.handover_active:
		return
	_tap_sfx()
	var nxt: bool = not diorama.is_data_overlay_visible()
	diorama.set_data_overlay_visible(nxt, controller.state)
	_update_layers_btn_visual(nxt)
	_show_toast("Height & water shown" if nxt else "Overlay hidden")


func _update_layers_btn_visual(is_on: bool) -> void:
	if _layers_btn_dict.is_empty():
		return
	var mat: ShaderMaterial = _layers_btn_dict["mat"]
	var ic: MinimalIcon = _layers_btn_dict["icon"]
	mat.set_shader_parameter("glass_color", GlassTheme.ACCENT_WATER if is_on else GlassTheme.SUN_GLASS_LIGHT)
	mat.set_shader_parameter("glow_boost", 0.55 if is_on else 0.0)
	ic.set_color(Color("#FFFFFF") if is_on else GlassTheme.SUN_INK_PRIMARY)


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
	_p1_basket_lbl.text = "%d / %d" % [s.harvests[0], balance.harvests_to_win]
	_p2_basket_lbl.text = "%d / %d" % [s.harvests[1], balance.harvests_to_win]
	var max_r: int = controller.tutorial_max_rounds if controller.mode == PlanController.MODE_TUTORIAL else balance.max_rounds
	_round_pill_lbl.text = "R%d/%d" % [s.round_index, max_r]

	# Highlight active player clearly
	var is_p1_turn: bool = (controller.current_player == SimTypes.PlayerId.P1)
	if _p1_turn_lbl != null:
		_p1_turn_lbl.text = "YOUR TURN" if (is_p1_turn and controller.mode != PlanController.MODE_PASS_AND_PLAY) else ("P1 TURN" if is_p1_turn else "TERRACOTTA")
	if _p2_turn_lbl != null:
		_p2_turn_lbl.text = "AI" if controller.mode == PlanController.MODE_SOLO_AI else ("P2 TURN" if not is_p1_turn else "INDIGO")
	if _p1_basket_mat != null:
		_p1_basket_mat.set_shader_parameter("glow_boost", 0.50 if is_p1_turn else 0.0)
	if _p2_basket_mat != null:
		_p2_basket_mat.set_shader_parameter("glow_boost", 0.50 if not is_p1_turn else 0.0)
	if _p2_basket_box != null:
		_p2_basket_box.visible = (controller.mode != PlanController.MODE_TUTORIAL)

	var snap: Dictionary = controller.get_draft_snapshot()
	var s_left: int = int(snap["steps_left"])
	var a_left: int = int(snap["acts_left"])
	for i: int in range(_boot_pips.size()):
		_boot_pips[i].visible = (i < int(snap["max_steps"]))
		_boot_pips[i].add_theme_stylebox_override("panel", _make_pip_style(Color("#5A8E3E") if i < s_left else Color(0.55, 0.50, 0.44, 0.28), 999))
	var ed_col: Color = Color("#C85A32") if is_p1_turn else Color("#4A3F7A")
	for i: int in range(_shovel_pips.size()):
		_shovel_pips[i].visible = (i < int(snap["max_acts"]))
		_shovel_pips[i].add_theme_stylebox_override("panel", _make_pip_style(ed_col if i < a_left else Color(0.55, 0.50, 0.44, 0.28), 6))

	var draft_n: int = controller.draft_plan.size()
	if _undo_btn != null:
		var can_undo: bool = (draft_n > 0) or controller.preview_active
		_undo_btn.modulate.a = 1.0 if can_undo else 0.45
	if _undo_lbl != null:
		_undo_lbl.text = "Undo · %d" % draft_n if draft_n > 0 else "Undo"
	if _confirm_mat != null:
		_confirm_mat.set_shader_parameter("glow_boost", 0.55 if (a_left == 0 and draft_n > 0) else 0.0)

	for ci: int in range(_cloud_btns.size()):
		var cd: Dictionary = _cloud_btns[ci]
		var cb: Button = cd["button"]
		if ci < s.rain_queue.size():
			var tot: int = 0
			for dr: Dictionary in s.rain_queue[ci].drops:
				tot += int(dr.get("amount", 0))
			(cd["label"] as Label).text = "R%d · %d" % [s.round_index + ci, tot]
			cb.visible = true
			var active_c: bool = (_active_cloud_idx == ci)
			cb.modulate.a = 1.0 if (active_c or tot > 0) else 0.50
			(cd["mat"] as ShaderMaterial).set_shader_parameter("glow_boost", 0.65 if active_c else 0.0)
			(cd["mat"] as ShaderMaterial).set_shader_parameter("glass_color", Color(0.24, 0.58, 0.78, 0.85) if active_c else GlassTheme.SUN_GLASS_LIGHT)
			(cd["label"] as Label).add_theme_color_override("font_color", Color("#FFFFFF") if active_c else GlassTheme.SUN_INK_PRIMARY)
			(cd["icon"] as MinimalIcon).set_color(Color("#FFFFFF") if active_c else GlassTheme.SUN_INK_PRIMARY)
		else:
			cb.visible = false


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

	var start_pos: int = controller.state.get_farmer_pos(controller.current_player)
	diorama.path_overlay.show_planning_overlays(
		controller.state,
		ov["reachable"],
		ov["adjacent_soil"],
		controller.draft_plan,
		_selected_tile,
		tut_hl,
		start_pos
	)
	var snap: Dictionary = ov["snap"]
	var cur_pos: int = int(snap["pos"])
	var p1_pos: int = cur_pos if controller.current_player == SimTypes.PlayerId.P1 else controller.state.get_farmer_pos(SimTypes.PlayerId.P1)
	var p2_pos: int = cur_pos if controller.current_player == SimTypes.PlayerId.P2 else controller.state.get_farmer_pos(SimTypes.PlayerId.P2)
	diorama.sync_farmers_to_positions(controller.state, p1_pos, p2_pos, 0.22)
	diorama.set_active_farmer_beacon(controller.state, controller.current_player, cur_pos)
	if diorama.is_data_overlay_visible():
		diorama.refresh_data_overlay(controller.state)


func _incoming_rain_for_tile(tile_idx: int) -> int:
	if controller.state == null or controller.state.rain_queue.is_empty():
		return 0
	var idx_r: int = _active_cloud_idx if (_active_cloud_idx >= 0 and _active_cloud_idx < controller.state.rain_queue.size()) else 0
	var rr: RainRound = controller.state.rain_queue[idx_r]
	for d: Dictionary in rr.drops:
		if int(d.get("tile_idx", -1)) == tile_idx:
			return int(d.get("amount", 0))
	return 0


func _on_tile_tapped(tile_idx: int) -> void:
	if director.is_playing() or controller.handover_active or _is_ai_thinking():
		return
	if controller.preview_active:
		_on_toggle_preview()
		return
	_nudge_active = false
	if _nudge_lbl != null:
		_nudge_lbl.text = "Confirm"

	# Tactile ripple at every tapped 3D tile!
	var spos: Vector2 = diorama.get_tile_screen_pos(tile_idx)
	if _tap_ripple != null and spos.x > -500.0:
		_tap_ripple.spawn(spos)

	var resp: Dictionary = controller.try_tap_tile(tile_idx)
	var rain_amt: int = _incoming_rain_for_tile(tile_idx)
	match str(resp["result"]):
		"moved":
			_selected_tile = -1
			_action_bubble.hide_bubble()
			_inspector_chip.hide_chip()
			_tap_sfx()
			_refresh_hud()
			_refresh_overlays()
			tut_director.notify_user_action("MOVE", tile_idx)
		"open_action":
			_selected_tile = tile_idx
			_inspector_chip.hide_chip()
			_tap_sfx()
			var s: GameState = controller.state
			var h_val: int = int(controller.get_draft_snapshot()["heights"][tile_idx])
			var w_val: int = int(s.water[tile_idx])
			var meta_str: String = "Soil · H %d · W %d" % [h_val, w_val]
			if int(s.bund_pressure[tile_idx]) > 0:
				meta_str += " · Cracked %d/2" % int(s.bund_pressure[tile_idx])
			if rain_amt > 0:
				meta_str += " · +%d rain" % rain_amt
			var snap_d: Dictionary = controller.get_draft_snapshot()
			var step_blk: String = "No steps left" if int(snap_d["steps_left"]) <= 0 else "Too steep or deep"
			var dig_blk: String = "No edits left" if int(snap_d["acts_left"]) <= 0 else "Already at min height 0"
			var raise_blk: String = "No edits left" if int(snap_d["acts_left"]) <= 0 else "Already at max height 4"
			_action_bubble.show_for_tile(
				tile_idx, spos,
				bool(resp["can_dig"]), bool(resp["can_raise"]), bool(resp.get("can_step", false)), bool(resp["has_action"]),
				get_viewport_rect().size, _safe_top, _safe_bottom,
				meta_str, step_blk, dig_blk, raise_blk
			)
			if tut_director.active:
				var req_k: String = str(tut_director.get_required_cmd().get("kind", "")).to_upper()
				if req_k == "MOVE" or req_k == "DIG" or req_k == "RAISE":
					call_deferred("_point_hand_at_bubble_action", req_k)
			_refresh_overlays()
		"blocked":
			_action_bubble.hide_bubble()
			diorama.terrain.trigger_wobble(tile_idx)
			var r_key: String = str(resp.get("reason", ""))
			var note: String = ""
			var steps_left: int = int(controller.get_draft_snapshot()["steps_left"])
			if r_key == "rock":
				note = "Solid rock"
			elif r_key == "deep_water":
				note = "Too deep (2+)"
			elif r_key == "too_steep":
				note = "Too steep (+2)"
			elif r_key == "out_of_steps":
				note = "No steps left" if steps_left <= 0 else "Out of reach (%d steps left)" % steps_left
			_inspector_chip.show_tile(controller.state, tile_idx, controller.current_player, rain_amt, note)
		"self":
			_selected_tile = -1
			_action_bubble.hide_bubble()
			_tap_sfx()
			_inspector_chip.show_tile(controller.state, tile_idx, controller.current_player, rain_amt, "Tap an adjacent tile to dig or walk")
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


func _point_hand_at_bubble_action(req_kind: String) -> void:
	if _action_bubble != null and _action_bubble.visible:
		var btn_pos: Vector2 = _action_bubble.get_button_center_screen(req_kind)
		if btn_pos.x > -500.0:
			tut_hand.point_at_screen(btn_pos)


func _update_preview_button_visual(is_preview: bool) -> void:
	if _preview_btn_dict.is_empty():
		return
	(_preview_btn_dict["label"] as Label).text = "Edit" if is_preview else "Preview"
	var mat: ShaderMaterial = _preview_btn_dict["mat"]
	var ink: Color = Color("#FFFFFF") if is_preview else Color("#1A4F6B")
	mat.set_shader_parameter("glass_color", GlassTheme.ACCENT_WATER if is_preview else Color(0.84, 0.92, 0.96, 0.76))
	(_preview_btn_dict["label"] as Label).add_theme_color_override("font_color", ink)
	(_preview_btn_dict["icon"] as MinimalIcon).set_color(ink)


func _on_undo() -> void:
	if director.is_playing() or controller.handover_active or _is_ai_thinking():
		return
	if controller.preview_active:
		_on_toggle_preview()
		return
	if controller.undo_last():
		_tap_sfx()
		_action_bubble.hide_bubble()
		_selected_tile = -1
		_refresh_hud()
		_refresh_overlays()
	else:
		_show_toast("Nothing to undo")


func _clear_all_draft() -> void:
	if controller.draft_plan.is_empty():
		return
	controller.draft_plan.clear()
	_action_bubble.hide_bubble()
	_selected_tile = -1
	_tap_sfx()
	_show_toast("Turn cleared")
	_refresh_hud()
	_refresh_overlays()


func _format_preview_summary(pr: RoundResult) -> Dictionary:
	var harv: int = 0
	var grow: int = 0
	var flood: int = 0
	var erode: int = 0
	var dry: int = 0
	var own_flood: bool = false
	for ev: SimEvent in pr.events:
		match ev.kind:
			SimTypes.EventKind.FIELD_HARVEST: harv += 1
			SimTypes.EventKind.FIELD_GROW: grow += 1
			SimTypes.EventKind.FIELD_FLOOD:
				flood += 1
				if ev.player == controller.current_player:
					own_flood = true
			SimTypes.EventKind.EROSION: erode += 1
			SimTypes.EventKind.FIELD_DRY: dry += 1
	var parts: Array[String] = []
	if harv > 0: parts.append("+%d Harvest" % harv)
	if grow > 0: parts.append("%d Grow" % grow)
	if flood > 0: parts.append("%d Flood" % flood)
	if erode > 0: parts.append("%d Erode" % erode)
	if dry > 0: parts.append("%d Dry" % dry)
	var msg: String = "Preview · " + (" · ".join(parts) if not parts.is_empty() else "No crop changes")
	var col: Color = Color(0.72, 0.24, 0.20, 0.88) if own_flood else Color(0.14, 0.36, 0.50, 0.88)
	return {"text": msg, "color": col}


func _on_toggle_preview() -> void:
	if director.is_playing() or controller.handover_active or _is_ai_thinking():
		return
	_tap_sfx()
	if controller.preview_active:
		controller.close_preview()
		_preview_banner.visible = false
		_update_preview_button_visual(false)
		diorama.hide_preview_ghost()
		diorama.sync_state(controller.state, true)
		_refresh_hud()
		_refresh_overlays()
	else:
		var pr: RoundResult = controller.build_preview()
		if pr != null:
			_action_bubble.hide_bubble()
			_inspector_chip.hide_chip()
			var summary: Dictionary = _format_preview_summary(pr)
			if _preview_banner_lbl != null:
				_preview_banner_lbl.text = str(summary["text"])
			if _preview_banner_mat != null:
				_preview_banner_mat.set_shader_parameter("glass_color", summary["color"] as Color)
			_preview_banner.visible = true
			_update_preview_button_visual(true)
			diorama.path_overlay.clear_all()
			diorama.sync_state(pr.state, false)
			diorama.path_overlay.show_preview_outcomes(pr)
			var dest_pos: int = pr.state.get_farmer_pos(controller.current_player)
			diorama.show_preview_ghost(pr.state, controller.current_player, dest_pos)
			if diorama.is_data_overlay_visible():
				diorama.refresh_data_overlay(pr.state)
			_refresh_hud()


func _toggle_cloud_forecast(idx: int) -> void:
	if director.is_playing() or controller.handover_active or _is_ai_thinking():
		return
	_tap_sfx()
	if _active_cloud_idx == idx:
		_active_cloud_idx = -1
		diorama.water_layer.clear_rain_forecast()
	elif controller.state != null and idx < controller.state.rain_queue.size():
		_active_cloud_idx = idx
		diorama.water_layer.show_rain_forecast(controller.state, controller.state.rain_queue[idx])
	_refresh_hud()


func _on_confirm() -> void:
	if director.is_playing() or _is_ai_thinking():
		return
	if not _nudge_active and controller.mode != PlanController.MODE_TUTORIAL and controller.has_unused_reachable_actions():
		_nudge_active = true
		_nudge_lbl.text = "Confirm?"
		_show_toast("Edits left · Tap again")
		return
	_nudge_active = false
	_nudge_lbl.text = "Confirm"
	if controller.preview_active:
		controller.close_preview()
		_preview_banner.visible = false
		_update_preview_button_visual(false)
		diorama.sync_state(controller.state, true)
	_action_bubble.hide_bubble()
	_inspector_chip.hide_chip()
	diorama.hide_preview_ghost()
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
			if _tray_center != null:
				_tray_center.visible = false
			_event_chip_lbl.text = "Opponent planning"
			_start_ai_task()
		"resolve":
			_run_resolution(out["p1_plan"], out["p2_plan"])


func _raise_handover() -> void:
	tut_director.stop_tour()
	tut_hand.hide_hand()
	if _action_bubble != null:
		_action_bubble.hide_bubble()
	if _inspector_chip != null:
		_inspector_chip.hide_chip()
	diorama.diorama_camera.reset_gestures()
	diorama.diorama_camera.input_enabled = false
	diorama.diorama_camera.reset_to_home(true)
	var is_p2: bool = (controller.handover_target_player == SimTypes.PlayerId.P2)
	_handover_title_lbl.text = "Player 2 · Indigo" if is_p2 else "Player 1 · Terracotta"
	_handover_veil.color = Color("#E6E3EF") if is_p2 else Color("#EFE5DE")
	(_handover_btn_dict["mat"] as ShaderMaterial).set_shader_parameter("glass_color", GlassTheme.ACCENT_P2 if is_p2 else GlassTheme.ACCENT_P1)
	_handover_ready_at = Time.get_ticks_msec() * 0.001 + 0.35
	_show_screen(_handover_panel)


func _start_ai_task() -> void:
	if _ai_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_ai_task_id)
		_ai_task_id = -1
		_ai_pending_gen = -1
	_ai_gen += 1
	var s_clone: GameState = controller.state.clone()
	var bal_clone: BalanceConfig = balance.clone()
	var diff: String = controller.difficulty
	var profs: Dictionary = _ai_profiles
	var my_gen: int = _ai_gen
	_ai_pending_gen = my_gen
	_ai_mutex.lock()
	_ai_ready = false
	_ai_result_plan = []
	_ai_mutex.unlock()
	_ai_task_id = WorkerThreadPool.add_task(func() -> void:
		var plan: Array[TurnCommand] = AIPlayer.choose_plan(diff, s_clone, SimTypes.PlayerId.P2, bal_clone, profs)
		_ai_mutex.lock()
		if my_gen == _ai_gen:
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
	if _tray_center != null:
		_tray_center.visible = false
	_preview_banner.visible = false
	if _tour_banner != null and tut_director.is_waiting_playback():
		_tour_banner.visible = false
	director.start_playback(before, res)


func _on_playback_label(lbl: String) -> void:
	_event_chip_lbl.text = lbl


func _on_harvest_popped(player: int, _count: int) -> void:
	var box: PanelContainer = _p1_basket_box if player == SimTypes.PlayerId.P1 else _p2_basket_box
	if box == null or not is_instance_valid(box) or box.size.x <= 1.0:
		return
	box.pivot_offset = box.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(box, "scale", Vector2(1.20, 1.20), 0.14).set_trans(Tween.TRANS_BACK)
	tw.tween_property(box, "scale", Vector2.ONE, 0.22)


func _build_round_digest(res: RoundResult) -> String:
	if res == null:
		return ""
	var harv: int = 0
	var eroded: int = 0
	var stressed: int = 0
	var broken: int = 0
	var flooded: int = 0
	for ev: SimEvent in res.events:
		match ev.kind:
			SimTypes.EventKind.FIELD_HARVEST: harv += 1
			SimTypes.EventKind.EROSION: eroded += 1
			SimTypes.EventKind.BUND_STRESS: stressed += 1
			SimTypes.EventKind.BUND_BREAK: broken += 1
			SimTypes.EventKind.FIELD_FLOOD: flooded += 1
	var parts: Array[String] = []
	if harv > 0: parts.append("+%d Harvest" % harv)
	if flooded > 0: parts.append("%d Flooded" % flooded)
	if eroded > 0: parts.append("%d Eroded" % eroded)
	if broken > 0: parts.append("%d Wall broken" % broken)
	elif stressed > 0: parts.append("%d Wall stressed" % stressed)
	return " · ".join(parts)


func _on_playback_finished(res: RoundResult) -> void:
	_bottom_play_row.visible = false
	_bottom_plan_row.visible = true
	if _tray_center != null:
		_tray_center.visible = true
	var nxt: String = controller.after_playback(res)
	_persist_active_match()

	# If Live Tour is waiting for Beat 3 playback to finish before Beat 4 & 5, show those beats FIRST!
	if tut_director.is_waiting_playback() and tut_director.has_more_beats_after_current():
		diorama.sync_state(controller.state, true)
		_refresh_hud()
		_tour_banner.visible = true
		tut_director.notify_playback_finished(controller.state)
		_refresh_overlays()
		return

	if controller.mode != PlanController.MODE_TUTORIAL:
		_show_digest(_build_round_digest(res))

	match nxt:
		"handover":
			_raise_handover()
		"result":
			_show_result()
		"tutorial_win":
			_mark_and_show_tutorial_complete()
		"tutorial_retry":
			var f_hint: String = str(controller.tutorial_meta.get("fail_hint", "Try adjusting the channel and tapping Confirm again."))
			_fail_reason_lbl.text = f_hint
			_fail_modal.visible = true
		_:
			_refresh_hud()
			if controller.mode == PlanController.MODE_TUTORIAL and not tut_director.active:
				_apply_lesson_banner_for_round()
				_show_tutorial_rain_if_any()
			_refresh_overlays()


func _mark_and_show_tutorial_complete() -> void:
	if controller.is_live_tour:
		save_manager.mark_live_tour_completed()
	else:
		save_manager.mark_tutorial_completed(controller.tutorial_id)
	_refresh_tutorials()
	tut_director.stop_tour()
	tut_hand.hide_hand()
	_tour_banner.visible = false
	_result_title_lbl.text = "Lesson Complete"
	_result_score_lbl.text = str(controller.tutorial_meta.get("title", "Cleared"))
	_result_stats_lbl.text = str(controller.tutorial_meta.get("math_callout", ""))
	var nxt_p: String = _find_next_tutorial_path()
	(_result_primary_btn["label"] as Label).text = "Next Lesson" if nxt_p != "" else "All Lessons"
	(_result_secondary_btn["label"] as Label).text = "Lessons"
	_show_screen(_result_panel)


func _show_result() -> void:
	tut_director.stop_tour()
	tut_hand.hide_hand()
	diorama.water_layer.clear_rain_forecast()
	save_manager.clear_active_match()
	var s: GameState = controller.state
	if s.winner == SimTypes.PlayerId.P1:
		_result_title_lbl.text = "Terracotta wins"
		diorama.farmer_p1.set_anim(FarmerAvatar3D.AnimState.CELEBRATE)
		diorama.farmer_p2.set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED)
	elif s.winner == SimTypes.PlayerId.P2:
		_result_title_lbl.text = "Indigo wins"
		diorama.farmer_p2.set_anim(FarmerAvatar3D.AnimState.CELEBRATE)
		diorama.farmer_p1.set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED)
	else:
		_result_title_lbl.text = "Draw"
	_result_score_lbl.text = "%d  –  %d" % [s.harvests[0], s.harvests[1]]
	var st: Dictionary = controller.stats_tracker
	var wb: int = int(st.get("bunds_broken", 0))
	var wall_word: String = "wall" if wb == 1 else "walls"
	_result_stats_lbl.text = "%d rounds · %d eroded · %d flooded · %d %s broken" % [
		int(st.get("rounds_played", s.round_index)),
		int(st.get("rivers_carved", 0)),
		int(st.get("floods", 0)),
		wb,
		wall_word,
	]
	(_result_primary_btn["label"] as Label).text = "Play Again"
	(_result_secondary_btn["label"] as Label).text = "Title"
	_show_screen(_result_panel)


func _on_toggle_speed() -> void:
	_tap_sfx()
	var cur: int = 2 if director.speed_mult >= 1.5 else 1
	var nxt: int = 1 if cur == 2 else 2
	director.set_speed(float(nxt))
	if _speed_lbl != null:
		_speed_lbl.text = "%d×" % nxt
	save_manager.set_setting("anim_speed", nxt)


func _on_tour_demo_rain(show: bool) -> void:
	if show and controller.state != null and not controller.state.rain_queue.is_empty():
		_active_cloud_idx = 0
		diorama.water_layer.show_rain_forecast(controller.state, controller.state.rain_queue[0])
	elif not show:
		_active_cloud_idx = -1
		diorama.water_layer.clear_rain_forecast()


func _on_tour_beat_updated(badge: String, caption: String, mode_lbl: String, can_next: bool, show_replay: bool) -> void:
	_tour_banner.visible = true
	_tour_badge_lbl.text = "%s · %s" % [badge, mode_lbl]
	_tour_text_lbl.text = caption
	_tour_math_lbl.visible = false
	(_tour_showme_btn["button"] as Button).visible = false
	(_tour_hint_btn["button"] as Button).visible = false
	(_tour_reset_btn["button"] as Button).visible = false
	(_tour_replay_btn["button"] as Button).visible = show_replay
	if mode_lbl == "WATCH":
		(_tour_next_btn["button"] as Button).visible = true
		(_tour_next_btn["label"] as Label).text = "Try it"
	elif can_next:
		(_tour_next_btn["button"] as Button).visible = true
		(_tour_next_btn["label"] as Label).text = "Next"
	else:
		(_tour_next_btn["button"] as Button).visible = false
	_refresh_overlays()


func _on_tour_finished() -> void:
	_mark_and_show_tutorial_complete()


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
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_android_back()


func _handle_android_back() -> void:
	if _fail_modal != null and _fail_modal.visible:
		_fail_modal.visible = false
	elif _settings_modal != null and _settings_modal.visible:
		_settings_modal.visible = false
	elif _guide_modal != null and _guide_modal.visible:
		_guide_modal.visible = false
	elif _action_bubble != null and _action_bubble.visible:
		_selected_tile = -1
		_action_bubble.hide_bubble()
		_refresh_overlays()
	elif _inspector_chip != null and _inspector_chip.visible:
		_inspector_chip.hide_chip()
	elif _hud_panel != null and _hud_panel.visible and controller.preview_active:
		_on_toggle_preview()
	elif _setup_panel != null and _setup_panel.visible:
		_show_title()
	elif _hud_panel != null and _hud_panel.visible:
		_persist_active_match()
		_show_title()
	elif _result_panel != null and _result_panel.visible:
		_show_title()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
	if _digest_timer > 0.0:
		_digest_timer -= delta
		if _digest_timer <= 0.0:
			_digest_panel.visible = false
	if _orbit_hint_timer > 0.0:
		_orbit_hint_timer -= delta
		if _orbit_hint_timer <= 0.0:
			if _orbit_hint_panel != null:
				_orbit_hint_panel.visible = false
			save_manager.set_setting("seen_orbit_hint", true)
	if _undo_hold_active and not _undo_cleared_on_hold:
		_undo_hold_timer += delta
		if _undo_hold_timer >= 0.55 and not controller.draft_plan.is_empty():
			_undo_cleared_on_hold = true
			_clear_all_draft()

	if _ai_task_id >= 0:
		_ai_mutex.lock()
		var ready: bool = _ai_ready
		var plan_out: Array = _ai_result_plan
		var p_gen: int = _ai_pending_gen
		_ai_mutex.unlock()
		if ready:
			WorkerThreadPool.wait_for_task_completion(_ai_task_id)
			_ai_task_id = -1
			_ai_pending_gen = -1
			if p_gen == _ai_gen and _hud_panel != null and _hud_panel.visible:
				_run_resolution(_ai_pending_p1, plan_out)


class _TapRippleFX extends Control:
	var _ripples: Array[Dictionary] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func spawn(pos: Vector2) -> void:
		_ripples.append({"pos": pos, "t": 0.0})
		visible = true
		queue_redraw()

	func _process(delta: float) -> void:
		if _ripples.is_empty():
			return
		var alive: Array[Dictionary] = []
		for r: Dictionary in _ripples:
			r["t"] = float(r["t"]) + delta
			if float(r["t"]) < 0.36:
				alive.append(r)
		_ripples = alive
		queue_redraw()

	func _draw() -> void:
		for r: Dictionary in _ripples:
			var p: float = clampf(float(r["t"]) / 0.36, 0.0, 1.0)
			var rad: float = lerpf(16.0, 74.0, p)
			var a: float = (1.0 - p) * 0.72
			draw_arc(r["pos"] as Vector2, rad, 0.0, TAU, 28, Color(1.0, 0.98, 0.92, a), 4.0, true)
