class_name GameOverUI
extends CanvasLayer
## Layar Game Over: ringkasan run (waktu bertahan, total kill, level akhir)
## + tombol Main Lagi / Kembali ke Menu.
##
## ALWAYS agar tombol tetap bisa diklik/dinavigasi saat tree paused,
## mengikuti pola LevelUpUI.

signal restart_requested
signal menu_requested

@onready var _title_label: Label = $Center/Panel/MenuVBox/TitleLabel
@onready var _menu_vbox: VBoxContainer = $Center/Panel/MenuVBox
@onready var _panel: PanelContainer = %Panel
@onready var _time_label: Label = %TimeLabel
@onready var _kill_label: Label = %KillLabel
@onready var _level_label: Label = %LevelLabel
@onready var _restart_button: Button = %RestartButton
@onready var _menu_button: Button = %MenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_panel.add_theme_stylebox_override("panel", UiStyle.panel_style())
	_menu_vbox.add_theme_constant_override("separation", 14)
	_title_label.add_theme_font_size_override("font_size", 44)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	UiStyle.add_label_shadow(_title_label)
	for stats_label in [_time_label, _kill_label, _level_label]:
		stats_label.add_theme_font_size_override("font_size", 24)
		UiStyle.add_label_shadow(stats_label)
	_time_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
	_kill_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_level_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.8))
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	UiStyle.style_button(_restart_button, 22)
	UiStyle.style_button(_menu_button, 22)


## Tampilkan ringkasan run; dipanggil Main saat player mati.
func show_game_over(time_text: String, kill_count: int, level: int) -> void:
	_time_label.text = "Waktu Bertahan: %s" % time_text
	_kill_label.text = "Total Kill: %d" % kill_count
	_level_label.text = "Level Akhir: %d" % level
	visible = true
	_restart_button.grab_focus()


func hide_game_over() -> void:
	visible = false


func is_game_over_open() -> bool:
	return visible
