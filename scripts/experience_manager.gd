class_name ExperienceManager
extends Node
## Sistem EXP & level player: menerima EXP dari ExpGem, menaikkan level
## (kurva naik per level), lalu membuka Level-Up Draft (pause + 3 kartu).
##
## Terpasang sebagai anak Player. HUD (ProgressBar + label LV) dicari dari
## path eksportir yang diisi di main.tscn; LevelUpUI dicari di root scene
## utama (fallback: path eksportir / auto-apply bila UI tidak ada).

signal experience_changed(level: int, current_exp: int, required_exp: int)

const MAGNET_BASE_RADIUS := 120.0
const MAGNET_ID := "magnet"
const HEAL_ID := "heal"
const MAX_REROLLS_PER_DRAFT := 3 # jatah reroll kartu tiap draft level-up
const UPGRADE_PATHS: Array[String] = [
	"res://resources/upgrades/beam_damage_up.tres",
	"res://resources/upgrades/nova_cooldown_down.tres",
	"res://resources/upgrades/beam_charge_speed_up.tres",
	"res://resources/upgrades/magnet_radius_up.tres",
	"res://resources/upgrades/spark_damage_up.tres",
	"res://resources/upgrades/field_radius_up.tres",
	"res://resources/upgrades/nova_damage_up.tres",
	"res://resources/upgrades/heal_up.tres",
	"res://resources/upgrades/beam_parallel.tres",
	"res://resources/upgrades/beam_auto_aim.tres",
	"res://resources/upgrades/beam_color_cyan.tres",
	"res://resources/upgrades/beam_color_magenta.tres",
	"res://resources/upgrades/beam_color_ungu.tres",
	"res://resources/upgrades/beam_color_hijau.tres",
	"res://resources/upgrades/nova_echo.tres",
	"res://resources/upgrades/nova_radius.tres",
	"res://resources/upgrades/nova_knockback.tres",
	"res://resources/upgrades/spark_projectile_up.tres",
	"res://resources/upgrades/sky_smite_radius_up.tres",
	"res://resources/upgrades/sky_smite_cooldown_down.tres",
	"res://resources/upgrades/field_tick_up.tres",
	"res://resources/upgrades/field_slow_up.tres",
	"res://resources/upgrades/photon_damage_up.tres",
	"res://resources/upgrades/photon_distance_up.tres",
	"res://resources/upgrades/photon_return_up.tres",
	"res://resources/upgrades/drone_interval_up.tres",
	"res://resources/upgrades/drone_range_up.tres",
	"res://resources/upgrades/dash_radius_up.tres",
	"res://resources/upgrades/dash_knockback_up.tres",
	"res://resources/upgrades/spark_pierce_up.tres",
	"res://resources/upgrades/spark_homing_up.tres",
	"res://resources/upgrades/drone_twin_up.tres",
	"res://resources/upgrades/drone_sniper_up.tres",
	"res://resources/upgrades/photon_double_up.tres",
	"res://resources/upgrades/sky_twin_up.tres",
	"res://resources/upgrades/nova_gravitic.tres",
	"res://resources/upgrades/dash_trail_up.tres",
	"res://resources/upgrades/spark_napalm_up.tres",
	"res://resources/upgrades/photon_orbit_up.tres",
	"res://resources/upgrades/field_discharge_up.tres",
]
## Skill eksklusif draft: mulai terkunci, hanya bisa didapat (Lv1) lewat
## kartu unlock, lalu dinaikkan Lv2-5 lewat kartu level-up di draft.
const LOCKABLE_SKILL_IDS: Array[String] = [
	"spark_volley", "photon_boomerang", "chibi_drone", "static_field", "dash_shockwave", "sky_smite",
]
const UNLOCK_CARD_PATHS: Dictionary = {
	"spark_volley": "res://resources/upgrades/spark_volley_skill.tres",
	"photon_boomerang": "res://resources/upgrades/photon_boomerang_skill.tres",
	"chibi_drone": "res://resources/upgrades/chibi_drone_skill.tres",
	"static_field": "res://resources/upgrades/static_field_skill.tres",
	"dash_shockwave": "res://resources/upgrades/dash_shockwave_skill.tres",
	"sky_smite": "res://resources/upgrades/sky_smite_skill.tres",
}
const LEVEL_CARD_PATHS: Dictionary = {
	"spark_volley": "res://resources/upgrades/spark_volley_up.tres",
	"photon_boomerang": "res://resources/upgrades/photon_boomerang_up.tres",
	"chibi_drone": "res://resources/upgrades/chibi_drone_up.tres",
	"static_field": "res://resources/upgrades/static_field_up.tres",
	"dash_shockwave": "res://resources/upgrades/dash_shockwave_up.tres",
	"sky_smite": "res://resources/upgrades/sky_smite_up.tres",
}

@export var exp_bar_path: NodePath
@export var level_label_path: NodePath
@export var level_up_ui_path: NodePath

var current_level: int = 1
var current_exp: int = 0

## EXP yang dibutuhkan untuk naik dari level saat ini ke berikutnya.
## Kurva: 5, 9, 13, 17, ... (+4 per level).
var exp_to_next_level: int:
	get:
		return 5 + (current_level - 1) * 4

var _magnet_multiplier := 1.0
var _picked_counts: Dictionary = {} # upgrade.id -> jumlah terpilih musim ini
var _chosen_draft_groups: Dictionary = {} # draft_group -> true (eksklusif grup)
var _pending_levelups := 0
var _draft_open := false
var _rerolls_left := 0 # sisa reroll draft ini (di-reset tiap draft baru)
var _rng := RandomNumberGenerator.new()
var _exp_bar: ProgressBar
var _level_label: Label
var _skill_manager: SkillManager
var _level_up_ui: LevelUpUI
var _ui_connected := false


func _ready() -> void:
	_rng.randomize()
	if not exp_bar_path.is_empty():
		_exp_bar = get_node_or_null(exp_bar_path) as ProgressBar
	if not level_label_path.is_empty():
		_level_label = get_node_or_null(level_label_path) as Label
	# Fallback struktur proyek (Main/HUD/...): dipakai saat path eksportir belum diisi.
	var scene := get_tree().current_scene
	if scene != null:
		if _exp_bar == null:
			_exp_bar = scene.get_node_or_null("HUD/ExpProgressBar") as ProgressBar
		if _level_label == null:
			_level_label = scene.get_node_or_null("HUD/LevelLabel") as Label
	var player := get_parent()
	if player != null:
		_skill_manager = player.get_node_or_null("SkillManager") as SkillManager
	_ensure_level_up_ui()
	_update_hud()


## Radius magnet EXP efektif (naik lewat kartu upgrade magnet).
func get_magnet_radius() -> float:
	return MAGNET_BASE_RADIUS * _magnet_multiplier


func get_pending_levelups() -> int:
	return _pending_levelups


## Tambah EXP (dari ExpGem). Bila level naik, antrikan draft;
## beberapa level sekaligus membuka draft berurutan tanpa unpause.
func add_exp(amount: int) -> void:
	if amount <= 0:
		return
	current_exp += amount
	while current_exp >= exp_to_next_level:
		current_exp -= exp_to_next_level
		current_level += 1
		_pending_levelups += 1
	experience_changed.emit(current_level, current_exp, exp_to_next_level)
	_update_hud()
	if _pending_levelups > 0 and not _draft_open:
		_open_next_draft()


## Terapkan satu UpgradeData: skill (via SkillManager), magnet, atau heal.
## Terapkan kartu terpilih + catat stack/grup untuk pool draft berikutnya.
func apply_upgrade(upgrade: UpgradeData) -> bool:
	if upgrade == null:
		return false
	if not _apply_upgrade_effect(upgrade):
		return false
	_picked_counts[upgrade.id] = int(_picked_counts.get(upgrade.id, 0)) + 1
	if upgrade.draft_group != &"":
		_chosen_draft_groups[upgrade.draft_group] = true
	return true


func get_picked_count(upgrade_id: String) -> int:
	return int(_picked_counts.get(upgrade_id, 0))


func _apply_upgrade_effect(upgrade: UpgradeData) -> bool:
	if upgrade.skill_unlock:
		return _skill_manager != null and _skill_manager.unlock_skill(upgrade.target_skill_id)
	if upgrade.is_skill_level_up:
		return _skill_manager != null and _skill_manager.upgrade_skill(upgrade.target_skill_id)
	if upgrade.draft_group == &"beam_color":
		if _skill_manager == null:
			return false
		var color_ok := _skill_manager.apply_upgrade(upgrade)
		if color_ok and _skill_manager.beam_plasma != null:
			_skill_manager.beam_plasma.set_beam_color(upgrade.beam_color)
		return color_ok
	if upgrade.target_skill_id == MAGNET_ID:
		_magnet_multiplier *= upgrade.value
		return true
	if upgrade.id == HEAL_ID:
		var player := get_parent()
		if player != null and player.has_method("heal"):
			player.call("heal", int(round(upgrade.value)))
			return true
		return false
	if _skill_manager == null:
		return false
	return _skill_manager.apply_upgrade(upgrade)


func _open_next_draft() -> void:
	var choices := _build_draft_choices()
	if choices.is_empty():
		_pending_levelups = 0
		return
	var ui := _ensure_level_up_ui()
	if ui == null:
		# Fallback scene tanpa LevelUpUI: jangan pause/soft-lock, pakai pilihan pertama.
		push_warning("ExperienceManager: LevelUpUI tidak ditemukan, menerapkan upgrade pertama secara otomatis.")
		apply_upgrade(choices[0])
		_pending_levelups -= 1
		_update_hud()
		if _pending_levelups > 0:
			_open_next_draft()
		return
	_draft_open = true
	_rerolls_left = MAX_REROLLS_PER_DRAFT
	get_tree().paused = true
	ui.show_draft(choices, _rerolls_left)


func _on_upgrade_chosen(upgrade: UpgradeData) -> void:
	apply_upgrade(upgrade)
	_pending_levelups = maxi(_pending_levelups - 1, 0)
	_update_hud()
	if _pending_levelups > 0:
		var ui := _ensure_level_up_ui()
		if ui != null:
			_rerolls_left = MAX_REROLLS_PER_DRAFT
			ui.show_draft(_build_draft_choices(), _rerolls_left)
		else:
			_draft_open = false
			get_tree().paused = false
		return
	_draft_open = false
	var ui2 := _ensure_level_up_ui()
	if ui2 != null:
		ui2.hide_draft()
	get_tree().paused = false


## Reroll 3 kartu draft yang sedang terbuka (maks MAX_REROLLS_PER_DRAFT
## kali per draft; tombol di LevelUpUI menampilkan sisa jatahnya).
func _on_reroll_requested() -> void:
	if not _draft_open or _rerolls_left <= 0:
		return
	_rerolls_left -= 1
	var ui := _ensure_level_up_ui()
	if ui != null:
		ui.show_draft(_build_draft_choices(), _rerolls_left)


## Ambil 3 kartu acak berbeda dari pool resource upgrades.
## Heal dikeluarkan dari pool saat HP penuh agar tidak jadi pilihan sia-sia.
func _build_draft_choices() -> Array[UpgradeData]:
	var player := get_parent()
	var hp_full := false
	if player != null and player.has_method("is_hp_full"):
		hp_full = bool(player.call("is_hp_full"))
	var pool: Array[UpgradeData] = []
	for path in UPGRADE_PATHS:
		var upgrade := load(path) as UpgradeData
		if upgrade == null:
			continue
		if upgrade.id == HEAL_ID and hp_full:
			continue
		if upgrade.max_stacks > 0 and int(_picked_counts.get(upgrade.id, 0)) >= upgrade.max_stacks:
			continue
		# Peningkatan skill yang masih terkunci tidak muncul sebelum
		# skillnya didapat (kartu unlock-nya sendiri ditambahkan terpisah
		# di bawah dan tetap boleh muncul).
		if upgrade.target_skill_id in LOCKABLE_SKILL_IDS and _skill_manager != null:
			var locked_skill := _skill_manager.get_skill_by_id(upgrade.target_skill_id)
			if locked_skill == null or not locked_skill.unlocked:
				continue
		if upgrade.draft_group != &"" and bool(_chosen_draft_groups.get(upgrade.draft_group, false)):
			continue
		pool.append(upgrade)
	# Kartu eksklusif skill terkunci: unlock bila belum dimiliki,
	# kartu level-up bila sudah terbuka dan belum mentok Lv5.
	if _skill_manager != null:
		for skill_id in LOCKABLE_SKILL_IDS:
			var skill := _skill_manager.get_skill_by_id(skill_id)
			if skill == null or skill.data == null:
				continue
			var path := ""
			if not skill.unlocked:
				path = String(UNLOCK_CARD_PATHS.get(skill_id, ""))
			elif skill.level < maxi(skill.data.max_level, 1):
				path = String(LEVEL_CARD_PATHS.get(skill_id, ""))
			if path == "":
				continue
			var card := load(path) as UpgradeData
			if card != null:
				pool.append(card)
	var picks: Array[UpgradeData] = []
	var picked_groups: Dictionary = {}
	while picks.size() < 3 and not pool.is_empty():
		var idx := _rng.randi_range(0, pool.size() - 1)
		var candidate := pool[idx]
		pool.remove_at(idx)
		# Maksimal 1 kartu per draft_group dalam satu roll.
		if candidate.draft_group != &"" and bool(picked_groups.get(candidate.draft_group, false)):
			continue
		picks.append(candidate)
		if candidate.draft_group != &"":
			picked_groups[candidate.draft_group] = true
	return picks


func _ensure_level_up_ui() -> LevelUpUI:
	if is_instance_valid(_level_up_ui):
		return _level_up_ui
	if not level_up_ui_path.is_empty():
		_level_up_ui = get_node_or_null(level_up_ui_path) as LevelUpUI
	if _level_up_ui == null:
		var scene := get_tree().current_scene
		if scene != null:
			_level_up_ui = scene.get_node_or_null("LevelUpUI") as LevelUpUI
	if _level_up_ui != null and not _ui_connected:
		_level_up_ui.upgrade_chosen.connect(_on_upgrade_chosen)
		_level_up_ui.reroll_requested.connect(_on_reroll_requested)
		_ui_connected = true
	return _level_up_ui


func _update_hud() -> void:
	if _exp_bar != null:
		_exp_bar.max_value = exp_to_next_level
		_exp_bar.value = current_exp
	if _level_label != null:
		_level_label.text = "LV %d" % current_level
