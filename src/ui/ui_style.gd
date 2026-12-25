class_name UiStyle
extends RefCounted

## Shared visual identity for every UI surface (menu, HUD, level-up cards, pause
## and game-over overlays). Everything is built in code: no .theme file and no
## font assets, so the look works in a fresh checkout.

const BG := Color(0.015, 0.022, 0.030)
const GLASS := Color(0.045, 0.062, 0.075)
const ACCENT := Color(0.42, 0.95, 0.62)
const ACCENT_BRIGHT := Color(0.66, 1.00, 0.80)
const ACCENT_DIM := Color(0.26, 0.48, 0.36)
const TEXT := Color(0.90, 0.95, 0.92)
const TEXT_DIM := Color(0.58, 0.68, 0.66)
const WARN := Color(0.95, 0.70, 0.32)
const DANGER := Color(0.95, 0.32, 0.28)
const ICON_DIR := "res://assets/ui/icons/"

static var _icon_cache: Dictionary = {}


# ------------------------------------------------------------------ icons

static func icon(icon_name: StringName) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name]
	var tex: Texture2D = null
	var path := ICON_DIR + String(icon_name) + ".svg"
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_icon_cache[icon_name] = tex
	return tex


static func icon_rect(tex: Texture2D, size_px: float, tint: Color = Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size_px, size_px)
	r.modulate = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ------------------------------------------------------------------ style boxes

static func box(bg: Color, border: Color, border_w: int = 1, radius: int = 5, pad_h: float = 12.0, pad_v: float = 8.0) -> StyleBoxFlat:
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


static func glass(accent: Color = ACCENT, alpha: float = 0.86, pad_h: float = 14.0, pad_v: float = 12.0, radius: int = 6) -> StyleBoxFlat:
	return box(Color(GLASS.r, GLASS.g, GLASS.b, alpha), Color(accent.r, accent.g, accent.b, 0.55), 1, radius, pad_h, pad_v)


static func bar_track(radius: int = 3) -> StyleBoxFlat:
	return box(Color(0.07, 0.09, 0.11, 0.92), Color(0, 0, 0, 0), 0, radius, 0.0, 0.0)


static func bar_fill(color: Color, radius: int = 3) -> StyleBoxFlat:
	return box(color, Color(0, 0, 0, 0), 0, radius, 0.0, 0.0)


# ------------------------------------------------------------------ small controls

static func label(text: String, font_size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func progress_bar(fill: Color, height_px: float, radius: int = 3) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, height_px)
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = 1.0
	bar.add_theme_stylebox_override("background", bar_track(radius))
	bar.add_theme_stylebox_override("fill", bar_fill(fill, radius))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


static func wire_sfx(button: BaseButton, hover: StringName = &"ui_hover", click: StringName = &"ui_click") -> void:
	if button.has_meta("sfx_wired"):
		return
	button.set_meta("sfx_wired", true)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			AudioManager.play(hover, -16.0))
	button.pressed.connect(func() -> void: AudioManager.play(click, -6.0))


# ------------------------------------------------------------------ buttons

## kind: &"primary" | &"secondary" | &"danger" | &"ghost"
static func style_button(button: Button, kind: StringName = &"secondary", accent: Color = ACCENT, font_size: int = 15, icon_px: int = 22) -> void:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	match kind:
		&"primary":
			normal = box(Color(accent.r * 0.16, accent.g * 0.32, accent.b * 0.22, 0.96), accent, 2, 6, 18.0, 12.0)
			hover = box(Color(accent.r * 0.28, accent.g * 0.48, accent.b * 0.34, 0.99), ACCENT_BRIGHT, 2, 6, 18.0, 12.0)
			pressed = box(Color(accent.r * 0.10, accent.g * 0.22, accent.b * 0.15, 1.0), accent, 2, 6, 18.0, 12.0)
			button.add_theme_color_override("font_color", ACCENT_BRIGHT)
			button.add_theme_color_override("font_hover_color", Color.WHITE)
			button.add_theme_color_override("font_pressed_color", ACCENT_BRIGHT)
		&"danger":
			normal = box(Color(0.16, 0.06, 0.06, 0.90), Color(accent.r, accent.g, accent.b, 0.80), 1, 6, 16.0, 10.0)
			hover = box(Color(0.30, 0.09, 0.08, 0.95), accent, 2, 6, 16.0, 10.0)
			pressed = box(Color(0.12, 0.04, 0.04, 1.0), accent, 2, 6, 16.0, 10.0)
			button.add_theme_color_override("font_color", Color(1.0, 0.82, 0.78))
			button.add_theme_color_override("font_hover_color", Color.WHITE)
		&"ghost":
			normal = box(Color(0.05, 0.07, 0.08, 0.55), Color(accent.r, accent.g, accent.b, 0.35), 1, 6, 6.0, 6.0)
			hover = box(Color(0.10, 0.14, 0.13, 0.90), accent, 1, 6, 6.0, 6.0)
			pressed = box(Color(0.04, 0.06, 0.06, 1.0), accent, 1, 6, 6.0, 6.0)
		_:
			normal = box(Color(0.05, 0.07, 0.08, 0.82), Color(accent.r, accent.g, accent.b, 0.42), 1, 6, 16.0, 10.0)
			hover = box(Color(0.09, 0.13, 0.12, 0.94), Color(accent.r, accent.g, accent.b, 0.95), 1, 6, 16.0, 10.0)
			pressed = box(Color(0.03, 0.05, 0.05, 1.0), accent, 1, 6, 16.0, 10.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", box(Color(0.06, 0.07, 0.08, 0.70), Color(0.20, 0.24, 0.25, 0.60), 1, 6, 16.0, 10.0))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_constant_override("icon_max_width", icon_px)
	if not button.has_theme_color_override("font_color"):
		button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", Color(0.40, 0.46, 0.46))
	button.focus_mode = Control.FOCUS_NONE
	wire_sfx(button)


static func style_line_edit(edit: LineEdit, font_size: int = 15) -> void:
	edit.add_theme_stylebox_override("normal", box(Color(0.04, 0.06, 0.07, 0.90), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.35), 1, 5, 10.0, 7.0))
	edit.add_theme_stylebox_override("focus", box(Color(0.05, 0.08, 0.08, 0.96), ACCENT, 1, 5, 10.0, 7.0))
	edit.add_theme_stylebox_override("read_only", box(Color(0.04, 0.05, 0.06, 0.70), Color(0.20, 0.24, 0.25, 0.60), 1, 5, 10.0, 7.0))
	edit.add_theme_color_override("font_color", TEXT)
	edit.add_theme_color_override("font_placeholder_color", TEXT_DIM)
	edit.add_theme_color_override("caret_color", ACCENT)
	edit.add_theme_font_size_override("font_size", font_size)


static func style_slider(slider: HSlider) -> void:
	var track := box(Color(0.10, 0.13, 0.15, 0.95), Color(0, 0, 0, 0), 0, 3, 0.0, 0.0)
	var area := box(Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85), Color(0, 0, 0, 0), 0, 3, 0.0, 0.0)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", area)
	slider.add_theme_stylebox_override("grabber_area_highlight", area)
	slider.custom_minimum_size = Vector2(0.0, 18.0)
