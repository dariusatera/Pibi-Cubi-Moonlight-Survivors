class_name ChibiDroneSkill
extends BaseSkill
## Chibi Drone: drone melayang mengorbit player dan menembak musuh
## terdekat dalam jangkauan (katalog arsenal #A2, otomatis tanpa input).
## Scaling level: interval tembak -0,08 dtk/level, damage +1/level,
## radius orbit +4px/level, Lv5 menembak 2 peluru sekaligus.

const RANGE := 430.0
const PROJECTILE_SPEED := 560.0
const PROJECTILE_LIFE := 1.0
const KNOCKBACK := 90.0
const BASE_INTERVAL := 0.8
const COLOR := Color(0.55, 0.9, 1.0)
# Visual (shader body/eyes + cahaya lokal), lihat _setup_visuals().
const BODY_SHADER: Shader = preload("res://shaders/drone_body.gdshader")
const EYES_SHADER: Shader = preload("res://shaders/drone_eyes.gdshader")
const BODY_QUAD_SIZE := Vector2(48.0, 42.0) # piksel dunia; badan tergambar ~34px
const EYES_QUAD_SIZE := Vector2(26.0, 16.0)
const LIGHT_TEXTURE_SIZE := 256 # px tekstur radial PointLight2D
const LIGHT_DIAMETER_PX := 60.0 # diameter cahaya: kecil & lokal mengikuti badan
const LIGHT_COLOR := Color(0.45, 0.85, 1.0) # cyan drone
const MAX_DRONES := 2
const TWIN_DAMAGE_FACTOR := 0.75 # damage per drone saat Twin Drone aktif (total tidak dobel penuh)
# SFX tembakan drone: Mixkit 2825 "Sci-fi laser in space sound" (Free
# License), dipotong 0,55 dtk pertama + fade-out; mid+high 98% supaya
# pew pelan tetap terdengar di speaker HP. Lebih ringan dari spark_shot.
const SHOT_SFX: AudioStream = preload("res://assets/audio/sfx/drone_shot.mp3")

var _shot_player: AudioStreamPlayer

var _orbit_angle := -PI / 2.0
var _shoot_left := BASE_INTERVAL
var _time := 0.0
var _look_dir := Vector2.DOWN
var _drone_roots: Array[Node2D] = []
var _eyes_material: ShaderMaterial
var _drone_lights: Array[PointLight2D] = []


func _ready() -> void:
	unlocked = false # eksklusif draft: belum dimiliki di awal permainan
	_shot_player = AudioStreamPlayer.new()
	_shot_player.stream = SHOT_SFX
	_shot_player.volume_db = -16.0 # tembakan tiap ~0,8 dtk: sengaja di bawah spark_shot
	_shot_player.max_polyphony = 4 # Twin Drone: dua tembakan nyaris bersamaan tidak saling potong
	add_child(_shot_player)
	_setup_visuals()


func _process(delta: float) -> void:
	if not unlocked:
		for root in _drone_roots: # drone belum dipanggil: tidak ada visual apa pun
			root.visible = false
		return
	_tick_cooldown(delta)
	_time += delta
	_orbit_angle += delta * 0.9
	_shoot_left -= delta
	if _shoot_left <= 0.0:
		_shoot_left = float(get_final_stat(&"shot_interval"))
		_fire_at_nearest()
	_update_visuals()


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"shot_interval":
			return _add_per_level(BASE_INTERVAL, -0.08)
		&"range":
			return _add_per_level(RANGE, 30.0)
		&"drone_count":
			return 1
		&"projectile_count":
			return 2 if level >= 5 else 1
		&"orbit_radius":
			return _add_per_level(64.0, 4.0)
		&"base_damage", &"damage":
			return _add_per_level(float(_base_stat(&"base_damage")), 1.0)
		_:
			return _base_stat(stat_name)


## Jumlah drone aktif 1..MAX_DRONES (kartu Twin Drone menambahkannya;
## drone kedua mengorbit di fase berlawanan, PI).
func _drone_count() -> int:
	return clampi(int(get_final_stat(&"drone_count")), 1, MAX_DRONES)


func _drone_pos(index: int = 0) -> Vector2:
	var radius := float(get_modified_stat(&"orbit_radius"))
	var phase := _orbit_angle + (PI * float(index) if _drone_count() > 1 else 0.0)
	return global_position + Vector2(cos(phase), sin(phase)) * radius


func _fire_at_nearest() -> void:
	var count := _drone_count()
	var damage := get_final_stat(&"base_damage")
	if count > 1:
		damage *= TWIN_DAMAGE_FACTOR
	for i in count:
		_fire_from(_drone_pos(i), damage)


func _fire_from(from: Vector2, damage: float) -> void:
	var best: Node2D = null
	var best_dist := float(get_final_stat(&"range"))
	for e in EnemyPawn.get_enemies_cached(get_tree()):
		if e == null:
			continue
		var d := from.distance_to(e.global_position + Vector2(0.0, -14.0))
		if d < best_dist:
			best = e
			best_dist = d
	if best == null:
		return
	var to_enemy := (best.global_position + Vector2(0.0, -14.0)) - from
	if to_enemy.length() < 0.001:
		return
	_look_dir = to_enemy.normalized()
	var shots := int(get_modified_stat(&"projectile_count"))
	for i in shots:
		var offset := deg_to_rad(5.0) * float(i - (shots - 1))
		var projectile := EnergyProjectile.new()
		projectile.setup(from, _look_dir.rotated(offset), PROJECTILE_SPEED,
			damage, PROJECTILE_LIFE, COLOR, KNOCKBACK, 6.0)
		_world_parent().add_child(projectile)
	_shot_player.pitch_scale = randf_range(1.18, 1.32) # pew lebih ringan/tinggi dari spark
	_shot_player.play()


## Bangun node visual drone (anak skill node, mengikuti posisi orbit):
## badan ber-shader, quad mata bercahaya, dan satu PointLight2D kecil.
## Pola cahaya meniru Static Field: tekstur radial cepat padam,
## texture_scale dari diameter aktual ((diameter_px * 1.05) / lebar
## tekstur), z_index sangat rendah supaya menerangi juga ground tiles.
## Diam sampai skill terbuka (diatur _update_visuals/_process).
func _setup_visuals() -> void:
	var body_material := ShaderMaterial.new()
	body_material.shader = BODY_SHADER
	body_material.set_shader_parameter("quad_size_px", BODY_QUAD_SIZE)
	var body_quad := QuadMesh.new()
	body_quad.size = BODY_QUAD_SIZE
	_eyes_material = ShaderMaterial.new()
	_eyes_material.shader = EYES_SHADER
	_eyes_material.set_shader_parameter("quad_size_px", EYES_QUAD_SIZE)
	_eyes_material.set_shader_parameter("look_dir", _look_dir)
	var eyes_quad := QuadMesh.new()
	eyes_quad.size = EYES_QUAD_SIZE
	var light_texture := _make_light_texture()
	# Satu root per slot drone maksimal (MAX_DRONES); slot berlebih
	# disembunyikan _update_visuals sampai kartu Twin Drone diambil.
	for i in MAX_DRONES:
		var root := Node2D.new()
		root.visible = false
		add_child(root)
		_drone_roots.append(root)
		var body := MeshInstance2D.new()
		body.mesh = body_quad
		body.material = body_material
		root.add_child(body)
		var eyes := MeshInstance2D.new()
		eyes.mesh = eyes_quad
		eyes.material = _eyes_material
		eyes.position = Vector2(0.0, -3.0) # wajah di atas pusat badan
		root.add_child(eyes)
		var light := PointLight2D.new()
		light.color = LIGHT_COLOR
		light.energy = 1.0
		light.blend_mode = Light2D.BLEND_MODE_ADD
		light.texture = light_texture
		light.texture_scale = (LIGHT_DIAMETER_PX * 1.05) / float(LIGHT_TEXTURE_SIZE)
		light.z_index = -100
		root.add_child(light)
		_drone_lights.append(light)


## Tempatkan root di posisi orbit + bobbing halus (sama seperti _draw
## lama), arahkan mata ke _look_dir terakhir, dan kedipkan cahaya
## pelan 0.8-1.2. Rotor berputar di dalam shader badan (TIME).
func _update_visuals() -> void:
	var radius := float(get_modified_stat(&"orbit_radius"))
	var count := _drone_count()
	for i in _drone_roots.size():
		var root := _drone_roots[i]
		root.visible = i < count
		if not root.visible:
			continue
		var phase := _orbit_angle + (PI * float(i) if count > 1 else 0.0)
		var orbit := Vector2(cos(phase), sin(phase)) * radius
		var bob := sin(_time * 6.0 + float(i) * 1.7) * 2.0
		root.position = orbit + Vector2(0.0, -26.0 + bob)
		if i < _drone_lights.size():
			_drone_lights[i].energy = clampf(
				1.0 + 0.16 * sin(_time * 2.3 + float(i) * 1.3)
				+ 0.10 * sin(_time * 6.7 + float(i) * 2.1), 0.8, 1.2)
	_eyes_material.set_shader_parameter("look_dir", _look_dir)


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
