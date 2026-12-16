class_name EnemyCharger
extends EnemyPawn
## EnemyCharger: mengejar normal, lalu saat dalam 250px berhenti 0,7 dtk
## berkedip merah dengan garis arah serang terkunci, kemudian menerjang
## cepat (460px/s) ke posisi terakhir player. Memaksa Dash/Nova/sidestep.
## Setelah menerjang ada RECOVER lalu cooldown sebelum windup berikutnya.

enum State { CHASE, WINDUP, CHARGING, RECOVER }

const TRIGGER_RANGE := 250.0
const WINDUP_TIME := 0.7
const CHARGE_SPEED := 460.0
const CHARGE_TIME := 0.55
const RECOVER_TIME := 0.8
const ATTACK_COOLDOWN := 1.4

var _state: State = State.CHASE
var _state_left := 0.0
var _attack_cooldown := 0.0
var _charge_dir := Vector2.RIGHT
var _time := 0.0
var _belly_points := PackedVector2Array() # cache perut, diisi setup()


func setup(_variant: int, pos: Vector2) -> void:
	position = pos
	_kind = "charger"
	_hp = 6.0
	_speed = 80.0
	_touch_damage = 12
	_exp_value = 2
	_variant_scale = 1.15
	_body_color = Color(0.85, 0.35, 0.3)
	_dark_color = Color(0.62, 0.22, 0.2)
	_light_color = Color(1.0, 0.62, 0.5)
	_state = State.CHASE
	_state_left = 0.0
	_attack_cooldown = 0.0
	# Cache badan 17x14 sendiri (base _ready tidak menimpanya karena sudah terisi).
	_body_local_points = _blob_points(Vector2.ZERO, Vector2(17, 14), float(_kind.hash() % 10))
	_body_outline_local = _body_local_points.duplicate()
	_body_outline_local.append(_body_local_points[0])
	# Cache perut: pola lama menghitung _ellipse_points (20 titik + trig)
	# di setiap _draw.
	_belly_points = _ellipse_points(Vector2(0, 7), Vector2(9, 6))


func _tick_behavior(delta: float) -> void:
	_time += delta
	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta
	match _state:
		State.CHASE:
			if _attack_cooldown <= 0.0 and _player != null:
				var to_player := _player.global_position - global_position
				if to_player.length() <= TRIGGER_RANGE and to_player.length() > 0.01:
					# Arah terkunci sejak windup mulai = yang ditunjukkan garis telegraph.
					_charge_dir = to_player.normalized()
					_look_dir = _charge_dir
					_state = State.WINDUP
					_state_left = WINDUP_TIME
		State.WINDUP:
			_state_left -= delta
			if _state_left <= 0.0:
				_state = State.CHARGING
				_state_left = CHARGE_TIME
		State.CHARGING:
			_state_left -= delta
			if _state_left <= 0.0:
				_state = State.RECOVER
				_state_left = RECOVER_TIME
				_attack_cooldown = ATTACK_COOLDOWN
		State.RECOVER:
			_state_left -= delta
			if _state_left <= 0.0:
				_state = State.CHASE


func _get_move_accel() -> float:
	# Terjang harus mencapai 460px/s hampir instan; berhenti windup juga tegas.
	match _state:
		State.CHARGING:
			return 2600.0
		State.WINDUP, State.RECOVER:
			return 1200.0
		_:
			return 320.0


func _compute_wish_velocity() -> Vector2:
	match _state:
		State.WINDUP, State.RECOVER:
			if _state == State.WINDUP:
				_look_dir = _charge_dir
			return Vector2.ZERO
		State.CHARGING:
			_look_dir = _charge_dir
			return _charge_dir * CHARGE_SPEED
		_:
			# Chase seperti base (termasuk slow).
			var target := Vector2.ZERO
			if _player != null:
				var to_player := _player.global_position - global_position
				if to_player.length() > 0.01:
					var speed_factor := _slow_factor if _slow_time_left > 0.0 else 1.0
					target = to_player.normalized() * _speed * speed_factor
					_look_dir = to_player.normalized()
			return target


func _draw() -> void:
	var draw_scale := _draw_scale_value()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)
	var fill := _body_fill_color()
	if _state == State.WINDUP:
		# Kedip merah makin cepat/terang selama windup.
		var blink := 0.5 + 0.5 * sin(_time * 28.0)
		fill = fill.lerp(Color(1.0, 0.15, 0.1), 0.35 + 0.45 * blink)
	var cy := -15.0 + _bob_offset
	var center := Vector2(0.0, cy)

	draw_colored_polygon(_foot_left_points, _dark_color)
	draw_colored_polygon(_foot_right_points, _dark_color)

	# Badan+outline lewat transform offset (identik _offset_points lama,
	# tanpa alokasi array titik per _draw).
	draw_set_transform(center * draw_scale, 0.0, Vector2.ONE * draw_scale)
	draw_colored_polygon(_body_local_points, fill)
	draw_polyline(_body_outline_local, OUTLINE, 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)

	# Tanduk samping
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, cy - 9), Vector2(-18, cy - 20), Vector2(-5, cy - 13)]), _dark_color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(11, cy - 9), Vector2(18, cy - 20), Vector2(5, cy - 13)]), _dark_color)

	# Perut dari cache setup() (pusat lokal (0,7) + offset transform cy).
	draw_set_transform(center * draw_scale, 0.0, Vector2.ONE * draw_scale)
	draw_colored_polygon(_belly_points, Color(1, 1, 1, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)

	# Mata marah mengikuti arah lihat/charge
	var eye_offset := _look_dir * 1.6
	for ex in [-6.0, 6.0]:
		var eye_pos := Vector2(ex, cy - 2) + eye_offset
		draw_circle(eye_pos, 3.4, Color.WHITE)
		draw_circle(eye_pos, 1.8, Color(0.16, 0.1, 0.12))
	# Alis miring
	draw_line(Vector2(-9, cy - 9) + eye_offset, Vector2(-2, cy - 6) + eye_offset, OUTLINE, 2.0)
	draw_line(Vector2(9, cy - 9) + eye_offset, Vector2(2, cy - 6) + eye_offset, OUTLINE, 2.0)
	# Mulut mengatup
	draw_line(Vector2(-5, cy + 6), Vector2(5, cy + 6), OUTLINE, 2.0)

	if _state == State.WINDUP:
		# Garis telegraph arah serang (putus-putus, berdenyut)
		var pulse := 0.6 + 0.4 * sin(_time * 20.0)
		var line_color := Color(1.0, 0.3, 0.25, pulse)
		for s in 3:
			var t0 := 0.35 + float(s) * 0.3
			draw_line(center + _charge_dir * (t0 * 110.0),
				center + _charge_dir * ((t0 + 0.18) * 110.0), line_color, 4.0)
		draw_arc(center + _charge_dir * 120.0, 8.0, 0.0, TAU, 16, line_color, 3.0)
	elif _state == State.CHARGING:
		# Jejak kecepatan di belakang badan
		var back := center - _charge_dir * 24.0
		for s in [-1.0, 0.0, 1.0]:
			var perp: Vector2 = Vector2(-_charge_dir.y, _charge_dir.x) * float(s) * 8.0
			draw_line(back + perp, back + perp - _charge_dir * 34.0,
				Color(1.0, 0.7, 0.6, 0.5), 3.0)
