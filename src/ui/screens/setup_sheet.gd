class_name SetupSheet
extends Control
## Unified setup sheet for Solo vs AI (difficulty + map selector), Pass & Play (map selector),
## and Tutorial Select (4 puzzle cards via TutorialLoader).

signal back_requested()
signal start_solo_requested(map_path: String, difficulty: String)
signal start_pnp_requested(map_path: String)
signal start_tutorial_requested(tut_path: String)

var _mode: String = "solo" # "solo", "pnp", "tutorial"
var _selected_diff: String = "easy"
var _selected_map_path: String = ""
var _map_entries: Array[Dictionary] = [] # {path, def: MapDefinition}
var _tut_entries: Array[Dictionary] = [] # {path, meta, completed}

var _content_margin: MarginContainer = null
var _title_lbl: Label = null
var _subtitle_lbl: Label = null
var _body_vbox: VBoxContainer = null
var _start_btn: Button = null
var _diff_buttons: Dictionary = {}
var _map_cards: Dictionary = {}


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SurveyUI.make_paper_backdrop(false))

	_content_margin = MarginContainer.new()
	_content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_margin.add_theme_constant_override("margin_left", 40)
	_content_margin.add_theme_constant_override("margin_right", 40)
	_content_margin.add_theme_constant_override("margin_top", 38)
	_content_margin.add_theme_constant_override("margin_bottom", 40)
	add_child(_content_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 20)
	_content_margin.add_child(root_v)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 16)
	root_v.add_child(hdr)

	var back_btn := SurveyUI.make_button("◂ Back", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.INK_SOFT, 26, 96.0)
	back_btn.custom_minimum_size = Vector2(150, 96)
	back_btn.pressed.connect(func() -> void: back_requested.emit())
	hdr.add_child(back_btn)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_child(title_box)

	_title_lbl = SurveyUI.make_label("Setup", 42, SurveyPalette.INK)
	title_box.add_child(_title_lbl)
	_subtitle_lbl = SurveyUI.make_label("", 22, SurveyPalette.INK_SOFT)
	title_box.add_child(_subtitle_lbl)

	# Scrollable body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(scroll)

	_body_vbox = VBoxContainer.new()
	_body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_vbox.add_theme_constant_override("separation", 18)
	scroll.add_child(_body_vbox)

	_start_btn = SurveyUI.make_button("Start Match ▸", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 36, 118.0)
	_start_btn.pressed.connect(_on_start_pressed)
	root_v.add_child(_start_btn)


func apply_safe_area(top_px: float, bottom_px: float) -> void:
	_content_margin.add_theme_constant_override("margin_top", int(38.0 + top_px))
	_content_margin.add_theme_constant_override("margin_bottom", int(40.0 + bottom_px))


func open_solo(maps: Array[Dictionary]) -> void:
	_mode = "solo"
	_map_entries = maps
	if _selected_map_path == "" and not _map_entries.is_empty():
		_selected_map_path = str(_map_entries[0]["path"])
	_title_lbl.text = "Solo vs AI"
	_subtitle_lbl.text = "You play ◇ TERRACOTTA (South) vs AI ○ INDIGO (North)"
	_start_btn.visible = true
	_start_btn.text = "Begin Survey Match ▸"
	_rebuild_body()


func open_pnp(maps: Array[Dictionary]) -> void:
	_mode = "pnp"
	_map_entries = maps
	if _selected_map_path == "" and not _map_entries.is_empty():
		_selected_map_path = str(_map_entries[0]["path"])
	_title_lbl.text = "Pass & Play"
	_subtitle_lbl.text = "Two farmers share one phone with private draft curtains"
	_start_btn.visible = true
	_start_btn.text = "Begin Pass & Play ▸"
	_rebuild_body()


func open_tutorials(tutorials: Array[Dictionary]) -> void:
	_mode = "tutorial"
	_tut_entries = tutorials
	_title_lbl.text = "Field Tutorials"
	_subtitle_lbl.text = "Four quick puzzles covering every rule of the valley"
	_start_btn.visible = false
	_rebuild_body()


func _rebuild_body() -> void:
	for child: Node in _body_vbox.get_children():
		child.queue_free()
	_diff_buttons.clear()
	_map_cards.clear()

	if _mode == "tutorial":
		_build_tutorial_cards()
		return

	if _mode == "solo":
		_body_vbox.add_child(SurveyUI.make_label("OPPONENT DISCIPLINE", 22, SurveyPalette.INK_MUTED))
		var diff_row := HBoxContainer.new()
		diff_row.add_theme_constant_override("separation", 16)
		_body_vbox.add_child(diff_row)

		_add_diff_card(diff_row, "easy", "Easy · Apprentice", "Greedy single-round planner with natural mistakes.")
		_add_diff_card(diff_row, "hard", "Hard · Surveyor", "2-round simultaneous maximin lookahead.")
		_refresh_diff_selection()

	_body_vbox.add_child(SurveyUI.make_label("CHOOSE VALLEY MAP", 22, SurveyPalette.INK_MUTED))
	for entry: Dictionary in _map_entries:
		var path: String = str(entry["path"])
		var mdef: MapDefinition = entry["def"] as MapDefinition
		_add_map_card(path, mdef)
	_refresh_map_selection()


func _add_diff_card(parent: HBoxContainer, key: String, heading: String, desc: String) -> void:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 148)
	btn.pressed.connect(func() -> void:
		_selected_diff = key
		_refresh_diff_selection()
	)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(v)
	v.add_child(SurveyUI.make_label(heading, 27, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(SurveyUI.make_label(desc, 20, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true))
	btn.add_child(margin)
	parent.add_child(btn)
	_diff_buttons[key] = btn


func _refresh_diff_selection() -> void:
	for k: Variant in _diff_buttons.keys():
		var btn: Button = _diff_buttons[k]
		var active: bool = (str(k) == _selected_diff)
		var bg: Color = SurveyPalette.P2_LIGHT if active else SurveyPalette.PAPER_PANEL
		var border: Color = SurveyPalette.P2_COLOR if active else SurveyPalette.PAPER_EDGE
		SurveyPalette.style_button(btn, bg, SurveyPalette.INK, border, 26, 14, 4 if active else 2)


func _add_map_card(path: String, mdef: MapDefinition) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 188)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func() -> void:
		_selected_map_path = path
		_refresh_map_selection()
	)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(h)

	var thumb := MapThumbnail.new(mdef)
	thumb.custom_minimum_size = Vector2(124, 152)
	h.add_child(thumb)

	var text_v := VBoxContainer.new()
	text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_v.alignment = BoxContainer.ALIGNMENT_CENTER
	text_v.add_theme_constant_override("separation", 8)
	text_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(text_v)

	var title_txt: String = mdef.display_name if mdef != null else path.get_file()
	text_v.add_child(SurveyUI.make_label(title_txt, 32, SurveyPalette.INK))
	var desc_txt: String = mdef.description if mdef != null else ""
	text_v.add_child(SurveyUI.make_label(desc_txt, 22, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_LEFT, true))
	text_v.add_child(SurveyUI.make_label("8×10 · 180° Symmetric · First to 8 Harvests", 20, SurveyPalette.INK_MUTED))

	_body_vbox.add_child(btn)
	_map_cards[path] = btn


func _refresh_map_selection() -> void:
	for k: Variant in _map_cards.keys():
		var btn: Button = _map_cards[k]
		var active: bool = (str(k) == _selected_map_path)
		var bg: Color = Color("#FFF9EA") if active else SurveyPalette.PAPER_PANEL
		var border: Color = SurveyPalette.P1_COLOR if active else SurveyPalette.PAPER_EDGE
		SurveyPalette.style_button(btn, bg, SurveyPalette.INK, border, 26, 14, 4 if active else 2)


func _build_tutorial_cards() -> void:
	if _tut_entries.is_empty():
		var empty_panel := PanelContainer.new()
		empty_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK_SOFT))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		empty_panel.add_child(v)
		v.add_child(SurveyUI.make_label("Tutorials Loading Soon", 30, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(SurveyUI.make_label("Tutorial puzzle levels will appear here once data/tutorials/*.json are installed.", 22, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true))
		_body_vbox.add_child(empty_panel)
		return

	for entry: Dictionary in _tut_entries:
		var path: String = str(entry.get("path", ""))
		var meta: Dictionary = entry.get("meta", {})
		var done: bool = bool(entry.get("completed", false))
		var order_num: int = int(meta.get("order", 1))
		var title_txt: String = str(meta.get("title", "Lesson %d" % order_num))
		var rule_tag: String = str(meta.get("rule_tag", "RULE %d" % order_num))
		var sub_txt: String = str(meta.get("subtitle", ""))

		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(0, 184)
		card_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg: Color = Color("#E8F2DF") if done else SurveyPalette.PAPER_PANEL
		var border: Color = SurveyPalette.CROP_GREEN if done else SurveyPalette.INK_SOFT
		SurveyPalette.style_button(card_btn, bg, SurveyPalette.INK, border, 26, 14, 3 if done else 2)
		card_btn.pressed.connect(func() -> void: start_tutorial_requested.emit(path))

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 22)
		margin.add_theme_constant_override("margin_right", 22)
		margin.add_theme_constant_override("margin_top", 16)
		margin.add_theme_constant_override("margin_bottom", 16)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_btn.add_child(margin)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 18)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(h)

		var badge_pc := PanelContainer.new()
		badge_pc.custom_minimum_size = Vector2(88, 88)
		badge_pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge_pc.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(
			SurveyPalette.CROP_GREEN if done else SurveyPalette.PAPER_BG,
			SurveyPalette.CROP_DARK if done else SurveyPalette.INK_SOFT,
			2, 44, 0, 0
		))
		badge_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var b_lbl := SurveyUI.make_label("✓" if done else str(order_num), 36, SurveyPalette.PAPER_PANEL if done else SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
		b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge_pc.add_child(b_lbl)
		h.add_child(badge_pc)

		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.add_theme_constant_override("separation", 4)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tv)

		tv.add_child(SurveyUI.make_label(rule_tag.to_upper(), 18, SurveyPalette.CROP_DARK if done else SurveyPalette.WATER_DEEP))
		tv.add_child(SurveyUI.make_label(title_txt, 31, SurveyPalette.INK))
		tv.add_child(SurveyUI.make_label(sub_txt, 21, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_LEFT, true))

		var play_lbl := SurveyUI.make_label("Replay ▸" if done else "Play ▸", 26, SurveyPalette.CROP_DARK if done else SurveyPalette.P1_COLOR, HORIZONTAL_ALIGNMENT_RIGHT)
		play_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(play_lbl)

		_body_vbox.add_child(card_btn)


func _on_start_pressed() -> void:
	if _selected_map_path == "" and not _map_entries.is_empty():
		_selected_map_path = str(_map_entries[0]["path"])
	if _mode == "solo":
		start_solo_requested.emit(_selected_map_path, _selected_diff)
	elif _mode == "pnp":
		start_pnp_requested.emit(_selected_map_path)
