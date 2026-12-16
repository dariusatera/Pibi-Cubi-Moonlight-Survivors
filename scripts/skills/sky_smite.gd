class_name SkySmiteSkill
extends BaseSkill
## Sky Smite: meteor AoE AUTO_COOLDOWN (adaptasi Meteor Drop katalog arsenal).
## Mulai TERKUNCI; hanya bisa didapat/dinaikkan lewat kartu Level-Up Draft.
## Setelah terbuka: tiap cooldown menjatuhkan meteor ke musuh terdekat
## dalam 720px (telegraph 0,45 dtk + meteor jatuh 0,4 dtk lalu ledakan),
## fallback titik 300px ke arah aim player bila tidak ada musuh.
## Scaling level: damage +4/level, radius +20px/level, cooldown x0,95/level.

const RANGE := 720.0
const FALLBACK_DAMAGE := 14.0
const FALLBACK_COOLDOWN := 3.2
const FALLBACK_RADIUS := 140.0
const TELEGRAPH_TIME := 0.45 # fase jatuh 0.4 dtk ditambah di SkySmiteStrike
const KNOCKBACK := 260.0

var _active_strike: SkySmiteStrike # strike terakhir (sumber cahaya layar)


func _ready() -> void:
	unlocked = false # eksklusif draft: belum dimiliki di awal permainan


func _process(delta: float) -> void:
	_tick_cooldown(delta)
	if not unlocked or not is_auto_cooldown() or not is_ready():
		return
	activate({})


func activate(context: Dictionary = {}) -> bool:
	if not unlocked or not is_ready():
		return false
	_begin_cooldown()
	var target_enemy := _find_nearest_enemy(RANGE)
	var target_pos: Vector2
	if target_enemy != null:
		target_pos = target_enemy.global_position + Vector2(0.0, -14.0)
	else:
		var aim := float(context.get("aim_angle", _auto_aim_angle(RANGE)))
		target_pos = global_position + Vector2.from_angle(aim) * 300.0
	var damage := get_final_stat(&"base_damage")
	var radius := float(get_final_stat(&"radius"))
	_spawn_strike(target_pos, damage, radius)
	# Twin Meteor: meteor kedua menyusul 0.25 dtk di titik yang sama
	# dengan 70% damage (pola echo Nova; ikut pause lewat SceneTreeTimer).
	if int(get_final_stat(&"meteor_count")) > 1:
		_spawn_twin_delayed(target_pos, damage * 0.7, radius)
	activated.emit(self)
	return true


func _spawn_strike(at: Vector2, damage: float, radius: float) -> void:
	var strike := SkySmiteStrike.new()
	strike.setup(at, damage, radius, TELEGRAPH_TIME, KNOCKBACK)
	_active_strike = strike
	_world_parent().add_child(strike)


func _spawn_twin_delayed(at: Vector2, damage: float, radius: float) -> void:
	await get_tree().create_timer(0.25, false).timeout
	if is_instance_valid(self):
		_spawn_strike(at, damage, radius)


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"radius":
			return _add_per_level(FALLBACK_RADIUS, 20.0)
		&"cooldown":
			return _scale_per_level(float(_base_stat(&"cooldown")), -0.05)
		&"base_damage", &"damage":
			return _add_per_level(float(_base_stat(&"base_damage")), 4.0)
		&"meteor_count":
			return 1
		_:
			return _base_stat(stat_name)


## Sumber cahaya layar post-grade dari strike aktif (kepala meteor /
## titik impact), diteruskan SkillManager ke shader layar — mekanisme
## sama seperti cahaya beam. 0 bila tidak ada strike hidup.
func get_meteor_light_pos_global() -> Vector2:
	if is_instance_valid(_active_strike):
		return _active_strike.get_light_pos_global()
	return global_position


func get_meteor_light_amount() -> float:
	if is_instance_valid(_active_strike):
		return _active_strike.get_light_amount()
	return 0.0


func _fallback_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"base_damage", &"damage":
			return FALLBACK_DAMAGE
		&"cooldown":
			return FALLBACK_COOLDOWN
		&"radius":
			return FALLBACK_RADIUS
		_:
			return 0.0
