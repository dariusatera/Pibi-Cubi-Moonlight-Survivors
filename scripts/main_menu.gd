class_name MainMenu
extends Control
## Main menu dibangun seluruhnya dari kode (background dari ekspor
## `background_texture`, panel + tombol + popup Pengaturan dibuat di
## _ready) — scene scenes/main_menu.tscn hanya root Control + script
## ini + nilai ekspor. Palet diselaraskan dengan karakter di artwork
## background (krem/biru malam/oranye hangat). Gameplay dibuka lewat
## `game_scene_path` (default scene utama project).

@export var background_texture: Texture2D
@export_file("*.tscn") var game_scene_path: String = "res://scenes/main.tscn"
@export var custom_font: Font
## Artwork menu (panel judul + tombol bergambar). Bila keempat tekstur
## ini terisi, menu memakai artwork tersebut; bila kosong, fallback ke
## panel StyleBox + Button biasa (_build_main_menu_styled).
@export var panel_texture: Texture2D
@export var btn_play_texture: Texture2D
@export var btn_settings_texture: Texture2D
@export var btn_exit_texture: Texture2D
## Soundtrack menu (loop). Kosong = tanpa musik. Volumenya lewat bus
## Master, jadi ikut slider Volume Suara di popup Pengaturan.
@export var menu_music: AudioStream
@export_range(-40.0, 0.0, 0.5) var menu_music_volume_db: float = -10.0

# Palet warna senada dengan karakter Fibi
const COL_OUTLINE := Color("#2B1E1A")
const COL_PANEL_BG := Color("#2F3B59")
const COL_PANEL_BORDER := Color("#FFF7E8")
const COL_TITLE_TOP := Color("#FFE58F")
const COL_TITLE_BOTTOM := Color("#FF8A5B")
const COL_BTN_PLAY := Color("#FFD97D")
const COL_BTN_PLAY_HOVER := Color("#FFE8A8")
const COL_BTN_NORMAL := Color("#7FB3E6")
const COL_BTN_NORMAL_HOVER := Color("#9CC9F5")
const COL_BTN_EXIT := Color("#6D82A8")
const COL_BTN_EXIT_HOVER := Color("#889EC4")

var settings_popup: PanelContainer
var _music_player: AudioStreamPlayer
var _btn_play: BaseButton
var _btn_settings: BaseButton
var _btn_settings_close: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().paused = false # pengaman bila datang dari scene yang paused
	_build_background()
	_build_main_menu()
	_build_settings_popup()
	_start_menu_music()
	if _btn_play != null:
		_btn_play.grab_focus()


## Soundtrack menu looping. Berhenti otomatis saat pindah scene
## (node menu ikut ter-free); loop di-set runtime di resource
## MP3-nya, pola yang sama dengan hum Static Field.
func _start_menu_music() -> void:
	if menu_music == null:
		return
	var mp3 := menu_music as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	_music_player = AudioStreamPlayer.new()
	_music_player.stream = menu_music
	_music_player.volume_db = menu_music_volume_db
	add_child(_music_player)
	_music_player.play()


func _build_background() -> void:
	var bg := TextureRect.new()
	bg.name = "Background"
	bg.texture = background_texture
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)


func _build_main_menu() -> void:
	if panel_texture != null and btn_play_texture != null \
			and btn_settings_texture != null and btn_exit_texture != null:
		_build_main_menu_image()
	else:
		_build_main_menu_styled()


## Menu artwork: panel judul (teks terbakar di gambar) sebagai latar,
## tiga TextureButton bergambar di setengah bawah panel.
func _build_main_menu_image() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel_root := Control.new()
	# Tinggi mengikuti aspek artwork panel agar tidak distorsi.
	var panel_size := panel_texture.get_size()
	panel_root.custom_minimum_size = Vector2(500, 500.0 * panel_size.y / panel_size.x)
	center.add_child(panel_root)

	var panel_tex := TextureRect.new()
	panel_tex.texture = panel_texture
	panel_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Tanpa ini ukuran tekstur asli (814px) ikut menentukan ukuran panel.
	panel_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel_tex.stretch_mode = TextureRect.STRETCH_SCALE
	panel_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_root.add_child(panel_tex)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.anchor_left = 0.5
	vbox.anchor_right = 0.5
	vbox.anchor_top = 0.46
	vbox.anchor_bottom = 1.0
	vbox.offset_left = -155.0
	vbox.offset_right = 155.0
	vbox.offset_top = 0.0
	vbox.offset_bottom = -20.0
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_root.add_child(vbox)

	_btn_play = _make_texture_button(btn_play_texture, "Mulai")
	_btn_play.pressed.connect(_on_play_pressed)
	vbox.add_child(_btn_play)

	_btn_settings = _make_texture_button(btn_settings_texture, "Pengaturan")
	_btn_settings.pressed.connect(_on_settings_pressed)
	vbox.add_child(_btn_settings)

	var btn_exit := _make_texture_button(btn_exit_texture, "Keluar")
	btn_exit.pressed.connect(_on_exit_pressed)
	vbox.add_child(btn_exit)

	panel_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(panel_root, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Tombol bergambar: Button polos (teks kosong, label hanya untuk
## aksesibilitas) dengan StyleBoxTexture per-state. Dipakai Button
## biasa, bukan TextureButton, karena minimum size TextureButton
## selalu mengikuti ukuran tekstur asli (~780px) dan meluber keluar
## VBox — Button + StyleBoxTexture menghormati custom_minimum_size.
## Animasi bouncy sama seperti _make_button (hover/focus 1.04x).
func _make_texture_button(tex: Texture2D, label_text: String) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.accessibility_name = label_text
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Lebar tetap 310, tinggi mengikuti aspek tekstur tombol asli.
	var tex_size := tex.get_size()
	btn.custom_minimum_size = Vector2(310, 310.0 * tex_size.y / tex_size.x)
	for state in [&"normal", &"hover", &"pressed", &"focus"]:
		var sb := StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 0.0
		sb.texture_margin_right = 0.0
		sb.texture_margin_top = 0.0
		sb.texture_margin_bottom = 0.0
		btn.add_theme_stylebox_override(state, sb)
	btn.mouse_entered.connect(_juice_to.bind(btn, Vector2(1.04, 1.04)))
	btn.mouse_exited.connect(_juice_to.bind(btn, Vector2.ONE))
	btn.focus_entered.connect(_juice_to.bind(btn, Vector2(1.04, 1.04)))
	btn.focus_exited.connect(_juice_to.bind(btn, Vector2.ONE))
	return btn


## Skala bouncy untuk tombol gambar; pivot di tengah tombol.
func _juice_to(btn: Control, target: Vector2) -> void:
	if btn == null or btn.size.x <= 0.0:
		return
	btn.pivot_offset = btn.size * 0.5
	var trans := Tween.TRANS_BACK if target.x > 1.0 else Tween.TRANS_QUAD
	create_tween().tween_property(btn, "scale", target, 0.1).set_trans(trans)


func _build_main_menu_styled() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Frame luar krem dengan outline coklat tua
	var outer_panel := PanelContainer.new()
	outer_panel.custom_minimum_size = Vector2(420, 0)
	var outer_style := _make_box(COL_PANEL_BG, COL_PANEL_BORDER, 6, 22, 28, 28)
	outer_style.shadow_color = Color(0, 0, 0, 0.35)
	outer_style.shadow_size = 10
	outer_style.shadow_offset = Vector2(0, 6)
	outer_panel.add_theme_stylebox_override("panel", outer_style)
	center.add_child(outer_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	outer_panel.add_child(vbox)

	# Judul Utama
	var title_top := _make_label("Fibi Cabi", 46, COL_TITLE_TOP, 8)
	vbox.add_child(title_top)

	var title_bottom := _make_label("DESTROYAH", 34, COL_TITLE_BOTTOM, 7)
	vbox.add_child(title_bottom)

	# Subtitle
	var subtitle := _make_label("Bertahanlah dari gelombang musuh", 16, Color("#F2F6FF"), 4)
	vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(spacer)

	# Tombol Menu
	_btn_play = _make_button("▶  Mulai", COL_BTN_PLAY, COL_BTN_PLAY_HOVER, COL_OUTLINE)
	_btn_play.pressed.connect(_on_play_pressed)
	vbox.add_child(_btn_play)

	_btn_settings = _make_button("⚙  Pengaturan", COL_BTN_NORMAL, COL_BTN_NORMAL_HOVER, Color.WHITE)
	_btn_settings.pressed.connect(_on_settings_pressed)
	vbox.add_child(_btn_settings)

	var btn_exit := _make_button("✖  Keluar", COL_BTN_EXIT, COL_BTN_EXIT_HOVER, Color.WHITE)
	btn_exit.pressed.connect(_on_exit_pressed)
	vbox.add_child(btn_exit)

	# Animasi muncul halus (fade-in)
	outer_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(outer_panel, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _build_settings_popup() -> void:
	settings_popup = PanelContainer.new()
	settings_popup.visible = false
	settings_popup.custom_minimum_size = Vector2(360, 0)
	settings_popup.set_anchors_preset(Control.PRESET_CENTER)
	settings_popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings_popup.grow_vertical = Control.GROW_DIRECTION_BOTH
	settings_popup.add_theme_stylebox_override("panel", _make_box(COL_PANEL_BG, COL_PANEL_BORDER, 5, 20, 24, 24))
	add_child(settings_popup)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	settings_popup.add_child(vbox)

	vbox.add_child(_make_label("Pengaturan", 28, COL_TITLE_TOP, 6))

	# Volume Master
	var vol_label := _make_label("Volume Suara", 16, Color.WHITE, 3)
	vol_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	vbox.add_child(vol_label)

	var vol_slider := HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	vol_slider.value_changed.connect(func(v: float) -> void:
		AudioServer.set_bus_volume_db(0, linear_to_db(max(v, 0.0001)))
	)
	vbox.add_child(vol_slider)

	# Fullscreen Toggle
	var fs_check := CheckButton.new()
	fs_check.text = "Layar Penuh (Fullscreen)"
	fs_check.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fs_check.toggled.connect(func(pressed: bool) -> void:
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if pressed else DisplayServer.WINDOW_MODE_WINDOWED
		)
	)
	vbox.add_child(fs_check)

	# Tombol Tutup
	_btn_settings_close = _make_button("Tutup", COL_BTN_PLAY, COL_BTN_PLAY_HOVER, COL_OUTLINE)
	_btn_settings_close.pressed.connect(_close_settings)
	vbox.add_child(_btn_settings_close)


func _make_label(text_val: String, size_px: int, color: Color, outline_px: int) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", COL_OUTLINE)
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_font:
		lbl.add_theme_font_override("font", custom_font)
	return lbl


func _make_button(label_text: String, bg_col: Color, hover_col: Color, text_col: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 52)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	if text_col == Color.WHITE:
		btn.add_theme_color_override("font_outline_color", COL_OUTLINE)
		btn.add_theme_constant_override("outline_size", 4)
	if custom_font:
		btn.add_theme_font_override("font", custom_font)

	var normal_box := _make_box(bg_col, COL_OUTLINE, 4, 14, 16, 10)
	var hover_box := _make_box(hover_col, COL_OUTLINE, 4, 14, 16, 10)
	var pressed_box := _make_box(bg_col.darkened(0.12), COL_OUTLINE, 4, 14, 16, 10)

	btn.add_theme_stylebox_override("normal", normal_box)
	btn.add_theme_stylebox_override("hover", hover_box)
	btn.add_theme_stylebox_override("pressed", pressed_box)
	btn.add_theme_stylebox_override("focus", hover_box)

	# Animasi bouncy saat disentuh kursor
	btn.mouse_entered.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		create_tween().tween_property(btn, "scale", Vector2(1.04, 1.04), 0.1).set_trans(Tween.TRANS_BACK)
	)
	btn.mouse_exited.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		create_tween().tween_property(btn, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_QUAD)
	)

	return btn


func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	return box


func _on_play_pressed() -> void:
	if ResourceLoader.exists(game_scene_path):
		get_tree().paused = false
		var err := get_tree().change_scene_to_file(game_scene_path)
		if err != OK:
			push_warning("MainMenu: gagal membuka gameplay (error %d)" % err)
	else:
		push_warning("Scene gameplay belum ditemukan di: " + game_scene_path)


func _on_settings_pressed() -> void:
	if settings_popup.visible:
		_close_settings()
	else:
		settings_popup.visible = true
		if _btn_settings_close != null:
			_btn_settings_close.grab_focus()


func _close_settings() -> void:
	settings_popup.visible = false
	if _btn_settings != null:
		_btn_settings.grab_focus()


func _on_exit_pressed() -> void:
	get_tree().quit()


## Esc menutup popup Pengaturan bila terbuka (pola sama seperti pause).
func _unhandled_input(event: InputEvent) -> void:
	if settings_popup == null or not settings_popup.visible:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			_close_settings()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var joy_event := event as InputEventJoypadButton
		if joy_event.pressed and joy_event.button_index == JOY_BUTTON_B:
			_close_settings()
			get_viewport().set_input_as_handled()
