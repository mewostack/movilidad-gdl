class_name UiTheme
extends RefCounted
## Tema visual de la interfaz (estética oscura y sobria).

const PANEL_BG := Color(0.075, 0.098, 0.13, 0.96)
const PANEL_BORDER := Color("#263041")
const SURFACE := Color("#1b2330")
const SURFACE_HOVER := Color("#243042")
const SURFACE_PRESSED := Color("#2d3b51")
const ACCENT := Color("#58a6ff")
const TEXT := Color("#e6edf3")
const TEXT_MUTED := Color("#8b98ab")
const TEXT_FAINT := Color("#5d6b7e")
const WARNING := Color("#e3b341")
const ERROR := Color("#f85149")

## Variaciones de tipo para etiquetas (Label.theme_type_variation).
const TITLE := "TitleLabel"
const HEADING := "HeadingLabel"
const MUTED := "MutedLabel"
const CAPTION := "CaptionLabel"
const SECTION := "SectionLabel"


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 14
	var bold := FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.9

	t.set_stylebox("panel", "PanelContainer", box(PANEL_BG, 10, PANEL_BORDER))
	t.set_stylebox("panel", "Panel", box(PANEL_BG, 10, PANEL_BORDER))
	t.set_color("font_color", "Label", TEXT)

	_label_variation(t, TITLE, 22, TEXT, bold)
	_label_variation(t, HEADING, 16, TEXT, bold)
	_label_variation(t, MUTED, 13, TEXT_MUTED, null)
	_label_variation(t, CAPTION, 11, TEXT_FAINT, null)
	_label_variation(t, SECTION, 11, TEXT_MUTED, bold)

	t.set_stylebox("normal", "Button", box(SURFACE, 6, PANEL_BORDER, 10, 6))
	t.set_stylebox("hover", "Button", box(SURFACE_HOVER, 6, PANEL_BORDER, 10, 6))
	t.set_stylebox("pressed", "Button", box(SURFACE_PRESSED, 6, ACCENT, 10, 6))
	t.set_stylebox("disabled", "Button", box(Color(SURFACE, 0.5), 6, Color(PANEL_BORDER, 0.5), 10, 6))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, 6, Color(ACCENT, 0.6), 10, 6))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(state, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", TEXT_FAINT)

	# Botón plano para filas de listas.
	t.set_type_variation("FlatRowButton", "Button")
	t.set_stylebox("normal", "FlatRowButton", box(Color.TRANSPARENT, 6, Color.TRANSPARENT, 8, 4))
	t.set_stylebox("hover", "FlatRowButton", box(SURFACE_HOVER, 6, Color.TRANSPARENT, 8, 4))
	t.set_stylebox("pressed", "FlatRowButton", box(SURFACE_PRESSED, 6, Color.TRANSPARENT, 8, 4))
	t.set_stylebox("focus", "FlatRowButton", StyleBoxEmpty.new())

	t.set_stylebox("separator", "HSeparator", line_box(PANEL_BORDER))
	t.set_constant("separation", "HSeparator", 12)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_stylebox("panel", "TooltipPanel", box(SURFACE, 6, PANEL_BORDER, 8, 4))
	return t


static func box(bg: Color, radius: int, border: Color = Color.TRANSPARENT, pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(1)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


static func line_box(color: Color) -> StyleBoxLine:
	var sb := StyleBoxLine.new()
	sb.color = color
	sb.thickness = 1
	return sb


## Crea una etiqueta con una variación de tipo del tema.
static func label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	return l


static func _label_variation(t: Theme, name: String, size: int, color: Color, font: Font) -> void:
	t.set_type_variation(name, "Label")
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)
	if font:
		t.set_font("font", name, font)
