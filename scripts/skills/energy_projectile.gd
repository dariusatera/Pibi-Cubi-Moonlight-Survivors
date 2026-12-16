class_name EnergyProjectile
extends Area2D
## Peluru energi lurus untuk Spark Volley & Chibi Drone (non-pierce).
## Dipanggil setup() SEBELUM masuk tree, lalu add_child oleh skill pemilik
## ke node world (current_scene/root) supaya tidak ikut bergerak bersama player.
##
## Visual: bolt plasma shader (shaders/plasma_bolt.gdshader) — inti putih
## HDR tipis + sheath berwarna per skill + ekor lidah api, semuanya
## searah gerak karena node dirotasi ke arah velocity — plus trail
## CPUParticles2D kecil yang tertinggal di ruang dunia. TANPA
## PointLight2D per peluru (jumlahnya banyak): silau cukup dari inti
## HDR yang melewati threshold glow env & bright-pass layar.

const BOLT_SHADER: Shader = preload("res://shaders/plasma_bolt.gdshader")
const BOLT_LENGTH_FACTOR := 8.0 # panjang quad = radius * ini
const BOLT_WIDTH_FACTOR := 5.4 # lebar quad = radius * ini (sheath dapat ruang di luar inti)
const TRAIL_AMOUNT := 26
const TRAIL_LIFETIME := 0.30

var _velocity := Vector2.ZERO
var _speed := 0.0
var _damage := 0.0
var _life_left := 1.0
var _knockback := 120.0
var _radius := 7.0
var _color := Color(1.0, 0.85, 0.4)
var _pierce_left := 0 # sisa musuh yang boleh ditembus (kartu Piercing)
var _homing_turn := 0.0 # rad/detik belok homing (kartu Homing); 0 = lurus
var _burn_dps := 0.0 # burn Napalm Sparks per detik; 0 = tidak membakar
var _hit_ids: Array[int] = []

const BURN_DURATION := 3.0


func setup(pos: Vector2, dir: Vector2, speed: float, damage: float, life: float,
		color: Color, knockback: float = 120.0, radius: float = 7.0,
		pierce: int = 0, homing_turn: float = 0.0, burn_dps: float = 0.0) -> void:
	global_position = pos
	_speed = speed
	_velocity = dir.normalized() * speed if dir.length() > 0.001 else Vector2.RIGHT * speed
	rotation = _velocity.angle()
	_damage = damage
	_life_left = life
	_knockback = knockback
	_radius = radius
	_color = color
	_pierce_left = pierce
	_homing_turn = homing_turn
	_burn_dps = burn_dps


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 # layer musuh default (CharacterBody2D)
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = _radius
	shape_node.shape = circle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	_setup_visuals()


## Bolt plasma + trail partikel. Dipanggil sekali dari _ready (setup()
## sudah jalan sebelumnya, jadi _radius/_color sudah terisi).
func _setup_visuals() -> void:
	var quad_size := Vector2(_radius * BOLT_LENGTH_FACTOR, _radius * BOLT_WIDTH_FACTOR)
	# Kompensasi grade malam: warna hangat (Spark) yang HDR-nya tinggi
	# tercuci biru-putih pucat setelah ter-clamp 0..1 di screen shader
	# lalu dikali tint malam (merah hanya x0.45). Sheath hangat dikirim
	# terkompensasi (merah dijaga, hijau/biru ditahan) dengan energy
	# shader 1.0 supaya sesudah clamp+grade warnanya tetap oranye;
	# inti putih tipis tetap yang membawa bloom. Warna dingin (Drone
	# cyan) justru didorong agar birunya bertahan melewati grade.
	var sheath_hdr: Color
	var sheath_energy := 1.0
	if _color.r > _color.b + 0.2:
		sheath_hdr = Color(_color.r * 1.45, _color.g * 1.0, _color.b * 0.75)
	else:
		sheath_hdr = Color(_color.r * 1.2, _color.g * 1.9, _color.b * 2.2)
		sheath_energy = 1.6
	var material := ShaderMaterial.new()
	material.shader = BOLT_SHADER
	material.set_shader_parameter("sheath_color", sheath_hdr)
	material.set_shader_parameter("sheath_energy", sheath_energy)
	material.set_shader_parameter("quad_size_px", quad_size)
	var bolt := MeshInstance2D.new()
	var quad := QuadMesh.new()
	quad.size = quad_size
	bolt.mesh = quad
	bolt.material = material
	add_child(bolt)

	# Trail: partikel kecil tertinggal di ruang dunia (local_coords=false)
	# dan terlempar pelan ke belakang (-X lokal = lawan arah gerak).
	var trail := CPUParticles2D.new()
	trail.amount = TRAIL_AMOUNT
	trail.lifetime = TRAIL_LIFETIME
	trail.local_coords = false
	trail.direction = Vector2.LEFT
	trail.spread = 16.0
	trail.gravity = Vector2.ZERO
	trail.initial_velocity_min = 6.0
	trail.initial_velocity_max = 30.0
	trail.scale_amount_min = 0.06
	trail.scale_amount_max = 0.13
	trail.color = Color(sheath_hdr.r, sheath_hdr.g, sheath_hdr.b, 0.9)
	trail.texture = _make_dot_texture()
	trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = 2.0
	add_child(trail)


## Tekstur titik radial lembut 32x32 (putih di tengah, memudar ke tepi).
func _make_dot_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 32
	texture.fill = 1
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	return texture


func _physics_process(delta: float) -> void:
	if _homing_turn > 0.0:
		_steer_homing(delta)
	global_position += _velocity * delta
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()


## Belok terbatas menuju musuh terbelum kena terdekat dalam 300px.
func _steer_homing(delta: float) -> void:
	var best: Node2D = null
	var best_dist := 300.0
	# Daftar cache per-frame (radius 300px terlalu besar untuk grid query;
	# iterasi 150 musuh di list bersama jauh lebih murah daripada alokasi
	# get_nodes_in_group per proyektil per frame seperti pola lama).
	for e in EnemyPawn.get_enemies_cached(get_tree()):
		if e == null or e.get_instance_id() in _hit_ids:
			continue
		var d := global_position.distance_to(e.global_position + Vector2(0.0, -14.0))
		if d < best_dist:
			best_dist = d
			best = e
	if best == null:
		return
	var desired := (best.global_position + Vector2(0.0, -14.0) - global_position).angle()
	var diff := wrapf(desired - _velocity.angle(), -PI, PI)
	var step := _homing_turn * delta
	_velocity = Vector2.from_angle(_velocity.angle() + clampf(diff, -step, step)) * _speed
	rotation = _velocity.angle()


func _on_body_entered(body: Node2D) -> void:
	if body is EnemyPawn:
		var id := body.get_instance_id()
		if id in _hit_ids:
			return
		_hit_ids.append(id)
		var from_pos := global_position - _velocity.normalized() * 12.0
		(body as EnemyPawn).take_damage(_damage, from_pos, _knockback)
		if _burn_dps > 0.0 and body.has_method("apply_burn"):
			body.call("apply_burn", _burn_dps, BURN_DURATION)
		if _pierce_left > 0:
			_pierce_left -= 1
			return
		queue_free()


# Visual tidak lagi lewat _draw(); lihat _setup_visuals() di _ready.
