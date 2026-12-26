class_name WorldActionBubble
extends Control
## Sleek floating frosted-glass capsule anchored over the tapped adjacent tile.
## Crisp vector icons + minimal labels (Step, Dig, Raise, Close/Undo) separated
## by hairline dividers — zero heavy dark cartoon borders.

signal step_pressed(tile_idx: int)
signal dig_pressed(tile_idx: int)
signal raise_pressed(tile_idx: int)
signal clear_pressed(tile_idx: int)
signal close_pressed()

var tile_idx: int = -1
var _step_btn: Button = null
var _dig_btn: Button = null
var _raise_btn: Button = null
var _clear_btn: Button = null
var _clear_icon: MinimalIcon = null
var _panel: PanelContainer = null
var _panel_mat: ShaderMaterial = null
var _caret: Control = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	var res: Dictionary = GlassTheme.make_glass_panel(Color(1.0, 0.992, 0.976, 0.76), GlassTheme.RADIUS_PILL, 10, 9)
	_panel = res["panel"]
	_panel_mat = res["mat"]
	add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	(res["content"] as MarginContainer).add_child(hbox)

	var s_d: Dictionary = GlassTheme.make_glass_button("Step", MinimalIcon.Kind.STEP, GlassTheme.ACCENT_STEP, Color("#FFFFFF"), 68, 22, GlassTheme.RADIUS_PILL, 600, 16)
	_step_btn = s_d["button"]
	_step_btn.custom_minimum_size = Vector2(124, 68)
	_step_btn.pressed.connect(func() -> void: step_pressed.emit(tile_idx))
	hbox.add_child(_step_btn)

	var d_d: Dictionary = GlassTheme.make_glass_button("Dig", MinimalIcon.Kind.DIG, GlassTheme.ACCENT_WATER, Color("#FFFFFF"), 68, 22, GlassTheme.RADIUS_PILL, 600, 16)
	_dig_btn = d_d["button"]
	_dig_btn.custom_minimum_size = Vector2(118, 68)
	_dig_btn.pressed.connect(func() -> void: dig_pressed.emit(tile_idx))
	hbox.add_child(_dig_btn)

	var r_d: Dictionary = GlassTheme.make_glass_button("Raise", MinimalIcon.Kind.RAISE, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 68, 22, GlassTheme.RADIUS_PILL, 600, 16)
	_raise_btn = r_d["button"]
	_raise_btn.custom_minimum_size = Vector2(132, 68)
	_raise_btn.pressed.connect(func() -> void: raise_pressed.emit(tile_idx))
	hbox.add_child(_raise_btn)

	var c_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.CLOSE, Color(1.0, 1.0, 1.0, 0.36), GlassTheme.SUN_INK_PRIMARY, 68, 22, GlassTheme.RADIUS_PILL, 600, 12)
	_clear_btn = c_d["button"]
	_clear_icon = c_d["icon"]
	_clear_btn.custom_minimum_size = Vector2(68, 68)
	_clear_btn.pressed.connect(func() -> void:
		if _clear_btn.get_meta("is_undo", false):
			clear_pressed.emit(tile_idx)
		else:
			close_pressed.emit()
	)
	hbox.add_child(_clear_btn)

	_caret = _CaretTriangle.new()
	_caret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caret.custom_minimum_size = Vector2(26, 13)
	_caret.size = Vector2(26, 13)
	add_child(_caret)


func get_button_center_screen(action_name: String) -> Vector2:
	var target: Button = null
	match action_name.to_upper():
		"STEP", "MOVE":
			target = _step_btn
		"DIG":
			target = _dig_btn
		"RAISE":
			target = _raise_btn
		"CLEAR", "CLOSE":
			target = _clear_btn
	if target == null or not is_instance_valid(target):
		return Vector2(-1000.0, -1000.0)
	return target.global_position + target.size * 0.5


func show_for_tile(
	p_tile_idx: int,
	screen_pos: Vector2,
	can_dig: bool,
	can_raise: bool,
	can_step: bool,
	has_existing_action: bool,
	viewport_size: Vector2,
	safe_top: float = 0.0,
	safe_bottom: float = 0.0
) -> void:
	tile_idx = p_tile_idx
	_set_btn_enabled(_step_btn, can_step)
	_set_btn_enabled(_dig_btn, can_dig)
	_set_btn_enabled(_raise_btn, can_raise)
	_clear_btn.set_meta("is_undo", has_existing_action)
	if _clear_icon != null:
		_clear_icon.setup(MinimalIcon.Kind.UNDO if has_existing_action else MinimalIcon.Kind.CLOSE, GlassTheme.SUN_INK_PRIMARY, 22.0, 2.4)
	visible = true

	var panel_sz := Vector2(486.0, 86.0)
	_panel.size = panel_sz
	var min_x: float = 22.0
	var max_x: float = maxf(min_x, viewport_size.x - panel_sz.x - 22.0)
	var min_y: float = 224.0 + safe_top
	var max_y: float = maxf(min_y, viewport_size.y - 310.0 - safe_bottom)
	var anchor_pos: Vector2 = screen_pos if screen_pos.x > -500.0 else viewport_size * 0.5
	var x: float = clampf(anchor_pos.x - panel_sz.x * 0.5, min_x, max_x)
	var y: float = clampf(anchor_pos.y - 128.0, min_y, max_y)
	_panel.position = Vector2(x, y)
	if _caret != null:
		_caret.visible = (screen_pos.x > -500.0)
		_caret.position = Vector2(clampf(anchor_pos.x - 13.0, x + 28.0, x + panel_sz.x - 54.0), y + panel_sz.y - 2.0)

	_panel.pivot_offset = panel_sz * 0.5
	_panel.scale = Vector2(0.84, 0.84)
	_panel.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.14)


func _set_btn_enabled(b: Button, enabled: bool) -> void:
	b.disabled = not enabled
	b.modulate.a = 1.0 if enabled else 0.36


func hide_bubble() -> void:
	visible = false
	tile_idx = -1


class _CaretTriangle extends Control:
	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x * 0.5, size.y)])
		draw_colored_polygon(pts, Color(1.0, 0.992, 0.976, 0.72))
