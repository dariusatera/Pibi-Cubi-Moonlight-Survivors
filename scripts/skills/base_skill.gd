class_name BaseSkill
extends Node2D
## Basis semua skill aktif player (arsenal: godot-roguelike-arsenal).
##
## Turunan wajib override _process()/_physics_process() sendiri dan
## memanggil _tick_cooldown(delta) di _process() agar cooldown berjalan;
## keuntungan: tidak ada tabrakan urutan _process antara base dan turunan.

signal activated(skill: BaseSkill)

## Data statis skill ini (diisi di scene, mis. beam_plasma.tres).
@export var data: SkillData

var level: int = 1
var cooldown_left: float = 0.0
## Skill terkunci tidak bisa terpicu/naik level. Default terbuka;
## Spark Volley & Photon Boomerang menguncinya di _ready dan hanya
## bisa dibuka lewat kartu Level-Up Draft.
var unlocked: bool = true

# Modifier dari kartu Level-Up (UpgradeData): diterapkan di get_final_stat().
var _stat_multipliers: Dictionary = {}
var _stat_additions: Dictionary = {}


## Aktifkan skill instan. Mengembalikan false bila sedang cooldown.
## Dipakai skill instan (nova); skill continuous (beam) override versi
## input-held-nya sendiri lewat set_input_held().
func activate(_context: Dictionary = {}) -> bool:
	if not is_ready():
		return false
	_begin_cooldown()
	activated.emit(self)
	return true


## Naik satu level, maksimal data.max_level. Mengembalikan false bila mentok.
func upgrade() -> bool:
	if data == null or level >= maxi(data.max_level, 1):
		return false
	level += 1
	return true


## Stat efektif skill: nilai dasar dari SkillData.
## Upgrade/modifier kelak menimpa fungsi ini di turunan.
func get_modified_stat(stat_name: StringName) -> Variant:
	return _base_stat(stat_name)


## Nilai dasar tanpa scaling level (dipakai override get_modified_stat turunan).
func _base_stat(stat_name: StringName) -> Variant:
	if data == null:
		return _fallback_stat(stat_name)
	match stat_name:
		&"cooldown":
			return data.cooldown
		&"base_damage", &"damage":
			return data.base_damage
		&"max_level":
			return data.max_level
		_:
			return _fallback_stat(stat_name)


## Helper scaling level untuk turunan: base + per_level * (level - 1).
func _add_per_level(base: float, per_level: float) -> float:
	return base + float(level - 1) * per_level


## Helper scaling level multiplikatif: base * (1 + factor_per_level * (level - 1)).
func _scale_per_level(base: float, factor_per_level: float) -> float:
	return base * (1.0 + float(level - 1) * factor_per_level)


## Terapkan satu kartu upgrade ke skill ini (dari SkillManager.apply_upgrade).
## operation: UpgradeData.Operation.MULTIPLY (value 1.2 = +20%) atau ADD.
## "damage" dan "base_damage" adalah stat yang sama.
func add_stat_modifier(stat_name: StringName, operation: int, value: float) -> void:
	var key := _canonical_stat(stat_name)
	if operation == UpgradeData.Operation.ADD:
		_stat_additions[key] = float(_stat_additions.get(key, 0.0)) + value
	else:
		_stat_multipliers[key] = float(_stat_multipliers.get(key, 1.0)) * value


## Stat final setelah modifier Level-Up: (base + tambahan) x pengali.
## Baca stat dari kode skill lewat sini (bukan get_modified_stat langsung)
## untuk stat yang bisa berubah lewat draft: damage, cooldown, charge_speed,
## radius, dsb.
func get_final_stat(stat_name: StringName) -> float:
	var key := _canonical_stat(stat_name)
	var base := float(get_modified_stat(key))
	var added := float(_stat_additions.get(key, 0.0))
	var multiplier := float(_stat_multipliers.get(key, 1.0))
	return (base + added) * multiplier


func _canonical_stat(stat_name: StringName) -> StringName:
	return &"base_damage" if stat_name == &"damage" else stat_name


func is_ready() -> bool:
	return cooldown_left <= 0.0


## True selama skill continuous sedang berjalan (beam: charging/firing).
func is_active() -> bool:
	return false


## Buka skill yang terkunci (dari kartu draft). False bila sudah terbuka.
func unlock_skill() -> bool:
	if unlocked:
		return false
	unlocked = true
	return true


func is_unlocked() -> bool:
	return unlocked


func is_auto_cooldown() -> bool:
	return data != null and data.trigger_mode == SkillData.TriggerMode.AUTO_COOLDOWN


## Musuh terdekat dalam jangkauan dari posisi skill ini (= posisi player),
## atau null bila tidak ada.
func _find_nearest_enemy(max_range: float) -> Node2D:
	var best: Node2D = null
	var best_dist_sq := max_range * max_range
	for e in EnemyPawn.get_enemies_cached(get_tree()):
		if e == null:
			continue
		var d_sq := global_position.distance_squared_to(e.global_position + Vector2(0.0, -14.0))
		if d_sq < best_dist_sq:
			best = e
			best_dist_sq = d_sq
	return best


## Sudut bidikan otomatis: ke musuh terdekat, fallback aim terakhir player
## (disimpan SkillManager tiap physics frame), terakhir arah bawah.
func _auto_aim_angle(max_range: float) -> float:
	var target := _find_nearest_enemy(max_range)
	if target != null:
		return (target.global_position + Vector2(0.0, -14.0) - global_position).angle()
	var manager := get_parent() as SkillManager
	if manager != null:
		return manager.aim_angle
	return PI / 2.0


func _tick_cooldown(delta: float) -> void:
	if cooldown_left > 0.0:
		cooldown_left = maxf(cooldown_left - delta, 0.0)


func _begin_cooldown() -> void:
	cooldown_left = get_final_stat(&"cooldown")


## Nilai cadangan bila SkillData belum terpasang di scene.
## Turunan override untuk mempertahankan angka lama sebagai fallback.
func _fallback_stat(_stat_name: StringName) -> Variant:
	return 0.0


## Node world untuk projectile/efek yang harus hidup mandiri dari player
## (current_scene, fallback root saat tidak ada current_scene).
func _world_parent() -> Node:
	var scene := get_tree().current_scene
	return scene if scene != null else get_tree().root


## Putar audio one-shot dari awal (dipakai voice & sfx per skill).
func _play_voice(player: AudioStreamPlayer) -> void:
	if player == null:
		return
	if player.playing:
		player.stop()
	player.play()
