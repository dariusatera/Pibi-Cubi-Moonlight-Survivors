class_name NovaBurstSkill
extends BaseSkill
## Nova Burst: gelombang cincin di sekitar player, damage + knockback instan.
## Diekstrak apa adanya dari player.gd (_cast_nova + animasi ring di _process);
## camera shake kini lewat signal activated yang didengar player.
##
## Kartu Nova Bergema menambah dentuman susulan: dentuman ke-2/ke-3
## berjarak 0,25 dtk, 70% damage & 50% knockback dari stat final, memakai
## posisi player dan radius efektif SAAT dentuman itu terjadi. Delay
## memakai SceneTreeTimer dengan process_always=false sehingga ikut
## berhenti saat game pause (Level-Up). Efek ring+sparks di-spawn sebagai
## node mandiri per dentuman (pola DashShockwave). Ring memakai quad
## 1:1 piksel dunia (ukuran quad = (radius + padding) * 2, tanpa scale
## node) dan shader nova_ring.gdshader menghitung semua jarak dalam
## piksel dunia dengan kurva ekspansi ease-out kubik; batas terluar
## gelombang tepat di radius efektif. Cooldown hanya sekali; voice hanya
## di dentuman 1, sedangkan SFX + layer bass prosedural dimainkan di semua
## dentuman dengan volume/pitch mengikuti faktor dampak hasil upgrade
## (damage x radius x knockback relatif nilai dasar, digeometri-ratakan).

const NOVA_RADIUS := 175.0
const NOVA_DURATION := 0.45
const NOVA_KNOCKBACK := 420.0
const FALLBACK_DAMAGE := 3.0
const FALLBACK_COOLDOWN := 3.5
const ECHO_DELAY := 0.25
const ECHO_DAMAGE_FACTOR := 0.7
const ECHO_KNOCKBACK_FACTOR := 0.5
const RING_SHADER: Shader = preload("res://shaders/nova_ring.gdshader")
const RING_PADDING := 48.0 # ruang piksel di luar radius untuk duri & halo
const RING_COLOR := Color(0.231, 0.510, 0.961) # #3B82F6 biru elektrik
const BASS_BASE_VOLUME_DB := -15.0 # layer bass prosedural diturunkan: sine <200Hz tak terdengar di speaker HP, cukup jadi badan di headphone/desktop
const SFX_BASE_VOLUME_DB := -5.0 # level nova_boom.ogg (Mixkit 2186 "Blast hit with echo") saat dampak x1
const BASS_SAMPLE_RATE := 22050
const BASS_DURATION := 0.45 # mengikuti umur visual dentuman

@onready var _voice_nova: AudioStreamPlayer = $VoiceNova
@onready var _nova_sfx: AudioStreamPlayer = $NovaSfx
@onready var _bass: AudioStreamPlayer = $NovaBass


func _ready() -> void:
	_bass.stream = _make_bass_thump_stream()
	_nova_sfx.max_polyphony = 3 # dentuman susulan tidak memotong ekor dentuman sebelumnya

# Efek aktif per dentuman (node mandiri di world, di-spawn per dentuman).
var _effect_nodes: Array[Node2D] = []
var _effect_materials: Array[ShaderMaterial] = []
var _effect_radii: Array[float] = []
var _effect_times: Array[float] = []


func activate(_context: Dictionary = {}) -> bool:
	if not is_ready():
		return false
	_begin_cooldown()
	_do_thump(0) # audio dimainkan per dentuman di _do_thump (termasuk echo)
	activated.emit(self)
	var echoes := clampi(int(get_final_stat(&"echo_count")), 0, 2)
	if echoes > 0:
		_schedule_echoes(echoes)
	return true


## Dentuman ke-index (0 = cast pertama 100%). Posisi & radius dibaca
## saat dentuman terjadi, bukan saat cast dimulai.
func _do_thump(index: int) -> void:
	var is_first := index == 0
	var radius := get_final_stat(&"radius")
	var damage := get_final_stat(&"base_damage") * (1.0 if is_first else ECHO_DAMAGE_FACTOR)
	var knockback := get_final_stat(&"knockback") * (1.0 if is_first else ECHO_KNOCKBACK_FACTOR)
	_play_thump_audio(index, damage, knockback, radius)
	var gravitic := get_final_stat(&"nova_pull") > 0.5
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node2D
		if e != null and global_position.distance_to(e.global_position) <= radius:
			if gravitic:
				# Tarikan: dari_pos di seberang musuh menjauhi player,
				# sehingga arah knockback musuh menuju player (setup beam).
				var away := (e.global_position - global_position).normalized()
				e.call("take_damage", damage, e.global_position + away * 120.0, knockback)
			else:
				e.call("take_damage", damage, global_position, knockback)
	_spawn_thump_effect(radius)


## Jeda antar-dentuman ikut pause: SceneTreeTimer process_always=false
## hanya berjalan saat tree tidak pause.
func _schedule_echoes(count: int) -> void:
	for i in count:
		await get_tree().create_timer(ECHO_DELAY, false).timeout
		if not is_instance_valid(self):
			return
		_do_thump(i + 1)


## Bunyi satu dentuman. Voice hanya di dentuman pertama; SFX + bass dimainkan
## di SEMUA dentuman dengan volume/pitch mengikuti dampak dentuman itu:
## makin besar damage/radius/knockback hasil upgrade, makin keras dan makin
## dalam (pitch turun) bunyi ledakannya. Dentuman susulan otomatis lebih
## pelan/tinggi karena damage & knockback-nya memakai faktor echo.
func _play_thump_audio(index: int, damage: float, knockback: float, radius: float) -> void:
	if index == 0:
		_play_voice(_voice_nova)
	var impact := _impact_factor(damage, knockback, radius)
	var boost_db := 20.0 * log(maxf(impact, 0.01)) / log(10.0)
	var pitch := clampf(pow(impact, -0.18), 0.78, 1.12)
	_nova_sfx.volume_db = SFX_BASE_VOLUME_DB + boost_db
	_nova_sfx.pitch_scale = pitch
	_nova_sfx.play() # max_polyphony: tumpang tindih, tidak memotong dentuman sebelumnya
	_bass.volume_db = BASS_BASE_VOLUME_DB + boost_db
	_bass.pitch_scale = pitch
	_bass.play()


## Faktor dampak 0,5..2,8: rata-rata geometris damage x knockback x radius
## relatif nilai dasarnya. Tanpa kartu = 1,0; echo saja = ~0,7 (lebih pelan).
func _impact_factor(damage: float, knockback: float, radius: float) -> float:
	var d_base := maxf(float(get_modified_stat(&"base_damage")), 0.001)
	var k_base := maxf(float(get_modified_stat(&"knockback")), 0.001)
	var r_base := maxf(float(get_modified_stat(&"radius")), 0.001)
	var geo: float = pow(
		maxf(damage / d_base, 0.01) * maxf(knockback / k_base, 0.01) * maxf(radius / r_base, 0.01),
		1.0 / 3.0)
	return clampf(geo, 0.5, 2.8)


func _process(delta: float) -> void:
	_tick_cooldown(delta)
	for i in range(_effect_nodes.size() - 1, -1, -1):
		_effect_times[i] += delta
		var t := clampf(_effect_times[i] / NOVA_DURATION, 0.0, 1.0)
		# Ease-out kubik: hentakan awal cepat (meledak), lalu melambat di radius akhir.
		# Ukuran quad tetap 1:1 piksel dunia; yang bergerak hanya front_radius_px di shader.
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var mat := _effect_materials[i]
		mat.set_shader_parameter("front_radius_px", eased * _effect_radii[i])
		mat.set_shader_parameter("intensity", (1.0 - t) * 1.2)
		if t >= 1.0:
			_effect_nodes[i].queue_free()
			_effect_nodes.remove_at(i)
			_effect_materials.remove_at(i)
			_effect_radii.remove_at(i)
			_effect_times.remove_at(i)


## Spawn efek ring+sparks mandiri untuk satu dentuman di posisi player saat ini.
func _spawn_thump_effect(radius: float) -> void:
	var root := Node2D.new()
	root.global_position = global_position + Vector2(0.0, -34.0)
	var quad_px := (radius + RING_PADDING) * 2.0
	var material := ShaderMaterial.new()
	material.shader = RING_SHADER
	material.set_shader_parameter("intensity", 1.2)
	material.set_shader_parameter("quad_size_px", quad_px)
	material.set_shader_parameter("front_radius_px", 0.0)
	material.set_shader_parameter("seed", randf_range(0.0, 100.0)) # variasi duri per dentuman
	material.set_shader_parameter("ring_color", RING_COLOR)
	var ring := MeshInstance2D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(quad_px, quad_px)
	ring.mesh = quad
	ring.material = material
	ring.scale = Vector2.ONE # quad sudah ukuran dunia; jangan di-scale node
	root.add_child(ring)

	# Sparks mengikuti muka gelombang: kecepatan diskalakan radius efektif / 175.
	var factor := radius / NOVA_RADIUS
	# Goresan tipis radial putih-biru yang menyelaraskan diri ke arah gerak.
	var streaks := CPUParticles2D.new()
	streaks.position = Vector2(0.0, 4.0)
	streaks.amount = 18
	streaks.lifetime = NOVA_DURATION
	streaks.one_shot = true
	streaks.explosiveness = 0.85
	streaks.local_coords = false
	streaks.emitting = false
	streaks.texture = _make_streak_texture()
	streaks.color = Color(0.72, 0.88, 1.0, 0.95)
	streaks.direction = Vector2.RIGHT
	streaks.spread = 180.0
	streaks.gravity = Vector2.ZERO
	streaks.initial_velocity_min = 120.0 * factor
	streaks.initial_velocity_max = 260.0 * factor
	streaks.scale_amount_min = 0.45
	streaks.scale_amount_max = 0.85
	streaks.particle_flag_align_y = true # tekstur goresan memanjang di sumbu Y
	root.add_child(streaks)
	# Titik percikan kecil aksen kuning-oranye terang sebagai kontras.
	var dots := CPUParticles2D.new()
	dots.position = Vector2(0.0, 4.0)
	dots.amount = 12
	dots.lifetime = NOVA_DURATION
	dots.one_shot = true
	dots.explosiveness = 0.85
	dots.local_coords = false
	dots.emitting = false
	dots.texture = _make_radial_dot_texture()
	dots.color = Color(1.0, 0.72, 0.28)
	dots.direction = Vector2.RIGHT
	dots.spread = 180.0
	dots.gravity = Vector2.ZERO
	dots.initial_velocity_min = 90.0 * factor
	dots.initial_velocity_max = 200.0 * factor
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


## Layer bass prosedural: sapuan sine 144->34Hz dengan decay eksponensial
## plus klik transient noise di awal. Dibangkitkan sekali di _ready.
func _make_bass_thump_stream() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = BASS_SAMPLE_RATE
	stream.stereo = false
	var count := int(float(BASS_SAMPLE_RATE) * BASS_DURATION)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var phase := 0.0
	for i in count:
		var t := float(i) / float(BASS_SAMPLE_RATE)
		var freq := 34.0 + 110.0 * exp(-t * 9.0)
		phase += TAU * freq / float(BASS_SAMPLE_RATE)
		var env := exp(-t * 7.0)
		var click := 0.0
		if t < 0.012:
			click = rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.012) * 0.45
		var v := clampf(sin(phase) * 0.85 * env + sin(phase * 2.0) * 0.18 * env + click, -1.0, 1.0)
		data.encode_s16(i * 2, int(round(v * 32767.0)))
	stream.data = data
	return stream


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"radius":
			return NOVA_RADIUS
		&"knockback":
			return NOVA_KNOCKBACK
		&"echo_count":
			return 0.0
		&"base_damage", &"damage":
			return float(_base_stat(&"base_damage"))
		&"cooldown":
			return float(_base_stat(&"cooldown"))
		_:
			return _base_stat(stat_name)


func _fallback_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"base_damage", &"damage":
			return FALLBACK_DAMAGE
		&"cooldown":
			return FALLBACK_COOLDOWN
		&"radius":
			return NOVA_RADIUS
		&"knockback":
			return NOVA_KNOCKBACK
		&"echo_count":
			return 0.0
		_:
			return 0.0
