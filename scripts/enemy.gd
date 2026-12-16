class_name EnemyPawn
extends CharacterBody2D
## Musuh sederhana bergaya chibi (blob pastel + outline) yang mengejar
## player. Tiga varian: slime (standar), brute (besar lambat HP tinggi),
## imp (kecil cepat HP rendah).
##
## Visual digambar prosedural di _draw(): badan blob, mata mengikuti
## arah gerak, aksesori khas varian (tunas slime / duri brute / tanduk imp),
## animasi bobbing jalan, flash putih saat kena hit, mengecil saat mati.
## Damage masuk lewat take_damage() dari BeamPlasmaSkill dan NovaBurstSkill
## (di bawah Player/SkillManager).

signal died(enemy)

const OUTLINE := Color(0.23, 0.14, 0.09, 0.9)

## Cache daftar musuh + grid spasial per physics frame, dipakai bersama
## semua EnemyPawn dan query skill: tanpa ini tiap musuh memanggil
## get_nodes_in_group("enemies") tiap frame (alokasi O(n^2) array saat
## musuh banyak), dan separation antar-musuh menjadi O(n^2) jarak/frame
## (diukur 38 ms physics/frame pada 150 musuh sebelum grid).
## Sel grid 32px >= radius separation 30px, jadi tetangga 3x3 sel cukup.
const GRID_CELL := 32.0
## Redraw animasi digilir antar-musuh: tiap musuh digambar ulang tiap
## REDRAW_STRIDE frame physics (30 fps pada stride 2) — _draw per musuh
## berisi ~11 perintah canvas, 150 musuh x 60fps saja sudah 1700 draw
## call/frame terukur (vs 46 tanpa musuh).
const REDRAW_STRIDE := 2
static var _enemy_cache: Array[Node2D] = []
static var _enemy_grid: Dictionary = {} # Vector2i sel -> Array[Node2D] origin musuh di sel itu
static var _enemy_cache_frame: int = -1

var _kind := "slime"
var _hp := 3.0
var _speed := 70.0
var _touch_damage := 8
var _exp_value := 1 # EXP dijatuhkan sebagai ExpGem saat mati (brute lebih besar)
var _variant_scale := 1.0
var _body_color := Color(0.45, 0.75, 0.42)
var _dark_color := Color(0.30, 0.58, 0.30)
var _light_color := Color(0.62, 0.86, 0.55)

var _player: Node2D
var _knockback := Vector2.ZERO
var _slow_factor := 1.0 # 1.0 = normal; dipakai Static Field via apply_slow()
var _slow_time_left := 0.0
var _burn_dps := 0.0 # burn Napalm Sparks: damage per detik yang diterapkan
var _burn_time_left := 0.0
var _burn_accum := 0.0
var _burn_tick_timer := 0.0
var _bob_time := 0.0
var _bob_offset := 0.0
var _flash_t := 0.0
var _spawn_t := 0.0
var _touch_cooldown := 0.0
var _redraw_phase := 0 # fase giliran redraw (lihat REDRAW_STRIDE)
var _dead := false
var _death_t := 0.0
var _look_dir := Vector2.DOWN

# Titik-titik gambar yang dihitung sekali di _ready (tanpa trig per frame).
var _foot_left_points := PackedVector2Array()
var _foot_right_points := PackedVector2Array()
var _body_local_points := PackedVector2Array()
var _body_outline_local := PackedVector2Array()
var _belly_local_points := PackedVector2Array() # pusat (0, 6) relatif pusat badan
var _sprout_local_points := PackedVector2Array() # pusat di origin, radii (6, 3)

@onready var _spawn_puff: CPUParticles2D = $SpawnPuff
@onready var _burst: CPUParticles2D = $BurstPuff
@onready var _death_sfx: AudioStreamPlayer = $DeathSfx


## Dipanggil spawner SEBELUM enemy masuk tree, untuk menentukan varian.
func setup(variant: int, pos: Vector2) -> void:
	position = pos
	match variant:
		1: # brute: besar, lambat, HP tinggi
			_kind = "brute"
			_hp = 7.0
			_speed = 46.0
			_touch_damage = 14
			_exp_value = 3
			_variant_scale = 1.35
			_body_color = Color(0.62, 0.52, 0.78)
			_dark_color = Color(0.46, 0.37, 0.62)
			_light_color = Color(0.76, 0.68, 0.90)
		2: # imp: kecil, cepat, HP rendah
			_kind = "imp"
			_hp = 2.0
			_speed = 118.0
			_touch_damage = 6
			_exp_value = 1
			_variant_scale = 0.82
			_body_color = Color(0.96, 0.62, 0.50)
			_dark_color = Color(0.80, 0.44, 0.36)
			_light_color = Color(1.00, 0.78, 0.62)
		_: # slime standar
			_kind = "slime"
			_hp = 3.0
			_speed = 72.0
			_touch_damage = 8
			_variant_scale = 1.0


func _ready() -> void:
	add_to_group("enemies")
	scale = Vector2.ONE * _variant_scale
	_player = get_tree().get_first_node_in_group("player") as Node2D
	_bob_time = randf() * TAU
	_redraw_phase = int(get_instance_id() % REDRAW_STRIDE)
	_spawn_puff.color = _light_color
	_burst.color = _light_color
	_spawn_puff.restart()
	# Cache titik gambar (dihitung sekali; _draw tinggal offset).
	_foot_left_points = _ellipse_points(Vector2(-7, -1), Vector2(4.5, 2.5))
	_foot_right_points = _ellipse_points(Vector2(7, -1), Vector2(4.5, 2.5))
	if _body_local_points.is_empty():
		_body_local_points = _blob_points(Vector2.ZERO, Vector2(15, 13), float(_kind.hash() % 10))
		_body_outline_local = _body_local_points.duplicate()
		_body_outline_local.append(_body_local_points[0])
	_belly_local_points = _ellipse_points(Vector2(0, 6), Vector2(8, 6))
	_sprout_local_points = _ellipse_points(Vector2.ZERO, Vector2(6, 3))


func take_damage(amount: float, from_pos: Vector2, knockback: float = 0.0) -> void:
	if _dead:
		return
	_hp -= amount
	_flash_t = 0.12
	var dir := global_position - from_pos
	if dir.length() > 0.01 and knockback > 0.0:
		_knockback += dir.normalized() * knockback
	if _hp <= 0.0:
		_die()


## Terapkan slow (factor 0..1, mis. 0.75 = kecepatan x0,75).
## Slow terkuat yang aktif menang; durasi di-refresh ke yang terlama.
func apply_slow(factor: float, duration: float) -> void:
	if _dead:
		return
	_slow_factor = minf(_slow_factor, clampf(factor, 0.1, 1.0))
	_slow_time_left = maxf(_slow_time_left, duration)


## Terapkan burn (Napalm Sparks): DPS terkuat menang, durasi terpanjang
## menang — pola yang sama seperti slow.
func apply_burn(dps: float, duration: float) -> void:
	if _dead:
		return
	_burn_dps = maxf(_burn_dps, dps)
	_burn_time_left = maxf(_burn_time_left, duration)


func is_slowed() -> bool:
	return _slow_time_left > 0.0


## EXP yang dijatuhkan musuh ini (dipakai ExpGem).
func get_exp_value() -> int:
	return _exp_value


func _die() -> void:
	_dead = true
	_death_t = 0.3
	_burst.restart()
	_spawn_exp_gem()
	_death_sfx.play()
	died.emit(self)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)


## Jatuhkan ExpGem di posisi musuh (sebelum queue_free di _physics_process).
func _spawn_exp_gem() -> void:
	var player_node: Node2D = _player
	if player_node == null and is_inside_tree():
		player_node = get_tree().get_first_node_in_group("player") as Node2D
	if player_node == null:
		return
	var exp_manager := player_node.get_node_or_null("ExperienceManager") as ExperienceManager
	var magnet_radius := 120.0
	if exp_manager != null:
		magnet_radius = exp_manager.get_magnet_radius()
	var gem := ExpGem.new()
	gem.setup(global_position + Vector2(0.0, -14.0), _exp_value, magnet_radius, player_node, exp_manager)
	var parent := get_parent()
	if parent != null:
		parent.add_child(gem)


## Hook perilaku turunan (EnemyCharger/EnemyShooter): dipanggil tiap physics
## frame saat musuh hidup, sebelum kecepatan gerak dihitung. Default: tidak ada.
func _tick_behavior(_delta: float) -> void:
	pass


## Akselerasi menuju kecepatan gerak (px/detik^2). Turunan bisa menaikkan
## untuk burst (mis. Charger saat menerjang/berhenti mendadak).
func _get_move_accel() -> float:
	return 320.0


## Kecepatan gerak dasar musuh. Default: mengejar player (dihormati slow).
## Turunan override untuk perilaku khusus (windup/charge, jaga jarak).
func _compute_wish_velocity() -> Vector2:
	var target := Vector2.ZERO
	if _player != null:
		var to_player := _player.global_position - global_position
		if to_player.length() > 0.01:
			var speed_factor := _slow_factor if _slow_time_left > 0.0 else 1.0
			target = to_player.normalized() * _speed * speed_factor
			_look_dir = to_player.normalized()
	return target


## Indeks sel grid untuk posisi origin dunia.
static func _grid_key(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / GRID_CELL), floori(pos.y / GRID_CELL))


## Bangun ulang cache daftar + grid maksimal sekali per physics frame.
## Pemanggil pertama pada frame itu yang membangun; sisanya memakai ulang
## (posisi dari awal frame — cukup untuk separation/query radius).
static func _ensure_enemy_cache(tree: SceneTree) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _enemy_cache_frame:
		return
	_enemy_cache_frame = frame
	_enemy_cache.clear()
	_enemy_grid.clear()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("enemies"):
		var n := node as Node2D
		if n == null:
			continue
		_enemy_cache.append(n)
		var key := _grid_key(n.global_position)
		if _enemy_grid.has(key):
			(_enemy_grid[key] as Array).append(n)
		else:
			_enemy_grid[key] = [n]


## Daftar semua musuh frame ini (dibagi semua turunan EnemyPawn dan skill).
static func get_enemies_cached(tree: SceneTree) -> Array[Node2D]:
	_ensure_enemy_cache(tree)
	return _enemy_cache


## Kandidat musuh yang originnya dalam radius dari center (sel-sel grid
## yang bersinggungan dengan kotak pembatas lingkaran). Pemanggil tetap
## memeriksa jarak persis versinya sendiri. Hanya radius kecil yang
## diuntungkan (mis. hit cakram 30px = 3x3 sel); radius besar lebih murah
## mengiterasi get_enemies_cached().
static func query_enemies(tree: SceneTree, center: Vector2, radius: float) -> Array[Node2D]:
	_ensure_enemy_cache(tree)
	var out: Array[Node2D] = []
	var r := maxf(radius, 0.0)
	var min_c := _grid_key(center - Vector2(r, r))
	var max_c := _grid_key(center + Vector2(r, r))
	for cx in range(min_c.x, max_c.x + 1):
		for cy in range(min_c.y, max_c.y + 1):
			var cell = _enemy_grid.get(Vector2i(cx, cy))
			if cell == null:
				continue
			for n in cell:
				out.append(n)
	return out


func _get_enemies_cached() -> Array[Node2D]:
	return get_enemies_cached(get_tree())


## Gaya pisah dari tetangga grid 3x3 sel saja (origin dalam 30px):
## hasil sama seperti iterasi semua musuh, tanpa biaya O(n) per musuh.
func _separation_force() -> Vector2:
	var sep := Vector2.ZERO
	var my_cell := _grid_key(global_position)
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var cell = _enemy_grid.get(my_cell + Vector2i(dx, dy))
			if cell == null:
				continue
			for other in cell:
				if other == null or other == self:
					continue
				var away := global_position - (other as Node2D).global_position
				var dist_sq := away.length_squared()
				if dist_sq > 0.0001 and dist_sq < 900.0: # 30px^2
					sep += away.normalized() * 50.0
	return sep


func _physics_process(delta: float) -> void:
	_flash_t = maxf(_flash_t - delta, 0.0)
	_touch_cooldown = maxf(_touch_cooldown - delta, 0.0)
	_slow_time_left = maxf(_slow_time_left - delta, 0.0)
	if _slow_time_left <= 0.0:
		_slow_factor = 1.0
	if _burn_time_left > 0.0 and not _dead:
		_burn_time_left -= delta
		_burn_accum += _burn_dps * delta
		_burn_tick_timer -= delta
		if _burn_tick_timer <= 0.0:
			_burn_tick_timer = 0.25
			if _burn_accum > 0.001:
				take_damage(_burn_accum, global_position)
			_burn_accum = 0.0
		if _burn_time_left <= 0.0:
			_burn_dps = 0.0
			_burn_accum = 0.0
	if _dead:
		_death_t -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 600.0 * delta)
		move_and_slide()
		queue_redraw()
		if _death_t <= 0.0:
			queue_free()
		return

	_spawn_t += delta
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node2D
	_tick_behavior(delta)
	var target := _compute_wish_velocity()
	# Pemisahan sederhana antar musuh supaya tidak saling menumpuk, dari
	# grid per-frame: hanya tetangga 3x3 sel yang diperiksa (lihat
	# _separation_force) — pola lama O(n^2) membebani frame saat musuh
	# menumpuk mengejar player.
	_get_enemies_cached() # pastikan grid frame ini sudah dibangun
	var separation := _separation_force()
	_knockback = _knockback.move_toward(Vector2.ZERO, 700.0 * delta)
	velocity = velocity.move_toward(target + separation + _knockback, _get_move_accel() * delta)
	move_and_slide()

	if velocity.length() > 5.0:
		_bob_time += delta * velocity.length() * 0.09
		_bob_offset = -absf(sin(_bob_time)) * 2.0
	# Sentuhan ke player -> damage dengan cooldown per musuh.
	if _touch_cooldown <= 0.0 and _player != null:
		for i in get_slide_collision_count():
			if get_slide_collision(i).get_collider() == _player:
				_player.call("take_damage", _touch_damage, global_position)
				_touch_cooldown = 1.0
				break
	# Redraw digilir per fase musuh (lihat REDRAW_STRIDE): animasi tetap
	# mulus di 30 fps, biaya canvas turun separuh saat musuh banyak.
	if (Engine.get_physics_frames() + _redraw_phase) % REDRAW_STRIDE == 0:
		queue_redraw()


## Nilai skala spawn/mati/flash (dipakai _draw dan glow mata).
func _draw_scale_value() -> float:
	var draw_scale := 1.0
	if _spawn_t < 0.35:
		var e := clampf(_spawn_t / 0.35, 0.0, 1.0)
		draw_scale = e * e * (3.0 - 2.0 * e)
	if _dead:
		draw_scale *= clampf(_death_t / 0.3, 0.0, 1.0)
	if _flash_t > 0.0: # pop sesaat saat kena hit (juice)
		draw_scale *= 1.0 + _flash_t * 1.2
	return draw_scale


## Terapkan skala spawn/mati/flash (dipakai _draw base dan turunan).
func _apply_draw_scale() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _draw_scale_value())


## Warna badan dasar + lerp flash putih & slow biru.
func _body_fill_color() -> Color:
	var fill := _body_color
	if _flash_t > 0.0:
		fill = fill.lerp(Color.WHITE, 0.65)
	if _slow_time_left > 0.0: # tint biru saat terkena slow (Static Field)
		fill = fill.lerp(Color(0.6, 0.85, 1.0), 0.35)
	if _burn_time_left > 0.0: # tint oranye saat terbakar (Napalm Sparks)
		fill = fill.lerp(Color(1.0, 0.55, 0.2), 0.4)
	return fill


func _draw() -> void:
	var draw_scale := _draw_scale_value()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)
	var fill := _body_fill_color()
	var cy := -15.0 + _bob_offset

	# Kaki kecil di bawah badan.
	draw_colored_polygon(_foot_left_points, _dark_color)
	draw_colored_polygon(_foot_right_points, _dark_color)

	# Badan blob + outline + perut: titik lokal digambar lewat transform
	# offset (0, cy) — hasilnya identik dengan _offset_points lama tanpa
	# mengalokasikan 3 PackedVector2Array baru tiap _draw per musuh.
	# Komponen translasi dikali draw_scale karena pola lama meng-offset
	# titik SEBELUM skala diterapkan.
	draw_set_transform(Vector2(0, cy) * draw_scale, 0.0, Vector2.ONE * draw_scale)
	draw_colored_polygon(_body_local_points, fill)
	draw_polyline(_body_outline_local, OUTLINE, 2.5)
	draw_colored_polygon(_belly_local_points, Color(1, 1, 1, 0.30))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)

	# Aksesori khas varian.
	match _kind:
		"slime":
			draw_line(Vector2(0, cy - 12), Vector2(2, cy - 19 + _bob_offset),
				OUTLINE, 2.0)
			draw_set_transform(Vector2(5, cy - 20 + _bob_offset) * draw_scale,
				0.0, Vector2.ONE * draw_scale)
			draw_colored_polygon(_sprout_local_points, _light_color)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * draw_scale)
		"brute":
			for x in [-10.0, 0.0, 10.0]:
				draw_colored_polygon(PackedVector2Array([
					Vector2(x - 4, cy - 10), Vector2(x + 4, cy - 10),
					Vector2(x, cy - 21 + _bob_offset)]), _dark_color)
		"imp":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-12, cy - 8), Vector2(-6, cy - 10), Vector2(-15, cy - 19)]),
				_dark_color)
			draw_colored_polygon(PackedVector2Array([
				Vector2(12, cy - 8), Vector2(6, cy - 10), Vector2(15, cy - 19)]),
				_dark_color)

	# Lidah api kecil di atas badan saat terbakar (Napalm Sparks).
	if _burn_time_left > 0.0:
		for fx in [-9.0, 0.0, 9.0]:
			var fh := 9.0 + 3.0 * sin(_spawn_t * 11.0 + fx)
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 4, cy - 11), Vector2(fx + 4, cy - 11),
				Vector2(fx, cy - 11 - fh)]), Color(1.0, 0.55, 0.15, 0.85))
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 2, cy - 11), Vector2(fx + 2, cy - 11),
				Vector2(fx, cy - 11 - fh * 0.6)]), Color(1.0, 0.85, 0.4, 0.9))

	# Mata mengikuti arah gerak.
	var eye_offset := _look_dir * 1.3
	for ex in [-5.5, 5.5]:
		var eye_pos := Vector2(ex, cy - 1) + eye_offset
		draw_circle(eye_pos, 3.4, Color.WHITE)
		draw_circle(eye_pos, 1.8, Color(0.16, 0.10, 0.12))
		draw_circle(eye_pos + Vector2(-0.6, -0.6), 0.7, Color.WHITE)
	# Mulut kecil.
	draw_arc(Vector2(0, cy + 3), 3.0, 0.15 * PI, 0.85 * PI, 12, OUTLINE, 1.5)


func _blob_points(center: Vector2, radii: Vector2, phase: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		var wobble := 1.0 + 0.06 * sin(a * 3.0 + phase) + 0.04 * sin(a * 7.0 + phase * 1.7)
		points.append(center + Vector2(cos(a) * radii.x * wobble, sin(a) * radii.y * wobble))
	return points


func _ellipse_points(center: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 20:
		var a := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return points
