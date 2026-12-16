class_name DashShockwaveSkill
extends BaseSkill
## Dash Shockwave: modifier pasif (katalog arsenal #B).
## Saat dash selesai, ledakan AoE mini meledak di titik akhir dash.
## Alur: player memancarkan dash_ended -> SkillManager.on_dash_ended()
## -> trigger_at() di sini. Scaling level: radius +20px/level,
## damage +2/level, knockback +30/level.

const EFFECT_DURATION := 0.35
# Visual menyamai bahasa ring Nova Burst: shader nova_ring.gdshader
# menghitung jarak dalam piksel dunia (quad tetap 1:1, front_radius_px
# yang bergerak dengan ease-out kubik), ubah warnanya ke oranye hangat.
const RING_SHADER: Shader = preload("res://shaders/nova_ring.gdshader")
const RING_PADDING := 48.0 # ruang piksel di luar radius untuk duri & halo
const RING_COLOR := Color(1.0, 0.34, 0.05) # oranye hangat pekat, biru rendah (aman grade malam)
const GLOW_COLOR := Color(1.0, 0.52, 0.16) # pendaran oranye terang
# Inti putih shader diturunkan (core_white_strength di material):
# warna hangat yang terlalu HDR tercuci putih sesudah clamp grade
# malam + bloom melebar. Dengan inti 0.35 & intensitas 0.9, inti
# tetap silau tipis tapi halo tetap oranye terbaca.
const EFFECT_INTENSITY := 0.9
const CORE_WHITE_STRENGTH := 0.25
# SFX burst akhir dash: Mixkit 1694 "Short explosion" (Free License),
# dipotong 0,85 dtk pertama + fade-out; mid+high 78%, peak langsung.
# Berbeda dari dash_whoosh milik player (bunyi saat dash mulai bergerak);
# ini bunyi ledakan mini saat dash selesai memicu shockwave.
const BURST_SFX: AudioStream = preload("res://assets/audio/sfx/dash_burst.mp3")

var _burst_player: AudioStreamPlayer
var _effect_nodes: Array[Node2D] = []
var _effect_materials: Array[ShaderMaterial] = []
var _effect_radii: Array[float] = []
var _effect_times: Array[float] = []


func _ready() -> void:
	unlocked = false # eksklusif draft: belum dimiliki di awal permainan
	_burst_player = AudioStreamPlayer.new()
	_burst_player.stream = BURST_SFX
	_burst_player.volume_db = -10.0
	_burst_player.max_polyphony = 3
	add_child(_burst_player)


func trigger_at(at_position: Vector2, from_position: Vector2) -> void:
	if not unlocked:
		return
	var radius := get_final_stat(&"radius")
	var damage := get_final_stat(&"base_damage")
	var knockback := float(get_final_stat(&"knockback"))
	# Satu burst per picu (mode trail pun satu bunyi), diputar di awal frame
	# yang sama dengan damage: bunyi menandai event dash berakhirnya.
	_burst_player.pitch_scale = randf_range(0.96, 1.06)
	_burst_player.play()
	if get_final_stat(&"dash_trail") > 0.5:
		# Trail Shockwave: damage sepanjang jalur dash (lebar 0.62x
		# radius, 80% damage) dan ring mini berurutan di sepanjang jalur.
		var trail_radius := radius * 0.62
		var mid := from_position.lerp(at_position, 0.5)
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Node2D
			if e == null:
				continue
			var ep := e.global_position + Vector2(0.0, -14.0)
			if _point_segment_distance(ep, from_position, at_position) <= trail_radius:
				e.call("take_damage", damage * 0.8, mid, knockback)
		for i in 5:
			_spawn_effect(from_position.lerp(at_position, float(i) / 4.0), trail_radius)
	else:
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Node2D
			if e == null:
				continue
			if at_position.distance_to(e.global_position + Vector2(0.0, -14.0)) <= radius:
				e.call("take_damage", damage, at_position, knockback)
		_spawn_effect(at_position, radius)
	activated.emit(self)


func _point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	var t := 0.0 if len2 <= 0.0001 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a.lerp(b, t))


## Sumber cahaya layar (fake GI post-grade di screen shader): efek
## ring yang umurnya paling muda (amount = 1-k terbesar). Amount
## memudar mengikuti umur ring; 0 bila tidak ada efek aktif.
func _light_effect_index() -> int:
	var best := -1
	var best_amount := 0.0
	for i in _effect_nodes.size():
		var k := clampf(_effect_times[i] / EFFECT_DURATION, 0.0, 1.0)
		if 1.0 - k > best_amount:
			best_amount = 1.0 - k
			best = i
	return best


func get_light_pos_global() -> Vector2:
	var i := _light_effect_index()
	if i >= 0 and is_instance_valid(_effect_nodes[i]):
		return _effect_nodes[i].global_position
	return Vector2.ZERO


func get_light_amount() -> float:
	var i := _light_effect_index()
	if i < 0:
		return 0.0
	var k := clampf(_effect_times[i] / EFFECT_DURATION, 0.0, 1.0)
	return 1.0 - k


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"radius":
			return _add_per_level(90.0, 20.0)
		&"knockback":
			return _add_per_level(280.0, 30.0)
		&"base_damage", &"damage":
			return _add_per_level(float(_base_stat(&"base_damage")), 2.0)
		_:
			return _base_stat(stat_name)


func _process(delta: float) -> void:
	_tick_cooldown(delta)
	for i in range(_effect_nodes.size() - 1, -1, -1):
		_effect_times[i] += delta
		var k := clampf(_effect_times[i] / EFFECT_DURATION, 0.0, 1.0)
		# Ease-out kubik seperti Nova: hentakan awal cepat, lalu
		# melambat tepat di radius damage. Ukuran quad tetap; yang
		# bergerak hanya front_radius_px di shader.
		var eased := 1.0 - pow(1.0 - k, 3.0)
		var mat := _effect_materials[i]
		mat.set_shader_parameter("front_radius_px", eased * _effect_radii[i])
		mat.set_shader_parameter("intensity", (1.0 - k) * EFFECT_INTENSITY)
		if k >= 1.0:
			_effect_nodes[i].queue_free()
			_effect_nodes.remove_at(i)
			_effect_materials.remove_at(i)
			_effect_radii.remove_at(i)
			_effect_times.remove_at(i)


## Ring piksel-dunia + sparks mengikuti pola Nova Burst persis
## (_spawn_thump_effect), dengan dua penyesuaian ground effect:
## root berskala oval (1, 0.78) seperti induk Static Field supaya
## ring & sparks berbentuk elips lantai top-down 3/4, dan kecepatan
## sparks diskalakan radius/durasi supaya muka gelombang sparks
## mencapai radius damage dalam 0.35 dtk.
func _spawn_effect(at_position: Vector2, radius: float) -> void:
	var root := Node2D.new()
	root.global_position = at_position
	root.scale = Vector2(1.0, 0.78) # ground effect oval (perspektif lantai)
	var quad_px := (radius + RING_PADDING) * 2.0
	var material := ShaderMaterial.new()
	material.shader = RING_SHADER
	material.set_shader_parameter("intensity", EFFECT_INTENSITY)
	material.set_shader_parameter("quad_size_px", quad_px)
	material.set_shader_parameter("front_radius_px", 0.0)
	material.set_shader_parameter("seed", randf_range(0.0, 100.0)) # variasi duri per ledakan
	material.set_shader_parameter("ring_color", RING_COLOR)
	material.set_shader_parameter("glow_color", GLOW_COLOR)
	material.set_shader_parameter("core_white_strength", CORE_WHITE_STRENGTH)
	var ring := MeshInstance2D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(quad_px, quad_px)
	ring.mesh = quad
	ring.material = material
	ring.scale = Vector2.ONE # quad sudah ukuran dunia; jangan di-scale node
	root.add_child(ring)

	# Sparks mengikuti muka gelombang: kecepatan rata-rata = radius/durasi.
	var base_speed := radius / EFFECT_DURATION
	# Goresan tipis radial terang yang menyelaraskan diri ke arah gerak.
	var streaks := CPUParticles2D.new()
	streaks.position = Vector2(0.0, 4.0)
	streaks.amount = 16
	streaks.lifetime = EFFECT_DURATION
	streaks.one_shot = true
	streaks.explosiveness = 0.85
	streaks.local_coords = false
	streaks.emitting = false
	streaks.texture = _make_streak_texture()
	streaks.color = Color(1.0, 0.82, 0.45, 0.95)
	streaks.direction = Vector2.RIGHT
	streaks.spread = 180.0
	streaks.gravity = Vector2.ZERO
	streaks.initial_velocity_min = base_speed * 0.35
	streaks.initial_velocity_max = base_speed * 0.75
	streaks.scale_amount_min = 0.45
	streaks.scale_amount_max = 0.85
	streaks.particle_flag_align_y = true # tekstur goresan memanjang di sumbu Y
	root.add_child(streaks)
	# Titik percikan kecil aksen kuning-oranye terang sebagai kontras.
	var dots := CPUParticles2D.new()
	dots.position = Vector2(0.0, 4.0)
	dots.amount = 10
	dots.lifetime = EFFECT_DURATION
	dots.one_shot = true
	dots.explosiveness = 0.85
	dots.local_coords = false
	dots.emitting = false
	dots.texture = _make_radial_dot_texture()
	dots.color = Color(1.0, 0.62, 0.22)
	dots.direction = Vector2.RIGHT
	dots.spread = 180.0
	dots.gravity = Vector2.ZERO
	dots.initial_velocity_min = base_speed * 0.25
	dots.initial_velocity_max = base_speed * 0.55
	dots.scale_amount_min = 0.05
	dots.scale_amount_max = 0.10
	root.add_child(dots)

	_world_parent().add_child(root)
	streaks.restart()
	dots.restart()
	_effect_nodes.append(root)
	_effect_materials.append(material)
	_effect_radii.append(radius)
	_effect_times.append(0.0)


## Tekstur titik radial lembut 32x32 (putih di tengah, memudar ke tepi).
func _make_radial_dot_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.8, 0.3, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 32
	texture.fill = 1
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	return texture


## Tekstur goresan tipis 8x32 yang memanjang di sumbu Y (untuk align ke kecepatan).
func _make_streak_texture() -> ImageTexture:
	var img := Image.create_empty(8, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var v := float(y) / 31.0
		var along := pow(sin(v * PI), 1.4)
		for x in 8:
			var across := clampf(1.0 - absf(float(x) - 3.5) / 4.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, along * across))
	return ImageTexture.create_from_image(img)
