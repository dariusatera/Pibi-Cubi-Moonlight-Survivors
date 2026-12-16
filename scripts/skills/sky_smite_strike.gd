class_name SkySmiteStrike
extends Node2D
## Efek Sky Smite per meteor: telegraph oval + bayangan membesar
## (0.45 dtk), bola api diagonal dari kiri-atas jatuh (0.4 dtk,
## trail api/asap GPU + PointLight2D + whoosh), lalu ledakan cel
## (gumpalan asap gelap + inti HDR), gelombang kejut tanah bergerigi,
## bekas gosong, kilatan PointLight2D, camera shake dan vignette dim.
## Hidup di world, bukan ikut player. Dipanggil setup() SEBELUM masuk
## tree oleh SkySmiteSkill; damage diterapkan tepat saat impact.
##
## SFX (Mixkit Free License / royalty-free):
## - meteor_impact.mp3: Mixkit "Explosion with rocks debris" (id 1703)
## - meteor_fall.mp3: Mixkit "Meteor whoosh" (id 3024)

const TELEGRAPH_SHADER: Shader = preload("res://shaders/meteor_telegraph.gdshader")
const CORE_SHADER: Shader = preload("res://shaders/meteor_fireball.gdshader")
const SHOCKWAVE_SHADER: Shader = preload("res://shaders/shockwave_ring.gdshader")
const DIM_SHADER: Shader = preload("res://shaders/focus_dim.gdshader")
const IMPACT_SFX: AudioStream = preload("res://assets/audio/sfx/meteor_impact.mp3")
const FALL_SFX: AudioStream = preload("res://assets/audio/sfx/meteor_fall.mp3")

const FALL_TIME := 0.4 # detik meteor meluncur diagonal sampai target
const FALL_OFFSET := Vector2(-300.0, -215.0) # titik mulai relatif target (kiri-atas)
const SHOCKWAVE_TIME := 0.3 # detik cincin gelombang kejut mengembang
const SCORCH_TIME := 2.2 # detik bekas gosong memudar pelan
const LIFETIME := 3.2 # detik total setelah impact sebelum node dibebaskan
const SHAKE_TIME := 0.25
const SHAKE_AMP := 7.0
const DIM_PEAK := 0.35
const METEOR_SIZE := Vector2(128.0, 96.0)

var _damage := 14.0
var _radius := 140.0
var _knockback := 260.0
var _telegraph_total := 0.45
var _time := 0.0
var _impact_t := -1.0 # < 0 = masih fase telegraph + jatuh
var _fall_started := false
var _light_amount := 0.0 # kekuatan cahaya layar post-grade (meteor jatuh -> impact flash)
var _shake_left := 0.0
var _fall_dir := Vector2.RIGHT
var _camera: Camera2D

var _ground_root: Node2D
var _telegraph_rect: ColorRect
var _telegraph_mat: ShaderMaterial
var _shadow_sprite: Sprite2D
var _shockwave_rect: ColorRect
var _shockwave_mat: ShaderMaterial
var _meteor_root: Node2D
var _meteor_rect: ColorRect
var _meteor_light: PointLight2D
var _trail_flame: GPUParticles2D
var _trail_ash: GPUParticles2D
var _explosion_blobs: GPUParticles2D
var _explosion_sparks: GPUParticles2D
var _impact_light: PointLight2D
var _fall_sfx_player: AudioStreamPlayer2D
var _impact_sfx_player: AudioStreamPlayer2D
var _dim_mat: ShaderMaterial


func setup(pos: Vector2, damage: float, radius: float,
		delay: float = 0.45, knockback: float = 260.0) -> void:
	global_position = pos
	_damage = damage
	_radius = radius
	_knockback = knockback
	_telegraph_total = delay


func _ready() -> void:
	_fall_dir = -FALL_OFFSET.normalized()
	_setup_ground_effects()
	_setup_meteor()
	_setup_particles()
	_setup_lights_and_audio()
	_setup_dim()
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		_camera = player.get_node_or_null("Camera2D") as Camera2D


## Telegraph + bayangan + gelombang kejut: semua di bawah induk
## berskala (1, 0.78) supaya ovalnya identik dengan perspektif lantai.
func _setup_ground_effects() -> void:
	_ground_root = Node2D.new()
	_ground_root.scale = Vector2(1.0, 0.78)
	add_child(_ground_root)
	# Bayangan meteor: sprite disc hitam lembut, membesar & menebal
	# mengikuti pendekatan meteor (diatur di _process).
	_shadow_sprite = Sprite2D.new()
	_shadow_sprite.texture = _make_disc_texture(128, 0.55)
	_shadow_sprite.modulate = Color(0.0, 0.0, 0.0, 0.35)
	_shadow_sprite.z_index = -2
	_ground_root.add_child(_shadow_sprite)
	# Telegraph: cincin luar + lingkaran dalam mengecil (shader).
	_telegraph_mat = ShaderMaterial.new()
	_telegraph_mat.shader = TELEGRAPH_SHADER
	_telegraph_rect = ColorRect.new()
	_telegraph_rect.material = _telegraph_mat
	_telegraph_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telegraph_rect.z_index = -1
	_ground_root.add_child(_telegraph_rect)
	# Gelombang kejut + gosong (shader), tampil setelah impact.
	_shockwave_mat = ShaderMaterial.new()
	_shockwave_mat.shader = SHOCKWAVE_SHADER
	_shockwave_rect = ColorRect.new()
	_shockwave_rect.material = _shockwave_mat
	_shockwave_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shockwave_rect.z_index = -1
	_shockwave_rect.visible = false
	_ground_root.add_child(_shockwave_rect)
	_apply_ground_sizes()


func _apply_ground_sizes() -> void:
	var tele_size := _radius * 2.2
	_telegraph_rect.size = Vector2(tele_size, tele_size)
	_telegraph_rect.position = -Vector2(tele_size, tele_size) * 0.5
	var shock_size := _radius * 3.8
	_shockwave_rect.size = Vector2(shock_size, shock_size)
	_shockwave_rect.position = -Vector2(shock_size, shock_size) * 0.5
	_shockwave_mat.set_shader_parameter(
		"target_radius_p", _radius / (shock_size * 0.5))


## Meteor: bola api prosedural tanpa tekstur (gradasi panas inti ->
## tepi, permukaan bergolak) miring mengikuti arah jatuh +
## PointLight2D oranye yang menyinari tanah di bawahnya.
func _setup_meteor() -> void:
	_meteor_root = Node2D.new()
	_meteor_root.position = FALL_OFFSET
	_meteor_root.visible = false
	add_child(_meteor_root)
	var core_mat := ShaderMaterial.new()
	core_mat.shader = CORE_SHADER
	_meteor_rect = ColorRect.new()
	_meteor_rect.material = core_mat
	_meteor_rect.size = METEOR_SIZE
	_meteor_rect.position = -METEOR_SIZE * 0.5
	_meteor_rect.pivot_offset = METEOR_SIZE * 0.5
	_meteor_rect.scale = Vector2(1.25, 0.9)
	_meteor_rect.rotation = _fall_dir.angle()
	_meteor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meteor_root.add_child(_meteor_rect)
	_meteor_light = PointLight2D.new()
	_meteor_light.color = Color(1.0, 0.55, 0.15)
	_meteor_light.energy = 2.0
	_meteor_light.blend_mode = Light2D.BLEND_MODE_ADD
	_meteor_light.texture = _make_light_texture(128, 0.65, 0.35)
	# Diameter 240px terpusat di meteor: kolam cahaya pekat mengikuti
	# kepala api turun, tanpa kabut cahaya lebar ke area sekitarnya.
	_meteor_light.texture_scale = 240.0 / 128.0
	_meteor_light.z_index = -100
	_meteor_root.add_child(_meteor_light)


## Emitter trail (mengikuti posisi meteor, partikel tertinggal di
## dunia) dan emitter ledakan (sekali tembak saat impact).
func _setup_particles() -> void:
	var disc := _make_disc_texture(64, 0.55)
	_trail_flame = _make_particles(64, 0.7, false, disc, _make_particle_mat(
		Vector3(-_fall_dir.x, -_fall_dir.y, 0.0), 16.0, 60.0, 140.0,
		Vector3(0.0, -40.0, 0.0), 0.35, 0.75, 9.0, 2.0,
		PackedFloat32Array([0.0, 0.35, 0.7, 1.0]),
		PackedColorArray([
			Color(2.2, 1.15, 0.4, 0.6), Color(1.7, 0.75, 0.28, 0.45),
			Color(0.35, 0.28, 0.24, 0.3), Color(0.12, 0.11, 0.11, 0.0)])))
	_trail_ash = _make_particles(48, 0.9, false, disc, _make_particle_mat(
		Vector3(-_fall_dir.x, -_fall_dir.y - 0.3, 0.0), 45.0, 10.0, 50.0,
		Vector3(0.0, 55.0, 0.0), 0.12, 0.3, 8.0, 1.0,
		PackedFloat32Array([0.0, 0.4, 0.75, 1.0]),
		PackedColorArray([
			Color(3.0, 1.6, 0.5, 1.0), Color(1.2, 0.5, 0.2, 0.7),
			Color(0.08, 0.07, 0.07, 0.8), Color(0.08, 0.07, 0.07, 0.0)])))
	# Ledakan cel: gumpalan asap gelap (blend normal, tepi disc lebih
	# tegas) dengan inti HDR yang cepat berubah jadi arang gelap.
	var blob_disc := _make_disc_texture(64, 0.78)
	_explosion_blobs = _make_particles(46, 1.1, true, blob_disc, _make_particle_mat(
		Vector3(0.0, -1.0, 0.0), 180.0, 90.0, 300.0,
		Vector3(0.0, -110.0, 0.0), 0.7, 1.5, 14.0, 2.7,
		PackedFloat32Array([0.0, 0.18, 0.38, 1.0]),
		PackedColorArray([
			Color(3.8, 2.1, 0.6, 1.0), Color(3.0, 1.15, 0.3, 0.95),
			Color(0.20, 0.13, 0.10, 0.95), Color(0.12, 0.1, 0.09, 0.0)])))
	_explosion_blobs.explosiveness = 0.9
	# Percikan api cepat (additive).
	_explosion_sparks = _make_particles(30, 0.38, true, disc, _make_particle_mat(
		Vector3(0.0, -1.0, 0.0), 180.0, 260.0, 520.0,
		Vector3(0.0, 420.0, 0.0), 0.08, 0.2, 10.0, 0.5,
		PackedFloat32Array([0.0, 1.0]),
		PackedColorArray([Color(4.0, 2.2, 0.7, 1.0), Color(2.0, 0.8, 0.25, 0.0)])))
	_explosion_sparks.explosiveness = 1.0
	var spark_mat := CanvasItemMaterial.new()
	spark_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_explosion_sparks.material = spark_mat
	for emitter in [_trail_flame, _trail_ash, _explosion_blobs, _explosion_sparks]:
		emitter.emitting = false
		add_child(emitter)


func _make_particles(amount: int, lifetime: float, one_shot: bool,
		texture: Texture2D, mat: ParticleProcessMaterial) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.9
	p.randomness = 0.35
	p.local_coords = false # partikel tertinggal di dunia (trail) / menyebar dari titik
	p.process_material = mat
	p.texture = texture
	return p


func _make_particle_mat(direction: Vector3, spread: float,
		vel_min: float, vel_max: float, gravity: Vector3,
		scale_min: float, scale_max: float, sphere_radius: float,
		damping: float, offsets: PackedFloat32Array,
		colors: PackedColorArray) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = sphere_radius
	mat.direction = direction
	mat.spread = spread
	mat.gravity = gravity
	mat.initial_velocity_min = vel_min
	mat.initial_velocity_max = vel_max
	mat.damping_min = damping * 0.7
	mat.damping_max = damping * 1.2
	mat.scale_min = scale_min
	mat.scale_max = scale_max
	var grad := Gradient.new()
	grad.offsets = offsets
	grad.colors = colors
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	mat.color_ramp = ramp
	return mat


## Kilatan impact: PointLight2D oranye terang (energy di-tween dari 2.6
## ke 0 dalam 0.4 dtk saat impact) + dua player SFX (whoosh jatuh &
## boom impact, Mixkit).
func _setup_lights_and_audio() -> void:
	_impact_light = PointLight2D.new()
	_impact_light.color = Color(1.0, 0.6, 0.2)
	_impact_light.energy = 0.0
	_impact_light.blend_mode = Light2D.BLEND_MODE_ADD
	_impact_light.texture = _make_light_texture(128)
	_impact_light.texture_scale = (_radius * 4.2) / 128.0
	_impact_light.z_index = -100
	add_child(_impact_light)
	_fall_sfx_player = AudioStreamPlayer2D.new()
	_fall_sfx_player.stream = FALL_SFX
	_fall_sfx_player.volume_db = -6.0
	_fall_sfx_player.max_distance = 1400.0
	add_child(_fall_sfx_player)
	_impact_sfx_player = AudioStreamPlayer2D.new()
	_impact_sfx_player.stream = IMPACT_SFX
	_impact_sfx_player.volume_db = -2.0
	_impact_sfx_player.max_distance = 1600.0
	add_child(_impact_sfx_player)


## Vignette dimming sesaat saat ledakan (CanvasLayer di bawah HUD).
func _setup_dim() -> void:
	_dim_mat = ShaderMaterial.new()
	_dim_mat.shader = DIM_SHADER
	var vp_size := get_viewport_rect().size
	if vp_size.y > 0.0:
		_dim_mat.set_shader_parameter("aspect_ratio", vp_size.x / vp_size.y)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var rect := ColorRect.new()
	rect.material = _dim_mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)


## Tekstur disc radial putih dengan tepi tegas-ish (alpha penuh sampai
## 55%, hilang di tepi) untuk partikel & bayangan.
func _make_disc_texture(size_px: int, hard_stop: float) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, hard_stop, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.9),
		Color(1.0, 1.0, 1.0, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = size_px
	tex.height = size_px
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


## Tekstur radial lembut untuk PointLight2D (putih -> transparan).
## Alpha pusat/mid bisa diatur per light: meteor memakai alpha tinggi
## (0.85/0.45) supaya kolam cahayanya pekat mengikuti kepala api;
## impact memakai default lebih lembut (0.55/0.30) agar kilatannya
## tidak meledak putih ter-clamp di grade malam/screen shader.
func _make_light_texture(size_px: int, center_alpha := 0.55,
		mid_alpha := 0.30) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, center_alpha), Color(1.0, 1.0, 1.0, mid_alpha),
		Color(1.0, 1.0, 1.0, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = size_px
	tex.height = size_px
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


func _physics_process(delta: float) -> void:
	if _impact_t < 0.0:
		_time += delta
		var total_pre := _telegraph_total + FALL_TIME
		var prog := clampf(_time / total_pre, 0.0, 1.0)
		_telegraph_mat.set_shader_parameter("progress", prog)
		# Bayangan membesar & menebal seiring meteor mendekat.
		var shadow_scale := lerpf(0.45, 1.05, prog) * (_radius * 2.0 / 128.0)
		_shadow_sprite.scale = Vector2.ONE * shadow_scale
		_shadow_sprite.modulate.a = lerpf(0.35, 0.85, prog)
		if _time >= _telegraph_total:
			if not _fall_started:
				_fall_started = true
				_meteor_root.visible = true
				_trail_flame.emitting = true
				_trail_ash.emitting = true
				# Whoosh dipercepat supaya puncaknya jatuh tepat saat impact.
				_fall_sfx_player.pitch_scale = randf_range(1.4, 1.5)
				_fall_sfx_player.play()
			var ft := clampf((_time - _telegraph_total) / FALL_TIME, 0.0, 1.0)
			_light_amount = lerpf(0.35, 1.0, ft)
			_meteor_root.position = FALL_OFFSET.lerp(Vector2.ZERO, ft * ft)
			_meteor_rect.rotation = _fall_dir.angle() + sin(_time * 9.0) * 0.08
			_trail_flame.position = _meteor_root.position
			_trail_ash.position = _meteor_root.position
		if _time >= total_pre:
			_impact()
	else:
		_impact_t += delta
		# Kilatan layar post-grade memudar mengikuti tween PointLight2D.
		_light_amount = clampf(1.0 - _impact_t / 0.4, 0.0, 1.0)
		_shockwave_mat.set_shader_parameter(
			"ring_progress", clampf(_impact_t / SHOCKWAVE_TIME, 0.0, 1.0))
		_shockwave_mat.set_shader_parameter("scorch_alpha",
			clampf(1.0 - _impact_t / SCORCH_TIME, 0.0, 1.0) * 0.62)
		# Vignette dim: naik penuh sesaat lalu lepas dalam 0.35 dtk.
		_dim_mat.set_shader_parameter("amount",
			DIM_PEAK * clampf(1.0 - _impact_t / 0.35, 0.0, 1.0))
		if _shake_left > 0.0:
			_shake_left -= delta
			var amp := SHAKE_AMP * clampf(_shake_left / SHAKE_TIME, 0.0, 1.0)
			if _camera != null:
				_camera.offset = Vector2(
					randf_range(-amp, amp), randf_range(-amp, amp))
			if _shake_left <= 0.0 and _camera != null:
				_camera.offset = Vector2.ZERO
		if _impact_t >= LIFETIME:
			queue_free()


func _impact() -> void:
	_impact_t = 0.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node2D
		if e == null:
			continue
		if global_position.distance_to(e.global_position + Vector2(0.0, -14.0)) <= _radius:
			e.call("take_damage", _damage, global_position, _knockback)
	_meteor_root.visible = false
	_trail_flame.emitting = false
	_trail_ash.emitting = false
	_fall_sfx_player.stop()
	_telegraph_rect.visible = false
	_shadow_sprite.visible = false
	_shockwave_rect.visible = true
	_explosion_blobs.restart()
	_explosion_sparks.restart()
	_impact_light.energy = 3.2
	var light_tween := create_tween()
	light_tween.tween_property(_impact_light, "energy", 0.0, 0.4)
	_impact_sfx_player.pitch_scale = randf_range(0.92, 1.08)
	_impact_sfx_player.play()
	# Ekor rumble panjang difade sebelum node dibebaskan di LIFETIME.
	var sfx_tween := create_tween()
	sfx_tween.tween_property(_impact_sfx_player, "volume_db", -36.0, 1.2).set_delay(1.6)
	_shake_left = SHAKE_TIME


## --- API cahaya layar (screen-space fake GI, sama seperti beam) -------
## Posisi sumber cahaya di layar: kepala meteor saat jatuh, titik
## impact setelahnya. Dibaca SkillManager -> player.gd -> shader layar.
func get_light_pos_global() -> Vector2:
	if _impact_t >= 0.0 or not _fall_started:
		return global_position
	return global_position + _meteor_root.position


## Kekuatan cahaya layar 0..1: naik mengikuti fase jatuh, kilatan penuh
## sesaat lalu memudar 0.4 dtk setelah impact (ikut tween light fisik).
func get_light_amount() -> float:
	return _light_amount
