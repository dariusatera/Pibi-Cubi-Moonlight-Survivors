class_name PhotonBoomerangProjectile
extends Node2D
## Cakram cahaya Photon Boomerang: meluncur keluar menembus musuh,
## berhenti sesaat di titik terjauh, lalu pulang homing ke player.
## Setiap musuh kena maksimal 1x per lemparan.
##
## Visual: disc shader (shaders/photon_disc.gdshader) yang dirotasi
## node-nya tiap frame — inti putih HDR tipis + pendaran cyan rapat —
## trail CPUParticles2D di ruang dunia selama pergi DAN pulang
## (arahnya mengikuti _move_dir), plus satu PointLight2D cyan yang
## menempel di cakram dengan diameter tekstur mengikuti ukuran
## cakram aktual (pola Static Field).

enum Phase { OUTBOUND, PAUSED, ORBITING, RETURNING }

const HIT_RADIUS := 30.0
const ORBIT_DURATION := 1.15 # detik satu putaran penuh Orbit Blade
const DISC_SHADER: Shader = preload("res://shaders/photon_disc.gdshader")
const DISC_QUAD_SIZE := Vector2(72.0, 72.0) # piksel dunia
const DISC_RADIUS_PX := 19.0 # jari-jari bilah/cincin cakram aktual
const LIGHT_TEXTURE_SIZE := 256 # px tekstur radial PointLight2D
const LIGHT_DIAMETER_PX := 40.0 # diameter cahaya, mengikuti cakram (radius 19 + halo)
const LIGHT_COLOR := Color(0.35, 0.85, 1.0) # cyan elektrik
const TRAIL_AMOUNT := 34
const TRAIL_LIFETIME := 0.42
# Blip "cakram tertangkap" saat pulang tiba di player: potongan 0,2 dtk
# Mixkit 2825 "Sci-fi laser in space sound" (Free License), sama sumbernya
# dengan drone_shot tapi dipotong jauh lebih pendek + fade-out.
const CATCH_SFX: AudioStream = preload("res://assets/audio/sfx/boomerang_catch.mp3")

var _phase: Phase = Phase.OUTBOUND
var _dir := Vector2.RIGHT
var _out_speed := 620.0
var _return_speed := 680.0
var _max_distance := 380.0
var _pause_left := 0.0
var _damage := 8.0
var _knockback := 160.0
var _life_left := 3.5
var _traveled := 0.0
var _spin := 0.0
var _target: Node2D
var _move_dir := Vector2.RIGHT
var _orbit_enabled := false # kartu Orbit Blade: fase ORBITING setelah pause
var _orbit_angle := 0.0
var _orbit_radius := 0.0
var _orbit_left := 0.0
var _hit_ids: Array[int] = []
var _disc: MeshInstance2D
var _trail: CPUParticles2D
var _light: PointLight2D


func setup(pos: Vector2, dir: Vector2, damage: float, max_distance: float,
		out_speed: float, return_speed: float, pause_time: float, target: Node2D,
		orbit_enabled: bool = false) -> void:
	global_position = pos
	_dir = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
	_move_dir = _dir
	_damage = damage
	_max_distance = max_distance
	_out_speed = out_speed
	_return_speed = return_speed
	_pause_left = pause_time
	_target = target
	_orbit_enabled = orbit_enabled


func _ready() -> void:
	_setup_visuals()


## Disc shader + trail partikel + cahaya lokal. Dipanggil dari _ready
## (setup() sudah jalan sebelumnya).
func _setup_visuals() -> void:
	var material := ShaderMaterial.new()
	material.shader = DISC_SHADER
	material.set_shader_parameter("quad_size_px", DISC_QUAD_SIZE)
	material.set_shader_parameter("disc_radius", DISC_RADIUS_PX)
	_disc = MeshInstance2D.new()
	var quad := QuadMesh.new()
	quad.size = DISC_QUAD_SIZE
	_disc.mesh = quad
	_disc.material = material
	add_child(_disc)

	# Trail di ruang dunia: arahnya diperbarui tiap physics frame ke
	# lawan _move_dir, jadi pijar tertinggal di belakang cakram baik
	# saat pergi maupun pulang.
	_trail = CPUParticles2D.new()
	_trail.amount = TRAIL_AMOUNT
	_trail.lifetime = TRAIL_LIFETIME
	_trail.local_coords = false
	_trail.direction = Vector2.LEFT
	_trail.spread = 20.0
	_trail.gravity = Vector2.ZERO
	_trail.initial_velocity_min = 15.0
	_trail.initial_velocity_max = 55.0
	_trail.scale_amount_min = 0.06
	_trail.scale_amount_max = 0.13
	_trail.color = Color(0.8, 1.7, 2.1, 0.9)
	_trail.texture = _make_dot_texture()
	_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 3.0
	add_child(_trail)

	# Satu cahaya cyan mengikuti cakram; diameter tekstur dari diameter
	# cakram aktual supaya cahaya tidak melebar jauh keluar disc.
	_light = PointLight2D.new()
	_light.color = LIGHT_COLOR
	_light.energy = 1.15
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	_light.texture = _make_light_texture()
	_light.texture_scale = (LIGHT_DIAMETER_PX * 1.05) / float(LIGHT_TEXTURE_SIZE)
	_light.z_index = -100
	add_child(_light)


## Blip tertangkap: player sementara di parent (world), membebaskan
## dirinya lewat signal finished — kalau jadi anak proyektil ini, bunyi
## ikut terpotong saat proyektil antre queue_free di frame yang sama.
func _play_catch_blip() -> void:
	var host := get_parent()
	if host == null:
		host = get_tree().root
	var player := AudioStreamPlayer.new()
	player.stream = CATCH_SFX
	player.volume_db = -14.0
	player.pitch_scale = randf_range(0.95, 1.05)
	player.finished.connect(player.queue_free)
	host.add_child(player)
	player.play()


## Tekstur titik radial lembut 32x32 untuk trail.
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


## Tekstur radial PointLight2D: alpha 1.0 di pusat, 0.4 di 70%, 0 di 95%.
func _make_light_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.7, 0.95])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.4),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = LIGHT_TEXTURE_SIZE
	tex.height = LIGHT_TEXTURE_SIZE
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


func _physics_process(delta: float) -> void:
	_spin += delta * 18.0
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()
		return

	match _phase:
		Phase.OUTBOUND:
			_move_dir = _dir
			var step := _dir * _out_speed * delta
			global_position += step
			_traveled += step.length()
			if _traveled >= _max_distance:
				_phase = Phase.PAUSED
		Phase.PAUSED:
			_pause_left -= delta
			if _pause_left <= 0.0:
				if _orbit_enabled and is_instance_valid(_target):
					var center := _target.global_position + Vector2(0.0, -20.0)
					_orbit_radius = global_position.distance_to(center)
					_orbit_angle = (global_position - center).angle()
					_orbit_left = ORBIT_DURATION
					_phase = Phase.ORBITING
				else:
					_phase = Phase.RETURNING
		Phase.ORBITING:
			if not is_instance_valid(_target):
				_phase = Phase.RETURNING
			else:
				_orbit_left -= delta
				_orbit_angle += TAU * delta / ORBIT_DURATION
				var center2 := _target.global_position + Vector2(0.0, -20.0)
				var new_pos := center2 + Vector2.from_angle(_orbit_angle) * _orbit_radius
				_move_dir = (new_pos - global_position).normalized()
				global_position = new_pos
				if _orbit_left <= 0.0:
					_phase = Phase.RETURNING
		Phase.RETURNING:
			if not is_instance_valid(_target):
				queue_free()
				return
			var home := _target.global_position + Vector2(0.0, -20.0)
			var to_home := home - global_position
			if to_home.length() <= 26.0:
				_play_catch_blip() # sebelum queue_free: player sementara dibuat terpisah
				queue_free()
				return
			_move_dir = to_home.normalized()
			global_position += _move_dir * _return_speed * delta

	# Visual mengikuti fase: disc berputar oleh _spin, trail terlempar
	# ke belakang _move_dir (pergi & pulang), cahaya berdenyut pelan.
	if _disc != null:
		_disc.rotation = _spin
	if _trail != null:
		_trail.direction = -_move_dir
	if _light != null:
		_light.energy = 1.0 + 0.12 * sin(_spin * 0.7)
	_check_hits()


func _check_hits() -> void:
	# Kandidat dari grid spasial per-frame (radius kecil = 3x3 sel; pola
	# lama memanggil get_nodes_in_group tiap physics frame per cakram).
	# Pusat query digeser +14y karena yang diuji adalah pusat badan musuh
	# (origin + (0,-14)); pemeriksaan jarak persis tetap dilakukan di bawah.
	var candidates := EnemyPawn.query_enemies(get_tree(),
		global_position + Vector2(0.0, 14.0), HIT_RADIUS)
	for e in candidates:
		if e == null or not is_instance_valid(e):
			continue
		var id := e.get_instance_id()
		if id in _hit_ids:
			continue
		# Badan musuh berada di sekitar origin - 14 (lihat enemy.tscn).
		if global_position.distance_to(e.global_position + Vector2(0.0, -14.0)) <= HIT_RADIUS:
			_hit_ids.append(id)
			e.call("take_damage", _damage, global_position - _move_dir * 12.0, _knockback)


# Visual tidak lagi lewat _draw(); lihat _setup_visuals() di _ready.
