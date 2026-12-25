class_name SurveyPalette
extends RefCounted
## Colorblind-safe hand-drawn survey map palette, typography, and StyleBox helpers.

# Base parchment & ink
const PAPER_BG := Color("#EFE6D2")
const PAPER_PANEL := Color("#F7F1E3")
const PAPER_EDGE := Color("#D8CCB2")
const PAPER_RULED := Color("#5A4B3C22")
const INK := Color("#2B241E")
const INK_SOFT := Color("#5A4B3C")
const INK_MUTED := Color("#7E7060")
const INK_FAINT := Color("#5A4B3C55")

# Terrain elevation ramp (0 low -> 4 high): warm parchment to sienna/umber
const ELEV_COLORS: Array[Color] = [
	Color("#E7DEC8"), # 0: low alluvial basin
	Color("#DDD0B4"), # 1: gentle lower terrace
	Color("#D0BF9B"), # 2: mid terrace
	Color("#BFAA81"), # 3: upper ridge
	Color("#A98E64"), # 4: highland crest
]

# Double-encoded player identities (CVD-safe)
const P1_COLOR := Color("#C85A32")       # Terracotta (South/Bottom)
const P1_LIGHT := Color("#EED4C7")
const P1_DARK := Color("#8E3B1D")
const P1_GLYPH: String = "◇"
const P1_LABEL: String = "TERRACOTTA"

const P2_COLOR := Color("#4A3F7A")       # Deep Plum-Indigo (North/Top)
const P2_LIGHT := Color("#D8D4E8")
const P2_DARK := Color("#2F2752")
const P2_GLYPH: String = "○"
const P2_LABEL: String = "INDIGO"

# Environment semantics
const WATER_1 := Color("#2A7FA85C")      # Translucent watercolor wash
const WATER_2 := Color("#226E968F")      # Deeper teal wash
const WATER_3 := Color("#164E73BA")      # Deep flood wash
const WATER_SOLID := Color("#24749C")
const WATER_DEEP := Color("#164E73")
const WATER_WAVE := Color("#EAF6FA99")

const CROP_GREEN := Color("#5F8D3E")
const CROP_DARK := Color("#3E6226")
const CROP_GOLD := Color("#D4A12A")
const CROP_GOLD_BRIGHT := Color("#F0CA52")
const MUD_FURROW := Color("#7A644C")

const ROCK_BASE := Color("#635E58")
const ROCK_DARK := Color("#45413C")
const ROCK_LIGHT := Color("#827B72")

const OUTFLOW_COLOR := Color("#2C6E85")
const BUND_COLOR := Color("#B85028")
const AMBER_WARN := Color("#D98218")
const AMBER_BG := Color("#FFF0C9")
const DANGER_RED := Color("#A83324")
const DANGER_BG := Color("#F7DDD8")
const PREVIEW_BANNER_BG := Color("#3C4C54")
const PREVIEW_BANNER_STRIPE := Color("#4E626C")
const GHOST_WATER := Color("#2A7FA870")


static func elev_color(h: int) -> Color:
	return ELEV_COLORS[clampi(h, 0, ELEV_COLORS.size() - 1)]


static func player_color(player: int) -> Color:
	if player == SimTypes.PlayerId.P1:
		return P1_COLOR
	if player == SimTypes.PlayerId.P2:
		return P2_COLOR
	return INK_SOFT


static func player_light(player: int) -> Color:
	if player == SimTypes.PlayerId.P1:
		return P1_LIGHT
	if player == SimTypes.PlayerId.P2:
		return P2_LIGHT
	return PAPER_PANEL


static func player_glyph(player: int) -> String:
	if player == SimTypes.PlayerId.P1:
		return P1_GLYPH
	if player == SimTypes.PlayerId.P2:
		return P2_GLYPH
	return "•"


static func player_label(player: int) -> String:
	if player == SimTypes.PlayerId.P1:
		return P1_LABEL
	if player == SimTypes.PlayerId.P2:
		return P2_LABEL
	return "NEUTRAL"


static func player_name(player: int) -> String:
	if player == SimTypes.PlayerId.P1:
		return "Player 1"
	if player == SimTypes.PlayerId.P2:
		return "Player 2"
	return "Valley"


static func water_wash(amount: int) -> Color:
	if amount <= 0:
		return Color(0, 0, 0, 0)
	if amount == 1:
		return WATER_1
	if amount == 2:
		return WATER_2
	return WATER_3


static func make_panel_style(
	bg: Color = PAPER_PANEL,
	border: Color = INK_SOFT,
	border_width: int = 2,
	radius: int = 12,
	pad_h: int = 18,
	pad_v: int = 14
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.17, 0.14, 0.11, 0.14)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_button_style(
	bg: Color,
	border: Color,
	border_width: int = 2,
	radius: int = 12
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


static func style_button(
	btn: Button,
	bg: Color = PAPER_PANEL,
	fg: Color = INK,
	border: Color = INK_SOFT,
	font_size: int = 30,
	radius: int = 12,
	border_width: int = 2
) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_focus_color", fg)
	btn.add_theme_color_override("font_disabled_color", Color("#6E6254"))
	btn.add_theme_stylebox_override("normal", make_button_style(bg, border, border_width, radius))
	btn.add_theme_stylebox_override("hover", make_button_style(bg.lightened(0.05), border, border_width, radius))
	btn.add_theme_stylebox_override("pressed", make_button_style(bg.darkened(0.08), border, border_width + 1, radius))
	btn.add_theme_stylebox_override("focus", make_button_style(bg, border, border_width + 1, radius))
	btn.add_theme_stylebox_override("disabled", make_button_style(Color("#DED4BE"), Color("#B8AC96"), border_width, radius))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
