class_name GlassTheme
extends RefCounted
## Design tokens, offline bundled OFL typography (Fraunces + Plus Jakarta Sans),
## adaptive sunlit <-> storm glass palettes, and reusable SDF glass factories.

const GLASS_SHADER: Shader = preload("res://src/ui/shaders/frosted_glass.gdshader")

static var _fraunces_base: FontFile = null
static var _jakarta_base: FontFile = null
static var _font_cache: Dictionary = {}

# Sunlit Glass Palette (warm alabaster mist over golden terracotta)
const SUN_GLASS_LIGHT := Color(1.0, 0.992, 0.976, 0.62)
const SUN_GLASS_CARD := Color(0.99, 0.98, 0.955, 0.78)
const SUN_INK_PRIMARY := Color("#1E1A17")
const SUN_INK_SECONDARY := Color("#544A42")
const SUN_RIM_TOP := Color(1.0, 1.0, 1.0, 0.82)
const SUN_RIM_BOT := Color(1.0, 1.0, 1.0, 0.22)

# Storm Glass Palette (cool smoked slate over monsoon indigo)
const STORM_GLASS_LIGHT := Color(0.11, 0.16, 0.23, 0.60)
const STORM_GLASS_CARD := Color(0.10, 0.14, 0.20, 0.78)
const STORM_INK_PRIMARY := Color("#F4F7FA")
const STORM_INK_SECONDARY := Color("#B8C8DA")
const STORM_RIM_TOP := Color(0.84, 0.92, 1.0, 0.42)
const STORM_RIM_BOT := Color(0.75, 0.86, 0.98, 0.10)

# Cohesive Translucent Accent Washes
const ACCENT_P1 := Color(0.784, 0.353, 0.196, 0.84) # Terracotta #C85A32
const ACCENT_P1_SOFT := Color(0.94, 0.82, 0.76, 0.68)
const ACCENT_P2 := Color(0.290, 0.247, 0.478, 0.84) # Plum-Indigo #4A3F7A
const ACCENT_P2_SOFT := Color(0.86, 0.84, 0.94, 0.68)
const ACCENT_STEP := Color(0.35, 0.56, 0.24, 0.82) # Paddy Sage
const ACCENT_WATER := Color(0.15, 0.50, 0.68, 0.84) # Monsoon Cerulean
const ACCENT_GOLD := Color(0.92, 0.70, 0.22, 0.86) # Harvest Gold
const ACCENT_CLEAR := Color(1.0, 0.992, 0.976, 0.52)

const RADIUS_PILL: float = 999.0
const RADIUS_SHEET: float = 28.0
const RADIUS_CARD: float = 22.0
const RADIUS_CHIP: float = 16.0


static func _ensure_fonts() -> void:
	if _fraunces_base == null:
		_fraunces_base = load("res://assets/fonts/Fraunces.ttf") as FontFile
	if _jakarta_base == null:
		_jakarta_base = load("res://assets/fonts/PlusJakartaSans.ttf") as FontFile


## Variable font helper for Fraunces display headings & harvest numbers.
static func display_font(weight: int = 600, opsz: float = 60.0, tracking: int = 0, tabular: bool = false) -> Font:
	_ensure_fonts()
	var key: String = "fr_%d_%.0f_%d_%d" % [weight, opsz, tracking, 1 if tabular else 0]
	if _font_cache.has(key):
		return _font_cache[key]
	if _fraunces_base == null:
		return ThemeDB.fallback_font
	var ts: TextServer = TextServerManager.get_primary_interface()
	var fv := FontVariation.new()
	fv.base_font = _fraunces_base
	var axes: Dictionary = {
		ts.name_to_tag("wght"): float(weight),
		ts.name_to_tag("opsz"): opsz,
		ts.name_to_tag("SOFT"): 60.0,
		ts.name_to_tag("WONK"): 0.0,
	}
	fv.variation_opentype = axes
	if tracking != 0:
		fv.spacing_glyph = tracking
	if tabular:
		fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	_font_cache[key] = fv
	return fv


## Variable font helper for Plus Jakarta Sans clean UI copy & pill buttons.
static func ui_font(weight: int = 500, tracking: int = 0, tabular: bool = false) -> Font:
	_ensure_fonts()
	var key: String = "jk_%d_%d_%d" % [weight, tracking, 1 if tabular else 0]
	if _font_cache.has(key):
		return _font_cache[key]
	if _jakarta_base == null:
		return ThemeDB.fallback_font
	var ts: TextServer = TextServerManager.get_primary_interface()
	var fv := FontVariation.new()
	fv.base_font = _jakarta_base
	fv.variation_opentype = {ts.name_to_tag("wght"): float(weight)}
	if tracking != 0:
		fv.spacing_glyph = tracking
	if tabular:
		fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	_font_cache[key] = fv
	return fv


## Empty transparent StyleBox so a Control's layout/margins work cleanly over an SDF glass layer.
static func transparent_box(pad_l: int = 18, pad_r: int = 18, pad_t: int = 10, pad_b: int = 10) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad_l
	sb.content_margin_right = pad_r
	sb.content_margin_top = pad_t
	sb.content_margin_bottom = pad_b
	return sb


## Attaches a live SDF frosted-glass backdrop behind any Control (auto-tracks size!).
static func attach_glass_bg(host: Control, glass_col: Color, radius: float = RADIUS_PILL, rim_top: Color = SUN_RIM_TOP, rim_bot: Color = SUN_RIM_BOT) -> ShaderMaterial:
	var bg := ColorRect.new()
	bg.name = "GlassBG"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.show_behind_parent = true
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = GLASS_SHADER
	mat.set_shader_parameter("glass_color", glass_col)
	mat.set_shader_parameter("corner_radius", radius)
	mat.set_shader_parameter("rim_color_top", rim_top)
	mat.set_shader_parameter("rim_color_bottom", rim_bot)
	mat.set_shader_parameter("rect_size", host.size.max(Vector2(24.0, 24.0)))
	bg.material = mat
	host.add_child(bg)
	host.move_child(bg, 0)
	var sync_size := func() -> void:
		if not is_instance_valid(bg) or not is_instance_valid(host):
			return
		var sz: Vector2 = bg.size
		if sz.x < 4.0 or sz.y < 4.0:
			sz = host.size
		if sz.x >= 4.0 and sz.y >= 4.0:
			mat.set_shader_parameter("rect_size", sz)
	host.resized.connect(sync_size)
	bg.resized.connect(sync_size)
	host.visibility_changed.connect(sync_size)
	sync_size.call_deferred()
	return mat


## Creates a properly padded frosted-glass panel where GlassBG fills 100% of the
## outer bounds (even under PanelContainer layout!). Returns inner content host via panel.
static func make_glass_panel(
	glass_col: Color = SUN_GLASS_LIGHT,
	radius: float = RADIUS_CARD,
	pad_x: int = 20,
	pad_y: int = 14
) -> Dictionary:
	# MarginContainer with ZERO StyleBox margins lets GlassBG cover the full rect,
	# while the returned inner PanelContainer applies the crisp padding!
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", transparent_box(0, 0, 0, 0))
	var mat: ShaderMaterial = attach_glass_bg(panel, glass_col, radius)
	var inner := MarginContainer.new()
	inner.name = "GlassInner"
	inner.mouse_filter = Control.MOUSE_FILTER_PASS
	inner.add_theme_constant_override("margin_left", pad_x)
	inner.add_theme_constant_override("margin_right", pad_x)
	inner.add_theme_constant_override("margin_top", pad_y)
	inner.add_theme_constant_override("margin_bottom", pad_y)
	# Override add_child usage safely via helper in DioramaApp/WorldActionBubble OR
	# wrap with a PanelContainer whose margins pad real children cleanly!
	panel.add_child(inner)
	return {"panel": panel, "content": inner, "mat": mat}


static func make_glass_button(
	label_text: String,
	icon_kind: int = -1,
	glass_col: Color = SUN_GLASS_LIGHT,
	ink_col: Color = SUN_INK_PRIMARY,
	min_h: int = 84,
	font_sz: int = 26,
	radius: float = RADIUS_PILL,
	font_weight: int = 600,
	pad_x: int = 22
) -> Dictionary:
	var btn := Button.new()
	btn.text = ""
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, min_h)
	btn.add_theme_stylebox_override("normal", transparent_box(pad_x, pad_x, 8, 8))
	btn.add_theme_stylebox_override("hover", transparent_box(pad_x, pad_x, 8, 8))
	btn.add_theme_stylebox_override("pressed", transparent_box(pad_x, pad_x, 8, 8))
	btn.add_theme_stylebox_override("disabled", transparent_box(pad_x, pad_x, 8, 8))
	btn.add_theme_stylebox_override("focus", transparent_box(pad_x, pad_x, 8, 8))

	var is_accent: bool = glass_col.a > 0.72 and glass_col.get_luminance() < 0.55
	var r_top: Color = Color(1.0, 1.0, 1.0, 0.52) if is_accent else SUN_RIM_TOP
	var r_bot: Color = Color(1.0, 1.0, 1.0, 0.14) if is_accent else SUN_RIM_BOT
	var mat: ShaderMaterial = attach_glass_bg(btn, glass_col, radius, r_top, r_bot)

	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.add_theme_constant_override("separation", 10 if (icon_kind >= 0 and label_text != "") else 0)
	btn.add_child(content)

	var icon_node: MinimalIcon = null
	if icon_kind >= 0:
		icon_node = MinimalIcon.new()
		var isz: float = clampf(float(font_sz) * 1.15, 28.0, 40.0)
		icon_node.setup(icon_kind, ink_col, isz, 3.0)
		content.add_child(icon_node)

	var lbl: Label = null
	if label_text != "":
		lbl = Label.new()
		lbl.text = label_text
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", ui_font(font_weight, 1))
		lbl.add_theme_font_size_override("font_size", font_sz)
		lbl.add_theme_color_override("font_color", ink_col)
		content.add_child(lbl)

	# Tactile press glow + gentle 0.965x spring scale!
	btn.button_down.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		mat.set_shader_parameter("glow_boost", 0.65)
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.962, 0.962), 0.08).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func() -> void:
		mat.set_shader_parameter("glow_boost", 0.0)
		var tw: Tween = btn.create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func() -> void:
		mat.set_shader_parameter("glow_boost", 0.0)
		btn.scale = Vector2.ONE
	)
	return {"button": btn, "mat": mat, "label": lbl, "icon": icon_node, "base_glass": glass_col, "base_ink": ink_col}
