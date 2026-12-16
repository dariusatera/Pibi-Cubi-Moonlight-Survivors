class_name StaticFieldSkill
extends BaseSkill
## Static Field: aura listrik di sekitar player (katalog arsenal #A4).
## Setiap interval memberi damage kecil ke musuh di dalam radius dan
## memperlambat mereka (slow ditangani EnemyPawn.apply_slow()).
## Scaling level: radius +15px/level, damage +0,5/level, slow factor -0,05/level.
##
## Visual: ColorRect shader listrik (shaders/electric_aura.gdshader) —
## cincin ganda bersegmen + petir bercabang + percikan lantai, HDR untuk
## bloom — dan PointLight2D biru berdenyut, keduanya anak satu Node2D
## induk berskala (1, 0.78) di CENTER_OFFSET supaya pusat dan bentuk
## oval perspektif lantai top-down 3/4-nya identik. Visual, cahaya &
## hum listrik looping (assets/audio/sfx/static_field_hum.ogg, Mixkit
## 2138 "Electricity intense hum") hanya tampil setelah skill didapat.

const CENTER_OFFSET := Vector2(0.0, -20.0)
const SLOW_DURATION := 0.7
const AURA_SHADER: Shader = preload("res://shaders/electric_aura.gdshader")
const HUM_STREAM: AudioStream = preload("res://assets/audio/sfx/static_field_hum.ogg")
const AURA_MIN_SIZE := 320.0 # px; membesar mengikuti radius stat (level)
const LIGHT_TEXTURE_SIZE := 256 # px tekstur radial PointLight2D
const LIGHT_COLOR := Color(0.12, 0.42, 1.0, 1.0) # biru elektrik pekat

var _tick_left := 0.4
var _aura_root: Node2D
var _aura_rect: ColorRect
var _aura_material: ShaderMaterial
var _aura_light: PointLight2D
var _hum_player: AudioStreamPlayer
var _light_energy_target := 0.95
var _flicker_left := 0.0
var _aura_radius_applied := -1.0


func _ready() -> void:
	unlocked = false # eksklusif draft: belum dimiliki di awal permainan
	_setup_aura()


## Bangun induk aura (Node2D di CENTER_OFFSET, skala oval (1, 0.78)) dan
## kedua anaknya: ColorRect shader di position -size/2 dan PointLight2D
## di position ZERO — pusat dan bentuk oval keduanya identik. Rect
## z_index -1 supaya di bawah sprite karakter tapi di atas ground tiles.
func _setup_aura() -> void:
	_aura_root = Node2D.new()
	_aura_root.position = CENTER_OFFSET
	_aura_root.scale = Vector2(1.0, 0.78)
	add_child(_aura_root)
	_aura_material = ShaderMaterial.new()
	_aura_material.shader = AURA_SHADER
	_aura_rect = ColorRect.new()
	_aura_rect.material = _aura_material
	_aura_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aura_rect.z_index = -1
	_aura_root.add_child(_aura_rect)
	_aura_light = PointLight2D.new()
	_aura_light.position = Vector2.ZERO
	_aura_light.color = LIGHT_COLOR
	_aura_light.energy = 0.95
	_aura_light.blend_mode = Light2D.BLEND_MODE_ADD
	_aura_light.texture = _make_light_texture()
	# z sangat rendah supaya cahaya mengenai ground tiles (z -20) juga.
	_aura_light.z_index = -100
	_aura_root.add_child(_aura_light)
	# Hum listrik looping mengikuti visibilitas aura (diatur
	# _set_aura_visible): segmen stabil Mixkit 2138 dengan fade di
	# ujung-ujungnya supaya loop tidak klik.
	# Non-posisional seperti beam hum/charge: sumbernya selalu menempel
	# pemain, jadi atenuasi jarak AudioStreamPlayer2D terhadap kamera
	# (terasa di tepi map saat kamera ke-clamp limit) tidak diperlukan.
	# Gain -10 dB: file aslinya pelan (mean -22.4 dB, peak -8.3 dB), jadi
	# efektif ~-32 dB mean — terdengar jelas sebagai hum aura, tetap di
	# bawah beam hum (-14..-9 dB di atas file yang sudah keras).
	_hum_player = AudioStreamPlayer.new()
	_hum_player.stream = HUM_STREAM
	var hum := HUM_STREAM as AudioStreamOggVorbis
	if hum != null:
		hum.loop = true
	_hum_player.volume_db = -10.0
	add_child(_hum_player)
	_apply_aura_radius(float(get_final_stat(&"radius")))
	_set_aura_visible(false)


## Tekstur radial untuk PointLight2D: alpha 1.0 di pusat, turun ke 0.4
## di 70% radius, dan 0 di 95% — cahaya cepat padam di pinggir sehingga
## tidak ada lingkaran cahaya bulat yang melebar keluar cincin oval.
## RGB putih; warna biru datang dari properti color light-nya.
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


func _set_aura_visible(v: bool) -> void:
	# Induk yang disembunyikan menyembunyikan rect dan light sekaligus;
	# hum looping mengikuti visibilitas yang sama.
	if _aura_root != null:
		_aura_root.visible = v
	if _hum_player != null:
		if v and not _hum_player.playing:
			_hum_player.play()
		elif not v and _hum_player.playing:
			_hum_player.stop()


## Sesuaikan ukuran rect, radius cincin shader, dan jangkauan cahaya
## dengan stat radius sekarang (berubah saat level naik). Rect minimal
## 320px, terpusat di induk dengan position -size/2; skala oval (1, 0.78)
## ada di induk sehingga rect dan light sama-sama oval.
func _apply_aura_radius(radius: float) -> void:
	if _aura_rect == null or absf(radius - _aura_radius_applied) < 0.01:
		return
	_aura_radius_applied = radius
	var size := maxf(AURA_MIN_SIZE, radius * 2.7)
	_aura_rect.size = Vector2(size, size)
	_aura_rect.position = -Vector2(size, size) * 0.5
	if _aura_material != null:
		_aura_material.set_shader_parameter("ring_radius", radius / (size * 0.5))
	if _aura_light != null:
		# Diameter tekstur cahaya = diameter cincin aktual × 1.05, supaya
		# jangkauan cahaya pas dengan cincin oval (bukan lingkaran raksasa).
		var ring_diameter_px := radius * 2.0
		_aura_light.texture_scale = (ring_diameter_px * 1.05) / float(LIGHT_TEXTURE_SIZE)


func _process(delta: float) -> void:
	if not unlocked:
		_set_aura_visible(false)
		return
	_tick_cooldown(delta)
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = float(get_final_stat(&"cooldown")) # kartu tick memodifikasi cooldown
		_pulse()
	_set_aura_visible(true)
	_apply_aura_radius(float(get_final_stat(&"radius")))
	# Denyut cahaya: target energy acak 0.75–1.15 diganti berkala, nilai
	# sekarang mengejar cepat supaya kedipan terasa listrik, bukan strobo.
	_flicker_left -= delta
	if _flicker_left <= 0.0:
		_flicker_left = randf_range(0.05, 0.14)
		_light_energy_target = randf_range(0.75, 1.15)
	if _aura_light != null:
		_aura_light.energy = move_toward(
			_aura_light.energy, _light_energy_target, delta * 12.0)


func get_modified_stat(stat_name: StringName) -> Variant:
	match stat_name:
		&"radius":
			return _add_per_level(120.0, 15.0)
		&"slow_factor":
			return _add_per_level(0.75, -0.05)
		&"slow_duration":
			return SLOW_DURATION
		&"tick_interval":
			var base := float(_base_stat(&"cooldown"))
			return base if base > 0.0 else 0.4
		&"base_damage", &"damage":
			return _add_per_level(float(_base_stat(&"base_damage")), 0.5)
		_:
			return _base_stat(stat_name)


func _center() -> Vector2:
	return global_position + CENTER_OFFSET


func _pulse() -> void:
	var radius := get_final_stat(&"radius")
	var damage := get_final_stat(&"base_damage")
	var slow_factor := float(get_final_stat(&"slow_factor"))
	var slow_duration := float(get_modified_stat(&"slow_duration"))
	var center := _center()
	# Satu iterasi daftar cache per-frame: damage+slow di dalam radius,
	# sekaligus mencari kandidat Static Discharge (pola lama:
	# get_nodes_in_group dua kali per pulse).
	var discharge := get_final_stat(&"static_discharge") > 0.5
	var best: Node2D = null
	var best_dist := radius * 1.8
	for e in EnemyPawn.get_enemies_cached(get_tree()):
		if e == null:
			continue
		var d := center.distance_to(e.global_position + Vector2(0.0, -14.0))
		if d <= radius:
			e.call("take_damage", damage, global_position, 0.0)
			if e.has_method("apply_slow"):
				e.call("apply_slow", slow_factor, slow_duration)
		elif discharge and d < best_dist:
			# Static Discharge: musuh terdekat di luar radius (sampai
			# 1.8x radius), disambar 50% damage tick tanpa slow.
			best_dist = d
			best = e
	if discharge and best != null:
		best.call("take_damage", damage * 0.5, center, 0.0)
		_spawn_discharge_sparks(best.global_position + Vector2(0.0, -14.0))


## Percikan sesaat di titik Static Discharge (burst CPU kecil, bebas
## sendiri setelah 0.6 dtk).
func _spawn_discharge_sparks(at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.amount = 12
	p.lifetime = 0.3
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	p.direction = Vector2.RIGHT
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 130.0
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.12
	p.color = Color(0.6, 0.85, 1.0, 0.95)
	p.texture = _make_light_texture()
	_world_parent().add_child(p)
	p.global_position = at
	p.restart()
	var timer := get_tree().create_timer(0.6, false)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free())
