class_name EnemyShooter
extends EnemyPawn
## EnemyShooter: alien melayang yang menjaga jarak ~320px dari player
## (mendekat bila >340, mundur bila <280, strafe pelan di antaranya)
## dan menembakkan EnemyProjectile lambat ke arah player tiap 2,5 dtk.

const KEEP_MIN := 280.0
const KEEP_MAX := 340.0
const SHOOT_INTERVAL := 2.5
const SHOOT_RANGE := 560.0
const PROJECTILE_SPEED := 240.0
const PROJECTILE_DAMAGE := 10
const CENTER_OFFSET := Vector2(0.0, -22.0)

var _shoot_left := 1.2
var _strafe_sign := 1.0
var _strafe_left := 3.0
var _time := 0.0
var _shadow_points := PackedVector2Array() # cache bayangan tanah, diisi malas di _draw pertama


func setup(_variant: int, pos: Vector2) -> void:
	position = pos
	_kind = "shooter"
	_hp = 4.0
	_speed = 62.0
	_touch_damage = 6
	_exp_value = 2
	_variant_scale = 0.95
	_body_color = Color(0.62, 0.5, 0.85)
	_dark_color = Color(0.42, 0.32, 0.68)
	_light_color = Color(0.82, 0.72, 1.0)
	_shoot_left = 1.2


func _tick_behavior(delta: float) -> void:
	_time += delta
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_sign = -_strafe_sign
		_strafe_left = randf_range(2.0, 4.0)
	if _player == null:
		return
	_shoot_left -= delta
	if _shoot_left > 0.0:
		return
	var to_player := (_player.global_position + Vector2(0.0, -20.0)) - _center()
	if to_player.length() > SHOOT_RANGE:
		_shoot_left = 0.0 # coba lagi frame berikut sampai masuk jangkauan
		return
	_shoot_left = SHOOT_INTERVAL
	_fire(to_player.normalized())


func _compute_wish_velocity() -> Vector2:
	if _player == null:
		return Vector2.ZERO
	var to_player := _player.global_position - global_position
	var dist := to_player.length()
	if dist <= 0.01:
		return Vector2.ZERO
	var dir := to_player.normalized()
	_look_dir = dir
	var speed_factor := _slow_factor if _slow_time_left > 0.0 else 1.0
	if dist > KEEP_MAX:
		return dir * _speed * speed_factor
	if dist < KEEP_MIN:
		return -dir * _speed * 0.85 * speed_factor
	# Di dalam pita jarak: strafe mengorbit pelan.
	return Vector2(-dir.y, dir.x) * _strafe_sign * 36.0 * speed_factor


func _center() -> Vector2:
	return global_position + CENTER_OFFSET


func _fire(dir: Vector2) -> void:
	var tip := _center() + dir * 26.0
	var projectile := EnemyProjectile.new()
	projectile.setup(tip, dir, PROJECTILE_SPEED, PROJECTILE_DAMAGE, 2.5,
		Color(1.0, 0.45, 0.85), 9.0)
	var parent := get_parent()
	if parent != null:
		parent.add_child(projectile)


func _draw() -> void:
	_apply_draw_scale()
	var fill := _body_fill_color()
	var hover := sin(_time * 3.0) * 3.0
	var center := CENTER_OFFSET + Vector2(0.0, hover)

	# Bayangan di tanah (titik elips di-cache: pola lama menghitungnya
	# ulang dengan trig di setiap _draw).
	if _shadow_points.is_empty():
		_shadow_points = _ellipse_points(Vector2(0, 3), Vector2(14, 4))
	draw_colored_polygon(_shadow_points, Color(0.1, 0.08, 0.2, 0.25))

	# Badan alien berlian melayang
	var body := PackedVector2Array([
		center + Vector2(0, -16), center + Vector2(13, 0),
		center + Vector2(0, 16), center + Vector2(-13, 0),
	])
	draw_colored_polygon(body, fill)
	var outline_points := body
	outline_points.append(body[0])
	draw_polyline(outline_points, OUTLINE, 2.5)

	# Laras ke arah player + moncong
	var muzzle := center + _look_dir * 24.0
	draw_line(center + _look_dir * 6.0, muzzle, _dark_color, 7.0)
	draw_circle(muzzle, 5.0, Color(1.0, 0.45, 0.85))
	draw_arc(muzzle, 6.5, 0.0, TAU, 16, OUTLINE, 2.0)

	# Inti bercahaya
	draw_circle(center + _look_dir * 3.0, 5.0, _light_color)
	# Mata tunggal
	var eye := center + Vector2(0.0, -7.0) + _look_dir * 2.0
	draw_circle(eye, 3.5, Color.WHITE)
	draw_circle(eye + _look_dir * 1.5, 1.8, Color(0.16, 0.1, 0.2))

	# Antena dengan ujung berdenyut
	draw_line(center + Vector2(0, -16), center + Vector2(0, -23), OUTLINE, 2.0)
	var tip_alpha := 0.6 + 0.4 * sin(_time * 6.0)
	draw_circle(center + Vector2(0, -24), 2.5, Color(1.0, 0.85, 0.4, tip_alpha))

	# Percikan orbit kecil
	var orb_pos := center + Vector2.from_angle(_time * 2.5) * 19.0
	draw_circle(orb_pos, 2.0, Color(0.85, 0.9, 1.0, 0.8))
