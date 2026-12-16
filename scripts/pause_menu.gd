class_name PauseMenu
extends CanvasLayer
## Overlay Pause: Lanjut / Ulangi / Menu Utama.
##
## Scene-nya (scenes/pause_menu.tscn) dan script ini ALWAYS agar Esc bisa
## membuka pause saat tree jalan DAN menutupnya saat tree paused. Keputusan
## boleh/tidak toggle ada di Main (main.gd) — script ini hanya meneruskan
## sinyal, termasuk mengabaikan konteks draft/game-over di sisi Main.

signal pause_toggle_requested
signal resume_requested
signal restart_requested
signal menu_requested

@onready var _title_label: Label = $Center/Panel/MenuVBox/TitleLabel
@onready var _menu_vbox: VBoxContainer = $Center/Panel/MenuVBox
@onready var _panel: PanelContainer = %Panel
@onready var _resume_button: Button = %ResumeButton
@onready var _restart_button: Button = %RestartButton
@onready var _menu_button: Button = %MenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_panel.add_theme_stylebox_override("panel", UiStyle.panel_style())
	_menu_vbox.add_theme_constant_override("separation", 16)
	_title_label.add_theme_font_size_override("font_size", 40)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
	UiStyle.add_label_shadow(_title_label)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	UiStyle.style_button(_resume_button, 22)
	UiStyle.style_button(_restart_button, 22)
	UiStyle.style_button(_menu_button, 22)


func show_pause() -> void:
	visible = true
	_resume_button.grab_focus()


func hide_pause() -> void:
	visible = false


func is_pause_open() -> bool:
	return visible


## Raw event (bukan InputMap): ikuti pola LevelUpUI._unhandled_input.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			pause_toggle_requested.emit()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var joy_event := event as InputEventJoypadButton
		if joy_event.pressed and joy_event.button_index == JOY_BUTTON_START:
			pause_toggle_requested.emit()
			get_viewport().set_input_as_handled()
