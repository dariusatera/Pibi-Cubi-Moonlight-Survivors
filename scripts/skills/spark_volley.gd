class_name SparkVolleySkill
extends BaseSkill
## Spark Volley: kipas peluru energi AUTO_COOLDOWN (katalog arsenal #A1).
## Mulai TERKUNCI; hanya bisa didapat/dinaikkan lewat kartu Level-Up Draft.
## Setelah terbuka menembak sendiri tiap cooldown ke musuh terdekat
## dalam 600px (fallback: aim player). Scaling level: jumlah peluru
## 3 + 1/level, damage +1,5/level, cooldown x0,94/level — damage,
## cooldown, dan jumlah peluru semuanya lewat get_final_stat()
## (jadi kartu haste/bonus_projectiles ikut berlaku).
## Nilai data dasar di spark_volley.tres.

const SPEED := 720.0
const LIFE := 0.85 # ~610px jangkauan
const RANGE := 600.0 # jangkauan auto-target
const KNOCKBACK := 120.0
const SPREAD_PER_LEVEL := 6.0 # derajat tambahan lebar kipas per level
const COLOR := Color(1.0, 0.72, 0.3)
# SFX tembakan volley: Mixkit 1678 "Laser cannon shot" (Free License),
# dipotong 0,6 dtk pertama + fade-out; mid+high 88% (terdengar di speaker HP).
const SHOT_SFX: AudioStream = preload("res://assets/audio/sfx/spark_shot.mp3")

var _shot_player: AudioStreamPlayer


func _ready() -> void:
	unlocked = false # eksklusif draft: belum dimiliki di awal permainan
	_shot_player = AudioStreamPlayer.new()
	_shot_player.stream = SHOT_SFX
	_shot_player.volume_db = -10.0
	_shot_player.max_polyphony = 4 # volley susulan tidak memotong ekor tembakan sebelumnya
	add_child(_shot_player)


func _process(delta: float) -> void:
	_tick_cooldown(delta)
	if not unlocked or not is_auto_cooldown() or not is_ready():
		return
	activate({"aim_angle": _auto_aim_angle(RANGE)})


func activate(context: Dictionary = {}) -> bool:
	if not unlocked or not is_ready():
		return false
	_begin_cooldown()
	var aim_angle := float(context.get("aim_angle", PI / 2.0))
	var count := int(get_final_stat(&"projectile_count"))
	var damage := get_final_stat(&"base_damage")
	var spread_total := deg_to_rad(float(get_modified_stat(&"spread_degrees")))
	var pierce := int(get_final_stat(&"pierce_count"))
	var homing := float(get_final_stat(&"homing_turn"))
	var burn_dps := damage * 0.4 if get_final_stat(&"napalm") > 0.5 else 0.0
	var parent := _world_parent()
	var origin := global_position + Vector2.from_angle(aim_angle) * 26.0
	for i in count:
		var t := 0.0 if count == 1 else -0.5 + float(i) / float(count - 1)
		var dir := Vector2.from_angle(aim_angle + t * spread_total)
		var projectile := EnergyProjectile.new()
		projectile.setup(origin, dir, SPEED, damage, LIFE, COLOR, KNOCKBACK, 7.0, pierce, homing, burn_dps)
		parent.add_child(projectile)
	_shot_player.pitch_scale = randf_range(0.94, 1.08) # variasi kecil antar-volley
	_shot_player.play()
	activated.emit(self)
	return true


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"projectile_count":
			return 3 + (level - 1)
		&"spread_degrees":
			# Lv1 36deg (3 peluru @18deg), tumbuh 6deg/level sampai Lv5 60deg (7 peluru @10deg).
			return 36.0 + float(level - 1) * SPREAD_PER_LEVEL
		&"cooldown":
			return _scale_per_level(float(_base_stat(&"cooldown")), -0.06)
		&"base_damage", &"damage":
			return _add_per_level(float(_base_stat(&"base_damage")), 1.5)
		_:
			return _base_stat(stat_name)

