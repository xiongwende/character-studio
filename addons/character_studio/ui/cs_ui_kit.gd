@tool
extends RefCounted
## CharacterStudio v2.5 · 统一 UI 组件与规范
## 统一配色、字号、面板圆角、主/次按钮层级与卡片样式；供壳层、舞台工坊、建模·烘焙复用。

const C_BG := Color("#14191b")
const C_SIDEBAR := Color("#171d20")
const C_PANEL := Color("#1c2326")
const C_PANEL2 := Color("#222b2f")
const C_INPUT := Color("#101518")
const C_BORDER := Color("#354147")
const C_BORDER_SOFT := Color("#283237")
const C_TEXT := Color("#ece6d8")
const C_TEXT_HI := Color("#fff5df")
const C_MUTED := Color("#a8b2ac")
const C_GOLD := Color("#d8b36a")
const C_GOLD_HI := Color("#f0cf88")
const C_GOLD_DIM := Color("#7c6a47")
const C_GREEN := Color("#96c99f")
const C_GREEN_BG := Color("#1f3328")
const C_RED := Color("#e08b7a")
const C_BLUE := Color("#8eb8dc")
const C_BLUE_BG := Color("#1d2c38")
const C_ACCENT_TEXT := Color("#1b1509")

const FONT_TITLE := 17
const FONT_SECTION := 14
const FONT_BODY := 13
const FONT_SMALL := 11


static func sb(bg: Color, border: Color, radius: int = 6, pad_h: float = 10.0, pad_v: float = 6.0, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


static func make_panel(bg: Color = C_PANEL, border: Color = C_BORDER_SOFT, radius: int = 10, pad: float = 10.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, border, radius, pad, pad))
	return p


static func make_card(bg: Color = C_PANEL2, border: Color = C_BORDER, radius: int = 8, pad: float = 9.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, border, radius, pad, pad))
	return p


static func make_label(text: String, size: int = FONT_BODY, color: Color = C_TEXT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func make_section(text: String, size: int = FONT_SECTION) -> Label:
	var l := make_label(text, size, C_GOLD)
	return l


static func make_hint(text: String, size: int = FONT_SMALL, color: Color = C_MUTED) -> Label:
	var l := make_label(text, size, color, true)
	return l


static func make_primary_btn(text: String, min_h: float = 36.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	apply_btn(b, true)
	return b


static func make_btn(text: String, min_h: float = 34.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	apply_btn(b, false)
	return b


static func make_toggle_btn(text: String, min_h: float = 32.0) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, min_h)
	apply_toggle(b, false)
	return b


static func apply_btn(b: Button, primary: bool = false, active: bool = false) -> void:
	var base_bg := C_GOLD if primary else C_PANEL2
	var base_border := C_GOLD_HI if primary else C_BORDER
	var fg := C_ACCENT_TEXT if primary else C_TEXT
	if primary:
		base_bg = C_GOLD if not active else C_GOLD_HI
		base_border = C_GOLD_HI
	elif active:
		base_bg = Color("#3a3324")
		base_border = C_GOLD
		fg = C_GOLD_HI
	var normal := sb(base_bg, base_border, 6, 11.0, 6.0)
	var hover := sb(base_bg.lightened(0.10) if not primary else base_bg.lightened(0.08), base_border.lightened(0.12), 6, 11.0, 6.0)
	var pressed := sb(base_bg.darkened(0.10), base_border, 6, 11.0, 6.0)
	var focus := sb(base_bg, C_GOLD_HI, 6, 11.0, 6.0)
	var disabled := sb(C_INPUT, C_BORDER_SOFT, 6, 11.0, 6.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", disabled)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fg)
	b.add_theme_color_override("font_disabled_color", Color(C_MUTED.r, C_MUTED.g, C_MUTED.b, 0.55))
	b.add_theme_font_size_override("font_size", FONT_BODY)


static func apply_toggle(b: Button, active: bool, primary: bool = false) -> void:
	apply_btn(b, primary, active)


static func make_chip(text: String, tone: String = "info") -> PanelContainer:
	var bg := C_BLUE_BG
	var border := Color("#36536a")
	var fg := C_BLUE
	match tone:
		"good":
			bg = C_GREEN_BG
			border = Color("#3e6348")
			fg = C_GREEN
		"warn":
			bg = Color("#3a2f1c")
			border = C_GOLD_DIM
			fg = C_GOLD_HI
		"bad":
			bg = Color("#3a2422")
			border = Color("#6b403a")
			fg = C_RED
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, border, 999, 8.0, 2.0))
	var l := make_label(text, FONT_SMALL, fg)
	l.add_theme_font_size_override("font_size", 11)
	p.add_child(l)
	return p


static func make_sep() -> HSeparator:
	var sep := HSeparator.new()
	var s := StyleBoxLine.new()
	s.color = C_BORDER_SOFT
	s.thickness = 1
	sep.add_theme_stylebox_override("separator", s)
	return sep


static func configure_preview_bg(tr: TextureRect, empty_text: String = "") -> void:
	## 预览底板：深色纯底、居中保持比例；不依赖外部素材，空状态由调用方额外 Label 表达
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE