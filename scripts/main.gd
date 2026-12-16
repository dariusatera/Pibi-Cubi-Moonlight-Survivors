extends Node2D
## Coordinator satu run di scenes/main.tscn: akumulator waktu bertahan,
## penghitung kill, dan satu-satunya pemilik transisi pause selain draft
## ExperienceManager. Timer berhenti otomatis saat paused karena node root
## ini pausable biasa (hanya overlay: PauseMenu/GameOverUI yang ALWAYS).
##
## Invariant: paling banyak satu overlay terbuka dalam satu waktu.
## - LevelUpUI terbuka  -> Esc/Start diabaikan, tree tetap paused oleh draft.
## - GameOverUI terbuka -> Esc/Start diabaikan, run sudah selesai.
## - PauseMenu terbuka  -> Esc/Start/Lanjut menutupnya dan meng-unpause.

const MAIN_MENU_PATH := "res://scenes/main_menu.tscn"

var _elapsed := 0.0
var _kill_count := 0
var _game_over := false
var _last_timer_second := -1

@onready var _timer_label: Label = $HUD/TimerLabel
@onready var _kill_label: Label = $HUD/KillLabel
@onready var _level_up_ui: LevelUpUI = $LevelUpUI
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _game_over_ui: GameOverUI = $GameOverUI
@onready var _player: Node = $World/Player
@onready var _wave_manager: WaveManager = $World/WaveManager


func _ready() -> void:
	_style_hud_label(_timer_label, Color(1.0, 0.95, 0.6))
	_style_hud_label(_kill_label, Color(1.0, 0.75, 0.7))
	if _player != null:
		_player.connect(&"died", _on_player_died)
	if _wave_manager != null:
		_wave_manager.enemy_killed.connect(_on_enemy_killed)
	if _pause_menu != null:
		_pause_menu.pause_toggle_requested.connect(toggle_pause)
		_pause_menu.resume_requested.connect(resume_game)
		_pause_menu.restart_requested.connect(restart_run)
		_pause_menu.menu_requested.connect(go_to_main_menu)
	if _game_over_ui != null:
		_game_over_ui.restart_requested.connect(restart_run)
		_game_over_ui.menu_requested.connect(go_to_main_menu)
	_update_timer_label(true)
	_update_kill_label()




func _process(delta: float) -> void:
	# Hanya dipanggil saat tree tidak paused: berhenti di Pause/Draft/GameOver.
	_elapsed += delta
	_update_timer_label(false)


## N: mode tanpa musuh (showcase/screenshot) — matikan spawn wave
## dan bersihkan musuh aktif; tekan lagi untuk menyalakan kembali.
## Juga bisa dari Inspector WaveManager (Spawning Enabled) atau
## argumen command-line --no-enemies.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_N and _wave_manager != null:
		_wave_manager.set_spawning_enabled(not _wave_manager.spawning_enabled)


## Format total waktu run sebagai MM:SS (menit boleh lebih dari 59).
func get_run_time_text() -> String:
	var total_seconds := int(_elapsed)
	return "%02d:%02d" % [total_seconds / 60, total_seconds % 60]


func get_kill_count() -> int:
	return _kill_count


func get_final_level() -> int:
	if _player == null:
		return 1
	var exp_manager := _player.get_node_or_null("ExperienceManager") as ExperienceManager
	if exp_manager != null:
		return exp_manager.current_level
	return 1


func is_game_over() -> bool:
	return _game_over


func toggle_pause() -> void:
	if _game_over:
		return
	if _level_up_ui != null and _level_up_ui.is_draft_open():
		return # draft sedang terbuka: Esc/Start tidak boleh meng-unpause
	if _pause_menu != null and _pause_menu.is_pause_open():
		resume_game()
	else:
		open_pause()


func open_pause() -> void:
	if _game_over or (_level_up_ui != null and _level_up_ui.is_draft_open()):
		return
	get_tree().paused = true
	if _pause_menu != null:
		_pause_menu.show_pause()


func resume_game() -> void:
	if _game_over:
		return
	if _level_up_ui != null and _level_up_ui.is_draft_open():
		return
	if _pause_menu != null:
		_pause_menu.hide_pause()
		get_tree().paused = false


## Restart selalu meng-unpause lebih dulu agar scene baru tidak ikut paused.
## Reload scene membersihkan semua state run karena semuanya node in-scene
## (proyek ini tidak punya autoload yang membawa state antar-scene).
func restart_run() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func go_to_main_menu() -> void:
	get_tree().paused = false
	var err := get_tree().change_scene_to_file(MAIN_MENU_PATH)
	if err != OK:
		push_warning("Main: gagal pindah ke Main Menu (error %d)" % err)


func _on_enemy_killed(_enemy: EnemyPawn) -> void:
	_kill_count += 1
	_update_kill_label()


func _on_player_died() -> void:
	if _game_over:
		return
	_game_over = true
	# Pengaman tabrakan frame yang sama: Game Over selalu menang atas draft.
	if _level_up_ui != null and _level_up_ui.is_draft_open():
		_level_up_ui.hide_draft()
	if _pause_menu != null and _pause_menu.is_pause_open():
		_pause_menu.hide_pause()
	get_tree().paused = true
	if _game_over_ui != null:
		_game_over_ui.show_game_over(get_run_time_text(), _kill_count, get_final_level())


func _update_timer_label(force: bool) -> void:
	if _timer_label == null:
		return
	var second := int(_elapsed)
	if force or second != _last_timer_second:
		_last_timer_second = second
		_timer_label.text = get_run_time_text()


func _update_kill_label() -> void:
	if _kill_label != null:
		_kill_label.text = "Kill: %d" % _kill_count


func _style_hud_label(label: Label, color: Color) -> void:
	if label == null:
		return
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", color)
