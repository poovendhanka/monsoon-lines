class_name DioramaApp
extends Control
## Minimal frosted-glass portrait 3D app shell for Monsoon Lines 2.0.
## Open-sky Fraunces wordmark, Plus Jakarta Sans UI, crisp custom vector icons,
## adaptive sunlit <-> storm glass pills, Settings & Field Guide modals, and Live Tour.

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
var _ui_layer: Control = null
var _title_panel: Control = null
var _setup_panel: Control = null
var _hud_panel: Control = null
var _handover_panel: Control = null
var _result_panel: Control = null
var _settings_modal: Control = null
var _guide_modal: Control = null
var _action_bubble: WorldActionBubble = null

# Adaptive glass registry (smooth sunlit -> storm transitions!)
var _adaptive_panels: Array[Dictionary] = [] # {mat, label, icon, is_card}

# Dynamic HUD refs
var _p1_basket_lbl: Label = null
var _p2_basket_lbl: Label = null
var _p1_basket_box: PanelContainer = null
var _p2_basket_box: PanelContainer = null
var _round_pill_lbl: Label = null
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
var _tour_next_btn: Dictionary = {}
var _preview_banner: PanelContainer = null
var _handover_title_lbl: Label = null
var _handover_btn_dict: Dictionary = {}
var _handover_veil: ColorRect = null
var _handover_ready_at: float = 0.0
var _result_title_lbl: Label = null
var _result_score_lbl: Label = null
var _selected_tile: int = -1
var _setup_mode: String = "solo"
var _setup_diff: String = "easy"
var _setup_list: VBoxContainer = null
var _toast_panel: PanelContainer = null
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
var _nudge_lbl: Label = null
var _undo_btn: Button = null
var _preview_btn_dict: Dictionary = {}
var _ui_canvas: CanvasLayer = null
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
	tut_director.beat_updated.connect(_on_tour_beat_updated)
	tut_director.tour_finished.connect(_on_tour_finished)
	add_child(tut_director)

	_ui_canvas = CanvasLayer.new()
	_ui_canvas.layer = 1
	add_child(_ui_canvas)

	_ui_layer = Control.new()
	_ui_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_canvas.add_child(_ui_layer)

	tut_hand = TutorialHand.new()
	_ui_canvas.add_child(tut_hand)

	_build_title()
	_build_setup()
	_build_hud()
	_build_handover()
	_build_result()
	_build_settings_modal()
	_build_guide_modal()
	_build_toast()

	diorama.diorama_camera.tile_tapped.connect(_on_tile_tapped)
	diorama.diorama_camera.camera_moved.connect(func() -> void:
		if _action_bubble != null:
			_action_bubble.hide_bubble()
	)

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

	# Quiet top-right utility circles (Field Guide + Settings), Monument Valley style!
	var util_row := HBoxContainer.new()
	util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	util_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	util_row.offset_left = -196
	util_row.offset_right = -36
	util_row.offset_top = 54 + _safe_top
	util_row.offset_bottom = 122 + _safe_top
	util_row.add_theme_constant_override("separation", 12)
	_title_panel.add_child(util_row)

	var guide_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.BOOK, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 68, 26, GlassTheme.RADIUS_PILL, 500, 12)
	(guide_d["button"] as Button).custom_minimum_size = Vector2(68, 68)
	(guide_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _guide_modal.visible = true)
	util_row.add_child(guide_d["button"])

	var set_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.SETTINGS, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 68, 26, GlassTheme.RADIUS_PILL, 500, 12)
	(set_d["button"] as Button).custom_minimum_size = Vector2(68, 68)
	(set_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_settings())
	util_row.add_child(set_d["button"])

	# Open-sky floating editorial wordmark (ZERO beige box behind title!)
	var header_v := VBoxContainer.new()
	header_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_v.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header_v.offset_left = 48
	header_v.offset_right = -48
	header_v.offset_top = 152
	header_v.offset_bottom = 320
	header_v.alignment = BoxContainer.ALIGNMENT_CENTER
	header_v.add_theme_constant_override("separation", 10)
	_title_panel.add_child(header_v)

	var title := Label.new()
	title.text = "MONSOON\nLINES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", GlassTheme.display_font(600, 72.0, 5))
	title.add_theme_font_size_override("font_size", 74)
	title.add_theme_color_override("font_color", Color("#1F1A16"))
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.98, 0.94, 0.65))
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.add_theme_constant_override("shadow_outline_size", 10)
	title.add_theme_constant_override("line_spacing", -10)
	header_v.add_child(title)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(68, 2)
	rule.color = Color(0.24, 0.19, 0.16, 0.45)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header_v.add_child(rule)

	var sub := Label.new()
	sub.text = "SHAPE THE VALLEY"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", GlassTheme.ui_font(600, 4))
	sub.add_theme_font_size_override("font_size", 19)
	sub.add_theme_color_override("font_color", Color(0.22, 0.18, 0.15, 0.78))
	header_v.add_child(sub)

	# Sleek floating frosted-glass action dock anchored low so the living diorama owns the screen.
	var dock_v := VBoxContainer.new()
	dock_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock_v.offset_left = 76
	dock_v.offset_right = -76
	dock_v.offset_top = -476 - _safe_bottom
	dock_v.offset_bottom = -88 - _safe_bottom
	dock_v.alignment = BoxContainer.ALIGNMENT_END
	dock_v.add_theme_constant_override("separation", 14)
	_title_panel.add_child(dock_v)

	var cont_d: Dictionary = GlassTheme.make_glass_button("Continue", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_STEP, Color("#FFFFFF"), 82, 26, GlassTheme.RADIUS_PILL, 600)
	_continue_btn = cont_d["button"]
	_continue_btn.pressed.connect(_on_continue_match)
	_continue_btn.visible = false
	dock_v.add_child(_continue_btn)

	var solo_d: Dictionary = GlassTheme.make_glass_button("Solo", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 88, 28, GlassTheme.RADIUS_PILL, 600)
	(solo_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("solo"))
	dock_v.add_child(solo_d["button"])

	var pnp_d: Dictionary = GlassTheme.make_glass_button("Pass & Play", MinimalIcon.Kind.CIRCLE, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 88, 28, GlassTheme.RADIUS_PILL, 600)
	(pnp_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("pnp"))
	dock_v.add_child(pnp_d["button"])

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	dock_v.add_child(sub_row)

	var learn_d: Dictionary = GlassTheme.make_glass_button("Learn", MinimalIcon.Kind.BOOK, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 74, 24, GlassTheme.RADIUS_PILL, 500)
	(learn_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(learn_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("tutorial"))
	sub_row.add_child(learn_d["button"])

	var tour_d: Dictionary = GlassTheme.make_glass_button("Live Tour", MinimalIcon.Kind.TOUR, Color(0.95, 0.78, 0.34, 0.76), Color("#231D15"), 74, 24, GlassTheme.RADIUS_PILL, 600)
	(tour_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(tour_d["button"] as Button).pressed.connect(func() -> void:
		_tap_sfx()
		_start_tutorial_by_path("res://data/tutorials/00_live_tour.json")
	)
	sub_row.add_child(tour_d["button"])


func _build_setup() -> void:
	var wrap := GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 28, 28)
	_setup_panel = wrap["panel"]
	_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_panel.offset_left = 44
	_setup_panel.offset_right = -44
	_setup_panel.offset_top = 128
	_setup_panel.offset_bottom = -96
	_ui_layer.add_child(_setup_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	(wrap["content"] as MarginContainer).add_child(v)

	var back_d: Dictionary = GlassTheme.make_glass_button("Back", MinimalIcon.Kind.BACK, Color(1.0, 1.0, 1.0, 0.44), GlassTheme.SUN_INK_PRIMARY, 66, 22, GlassTheme.RADIUS_PILL, 500, 18)
	var back_btn: Button = back_d["button"]
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_btn.custom_minimum_size = Vector2(148, 66)
	back_btn.pressed.connect(func() -> void: _tap_sfx(); _show_screen(_title_panel))
	v.add_child(back_btn)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)

	_setup_list = VBoxContainer.new()
	_setup_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_list.add_theme_constant_override("separation", 14)
	sc.add_child(_setup_list)


func _open_setup(mode_key: String) -> void:
	_setup_mode = mode_key
	for ch: Node in _setup_list.get_children():
		ch.queue_free()

	if mode_key == "solo":
		_add_section_heading(_setup_list, "Opponent")
		var diff_row := HBoxContainer.new()
		diff_row.add_theme_constant_override("separation", 12)
		_setup_list.add_child(diff_row)

		var easy_d: Dictionary = GlassTheme.make_glass_button(
			"Easy", -1,
			GlassTheme.ACCENT_STEP if _setup_diff == "easy" else Color(1.0, 1.0, 1.0, 0.40),
			Color("#FFFFFF") if _setup_diff == "easy" else GlassTheme.SUN_INK_PRIMARY,
			74, 24, GlassTheme.RADIUS_PILL, 600
		)
		(easy_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(easy_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _setup_diff = "easy"; _open_setup("solo"))
		diff_row.add_child(easy_d["button"])

		var hard_d: Dictionary = GlassTheme.make_glass_button(
			"Hard", -1,
			GlassTheme.ACCENT_P1 if _setup_diff == "hard" else Color(1.0, 1.0, 1.0, 0.40),
			Color("#FFFFFF") if _setup_diff == "hard" else GlassTheme.SUN_INK_PRIMARY,
			74, 24, GlassTheme.RADIUS_PILL, 600
		)
		(hard_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(hard_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _setup_diff = "hard"; _open_setup("solo"))
		diff_row.add_child(hard_d["button"])

	if mode_key == "solo" or mode_key == "pnp":
		_add_section_heading(_setup_list, "Valley")
		for m_entry: Dictionary in _maps_cache:
			var md: MapDefinition = m_entry["def"]
			var m_path: String = str(m_entry["path"])
			var bd: Dictionary = GlassTheme.make_glass_button(md.display_name, -1, Color(1.0, 1.0, 1.0, 0.56), GlassTheme.SUN_INK_PRIMARY, 84, 26, GlassTheme.RADIUS_CARD, 600)
			(bd["button"] as Button).pressed.connect(func() -> void:
				_tap_sfx()
				if mode_key == "solo":
					controller.start_solo_ai(md, balance, _setup_diff, m_path)
				else:
					controller.start_pass_and_play(md, balance, m_path)
				_enter_gameplay()
			)
			_setup_list.add_child(bd["button"])
	else:
		_refresh_tutorials()
		_add_section_heading(_setup_list, "Lessons")
		for t_item: Dictionary in _tutorials_cache:
			var e: Dictionary = t_item["entry"]
			var done: bool = bool(t_item["completed"])
			var t_path: String = str(e["path"])
			var is_tour: bool = bool(e.get("is_live_tour", false))

			var card_d: Dictionary = GlassTheme.make_glass_panel(
				Color(0.98, 0.90, 0.68, 0.62) if is_tour else Color(1.0, 1.0, 1.0, 0.48),
				GlassTheme.RADIUS_CARD, 22, 18
			)
			_setup_list.add_child(card_d["panel"])

			var ch_h := HBoxContainer.new()
			ch_h.add_theme_constant_override("separation", 14)
			(card_d["content"] as MarginContainer).add_child(ch_h)

			var cv := VBoxContainer.new()
			cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cv.add_theme_constant_override("separation", 4)
			ch_h.add_child(cv)

			var tag_lbl := Label.new()
			tag_lbl.text = str(e.get("rule_tag", "Lesson")).to_upper()
			tag_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 3))
			tag_lbl.add_theme_font_size_override("font_size", 16)
			tag_lbl.add_theme_color_override("font_color", Color("#9E5E1B") if is_tour else GlassTheme.SUN_INK_SECONDARY)
			cv.add_child(tag_lbl)

			var title_row := HBoxContainer.new()
			title_row.add_theme_constant_override("separation", 8)
			cv.add_child(title_row)
			if done:
				var chk := MinimalIcon.new()
				chk.setup(MinimalIcon.Kind.CHECK, Color("#4D8232"), 22.0, 2.8)
				title_row.add_child(chk)
			var lbl := Label.new()
			lbl.text = str(e["title"])
			lbl.add_theme_font_override("font", GlassTheme.display_font(600, 36.0))
			lbl.add_theme_font_size_override("font_size", 28)
			lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
			title_row.add_child(lbl)

			var sub := Label.new()
			sub.text = str(e["subtitle"])
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub.add_theme_font_override("font", GlassTheme.ui_font(400))
			sub.add_theme_font_size_override("font_size", 20)
			sub.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
			cv.add_child(sub)

			var go_d: Dictionary = GlassTheme.make_glass_button(
				"Watch" if is_tour else "Open",
				MinimalIcon.Kind.TOUR if is_tour else MinimalIcon.Kind.PLAY,
				Color(0.92, 0.72, 0.24, 0.85) if is_tour else GlassTheme.ACCENT_P1,
				Color("#231D15") if is_tour else Color("#FFFFFF"),
				64, 21, GlassTheme.RADIUS_PILL, 600, 18
			)
			var go_btn: Button = go_d["button"]
			go_btn.custom_minimum_size = Vector2(142, 64)
			go_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			go_btn.pressed.connect(func() -> void: _tap_sfx(); _start_tutorial_by_path(t_path))
			ch_h.add_child(go_btn)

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

	# Top floating slender glass pills
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 48 + _safe_top
	top.offset_bottom = 120 + _safe_top
	top.add_theme_constant_override("separation", 10)
	_hud_panel.add_child(top)

	# P2 Indigo Harvest Capsule
	var p2_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.ACCENT_P2_SOFT, GlassTheme.RADIUS_PILL, 18, 10)
	_p2_basket_box = p2_d["panel"]
	_p2_basket_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_p2_basket_box)
	var p2_h := HBoxContainer.new()
	p2_h.alignment = BoxContainer.ALIGNMENT_CENTER
	p2_h.add_theme_constant_override("separation", 10)
	(p2_d["content"] as MarginContainer).add_child(p2_h)
	var p2_ic := MinimalIcon.new()
	p2_ic.setup(MinimalIcon.Kind.CIRCLE, Color("#4A3F7A"), 24.0, 3.0)
	p2_h.add_child(p2_ic)
	_p2_basket_lbl = Label.new()
	_p2_basket_lbl.text = "0 / 8"
	_p2_basket_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 32.0, 0, true))
	_p2_basket_lbl.add_theme_font_size_override("font_size", 28)
	_p2_basket_lbl.add_theme_color_override("font_color", Color("#2D254F"))
	p2_h.add_child(_p2_basket_lbl)

	# Round glass pill
	var r_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_LIGHT, GlassTheme.RADIUS_PILL, 20, 10)
	var round_box: PanelContainer = r_d["panel"]
	top.add_child(round_box)
	_round_pill_lbl = Label.new()
	_round_pill_lbl.text = "R1"
	_round_pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_pill_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 1, true))
	_round_pill_lbl.add_theme_font_size_override("font_size", 24)
	_round_pill_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	(r_d["content"] as MarginContainer).add_child(_round_pill_lbl)
	_register_adaptive(r_d["mat"], _round_pill_lbl, null, false)

	# P1 Terracotta Harvest Capsule
	var p1_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.ACCENT_P1_SOFT, GlassTheme.RADIUS_PILL, 18, 10)
	_p1_basket_box = p1_d["panel"]
	_p1_basket_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_p1_basket_box)
	var p1_h := HBoxContainer.new()
	p1_h.alignment = BoxContainer.ALIGNMENT_CENTER
	p1_h.add_theme_constant_override("separation", 10)
	(p1_d["content"] as MarginContainer).add_child(p1_h)
	var p1_ic := MinimalIcon.new()
	p1_ic.setup(MinimalIcon.Kind.DIAMOND, Color("#C85A32"), 24.0, 2.5)
	p1_h.add_child(p1_ic)
	_p1_basket_lbl = Label.new()
	_p1_basket_lbl.text = "0 / 8"
	_p1_basket_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 32.0, 0, true))
	_p1_basket_lbl.add_theme_font_size_override("font_size", 28)
	_p1_basket_lbl.add_theme_color_override("font_color", Color("#7C3116"))
	p1_h.add_child(_p1_basket_lbl)

	# Circular home button
	var home_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.HOME, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 74, 26, GlassTheme.RADIUS_PILL, 500, 12)
	var home_btn: Button = home_d["button"]
	home_btn.custom_minimum_size = Vector2(74, 74)
	home_btn.pressed.connect(func() -> void:
		_tap_sfx()
		tut_director.stop_tour()
		_persist_active_match()
		_show_title()
	)
	top.add_child(home_btn)
	_register_adaptive(home_d["mat"], null, home_d["icon"], false)

	# Compact rain forecast glass chips + compass circle
	var clouds_row := HBoxContainer.new()
	clouds_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clouds_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	clouds_row.offset_left = 26
	clouds_row.offset_right = -108
	clouds_row.offset_top = 138 + _safe_top
	clouds_row.offset_bottom = 198 + _safe_top
	clouds_row.add_theme_constant_override("separation", 10)
	_hud_panel.add_child(clouds_row)
	_cloud_btns.clear()
	for ci: int in range(3):
		var cd: Dictionary = GlassTheme.make_glass_button("R%d" % (ci + 1), MinimalIcon.Kind.CLOUD, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 58, 20, GlassTheme.RADIUS_PILL, 600, 14)
		var cb: Button = cd["button"]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c_idx: int = ci
		cb.pressed.connect(func() -> void: _toggle_cloud_forecast(c_idx))
		clouds_row.add_child(cb)
		_cloud_btns.append(cd)
		_register_adaptive(cd["mat"], cd["label"], cd["icon"], false)

	var comp_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.COMPASS, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 58, 24, GlassTheme.RADIUS_PILL, 500, 10)
	var comp_btn: Button = comp_d["button"]
	comp_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	comp_btn.offset_left = -94
	comp_btn.offset_right = -24
	comp_btn.offset_top = 138 + _safe_top
	comp_btn.offset_bottom = 198 + _safe_top
	comp_btn.pressed.connect(func() -> void:
		_tap_sfx()
		diorama.diorama_camera.reset_to_home(false)
	)
	_hud_panel.add_child(comp_btn)
	_register_adaptive(comp_d["mat"], null, comp_d["icon"], false)

	# Sleek Preview pill ribbon (zero emojis!)
	var pb_d: Dictionary = GlassTheme.make_glass_panel(Color(0.14, 0.36, 0.50, 0.72), GlassTheme.RADIUS_PILL, 24, 10)
	_preview_banner = pb_d["panel"]
	_preview_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(pb_d["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_preview_banner.offset_left = 120
	_preview_banner.offset_right = -120
	_preview_banner.offset_top = 216 + _safe_top
	_preview_banner.offset_bottom = 268 + _safe_top
	_preview_banner.visible = false
	var pb_lbl := Label.new()
	pb_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb_lbl.text = "Preview · Tap any tile to edit"
	pb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pb_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 1))
	pb_lbl.add_theme_font_size_override("font_size", 21)
	pb_lbl.add_theme_color_override("font_color", Color("#F4FAFD"))
	(pb_d["content"] as MarginContainer).add_child(pb_lbl)
	_hud_panel.add_child(_preview_banner)

	# Minimal frosted Live Tour strip
	var tb_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_CARD, 20, 14)
	_tour_banner = tb_d["panel"]
	_tour_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tour_banner.offset_left = 26
	_tour_banner.offset_right = -26
	_tour_banner.offset_top = 214 + _safe_top
	_tour_banner.offset_bottom = 318 + _safe_top
	_tour_banner.visible = false
	_hud_panel.add_child(_tour_banner)

	var tb_h := HBoxContainer.new()
	tb_h.add_theme_constant_override("separation", 14)
	(tb_d["content"] as MarginContainer).add_child(tb_h)

	var accent_bar := Panel.new()
	accent_bar.custom_minimum_size = Vector2(5, 0)
	accent_bar.add_theme_stylebox_override("panel", _make_pip_style(Color("#E5AC2A"), 3))
	tb_h.add_child(accent_bar)

	var tb_v := VBoxContainer.new()
	tb_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_v.alignment = BoxContainer.ALIGNMENT_CENTER
	tb_h.add_child(tb_v)

	_tour_badge_lbl = Label.new()
	_tour_badge_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 3))
	_tour_badge_lbl.add_theme_font_size_override("font_size", 16)
	_tour_badge_lbl.add_theme_color_override("font_color", Color("#A46816"))
	tb_v.add_child(_tour_badge_lbl)

	_tour_text_lbl = Label.new()
	_tour_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tour_text_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	_tour_text_lbl.add_theme_font_size_override("font_size", 24)
	_tour_text_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	tb_v.add_child(_tour_text_lbl)

	_tour_next_btn = GlassTheme.make_glass_button("Try it", -1, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 60, 21, GlassTheme.RADIUS_PILL, 600, 18)
	(_tour_next_btn["button"] as Button).custom_minimum_size = Vector2(126, 60)
	(_tour_next_btn["button"] as Button).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(_tour_next_btn["button"] as Button).pressed.connect(func() -> void:
		if tut_director.beat_mode == TutorialDirector.BeatMode.WATCH:
			tut_director.skip_watch_to_try()
		else:
			tut_director.advance_beat()
	)
	tb_h.add_child(_tour_next_btn["button"])

	# Bottom slender glass dock
	var bottom_wrap := VBoxContainer.new()
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_wrap.offset_left = 26
	bottom_wrap.offset_right = -26
	bottom_wrap.offset_top = -196 - _safe_bottom
	bottom_wrap.offset_bottom = -38 - _safe_bottom
	bottom_wrap.add_theme_constant_override("separation", 12)
	_hud_panel.add_child(bottom_wrap)

	# Centered resource dot pill (rounded step circles + edit diamonds)
	var tray_center := CenterContainer.new()
	tray_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.add_child(tray_center)
	var tray_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_LIGHT, GlassTheme.RADIUS_PILL, 22, 10)
	tray_center.add_child(tray_d["panel"])
	var tray_h := HBoxContainer.new()
	tray_h.alignment = BoxContainer.ALIGNMENT_CENTER
	tray_h.add_theme_constant_override("separation", 10)
	(tray_d["content"] as MarginContainer).add_child(tray_h)

	var st_ic := MinimalIcon.new()
	st_ic.setup(MinimalIcon.Kind.STEP, GlassTheme.SUN_INK_SECONDARY, 20.0, 2.4)
	tray_h.add_child(st_ic)
	_register_adaptive(tray_d["mat"], null, st_ic, false)

	_boot_pips.clear()
	for _bi: int in range(6):
		var pr := Panel.new()
		pr.custom_minimum_size = Vector2(18, 18)
		pr.add_theme_stylebox_override("panel", _make_pip_style(Color("#5A8E3E"), 999))
		tray_h.add_child(pr)
		_boot_pips.append(pr)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(1, 20)
	divider.color = Color(0.3, 0.25, 0.2, 0.22)
	tray_h.add_child(divider)

	var ed_ic := MinimalIcon.new()
	ed_ic.setup(MinimalIcon.Kind.DIG, GlassTheme.SUN_INK_SECONDARY, 20.0, 2.4)
	tray_h.add_child(ed_ic)

	_shovel_pips.clear()
	for _si: int in range(3):
		var sr := Panel.new()
		sr.custom_minimum_size = Vector2(20, 20)
		sr.add_theme_stylebox_override("panel", _make_pip_style(Color("#C85A32"), 6))
		tray_h.add_child(sr)
		_shovel_pips.append(sr)

	# Planning capsule bar
	_bottom_plan_row = HBoxContainer.new()
	_bottom_plan_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_plan_row.add_theme_constant_override("separation", 10)
	bottom_wrap.add_child(_bottom_plan_row)

	var undo_d: Dictionary = GlassTheme.make_glass_button("Undo", MinimalIcon.Kind.UNDO, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 84, 24, GlassTheme.RADIUS_PILL, 600)
	_undo_btn = undo_d["button"]
	_undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_btn.pressed.connect(_on_undo)
	_bottom_plan_row.add_child(_undo_btn)
	_register_adaptive(undo_d["mat"], undo_d["label"], undo_d["icon"], false)

	_preview_btn_dict = GlassTheme.make_glass_button("Preview", MinimalIcon.Kind.PREVIEW, Color(0.84, 0.92, 0.96, 0.68), Color("#1A4F6B"), 84, 24, GlassTheme.RADIUS_PILL, 600)
	(_preview_btn_dict["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_preview_btn_dict["button"] as Button).pressed.connect(_on_toggle_preview)
	_bottom_plan_row.add_child(_preview_btn_dict["button"])

	var go_d: Dictionary = GlassTheme.make_glass_button("Confirm", MinimalIcon.Kind.CHECK, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 84, 25, GlassTheme.RADIUS_PILL, 600)
	(go_d["button"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(go_d["button"] as Button).pressed.connect(_on_confirm)
	_nudge_lbl = go_d["label"]
	_bottom_plan_row.add_child(go_d["button"])

	# Playback capsule bar
	_bottom_play_row = HBoxContainer.new()
	_bottom_play_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_play_row.add_theme_constant_override("separation", 10)
	_bottom_play_row.visible = false
	bottom_wrap.add_child(_bottom_play_row)

	var chip_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_PILL, 24, 14)
	var chip_box: PanelContainer = chip_d["panel"]
	chip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_chip_lbl = Label.new()
	_event_chip_lbl.text = "Resolving"
	_event_chip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_event_chip_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_event_chip_lbl.add_theme_font_size_override("font_size", 24)
	_event_chip_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	(chip_d["content"] as MarginContainer).add_child(_event_chip_lbl)
	_bottom_play_row.add_child(chip_box)
	_register_adaptive(chip_d["mat"], _event_chip_lbl, null, true)

	var spd_d: Dictionary = GlassTheme.make_glass_button("1×", -1, GlassTheme.SUN_GLASS_LIGHT, GlassTheme.SUN_INK_PRIMARY, 82, 24, GlassTheme.RADIUS_PILL, 600, 16)
	(spd_d["button"] as Button).custom_minimum_size = Vector2(106, 82)
	(spd_d["button"] as Button).pressed.connect(_on_toggle_speed)
	_speed_lbl = spd_d["label"]
	_bottom_play_row.add_child(spd_d["button"])
	_register_adaptive(spd_d["mat"], spd_d["label"], null, false)

	var skip_d: Dictionary = GlassTheme.make_glass_button("Skip", MinimalIcon.Kind.SKIP, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 82, 24, GlassTheme.RADIUS_PILL, 600, 20)
	(skip_d["button"] as Button).custom_minimum_size = Vector2(150, 82)
	(skip_d["button"] as Button).pressed.connect(func() -> void: director.skip_to_end())
	_bottom_play_row.add_child(skip_d["button"])

	# Floating glassy action bubble over tapped adjacent soil block
	_action_bubble = WorldActionBubble.new()
	_action_bubble.step_pressed.connect(_on_bubble_step)
	_action_bubble.dig_pressed.connect(_on_bubble_dig)
	_action_bubble.raise_pressed.connect(_on_bubble_raise)
	_action_bubble.clear_pressed.connect(_on_bubble_clear)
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
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 44, 40)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(680, 0)
	hc.add_child(card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 22)
	(card_d["content"] as MarginContainer).add_child(v)

	_handover_title_lbl = Label.new()
	_handover_title_lbl.text = "Player 2"
	_handover_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handover_title_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 60.0))
	_handover_title_lbl.add_theme_font_size_override("font_size", 52)
	_handover_title_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	v.add_child(_handover_title_lbl)

	var sub := Label.new()
	sub.text = "Keep choices hidden"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", GlassTheme.ui_font(400))
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	v.add_child(sub)

	_handover_btn_dict = GlassTheme.make_glass_button("Ready", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 92, 28, GlassTheme.RADIUS_PILL, 600)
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
	var res_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 42, 38)
	var r_card: PanelContainer = res_d["panel"]
	r_card.custom_minimum_size = Vector2(680, 0)
	_result_panel.add_child(r_card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 20)
	(res_d["content"] as MarginContainer).add_child(v)

	_result_title_lbl = Label.new()
	_result_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title_lbl.add_theme_font_override("font", GlassTheme.display_font(600, 60.0))
	_result_title_lbl.add_theme_font_size_override("font_size", 46)
	_result_title_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	v.add_child(_result_title_lbl)

	_result_score_lbl = Label.new()
	_result_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_score_lbl.add_theme_font_override("font", GlassTheme.display_font(500, 36.0, 0, true))
	_result_score_lbl.add_theme_font_size_override("font_size", 36)
	_result_score_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	v.add_child(_result_score_lbl)

	var again_d: Dictionary = GlassTheme.make_glass_button("Play Again", MinimalIcon.Kind.PLAY, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 86, 26, GlassTheme.RADIUS_PILL, 600)
	(again_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _open_setup("solo" if controller.mode == PlanController.MODE_SOLO_AI else "pnp"))
	v.add_child(again_d["button"])

	var home_d: Dictionary = GlassTheme.make_glass_button("Title", MinimalIcon.Kind.HOME, Color(1.0, 1.0, 1.0, 0.44), GlassTheme.SUN_INK_PRIMARY, 80, 24, GlassTheme.RADIUS_PILL, 500)
	(home_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _show_title())
	v.add_child(home_d["button"])


func _build_settings_modal() -> void:
	_settings_modal = Control.new()
	_settings_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_modal.visible = false
	_ui_layer.add_child(_settings_modal)

	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.09, 0.12, 0.30)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_modal.add_child(dim)

	var sc := CenterContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_modal.add_child(sc)
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 36, 32)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(760, 0)
	sc.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	(card_d["content"] as MarginContainer).add_child(v)
	_add_section_heading(v, "Settings")

	v.add_child(_make_setting_toggle("Sound effects", "sfx_enabled"))
	v.add_child(_make_setting_toggle("Rain ambience", "music_enabled"))
	v.add_child(_make_setting_toggle("Hide screen on pause", "auto_mask_on_pause"))

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 14)
	v.add_child(spd_row)
	var sl := Label.new()
	sl.text = "Playback speed"
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.add_theme_font_override("font", GlassTheme.ui_font(500))
	sl.add_theme_font_size_override("font_size", 24)
	sl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	spd_row.add_child(sl)
	var spd_b: Dictionary = GlassTheme.make_glass_button("2×" if int(save_manager.get_setting("anim_speed", 1)) >= 2 else "1×", -1, Color(1.0, 1.0, 1.0, 0.56), GlassTheme.SUN_INK_PRIMARY, 58, 22, GlassTheme.RADIUS_PILL, 600, 22)
	(spd_b["button"] as Button).custom_minimum_size = Vector2(118, 58)
	(spd_b["button"] as Button).pressed.connect(func() -> void:
		_on_toggle_speed()
		(spd_b["label"] as Label).text = _speed_lbl.text
	)
	spd_row.add_child(spd_b["button"])

	var close_d: Dictionary = GlassTheme.make_glass_button("Done", MinimalIcon.Kind.CHECK, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 74, 24, GlassTheme.RADIUS_PILL, 600)
	(close_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _settings_modal.visible = false)
	v.add_child(close_d["button"])


func _make_setting_toggle(label_txt: String, key: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", GlassTheme.ui_font(500))
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	row.add_child(l)
	var on_val: bool = bool(save_manager.get_setting(key, true))
	var bd: Dictionary = GlassTheme.make_glass_button("On" if on_val else "Off", -1, GlassTheme.ACCENT_STEP if on_val else Color(1.0, 1.0, 1.0, 0.44), Color("#FFFFFF") if on_val else GlassTheme.SUN_INK_PRIMARY, 56, 20, GlassTheme.RADIUS_PILL, 600, 20)
	var btn: Button = bd["button"]
	btn.custom_minimum_size = Vector2(118, 56)
	btn.pressed.connect(func() -> void:
		var nxt: bool = not bool(save_manager.get_setting(key, true))
		save_manager.set_setting(key, nxt)
		_apply_settings()
		(bd["label"] as Label).text = "On" if nxt else "Off"
		(bd["label"] as Label).add_theme_color_override("font_color", Color("#FFFFFF") if nxt else GlassTheme.SUN_INK_PRIMARY)
		(bd["mat"] as ShaderMaterial).set_shader_parameter("glass_color", GlassTheme.ACCENT_STEP if nxt else Color(1.0, 1.0, 1.0, 0.44))
		_tap_sfx()
	)
	row.add_child(btn)
	return row


func _open_settings() -> void:
	_settings_modal.visible = true


func _build_guide_modal() -> void:
	_guide_modal = Control.new()
	_guide_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_modal.visible = false
	_ui_layer.add_child(_guide_modal)

	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.09, 0.12, 0.30)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_modal.add_child(dim)

	var gc := CenterContainer.new()
	gc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_modal.add_child(gc)
	var card_d: Dictionary = GlassTheme.make_glass_panel(GlassTheme.SUN_GLASS_CARD, GlassTheme.RADIUS_SHEET, 36, 32)
	var card: PanelContainer = card_d["panel"]
	card.custom_minimum_size = Vector2(780, 0)
	gc.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	(card_d["content"] as MarginContainer).add_child(v)
	_add_section_heading(v, "Field Guide")

	var rules: Array[Array] = [
		[MinimalIcon.Kind.STEP, "Movement", "Up to 6 steps per round. Climb diff 1. Water 2+ blocks."],
		[MinimalIcon.Kind.DIG, "Shape Earth", "3 Dig or Raise edits adjacent to your farmer."],
		[MinimalIcon.Kind.CLOUD, "Water Flow", "Rain falls, then moves downhill from highest surface."],
		[MinimalIcon.Kind.DIAMOND, "Crops", "1–2 water grows rice. 0 dries it. 3+ floods."],
		[MinimalIcon.Kind.RAISE, "Bunds & Rivers", "Heavy flow erodes soil. Stressed walls break after 2 turns."],
	]
	for r: Array in rules:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var ic := MinimalIcon.new()
		ic.setup(int(r[0]), GlassTheme.ACCENT_P1, 30.0, 2.5)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rt := Label.new()
		rt.text = str(r[1])
		rt.add_theme_font_override("font", GlassTheme.ui_font(600))
		rt.add_theme_font_size_override("font_size", 22)
		rt.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
		tv.add_child(rt)
		var rd := Label.new()
		rd.text = str(r[2])
		rd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rd.add_theme_font_override("font", GlassTheme.ui_font(400))
		rd.add_theme_font_size_override("font_size", 19)
		rd.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
		tv.add_child(rd)
		row.add_child(tv)
		v.add_child(row)

	var close_d: Dictionary = GlassTheme.make_glass_button("Close", -1, GlassTheme.ACCENT_P2, Color("#FFFFFF"), 74, 24, GlassTheme.RADIUS_PILL, 600)
	(close_d["button"] as Button).pressed.connect(func() -> void: _tap_sfx(); _guide_modal.visible = false)
	v.add_child(close_d["button"])


func _build_toast() -> void:
	var td: Dictionary = GlassTheme.make_glass_panel(Color(0.12, 0.14, 0.18, 0.78), GlassTheme.RADIUS_PILL, 24, 10)
	_toast_panel = td["panel"]
	_toast_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_toast_panel.offset_left = -210
	_toast_panel.offset_right = 210
	_toast_panel.offset_top = -170
	_toast_panel.offset_bottom = -112
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(td["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl = Label.new()
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_toast_lbl.add_theme_font_size_override("font_size", 22)
	_toast_lbl.add_theme_color_override("font_color", Color("#F8FAFC"))
	(td["content"] as MarginContainer).add_child(_toast_lbl)
	_ui_layer.add_child(_toast_panel)


func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_panel.visible = true
	_toast_timer = 1.25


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


func _cancel_ai_task() -> void:
	_ai_gen += 1
	_ai_pending_gen = -1
	if _ai_task_id >= 0:
		# Let worker finish safely in background; stale result is discarded by _ai_gen check.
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
	_action_bubble.hide_bubble()
	_active_cloud_idx = -1
	_nudge_active = false
	if controller != null:
		controller.close_preview()
	_update_preview_button_visual(false)
	_preview_banner.visible = false
	_bottom_play_row.visible = false
	_bottom_plan_row.visible = true
	diorama.path_overlay.clear_all()
	diorama.water_layer.clear_rain_forecast()
	diorama.hide_preview_ghost()
	diorama.diorama_camera.reset_gestures()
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
			_tour_badge_lbl.text = str(controller.tutorial_meta.get("rule_tag", "LESSON")).to_upper()
			_tour_text_lbl.text = str(controller.tutorial_meta.get("hint_text", ""))
			(_tour_next_btn["button"] as Button).visible = false
		_refresh_overlays()


func _enter_gameplay() -> void:
	_cancel_ai_task()
	director.cancel_playback()
	_selected_tile = -1
	_active_cloud_idx = -1
	_nudge_active = false
	if _nudge_lbl != null:
		_nudge_lbl.text = "Confirm"
	_update_preview_button_visual(false)
	_tour_banner.visible = false
	_preview_banner.visible = false
	_bottom_plan_row.visible = true
	_bottom_play_row.visible = false
	_action_bubble.hide_bubble()
	diorama.hide_preview_ghost()
	diorama.diorama_camera.reset_gestures()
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
	_p1_basket_lbl.text = "%d / %d" % [s.harvests[0], balance.harvests_to_win]
	_p2_basket_lbl.text = "%d / %d" % [s.harvests[1], balance.harvests_to_win]
	var max_r: int = controller.tutorial_max_rounds if controller.mode == PlanController.MODE_TUTORIAL else balance.max_rounds
	_round_pill_lbl.text = "R%d/%d" % [s.round_index, max_r]

	var snap: Dictionary = controller.get_draft_snapshot()
	var s_left: int = int(snap["steps_left"])
	var a_left: int = int(snap["acts_left"])
	for i: int in range(_boot_pips.size()):
		_boot_pips[i].visible = (i < int(snap["max_steps"]))
		_boot_pips[i].add_theme_stylebox_override("panel", _make_pip_style(Color("#5A8E3E") if i < s_left else Color(0.55, 0.50, 0.44, 0.28), 999))
	var ed_col: Color = Color("#C85A32") if controller.current_player == SimTypes.PlayerId.P1 else Color("#4A3F7A")
	for i: int in range(_shovel_pips.size()):
		_shovel_pips[i].visible = (i < int(snap["max_acts"]))
		_shovel_pips[i].add_theme_stylebox_override("panel", _make_pip_style(ed_col if i < a_left else Color(0.55, 0.50, 0.44, 0.28), 6))

	if _undo_btn != null:
		var can_undo: bool = (not controller.draft_plan.is_empty()) or controller.preview_active
		_undo_btn.modulate.a = 1.0 if can_undo else 0.45

	for ci: int in range(_cloud_btns.size()):
		var cd: Dictionary = _cloud_btns[ci]
		var cb: Button = cd["button"]
		if ci < s.rain_queue.size():
			var tot: int = 0
			for dr: Dictionary in s.rain_queue[ci].drops:
				tot += int(dr.get("amount", 0))
			(cd["label"] as Label).text = "R%d · %d" % [s.round_index + ci, tot]
			cb.visible = true
			(cd["mat"] as ShaderMaterial).set_shader_parameter("glow_boost", 0.55 if _active_cloud_idx == ci else 0.0)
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
	if director.is_playing() or controller.handover_active or _is_ai_thinking():
		return
	if controller.preview_active:
		_on_toggle_preview()
		return
	_nudge_active = false
	if _nudge_lbl != null:
		_nudge_lbl.text = "Confirm"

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
				get_viewport_rect().size, _safe_top, _safe_bottom
			)
			if tut_director.active:
				var req_k: String = str(tut_director.get_required_cmd().get("kind", "")).to_upper()
				if req_k == "MOVE" or req_k == "DIG" or req_k == "RAISE":
					call_deferred("_point_hand_at_bubble_action", req_k)
			_refresh_overlays()
		"blocked":
			_action_bubble.hide_bubble()
			diorama.terrain.trigger_wobble(tile_idx)
			diorama.get_farmer(controller.current_player).set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED, 0.42)
			var r_key: String = str(resp.get("reason", ""))
			if r_key == "rock":
				_show_toast("Solid rock")
			elif r_key == "deep_water":
				_show_toast("Too deep")
			elif r_key == "too_steep":
				_show_toast("Too steep")
			elif r_key == "out_of_steps":
				_show_toast("No steps left")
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
	mat.set_shader_parameter("glass_color", GlassTheme.ACCENT_WATER if is_preview else Color(0.84, 0.92, 0.96, 0.68))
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
			_preview_banner.visible = true
			_update_preview_button_visual(true)
			diorama.path_overlay.clear_all()
			diorama.sync_state(pr.state, false)
			var dest_pos: int = pr.state.get_farmer_pos(controller.current_player)
			diorama.show_preview_ghost(pr.state, controller.current_player, dest_pos)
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
			_event_chip_lbl.text = "Opponent planning"
			_start_ai_task()
		"resolve":
			_run_resolution(out["p1_plan"], out["p2_plan"])


func _raise_handover() -> void:
	diorama.diorama_camera.reset_gestures()
	diorama.diorama_camera.input_enabled = false
	diorama.diorama_camera.reset_to_home(true)
	var is_p2: bool = (controller.handover_target_player == SimTypes.PlayerId.P2)
	_handover_title_lbl.text = "Player 2" if is_p2 else "Player 1"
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
	_preview_banner.visible = false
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
			_result_title_lbl.text = "Complete"
			_result_score_lbl.text = "Lesson cleared"
			_show_screen(_result_panel)
		"tutorial_retry":
			_show_toast("Try again")
			_start_tutorial_by_path(controller.tutorial_path)
		_:
			_refresh_hud()
			_refresh_overlays()


func _show_result() -> void:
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
	_show_screen(_result_panel)


func _on_toggle_speed() -> void:
	_tap_sfx()
	var cur: int = 2 if director.speed_mult >= 1.5 else 1
	var nxt: int = 1 if cur == 2 else 2
	director.set_speed(float(nxt))
	if _speed_lbl != null:
		_speed_lbl.text = "%d×" % nxt
	save_manager.set_setting("anim_speed", nxt)


func _on_tour_beat_updated(badge: String, caption: String, mode_lbl: String, can_next: bool) -> void:
	_tour_banner.visible = true
	_tour_badge_lbl.text = "%s · %s" % [badge, mode_lbl]
	_tour_text_lbl.text = caption
	(_tour_next_btn["button"] as Button).visible = true
	(_tour_next_btn["label"] as Label).text = "Try it" if mode_lbl == "WATCH" else ("Next" if can_next else "Replay")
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
			_toast_panel.visible = false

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
