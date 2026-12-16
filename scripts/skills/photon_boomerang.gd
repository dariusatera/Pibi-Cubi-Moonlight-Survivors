class_name PhotonBoomerangSkill
extends BaseSkill
## Photon Boomerang: cakram cahaya piercing AUTO_COOLDOWN (katalog arsenal #A3).
## Mulai TERKUNCI; hanya bisa didapat/dinaikkan lewat kartu Level-Up Draft.
## Setelah terbuka melempar sendiri tiap cooldown ke musuh terdekat dalam
## jangkauan terbangnya (fallback: aim player), cakram pulang ke player.
## Scaling level: damage +2/level, jarak +30px/level,
## kecepatan pulang +40/level, cooldown x0,9375/level.

const OUT_SPEED := 620.0
const PAUSE_TIME := 0.18
const BASE_MAX_DISTANCE := 380.0
const BASE_RETURN_SPEED := 680.0

# SFX lemparan cakram: Mixkit 1514 "Laser game whip" (Free License),
# dibuang jeda sunyi 0,18 dtk di awal + fade-out; mid+high 100%.
const THROW_SFX: AudioStream = preload("res://assets/audio/sfx/boomerang_throw.mp3")

var _actives: Array[PhotonBoomerangProjectile] = [] # cakram yang sedang terbang (sumber cahaya layar)
var _throw_player: AudioStreamPlayer


func _ready() -> void:
	unlocked = false # eksklusif draft: belum dimiliki di awal permainan
	_throw_player = AudioStreamPlayer.new()
	_throw_player.stream = THROW_SFX
	_throw_player.volume_db = -11.0
	_throw_player.max_polyphony = 2
	add_child(_throw_player)


func _process(delta: float) -> void:
	_tick_cooldown(delta)
	if not unlocked or not is_auto_cooldown() or not is_ready():
		return
	var reach := float(get_final_stat(&"max_distance")) + 80.0
	activate({"aim_angle": _auto_aim_angle(reach)})


func activate(context: Dictionary = {}) -> bool:
	if not unlocked or not is_ready():
		return false
	_begin_cooldown()
	var aim_angle := float(context.get("aim_angle", PI / 2.0))
	var disc_count := clampi(int(get_final_stat(&"disc_count")), 1, 2)
	var damage := get_final_stat(&"base_damage")
	for i in disc_count:
		# Double Disc: dua cakram menyebar +-0.22 rad dari garis bidik.
		var offset := 0.0 if disc_count == 1 else (-0.22 if i == 0 else 0.22)
		var dir := Vector2.from_angle(aim_angle + offset)
		var projectile := PhotonBoomerangProjectile.new()
		projectile.setup(
			global_position + dir * 24.0,
			dir,
			damage,
			float(get_final_stat(&"max_distance")),
			OUT_SPEED,
			float(get_final_stat(&"return_speed")),
			PAUSE_TIME,
			_find_player(),
			get_final_stat(&"orbit_blade") > 0.5)
		_actives.append(projectile) # cahaya post-grade mengikuti cakram-cakram ini
		_world_parent().add_child(projectile)
	# Bunyi lemparan sekali per aktivasi (Double Disc = tetap satu whoosh).
	_throw_player.pitch_scale = randf_range(0.95, 1.10)
	_throw_player.play()
	activated.emit(self)
	return true


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"max_distance":
			return _add_per_level(BASE_MAX_DISTANCE, 30.0)
		&"return_speed":
			return _add_per_level(BASE_RETURN_SPEED, 40.0)
		&"cooldown":
			return _scale_per_level(float(_base_stat(&"cooldown")), -0.0625)
		&"disc_count":
			return 1
		&"base_damage", &"damage":
			return _add_per_level(float(_base_stat(&"base_damage")), 2.0)
		_:
			return _base_stat(stat_name)


## Sumber cahaya layar (fake GI post-grade di screen shader): posisi
## cakram aktif apa adanya. Amount 1 selama cakram hidup (pergi,
## pause, pulang), 0 bila tidak ada cakram — shader yang membuat
## pendarannya silau tanpa ikut tint malam.
func _first_active_disc() -> PhotonBoomerangProjectile:
	for disc in _actives:
		if is_instance_valid(disc):
			return disc
	return null


func get_light_pos_global() -> Vector2:
	var disc := _first_active_disc()
	if disc != null:
		return disc.global_position
	return Vector2.ZERO


func get_light_amount() -> float:
	return 1.0 if _first_active_disc() != null else 0.0


## Player adalah ancestor SkillManager; proyektil pulang ke titik dada player.
func _find_player() -> Node2D:
	var node: Node = get_parent()
	while node != null and not node.is_in_group("player"):
		node = node.get_parent()
	return node as Node2D
