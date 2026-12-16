class_name UiStyle
extends RefCounted
## Helper styling UI bersama (dipakai main_menu, pause, game over,
## level-up, dan HUD). Semua fungsi statis: bikin StyleBoxFlat baru
## tiap panggil supaya tidak ada resource yang ter-share antar node.
##
## Palet mengikuti tampilan game malam: panel biru gelap pekat,
## border biru baja, aksen emas untuk fokus, aksen cyan untuk HP/
## cooldown. Ubah warna di sini saja, semua layar ikut.

const PANEL_BG := Color(0.07, 0.10, 0.18, 0.92)
const PANEL_BORDER := Color(0.45, 0.55, 0.75, 0.9)
const ACCENT_GOLD := Color(1.0, 0.85, 0.40)
const BUTTON_BG := Color(0.08, 0.12, 0.22, 0.95)
const BUTTON_BG_HOVER := Color(0.14, 0.20, 0.35, 0.98)
const BUTTON_BG_PRESSED := Color(0.05, 0.08, 0.16, 1.0)
const BUTTON_BORDER := Color(0.45, 0.55, 0.75)


## StyleBox panel membulat berbayangan untuk PanelContainer menu/HUD.
## Content margin ikut menentukan padding isi panel.
static func panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(16)
	style.set_border_width_all(2)
	style.border_color = PANEL_BORDER
	style.shadow_size = 8
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.content_margin_left = 28.0
	style.content_margin_right = 28.0
	style.content_margin_top = 22.0
	style.content_margin_bottom = 22.0
	return style


## Terapkan satu set style tombol yang konsisten (normal/hover/
## pressed/focus/disabled) + ukuran & warna font. Menggantikan
## _style_button() yang dulu diduplikasi di tiap layar menu.
static func style_button(button: Button, font_size: int = 22) -> void:
	if button == null:
		return
	button.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = BUTTON_BG
	normal.set_corner_radius_all(14)
	normal.set_border_width_all(2)
	normal.border_color = BUTTON_BORDER
	normal.shadow_size = 4
	normal.shadow_color = Color(0, 0, 0, 0.35)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = BUTTON_BG_HOVER
	hover.border_color = Color(0.65, 0.75, 0.95)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = BUTTON_BG_PRESSED
	pressed.border_color = Color(0.40, 0.95, 0.85)
	var focus := hover.duplicate() as StyleBoxFlat
	focus.set_border_width_all(3)
	focus.border_color = ACCENT_GOLD
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.08, 0.10, 0.16, 0.6)
	disabled.border_color = Color(0.30, 0.35, 0.45, 0.6)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.55))
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.90, 0.55))
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.60, 0.70))


## Style ProgressBar HUD: latar gelap membulat + isian berwarna.
static func style_bar(bar: ProgressBar, fill_color: Color) -> void:
	if bar == null:
		return
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.07, 0.12, 0.85)
	background.set_corner_radius_all(6)
	background.set_border_width_all(1)
	background.border_color = Color(0.35, 0.42, 0.58, 0.9)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(6)
	fill.shadow_size = 3
	fill.shadow_color = Color(0, 0, 0, 0.35)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Bayangan lembut di belakang teks judul label.
static func add_label_shadow(label: Label) -> void:
	if label == null:
		return
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 3)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Tekstur radial lembut 512px (putih di tengah -> transparan di tepi)
## untuk backdrop glow menu; warnanya diatur lewat modulate node.
static func make_radial_glow_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		Color(1, 1, 1, 0.55),
		Color(1, 1, 1, 0.18),
		Color(1, 1, 1, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
